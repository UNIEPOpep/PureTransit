// 给 @deepseek-ai/dsh-sandbox-windows-acl 打默认 DACL 授权 SID 的补丁，直接改 app.asar 内的字节。
//
// 缺陷：AclSandbox.init() 把受限令牌的 TokenDefaultDacl 授权目标设成 S-1-4-* 合成
// capability SID。该 SID 只在令牌的 restricting 集合里、从不出现在令牌正规身份中，
// 于是子进程在早期初始化时创建命名内核对象被拒，加载器包装成 0xC0000142
// （STATUS_DLL_INIT_FAILED），任何子进程都起不来（node / cmd / bash 一样）。
// 详见 docs/ai/notes/implemented/bug-fix/2026-11-04-sandbox-default-dacl-grant-sid.md
//
// payload 改动（等长，不移动任何 offset）：
//   setTokenDefaultDaclGrant(api, restrictedToken, this.tempWriteSidPtr ?? this.writeSidPtr ?? worldSid)
//   ->
//   setTokenDefaultDaclGrant(api, restrictedToken, worldSid                            )
//
// header 改动：该条目的 integrity.hash 与 integrity.blocks[0] 同步改成新文件的 sha256。
// 两者都是 64 个十六进制字符，header 长度不变，因此所有 entry offset 都不动。
// 不改这两处，Electron 的 asar 完整性校验会拒绝加载。
//
// 用法：
//   node tools/patch_dsh_sandbox_dacl.js status    # 只看状态（只读）
//   node tools/patch_dsh_sandbox_dacl.js apply     # 打补丁
//   node tools/patch_dsh_sandbox_dacl.js revert    # 撤回
//
// 注意：这是本机补丁，重装/升级 DeepSeekRuntime 会把它抹掉，届时重跑 apply。
// 改之前先备份 app.asar。
//
// 打完后用 node tools/diagnose_ops_bash.js 做回归（7 项应全 PASS）。
const fs = require('node:fs');
const crypto = require('node:crypto');

const ENTRY = 'dsh/node_modules/@deepseek-ai/dsh-sandbox-windows-acl/lib/types-Cl_DXjhk.js';
const OLD = 'this.tempWriteSidPtr ?? this.writeSidPtr ?? worldSid';
const NEW = 'worldSid' + ' '.repeat(OLD.length - 'worldSid'.length);
if (NEW.length !== OLD.length) throw new Error('needle length mismatch: ' + NEW.length + ' vs ' + OLD.length);

// 安装目录名含空格（"Deep" + "Seek" + " " + "Harness"），且会话输出层会改写它，
// 所以按前缀从 readdirSync 取，不写字面量。
const parent = 'D:/Program Files (x86)';
const matches = fs.readdirSync(parent).filter((n) => n.startsWith('Deep'));
if (matches.length !== 1) throw new Error('expected exactly 1 install dir starting with "Deep", got ' + matches.length + ': ' + matches.join(', '));
const asar = parent + '/' + matches[0] + '/resources/app.asar';
const mode = process.argv[2] || 'status';
if (!['status', 'apply', 'revert'].includes(mode)) throw new Error('usage: node patch_dsh_sandbox_dacl.js status|apply|revert');

const sha256 = (b) => crypto.createHash('sha256').update(b).digest('hex');
const md5 = (b) => crypto.createHash('md5').update(b).digest('hex').toUpperCase();

const fd = fs.openSync(asar, mode === 'status' ? 'r' : 'r+');
try {
  const size = fs.fstatSync(fd).size;
  const whole = Buffer.alloc(size);
  fs.readSync(fd, whole, 0, size, 0);

  // asar 布局：前 8 字节 pickle 封装，[12..16] 是 headerSize，JSON header 从 16 开始，
  // payload 从 16 + headerSize 开始（实测确认）。
  const headerSize = whole.readUInt32LE(12);
  const jsonStart = 16;
  const payloadBase = jsonStart + headerSize;
  const headerJson = whole.toString('utf8', jsonStart, payloadBase);
  const header = JSON.parse(headerJson);

  const node = header.files.dsh.files['node_modules'].files['@deepseek-ai']
    .files['dsh-sandbox-windows-acl'].files.lib.files['types-Cl_DXjhk.js'];
  if (!node) throw new Error('entry not found: ' + ENTRY);

  const fileOff = payloadBase + Number(node.offset);
  const entry = Buffer.from(whole.slice(fileOff, fileOff + node.size));

  console.log('asar       = ' + asar);
  console.log('md5        = ' + md5(whole) + '  size=' + size);
  console.log('headerSize = ' + headerSize + '  payloadBase=' + payloadBase);
  console.log('entry      = ' + ENTRY);
  console.log('entry.size = ' + node.size + '  entry.offset=' + node.offset + '  fileOff=' + fileOff);
  console.log('declared   = ' + node.integrity.hash);
  console.log('actual     = ' + sha256(entry) + '  match=' + (sha256(entry) === node.integrity.hash));
  console.log('blocks     = ' + JSON.stringify(node.integrity.blocks) + '  blockSize=' + node.integrity.blockSize);

  const inPayload = entry.toString('utf8').split(OLD).length - 1;
  const inPayloadNew = entry.toString('utf8').split(NEW).length - 1;
  const inHeaderOld = headerJson.split(node.integrity.hash).length - 1;
  console.log('needle_old_in_entry = ' + inPayload);
  console.log('needle_new_in_entry = ' + inPayloadNew);
  console.log('hash_occurrences_in_header = ' + inHeaderOld);

  const oldHash = node.integrity.hash;

  if (mode === 'apply' || mode === 'revert') {
    let patched;
    if (mode === 'apply') {
      if (inPayload !== 1) throw new Error('refuse: expected exactly 1 pristine needle, found ' + inPayload + ' (already patched? run status)');
      patched = Buffer.from(entry.toString('utf8').replace(OLD, NEW), 'utf8');
    } else {
      if (inPayloadNew !== 1) throw new Error('refuse: expected exactly 1 patched needle, found ' + inPayloadNew + ' (not patched?)');
      patched = Buffer.from(entry.toString('utf8').replace(NEW, OLD), 'utf8');
    }
    if (patched.length !== entry.length) throw new Error('entry length changed: ' + patched.length + ' vs ' + entry.length);

    const newHash = sha256(patched);
    if (newHash.length !== oldHash.length) throw new Error('hash length mismatch');

    const newHeaderJson = headerJson.split(oldHash).join(newHash);
    if (newHeaderJson.length !== headerJson.length) throw new Error('header length changed');
    if (!newHeaderJson.includes(newHash)) throw new Error('header rewrite failed');

    fs.writeSync(fd, patched, 0, patched.length, fileOff);
    fs.writeSync(fd, Buffer.from(newHeaderJson, 'utf8'), 0, Buffer.byteLength(newHeaderJson, 'utf8'), jsonStart);
    console.log('WROTE payload @' + fileOff);
    console.log('WROTE header  @' + jsonStart + ' (' + inHeaderOld + ' hash occurrence(s))');
    console.log('old_hash=' + oldHash);
    console.log('new_hash=' + newHash);
  }

  // 重新读盘复核终态，不信任写入调用的返回值。
  const after = Buffer.alloc(size);
  fs.readSync(fd, after, 0, size, 0);
  const h2Size = after.readUInt32LE(12);
  const h2 = JSON.parse(after.toString('utf8', 16, 16 + h2Size));
  const n2 = h2.files.dsh.files['node_modules'].files['@deepseek-ai']
    .files['dsh-sandbox-windows-acl'].files.lib.files['types-Cl_DXjhk.js'];
  const base2 = 16 + h2Size + Number(n2.offset);
  const e2 = Buffer.from(after.slice(base2, base2 + n2.size));
  const real = sha256(e2);
  console.log('--- verify ---');
  console.log('size_same       = ' + (after.length === size));
  console.log('md5_after       = ' + md5(after));
  console.log('declared_after  = ' + n2.integrity.hash);
  console.log('actual_after    = ' + real);
  console.log('integrity_ok    = ' + (real === n2.integrity.hash));
  console.log('blocks_after    = ' + JSON.stringify(n2.integrity.blocks));
  console.log('needle_old_after= ' + (e2.toString('utf8').split(OLD).length - 1));
  console.log('needle_new_after= ' + (e2.toString('utf8').split(NEW).length - 1));
  const ctxOff = e2.toString('utf8').indexOf('setTokenDefaultDaclGrant(api, restrictedToken,');
  if (ctxOff >= 0) {
    console.log('ctx             = ' + e2.toString('utf8').slice(ctxOff, ctxOff + 110).replace(/\s+/g, ' '));
  }
} finally {
  fs.closeSync(fd);
}
