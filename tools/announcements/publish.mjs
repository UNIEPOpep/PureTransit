import { createPublicKey, randomUUID, sign, verify } from 'node:crypto';
import { mkdir, open, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { buildSnapshot, requireInput } from './notices.mjs';

const LIMIT = 1024 * 1024;
const destinations = ['r2', 'oss'];
const allowed = ['id', 'revision', 'action', 'title', 'body', 'category', 'priority', 'citywide',
  'routes', 'stops', 'startsAt', 'endsAt', 'source', 'sourceUrl', 'sourcePublishedAt', 'relatedId'];

export function signSnapshot(snapshot, privateKey) {
  const bytes = Buffer.from(JSON.stringify(snapshot));
  const result = Buffer.from(JSON.stringify({ payload: bytes.toString('base64'),
    signature: sign(null, bytes, privateKey).toString('base64') }));
  requireInput(result.length <= LIMIT, '快照超过 1 MiB，请缩短正文或清理历史。');
  return result;
}

function readSnapshot(bytes, publicKey) {
  requireInput(bytes.length <= LIMIT, '快照过大。');
  const { payload, signature } = JSON.parse(bytes);
  const raw = Buffer.from(payload, 'base64');
  if (publicKey) requireInput(verify(null, raw, publicKey, Buffer.from(signature, 'base64')), '快照签名不一致。');
  const data = JSON.parse(raw);
  requireInput(data.schema === 1 && Number.isSafeInteger(data.sequence) && data.sequence > 0 &&
    Array.isArray(data.notices), '快照无法识别。');
  return data;
}

// 仅单维护者使用。任一端读不到旧对象（确认为不存在除外），不能盲写。
async function send(store, bytes, sequence, publicKey) {
  try {
    const remote = await store.get();
    if (remote != null) {
      if (bytes.equals(remote)) return 'ok';
      try {
        if (readSnapshot(remote, publicKey).sequence >= sequence) return 'conflict';
      } catch {
        return 'conflict'; // 远端非同一签名链，须人工核对。
      }
    }
    await store.put(Buffer.from(bytes));
    const back = await store.get();
    return back != null && bytes.equals(back) ? 'ok' : 'failed';
  } catch {
    return 'failed'; // SDK 错误可能包含请求细节，不回传到页面或日志。
  }
}

export async function publish(bytes, stores, publicKey, status = {}) {
  const { sequence } = readSnapshot(bytes, publicKey);
  const entries = await Promise.all(destinations.map(async name => [name, status[name] === 'ok'
    ? 'ok' : await send(stores[name], bytes, sequence, publicKey)]));
  return Object.fromEntries(entries);
}

async function readState(file) {
  try {
    return JSON.parse(await readFile(file, 'utf8'));
  } catch (error) {
    if (error.code === 'ENOENT') return { draft: null, history: [], envelope: null };
    throw error;
  }
}

export async function createPublisher({ directory, privateKey, stores, catalog }) {
  const configured = Boolean(privateKey?.asymmetricKeyType === 'ed25519' && stores?.r2 && stores?.oss);
  const publicKey = configured ? createPublicKey(privateKey) : null;
  await mkdir(directory, { recursive: true, mode: 0o700 });
  const file = join(directory, 'state.json');
  const lock = join(directory, 'editor.lock');
  const handle = await open(lock, 'wx', 0o600);
  let closed = false;
  async function close() {
    if (closed) return;
    closed = true;
    await handle.close();
    await rm(lock);
  }
  let data, current;
  try {
    await handle.writeFile(String(process.pid));
    data = await readState(file);
    current = data.envelope ? readSnapshot(Buffer.from(data.envelope), publicKey) : { sequence: 0, notices: [] };
    requireInput(current.sequence === (data.history.at(-1)?.sequence ?? 0), '本地历史与快照不一致。');
  } catch (error) {
    await close();
    throw error;
  }
  let pending = null;
  let busy = false;
  function available() {
    requireInput(!busy && !closed, '正在处理其他操作，请稍后刷新。');
  }
  async function exclusive(operation) {
    available();
    busy = true;
    pending = null;
    try { return await operation(); } finally { busy = false; }
  }
  async function commit(next) {
    const temp = join(directory, `state-${randomUUID()}.tmp`);
    await writeFile(temp, JSON.stringify(next), { flag: 'wx', mode: 0o600, flush: true });
    await rename(temp, file);
    data = next;
  }
  async function deliver() {
    const receipt = data.history.at(-1);
    const status = await publish(Buffer.from(data.envelope), stores, publicKey, receipt.status);
    const result = { ...receipt, status };
    await commit({ ...data, history: [...data.history.slice(0, -1), result] });
    return result;
  }
  return {
    close,
    state: () => structuredClone({ configured, draft: data.draft, history: data.history, current, busy }),
    async save(input) {
      return exclusive(async () => {
        const draft = input == null ? null : Object.fromEntries(allowed.filter(k => Object.hasOwn(input, k)).map(k => [k, input[k]]));
        await commit({ ...data, draft });
      });
    },
    preview(input) {
      available();
      pending = null;
      requireInput(!Object.values(data.history.at(-1)?.status ?? {}).includes('conflict'), '远端版本冲突，请核对并恢复正确的发布记录后再发布。');
      const snapshot = buildSnapshot(input, current, catalog);
      const size = 4 * Math.ceil(Buffer.byteLength(JSON.stringify(snapshot)) / 3) + 117;
      requireInput(size <= LIMIT, '快照超过 1 MiB，请缩短正文或清理历史。');
      const previous = current.notices.find(n => n.id === input.id);
      const action = input.action ?? (previous ? 'edit' : 'create');
      pending = { token: randomUUID(), snapshot, action, previous, expires: Date.now() + 300000 };
      return structuredClone(pending);
    },
    async confirm(token, approved) {
      available();
      requireInput(configured && approved === true, '需要完整发布配置和发布确认。');
      requireInput(pending && pending.token === token && pending.expires > Date.now(), '预览已过期，请重新核对。');
      const { snapshot, action, previous } = pending;
      return exclusive(async () => {
        const envelope = signSnapshot(snapshot, privateKey).toString();
        const item = action === 'archive' ? previous : snapshot.notices[0];
        const receipt = { sequence: snapshot.sequence, at: snapshot.publishedAt, action,
          id: item?.id ?? null, title: item?.title ?? '初始空清单', revision: item?.revision ?? null,
          status: { r2: 'pending', oss: 'pending' } };
        // 先原子落盘，再接触任一存储；断电后按原字节补传。
        const preserveDraft = action === 'initialize' || (['withdraw', 'archive'].includes(action) && data.draft?.id !== item.id);
        const draft = preserveDraft ? data.draft : null;
        await commit({ draft, history: [...data.history, receipt], envelope });
        current = snapshot;
        return deliver();
      });
    },
    async retry(sequence) {
      available();
      const last = data.history.at(-1);
      requireInput(configured && last && sequence === last.sequence && Object.values(last.status).some(s => s !== 'ok'),
        '只能补传当前未同步的快照。');
      return exclusive(deliver);
    },
  };
}
