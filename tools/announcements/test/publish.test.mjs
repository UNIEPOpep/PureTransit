import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createPublisher, signSnapshot } from '../publish.mjs';
import { memoryStore, draft, catalog } from './sample.mjs';

async function setup(t) {
  const directory = await mkdtemp(join(tmpdir(), 'notices-test-'));
  const opened = [];
  t.after(async () => {
    for (const session of opened) await session.close();
    await rm(directory, { recursive: true, force: true });
  });
  const keys = generateKeyPairSync('ed25519');
  const stores = { r2: memoryStore(), oss: memoryStore() };
  const options = { directory, privateKey: keys.privateKey, stores, catalog };
  const publisher = await createPublisher(options);
  opened.push(publisher);
  return { ...keys, ...stores, publisher, options, opened };
}

test('生成一份签名原文双写，回读一致才显示同步，确认只使用一次', async t => {
  const { publisher, r2, oss, publicKey } = await setup(t);
  const preview = publisher.preview(draft());
  assert.equal(r2.writes, 0);
  await assert.rejects(publisher.confirm(preview.token, false));
  const result = await publisher.confirm(preview.token, true);
  assert.deepEqual(result.status, { r2: 'ok', oss: 'ok' });
  assert.deepEqual(r2.bytes, oss.bytes);
  const { payload, signature } = JSON.parse(r2.bytes);
  assert.ok(verify(null, Buffer.from(payload, 'base64'), publicKey, Buffer.from(signature, 'base64')));
  const data = JSON.parse(Buffer.from(payload, 'base64'));
  assert.equal(data.sequence, 1);
  assert.deepEqual(data.notices, preview.snapshot.notices);
  await assert.rejects(publisher.confirm(preview.token, true));
  await assert.rejects(publisher.retry(1));
  assert.equal(oss.writes, 1);
});

test('首次分发可确认空清单，无需虚构公告，不能用它清空已有快照', async t => {
  const { publisher, r2, oss } = await setup(t);
  const empty = publisher.preview({ action: 'initialize' });
  assert.deepEqual(empty.snapshot.notices, []);
  assert.equal(r2.writes, 0);
  await publisher.confirm(empty.token, true);
  assert.deepEqual(r2.bytes, oss.bytes);
  assert.equal(publisher.state().current.sequence, 1);
  const release = publisher.preview(draft());
  await publisher.confirm(release.token, true);
  assert.throws(() => publisher.preview({ action: 'initialize' }));
  assert.equal(publisher.state().current.notices.length, 1);
});

test('R2 写入失败、重启后仅补传失败端，复用原字节且不增加序号', async t => {
  const { publisher, r2, oss, options, opened } = await setup(t);
  r2.reject = true;
  const { token } = publisher.preview(draft());
  assert.deepEqual((await publisher.confirm(token, true)).status, { r2: 'failed', oss: 'ok' });
  const original = oss.bytes;
  await publisher.close();
  const restored = await createPublisher(options);
  opened.push(restored);
  r2.reject = false;
  await assert.rejects(restored.retry(0));
  const receipt = await restored.retry(1);
  assert.equal(receipt.sequence, 1);
  assert.equal(oss.writes, 1);
  assert.deepEqual(r2.bytes, original);
  assert.equal(receipt.status.r2, 'ok');
});

test('双端失败不丢快照；回读被改变不报成功；远端新版本不允许覆盖', async t => {
  const { publisher, r2, oss, privateKey } = await setup(t);
  r2.reject = true;
  oss.mismatch = true;
  const preview = publisher.preview(draft());
  const result = await publisher.confirm(preview.token, true);
  assert.deepEqual(result.status, { r2: 'failed', oss: 'failed' });
  r2.reject = false;
  r2.bytes = signSnapshot({ ...preview.snapshot, sequence: 4 }, privateKey);
  oss.mismatch = false;
  const retry = await publisher.retry(1);
  assert.equal(retry.status.r2, 'conflict');
  assert.equal(retry.status.oss, 'ok');
  assert.equal(r2.writes, 1);
});

test('单目录互斥、预览过期、并发确认均不产生第二次上传', async t => {
  const { publisher, options, r2 } = await setup(t);
  await assert.rejects(createPublisher(options));
  const old = publisher.preview(draft());
  const fresh = publisher.preview(draft());
  await assert.rejects(publisher.confirm(old.token, true));
  const results = await Promise.allSettled([publisher.confirm(fresh.token, true), publisher.confirm(fresh.token, true)]);
  assert.equal(results.filter(r => r.status === 'fulfilled').length, 1);
  assert.equal(r2.writes, 1);
  assert.equal(publisher.state().history.length, 1);
});

test('存在同序冲突时不得通过另发一期覆盖，撤回其他公告不删除独立草稿', async t => {
  const { publisher, privateKey, r2 } = await setup(t);
  const first = publisher.preview(draft());
  await publisher.confirm(first.token, true);
  await publisher.save({ title: '另一条尚未整理的公告' });
  const pending = publisher.preview({ ...first.snapshot.notices[0], action: 'withdraw' });
  r2.bytes = signSnapshot({ ...first.snapshot, sequence: 2 }, privateKey);
  const receipt = await publisher.confirm(pending.token, true);
  assert.equal(receipt.status.r2, 'conflict');
  assert.equal(publisher.state().draft?.title, '另一条尚未整理的公告');
  assert.throws(() => publisher.preview(draft()), /冲突/);
  assert.equal(r2.writes, 1);
});

test('缺少密钥只能本地保存、预览，改稿后之前的确认失效', async t => {
  const { options, publisher, r2, opened } = await setup(t);
  await publisher.close();
  const local = await createPublisher({ ...options, privateKey: null });
  opened.push(local);
  const preview = local.preview(draft());
  await assert.rejects(local.confirm(preview.token, true));
  await local.save({ title: '未完稿' });
  assert.equal(local.state().draft.title, '未完稿');
  assert.equal(local.state().configured, false);
  assert.equal(r2.writes, 0);
});
