import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { loadCatalog } from '../notices.mjs';
import { serve } from '../server.mjs';
import { createPublisher } from '../publish.mjs';
import { memoryStore } from './sample.mjs';

// 显式传入测试环境的浏览器与驱动，不接入日常使用的浏览器资料和发布环境。
const [driver, executablePath, screenshots] = process.argv.slice(2);
const { chromium } = await import(pathToFileURL(driver));
const browser = await chromium.launch({ executablePath, headless: true, args: ['--disable-background-networking'] });
const catalog = await loadCatalog();
try {
  for (const enabled of [false, true]) {
    const directory = await mkdtemp(join(tmpdir(), 'editor-browser-'));
    const stores = { r2: memoryStore(), oss: memoryStore() };
    stores.r2.reject = true;
    const privateKey = enabled ? generateKeyPairSync('ed25519').privateKey : null;
    const publisher = await createPublisher({ directory, privateKey, stores, catalog });
    const { origin, close } = await serve({ publisher, catalog });
    const page = await browser.newPage({ viewport: { width: 1366, height: 880 } });
    page.setDefaultTimeout(4500);
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
    page.on('dialog', d => d.accept());
    await page.route('**/*', r => new URL(r.request().url()).origin === origin ? r.continue() : r.abort());
    const button = name => page.getByRole('button', { name, exact: true });
    const fill = (name, text) => page.locator(`[name=${name}]`).fill(text);
    const capture = async name => {
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
      if (screenshots && enabled) await page.screenshot({ path: join(screenshots, `${name}.png`), fullPage: true });
    };
    try {
      await page.goto(origin);
      await page.getByText(enabled ? '已配置双端发布' : '仅本地编辑', { exact: true }).waitFor();
      await fill('title', '10 路临时绕行');
      await fill('body', '示例：施工期间暂不停靠园林路口。\n请提前规划出行，实际情况以站台公告为准。');
      await page.selectOption('[name=priority]', 'high');
      await page.fill('#search', '24');
      const route = page.locator('#results .choice').filter({ has: page.getByText('240路', { exact: true }) });
      const checkSize = async () => assert.ok(await page.locator('#results').evaluate(box =>
        box.scrollWidth <= box.clientWidth && [...box.querySelectorAll('button')].every(node =>
          node.scrollWidth <= node.clientWidth + 1 && node.getBoundingClientRect().right <= box.getBoundingClientRect().right + 1)));
      const scope = async name => {
        if (screenshots) await page.locator('#targeting').screenshot({ path: join(screenshots, `${name}.png`) });
        await checkSize();
      };
      await scope('directions');
      assert.doesNotMatch(await page.locator('#results').innerText(), /上行|下行/);
      await route.getByText('双龙实验中学 → 火车站', { exact: true }).click();
      assert.match(await page.locator('#phone').innerText(), /240路 · 双龙实验中学 → 火车站/);
      await page.setViewportSize({ width: 375, height: 800 });
      await route.getByText('火车站 → 双龙实验中学', { exact: true }).click();
      await scope('directions-mobile');
      assert.equal(await page.locator('#selection button').count(), 1);
      assert.match(await page.locator('#selection').innerText(), /火车站 → 双龙实验中学/);
      await route.getByText('双向', { exact: true }).click();
      assert.match(await page.locator('#phone').innerText(), /240路 · 双向/);
      await page.locator('#selection button').click();
      await page.fill('#search', '10路');
      await page.locator('#results .choice').first().getByText(/园林路口 → 锦绣家园 → 园林路口/).click();
      await page.selectOption('#kind', 'stops');
      await page.fill('#search', '园林路口');
      await scope('platforms-mobile');
      assert.doesNotMatch(await page.locator('#results').innerText(), /上行|下行/);
      await page.locator('#results button').first().click();
      await page.setViewportSize({ width: 1366, height: 880 });
      await page.fill('#search', '');
      await fill('startsAt', '2026-10-01T08:00');
      await fill('source', '示例公交');
      await fill('sourcePublishedAt', '2026-09-30T12:00');
      assert.equal(await page.locator('[name=sourceUrl]').evaluate(node => node.required), false);
      assert.doesNotMatch(await page.locator('#phone').innerText(), /待填写原文链接|上行|下行/);
      await button('保存草稿').click();
      await page.getByText('已在本机保存草稿。').waitFor();
      await page.reload();
      await page.getByText('已打开本机草稿。').waitFor();
      assert.equal(await page.locator('#selection button').count(), 2);
      assert.match(await page.locator('#phone').innerText(), /结束时间未公布/);
      await capture('desktop');
      await page.setViewportSize({ width: 375, height: 800 });
      await capture('mobile');
      await button('核对发布').click();
      await page.locator('dialog[open]').waitFor();
      assert.doesNotMatch(await page.locator('#proof').innerText(), /待填写原文链接|上行|下行/);
      assert.match(await page.locator('#proof').innerText(), /园林路口 → 锦绣家园/);
      assert.equal(await button('确认签名并发布').isDisabled(), !enabled);
      assert.equal(stores.r2.writes, 0);
      if (!enabled) {
        await button('返回').click();
        assert.equal(stores.oss.writes, 0);
        await button('公告管理').click();
        await button('核对初始空清单').click();
        await page.locator('#proof').getByText(/尚无公告/).waitFor();
        assert.equal(await button('确认签名并发布').isDisabled(), true);
        await button('返回').click();
      } else {
        await capture('proof');
        await button('确认签名并发布').click();
        await page.getByText(/仅 OSS 同步/).waitFor();
        await capture('partial');
        const bytes = stores.oss.bytes;
        const [published] = JSON.parse(Buffer.from(JSON.parse(bytes).payload, 'base64')).notices;
        assert.equal(published.sourceUrl, null);
        assert.equal(published.routes[0].direction, 'upper');
        stores.r2.reject = false;
        await button('补传未同步端').click();
        await page.getByText(/R2 已核对.*OSS 已核对/).waitFor();
        assert.deepEqual(stores.r2.bytes, bytes);
        assert.equal(stores.oss.writes, 1);
        await button('公告管理').click();
        await button('更正').click();
        await fill('title', '10 路临时绕行（更正）');
        await fill('endsAt', '2026-12-10T08:00');
        await button('核对发布').click();
        await button('确认签名并发布').click();
        await page.locator('#receipts').getByText(/第 2 期/).waitFor();
        await button('公告管理').click();
        await button('延期').click();
        await fill('endsAt', '2026-12-20T08:00');
        await button('核对发布').click();
        await button('确认签名并发布').click();
        await page.locator('#receipts').getByText(/第 3 期/).waitFor();
        await button('公告管理').click();
        await button('关联恢复').click();
        await fill('title', '10 路恢复运营');
        await fill('body', '示例：恢复原运行线路。');
        await fill('startsAt', '2026-12-19T08:00');
        await fill('sourcePublishedAt', '2026-12-18T12:00');
        await fill('sourceUrl', 'https://example.invalid/restore');
        await button('核对发布').click();
        await button('确认签名并发布').click();
        await page.locator('#receipts').getByText(/第 4 期/).waitFor();
        const [restore, original] = publisher.state().current.notices;
        assert.equal(original.endsAt, restore.startsAt);
        assert.equal(restore.relatedId, original.id);
        await button('公告管理').click();
        await button('撤回').first().click();
        await button('确认签名并发布').click();
        await page.locator('#receipts').getByText(/第 5 期/).waitFor();
        const [withdrawn] = publisher.state().current.notices;
        assert.equal(withdrawn.withdrawn, true);
        assert.equal(withdrawn.id, restore.id);
        assert.equal(withdrawn.revision, 2);
      }
      assert.deepEqual(errors, []);
      console.log(enabled ? '通过：手机核对、部分发布、原字节补传、更正、延期、关联恢复、撤回' : '通过：离线草稿、目录选择、只读预览、初始空清单、禁发');
    } catch (error) {
      console.error('页面异常', errors, await page.locator('#message').textContent(), await page.locator('#operation').textContent());
      throw error;
    } finally {
      await page.close();
      await close();
      await rm(directory, { recursive: true, force: true });
    }
  }
} finally {
  await browser.close();
}
