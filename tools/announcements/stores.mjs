import { createPrivateKey, createPublicKey } from 'node:crypto';
import { readFile, realpath } from 'node:fs/promises';
import { isAbsolute, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { requireInput } from './notices.mjs';

export const objectKey = 'announcements/latest.json';
const mime = 'application/json; charset=utf-8';
const cache = 'public, max-age=60, must-revalidate';
const root = fileURLToPath(new URL('../../', import.meta.url));

export async function externalPath(path) {
  requireInput(isAbsolute(path), '请指定绝对路径。');
  const target = await realpath(path);
  const rel = relative(await realpath(root), target);
  requireInput(isAbsolute(rel) || /^\.\.[\\/]/.test(rel), '私钥与发布记录必须放在仓库之外。');
  return target;
}

export async function signingKey(env) {
  if (!env.NOTICE_SIGNING_KEY_FILE || !env.ANNOUNCEMENT_PUBLIC_KEY) return null;
  const key = createPrivateKey(await readFile(await externalPath(env.NOTICE_SIGNING_KEY_FILE)));
  requireInput(key.asymmetricKeyType === 'ed25519', '公告私钥类型不正确。');
  const raw = createPublicKey(key).export({ type: 'spki', format: 'der' }).subarray(-32).toString('base64');
  requireInput(raw === env.ANNOUNCEMENT_PUBLIC_KEY && raw !== 'KmgtEYK6cYHhxxg3JCD9YcM2vKnGNJEyWKqfS83mxcs=',
    '公钥不匹配或与数据包公钥相同。');
  return key;
}

async function readBounded(stream) {
  let size = 0;
  const chunks = [];
  for await (const chunk of stream) {
    size += chunk.length;
    requireInput(size <= 1024 * 1024, '远端对象超限。');
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

export async function createStores(env) {
  const { R2_ACCOUNT_ID, R2_BUCKET, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY,
    OSS_REGION, OSS_BUCKET, OSS_ACCESS_KEY_ID, OSS_ACCESS_KEY_SECRET } = env;
  if (![R2_ACCOUNT_ID, R2_BUCKET, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY,
    OSS_REGION, OSS_BUCKET, OSS_ACCESS_KEY_ID, OSS_ACCESS_KEY_SECRET].every(Boolean)) return null;
  const bucket = /^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/;
  requireInput(/^[a-f\d]{32}$/i.test(R2_ACCOUNT_ID) && /^oss-[a-z0-9-]+$/.test(OSS_REGION) &&
    bucket.test(OSS_BUCKET) && bucket.test(R2_BUCKET), '请核对两个存储桶和地域。');
  const { S3Client, PutObjectCommand, GetObjectCommand } = await import('@aws-sdk/client-s3');
  const { default: OSS } = await import('ali-oss');
  const s3 = new S3Client({ region: 'auto', endpoint: `https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com`,
    credentials: { accessKeyId: R2_ACCESS_KEY_ID, secretAccessKey: R2_SECRET_ACCESS_KEY },
    maxAttempts: 2, requestChecksumCalculation: 'WHEN_REQUIRED', responseChecksumValidation: 'WHEN_REQUIRED' });
  const oss = new OSS({ region: OSS_REGION, bucket: OSS_BUCKET, accessKeyId: OSS_ACCESS_KEY_ID,
    accessKeySecret: OSS_ACCESS_KEY_SECRET, secure: true, authorizationV4: true, timeout: 20000 });
  const object = { Bucket: R2_BUCKET, Key: objectKey };
  return {
    r2: {
      async get() {
        try {
          const result = await s3.send(new GetObjectCommand(object), { abortSignal: AbortSignal.timeout(20000) });
          return await readBounded(result.Body);
        } catch (error) {
          if (error.name === 'NoSuchKey') return null;
          throw error;
        }
      },
      async put(bytes) {
        await s3.send(new PutObjectCommand({ ...object, Body: bytes, ContentType: mime, CacheControl: cache }),
          { abortSignal: AbortSignal.timeout(20000) });
      },
    },
    oss: {
      async get() {
        try {
          return await readBounded((await oss.getStream(objectKey)).stream);
        } catch (error) {
          if (error.code === 'NoSuchKey') return null;
          throw error;
        }
      },
      async put(bytes) {
        await oss.put(objectKey, bytes, { mime, headers: { 'Cache-Control': cache } });
      },
    },
  };
}
