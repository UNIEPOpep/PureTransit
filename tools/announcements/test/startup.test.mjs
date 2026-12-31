import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { startEditor } from '../server.mjs';
import { loadPublishing } from '../stores.mjs';
import { signSnapshot } from '../publish.mjs';

// 只使用测试专属目录；不继承用户的密钥、发布状态或云配置。
const cloud = {
  R2_ACCOUNT_ID: 'a'.repeat(32), R2_BUCKET: 'fixture-r2',
  R2_ACCESS_KEY_ID: 'fixture-r2-id', R2_SECRET_ACCESS_KEY: 'synthetic-r2-only',
  OSS_REGION: 'oss-cn-hangzhou', OSS_BUCKET: 'fixture-oss',
  OSS_ACCESS_KEY_ID: 'fixture-oss-id', OSS_ACCESS_KEY_SECRET: 'synthetic-oss-only',
};

async function setup(t) {
  const home = await mkdtemp(join(tmpdir(), 'notices-home-'));
  t.after(() => rm(home, { recursive: true, force: true }));
  const keys = join(home, 'keystores', 'PureTransit', 'notice-keys');
  await mkdir(keys, { recursive: true });
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
  const file = join(keys, 'publish.json');
  const keyFile = join(keys, 'ed25519.pem');
  return { home, keys, file, keyFile, pem, publicKey };
}

async function openOnce(home, env = {}) {
  const app = await startEditor(home, env, 0);
  try {
    const result = await (await fetch(`${app.origin}/api/state`)).json();
    const response = JSON.stringify(result);
    for (const value of [...Object.values(cloud), 'PRIVATE KEY', home]) assert.equal(response.includes(value), false);
    for (const name of ['publish.json', 'ed25519.pem']) assert.equal((await fetch(`${app.origin}/${name}`)).status, 404);
    return result.state;
  } finally {
    await app.close();
  }
}

test('指定端口重启地址不变，端口被占用时明确失败并释放发布锁', async t => {
  const first = await setup(t);
  const second = await setup(t);
  const app = await startEditor(first.home, {}, 0);
  const port = Number(new URL(app.origin).port);
  try {
    await assert.rejects(async () => {
      const duplicate = await startEditor(second.home, {}, port);
      await duplicate.close();
    }, { code: 'EADDRINUSE' });
    assert.equal((await fetch(app.origin)).status, 200);
  } finally {
    await app.close();
  }
  const restarted = await startEditor(second.home, {}, port);
  try {
    assert.equal(restarted.origin, `http://127.0.0.1:${port}`);
  } finally {
    await restarted.close();
  }
});

test('只填文件即可连续启动两次，原私钥可签名、凭据不进浏览器及发布记录', async t => {
  const { home, keys, file, keyFile, pem, publicKey } = await setup(t);
  const body = `\uFEFF${JSON.stringify(cloud, null, 2)}\r\n`;
  await writeFile(file, body);
  await writeFile(keyFile, pem, { mode: 0o600 });
  const { privateKey } = await loadPublishing(home, {});
  const signed = JSON.parse(signSnapshot({ schema: 1, sequence: 1, notices: [] }, privateKey));
  assert.ok(verify(null, Buffer.from(signed.payload, 'base64'), publicKey, Buffer.from(signed.signature, 'base64')));
  for (let run = 0; run < 2; run++) {
    const state = await openOnce(home);
    assert.equal(state.configured, true);
    assert.equal(state.current.sequence, 0);
    assert.deepEqual(state.history, []);
  }
  assert.deepEqual((await readdir(keys)).sort(), ['ed25519.pem', 'publish.json']);
  assert.ok((await readFile(keyFile, 'utf8')) === pem);
  assert.ok((await readFile(file, 'utf8')) === body);
  assert.deepEqual(await readdir(join(home, '.puretransit-notices')), []);
});

test('空模板、缺失、畸形、未填完的文件均只允许编辑，不从环境变量拼接或覆盖文件', async t => {
  const { home, keys, keyFile, file, pem } = await setup(t);
  assert.equal((await openOnce(home)).configured, false);
  assert.deepEqual(await readdir(keys), []);
  await writeFile(keyFile, pem, { mode: 0o600 });
  const env = { ...cloud, NOTICE_SIGNING_KEY_FILE: keyFile };
  assert.equal((await openOnce(home, env)).configured, false);
  const example = await readFile(new URL('../publish.example.json', import.meta.url), 'utf8');
  assert.deepEqual(JSON.parse(example), Object.fromEntries(Object.keys(cloud).map(key => [key, ''])));
  for (const raw of [example, '{bad-json', 'null', JSON.stringify({ ...cloud, R2_SECRET_ACCESS_KEY: '  ' }),
    JSON.stringify({ ...cloud, OSS_ACCESS_KEY_ID: 1 }), JSON.stringify({ ...cloud, OSS_BUCKET: 'invalid/name' }),
    JSON.stringify({ ...cloud, NOTICE_SIGNING_KEY_FILE: 'outside.pem' })]) {
    await writeFile(file, raw);
    assert.equal((await openOnce(home, env)).configured, false);
    assert.equal(await readFile(file, 'utf8'), raw);
  }
});

test('缺私钥、无效私钥或显式指定的公钥不匹配时禁止发布，不创建也不重写私钥', async t => {
  const { home, keys, file, keyFile, pem } = await setup(t);
  await writeFile(file, JSON.stringify(cloud));
  assert.equal((await openOnce(home)).configured, false);
  assert.deepEqual(await readdir(keys), ['publish.json']);
  await writeFile(keyFile, 'not a signing key');
  assert.equal((await openOnce(home)).configured, false);
  assert.equal(await readFile(keyFile, 'utf8'), 'not a signing key');
  await writeFile(keyFile, pem);
  assert.equal((await openOnce(home, { ANNOUNCEMENT_PUBLIC_KEY: 'different' })).configured, false);
});
