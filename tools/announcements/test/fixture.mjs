import { generateKeyPairSync } from 'node:crypto';
import { writeFile } from 'node:fs/promises';
import { signSnapshot } from '../publish.mjs';
import { buildSnapshot } from '../notices.mjs';
import { catalog, draft } from './sample.mjs';

// 只保留一次性公钥和签名信封；私钥从未离开测试进程。
const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const snapshot = buildSnapshot(draft(), { sequence: 0, notices: [] }, catalog, new Date('2026-10-01T01:00:00Z'));
const sample = {
  publicKey: publicKey.export({ type: 'spki', format: 'der' }).subarray(-32).toString('base64'),
  envelope: JSON.parse(signSnapshot(snapshot, privateKey)),
};
await writeFile(new URL('../../../app/test/fixtures/notice_node.json', import.meta.url),
  `${JSON.stringify(sample, null, 2)}\n`, { flag: 'wx' });
