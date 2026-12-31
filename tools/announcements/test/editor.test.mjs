import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { buildSnapshot, loadCatalog } from '../notices.mjs';
import { createPublisher } from '../publish.mjs';
import { serve } from '../server.mjs';
import { createStores, objectKey } from '../stores.mjs';
import { memoryStore, draft, catalog } from './sample.mjs';

const empty = { sequence: 0, notices: [] };

test('目录只输出线路、方向、站台和站序，保留同名站的不同 ID', async () => {
  const data = await loadCatalog();
  assert.ok(data.routes.length > 0 && data.stops.length > 0);
  assert.deepEqual(Object.keys(data.stops[0]).sort(), ['direction', 'id', 'line', 'name', 'sequence']);
  assert.ok(new Set(data.stops.map(s => s.name)).size < data.stops.length);
  for (const route of data.routes) assert.ok(route.directions.every(d => ['upper', 'down'].includes(d)));
});

test('按具体方向的站序展示起终点，保留两向不同站牌，环线补途经站', async () => {
  const data = await loadCatalog();
  const labels = name => data.routes.find(r => r.name === name).labels;
  assert.equal(labels('240路').upper, '双龙实验中学 → 火车站');
  assert.equal(labels('240路').down, '火车站 → 双龙实验中学');
  assert.match(labels('245路').upper, /^小车河路首末站① → /);
  assert.match(labels('245路').down, / → 小车河路首末站②$/);
  assert.match(labels('10路').upper, /^园林路口 → 锦绣家园 → 园林路口/);
  for (const route of data.routes) {
    for (const dir of route.directions) assert.ok(route.labels[dir]);
  }
});

test('现场公告可没有原文链接；保留发布单位和时间，填写链接仍只接受 HTTPS', () => {
  for (const sourceUrl of [null, undefined, '', '   ']) {
    const [notice] = buildSnapshot({ ...draft(), sourceUrl }, empty, catalog).notices;
    assert.equal(notice.sourceUrl, null);
    assert.equal(notice.source, '示例公交');
    assert.equal(notice.sourcePublishedAt, '2026-09-29T00:00:00.000Z');
    const [edited] = buildSnapshot({ ...notice, sourceUrl: draft().sourceUrl }, { sequence: 1, notices: [notice] }, catalog).notices;
    assert.equal(edited.sourceUrl, draft().sourceUrl);
  }
  for (const sourceUrl of [false, 'http://example.invalid/a', '无', 'javascript:void(0)', 'https://user@example.invalid/']) {
    assert.throws(() => buildSnapshot({ ...draft(), sourceUrl }, empty, catalog));
  }
  assert.throws(() => buildSnapshot({ ...draft(), sourceUrl: null, sourcePublishedAt: '' }, empty, catalog));
});

test('范围和时间须有依据，未知结束时间保留为空；不能伪造目录、原文或高修订号', () => {
  const first = buildSnapshot(draft(), empty, catalog);
  const notice = first.notices[0];
  assert.equal(notice.endsAt, null);
  for (const change of [
    { startsAt: '2026-10-01T12:00:00' }, { startsAt: '2026-09-31T12:00:00Z' },
    { sourceUrl: 'file:///a' }, { sourceUrl: 'https://user@example.invalid/' }, { source: '' },
    { endsAt: '2026-08-01T00:00:00Z' }, { priority: '!' }, { title: '' }, { body: '' },
    { citywide: true }, { routes: [], stops: [] }, { routes: [{ id: 'R1', name: '示例线', direction: 'west' }] },
    { stops: [{ id: 'B', name: '错误站名' }] }, { id: notice.id, revision: 10 }, { relatedId: 'no' },
  ]) assert.throws(() => buildSnapshot({ ...draft(), ...change }, first, catalog));
  const edit = buildSnapshot({ ...notice, title: '更正' }, first, catalog);
  assert.equal(edit.notices[0].revision, 2);
  assert.throws(() => buildSnapshot(notice, edit, catalog));
  const withdrawn = buildSnapshot({ ...edit.notices[0], action: 'withdraw' }, edit, catalog);
  assert.equal(withdrawn.notices[0].withdrawn, true);
  assert.equal(withdrawn.notices[0].revision, 3);
  assert.throws(() => buildSnapshot({ ...notice, action: 'archive' }, first, catalog));
  assert.equal(buildSnapshot({ ...withdrawn.notices[0], action: 'archive' }, withdrawn, catalog).notices.length, 0);
});

test('延期保留原 ID，恢复公告明确关联并结束原影响，非自动推测', () => {
  const first = buildSnapshot({ ...draft(), endsAt: '2026-12-20T12:00:00Z' }, empty, catalog);
  const n = first.notices[0];
  const extended = buildSnapshot({ ...n, action: 'extend', endsAt: '2026-12-30T12:00:00Z' }, first, catalog);
  assert.equal(extended.notices[0].id, n.id);
  assert.throws(() => buildSnapshot({ ...n, action: 'extend', endsAt: n.endsAt }, first, catalog));
  const recovery = buildSnapshot({ ...draft(), category: 'recovery', relatedId: n.id,
    action: 'recover', startsAt: '2026-12-28T12:00:00Z' }, extended, catalog);
  assert.equal(recovery.notices[0].relatedId, n.id);
  assert.equal(recovery.notices[1].endsAt, recovery.notices[0].startsAt);
});

test('本地网页只接受同源确认，浏览器不能传入路径或上传目标', async t => {
  const directory = await mkdtemp(join(tmpdir(), 'editor-api-'));
  const stores = { r2: memoryStore(), oss: memoryStore() };
  const { privateKey } = generateKeyPairSync('ed25519');
  const publisher = await createPublisher({ directory, privateKey, stores, catalog });
  const { origin, close } = await serve({ publisher, catalog });
  t.after(async () => { await close(); await rm(directory, { recursive: true, force: true }); });
  assert.ok(origin.startsWith('http://127.0.0.1:'));
  const page = await fetch(origin);
  assert.match(await page.text(), /出行公告/);
  assert.match(page.headers.get('content-security-policy'), /frame-ancestors 'none'/);
  assert.equal((await fetch(`${origin}/state.json`)).status, 404);
  const { csrf, state } = await (await fetch(`${origin}/api/state`)).json();
  assert.equal(state.configured, true);
  assert.ok(csrf);
  assert.equal('privateKey' in state, false);
  const post = (method, body, headers = {}) => fetch(`${origin}/api/${method}`, {
    method: 'POST', headers: { 'content-type': 'application/json', 'x-notice-csrf': csrf, origin, ...headers },
    body: JSON.stringify(body),
  });
  assert.equal((await post('save', {}, { origin: 'https://example.invalid' })).status, 403);
  assert.equal((await post('save', {}, { 'x-notice-csrf': '' })).status, 403);
  assert.equal((await post('save', { body: 'a'.repeat(200000) })).status, 413);
  assert.equal((await post('preview', { ...draft(), source: '' })).status, 400);
  const { token } = await (await post('preview', draft())).json();
  assert.ok(token);
  assert.equal((await post('confirm', { token, approved: false })).status, 400);
  await post('save', { title: '已修改' });
  assert.equal((await post('confirm', { token, approved: true })).status, 400);
  assert.equal(stores.oss.writes, 0);
  const fresh = await (await post('preview', draft())).json();
  assert.equal((await post('confirm', { token: fresh.token, approved: true })).status, 200);
  assert.deepEqual(stores.r2.bytes, stores.oss.bytes);
});

test('未配置云存储禁用；适配器始终读写同一固定对象', async () => {
  assert.equal(await createStores({}), null);
  assert.equal(objectKey, 'announcements/latest.json');
});

test('已发布关联恢复后，修改恢复日期须同步原公告，不把失效日期留在旧时间', () => {
  const first = buildSnapshot(draft(), empty, catalog);
  const recovery = buildSnapshot({ ...draft(), category: 'recovery', relatedId: first.notices[0].id,
    action: 'recover', startsAt: '2026-12-28T12:00:00Z' }, first, catalog);
  const corrected = buildSnapshot({ ...recovery.notices[0], startsAt: '2026-12-29T10:00:00Z' }, recovery, catalog);
  assert.equal(corrected.notices[1].endsAt, corrected.notices[0].startsAt);
  assert.equal(corrected.notices[1].revision, 3);
});
