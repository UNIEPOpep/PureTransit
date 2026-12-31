import { randomUUID } from 'node:crypto';
import { readFile, mkdir } from 'node:fs/promises';
import { createServer } from 'node:http';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { InputError, loadCatalog, requireInput } from './notices.mjs';
import { createPublisher } from './publish.mjs';
import { createStores, externalPath, signingKey } from './stores.mjs';

const pages = new Map([
  ['/', ['index.html', 'text/html']], ['/style.css', ['style.css', 'text/css']],
  ['/editor.js', ['editor.js', 'text/javascript']],
]);

async function readBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > 128 * 1024) throw new RangeError();
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString()); }
  catch { throw new InputError('无法解析表单。'); }
}

export async function serve({ publisher, catalog }) {
  const csrf = randomUUID();
  let origin;
  const server = createServer(async (req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Content-Security-Policy', "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'");
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
    res.setHeader('Referrer-Policy', 'no-referrer');
    function json(status, value) {
      res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
      res.end(JSON.stringify(value));
    }
    const forbidden = () => json(403, { error: '请从本机编辑器打开。' });
    try {
      const h = req.headers;
      if (`http://${h.host}` !== origin || (h.origin && h.origin !== origin) ||
          (h['sec-fetch-site'] && !['none', 'same-origin'].includes(h['sec-fetch-site']))) return forbidden();
      if (req.method === 'GET') {
        if (req.url === '/api/state') return json(200, { csrf, state: publisher.state() });
        if (req.url === '/api/catalog') return json(200, catalog);
        if (pages.has(req.url)) {
          const [name, type] = pages.get(req.url);
          const body = await readFile(new URL(`public/${name}`, import.meta.url));
          res.writeHead(200, { 'Content-Type': `${type}; charset=utf-8` });
          return res.end(body);
        }
      } else if (req.method === 'POST') {
        if (h.origin !== origin || h['x-notice-csrf'] !== csrf || h['content-type'] !== 'application/json') return forbidden();
        if (Number(h['content-length']) > 128 * 1024) return json(413, { error: '表单过大。' });
        const body = await readBody(req);
        requireInput(body && typeof body === 'object' && !Array.isArray(body), '表单类型不正确。');
        switch (req.url) {
          case '/api/save': await publisher.save(body); return json(200, { saved: true });
          case '/api/preview': return json(200, publisher.preview(body));
          case '/api/confirm': return json(200, await publisher.confirm(body.token, body.approved));
          case '/api/retry':
            requireInput(body.approved === true, '请确认补传。');
            return json(200, await publisher.retry(body.sequence));
        }
      }
      json(404, { error: '没有这个操作。' });
    } catch (error) {
      if (error instanceof InputError) return json(400, { error: error.message });
      if (error instanceof RangeError) return json(413, { error: '数据超限。' });
      json(500, { error: '操作未完成，请刷新并核对本机记录和同步结果。' });
    }
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  origin = `http://127.0.0.1:${server.address().port}`;
  return { origin, async close() {
    await new Promise(resolve => server.close(resolve));
    await publisher.close();
  } };
}

async function main() {
  const env = process.env;
  const directory = env.NOTICE_STATE_DIR || join(homedir(), '.puretransit-notices');
  await mkdir(directory, { recursive: true, mode: 0o700 });
  const outside = await externalPath(directory);
  const catalog = await loadCatalog();
  let stores = null, privateKey = null;
  try {
    privateKey = await signingKey(env);
    if (privateKey) stores = await createStores(env);
  } catch {
    console.error('发布配置未通过检查，已禁用上传。');
  }
  const publisher = await createPublisher({ directory: outside, privateKey, stores, catalog });
  const editor = await serve({ publisher, catalog }).catch(async error => { await publisher.close(); throw error; });
  console.log(`出行公告编辑器：${editor.origin}（仅限本机，按 Ctrl+C 关闭）`);
  process.once('SIGINT', () => editor.close());
  process.once('SIGTERM', () => editor.close());
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  main().catch(() => {
    console.error('编辑器启动失败，请检查目录权限、编辑器锁、公告公钥和历史快照。');
    process.exitCode = 1;
  });
}
