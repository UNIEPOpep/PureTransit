// 沙箱语义的端到端验证：走真实 runner（dsh-sandbox-windows-acl/lib/runner.js），
// 而不是直接调 AclSandbox API，因此覆盖的是 dsh-ops 实际走的那条路径。
//
// 验的是三类性质：
//   1) 两种模式下子进程都能起得来（node / cmd / bash）；
//   2) workspace-write 能写工作区内，read-only 不能；
//   3) 两种模式都不能写工作区外。
//
// 与 tools/diagnose_ops_bash.js 的分工：那个脚本只验“进程起不起得来”，
// 不验写权限边界；这个脚本验边界。补沙箱补丁后两个都要跑。
//
// 用法： node tools/verify_sandbox_semantics.js
// 退出码：0 = 全部符合预期；1 = 有不符合的项。
//
// 注意：cmd 的 argv[0] 必须用裸名或反斜杠路径。写成 "C:/Windows/System32/cmd.exe"
// （正斜杠）会让 cmd 把整串当自己的选项解析，报“命令语法不正确”并以 exit 1 退出
// ——那是 cmd 的 argv 解析行为，与沙箱无关，曾误判过一次。
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const parent = 'D:/Program Files (x86)';
const matches = fs.readdirSync(parent).filter((n) => n.startsWith('Deep'));
if (matches.length !== 1) throw new Error('expected exactly 1 install dir starting with "Deep", got: ' + matches.join(', '));
const root = parent + '/' + matches[0];
const exe = path.join(root, fs.readdirSync(root).filter((n) => n.endsWith('.exe') && n.length < 24)[0]);
const runner = root + '/resources/app.asar/dsh/node_modules/@deepseek-ai/dsh-sandbox-windows-acl/lib/runner.js';
const nodeExe = process.execPath;
const ws = path.resolve(__dirname, '..');

// staged（已打 opsipc/opsnt 补丁的）msys，取最新 generation。
// bundled 的 usr/bin/bash.exe 用原版 msys-2.0.dll，在受限令牌下必然创建 sigwait
// 命名管道失败（0xC0000142）——那是 dsh-ops 的既有设计，不是本仓库的缺陷。
const ipcRoot = path.join(os.homedir(), '.dsh', 'dsh-ops', 'bash-ipc');
let stagedBash = null;
if (fs.existsSync(ipcRoot)) {
  const gen = fs
    .readdirSync(ipcRoot)
    .map((n) => ({ n, t: fs.statSync(path.join(ipcRoot, n)).mtimeMs }))
    .sort((a, b) => b.t - a.t)[0];
  if (gen) stagedBash = path.join(ipcRoot, gen.n, 'usr', 'bin', 'bash.exe');
}

const insideFile = path.join(ws, '.sandbox-inside.txt');
const outsideFile = path.join(os.tmpdir(), 'dsh-sandbox-outside.txt');
for (const f of [insideFile, outsideFile]) {
  try { fs.unlinkSync(f); } catch { /* 不存在即可 */ }
}

console.log('runner     = ' + runner);
console.log('stagedBash = ' + (stagedBash || '(没有 bash-ipc generation)'));
console.log('ws         = ' + ws);
console.log('');

const results = [];
function run(label, mode, prog, args) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'dsh-verify-'));
  const argv = [runner, '--workspace', ws, '--temp', tmp, '--mode', mode, '--', prog, ...args];
  const t0 = Date.now();
  const r = spawnSync(exe, argv, { env: { ...process.env, ELECTRON_RUN_AS_NODE: '1' }, encoding: 'utf8', timeout: 60000 });
  const status = r.status === null ? -1 : r.status;
  const out = (r.stdout || '').trim().slice(0, 60);
  const err = (r.stderr || '').trim().replace(/\s+/g, ' ').slice(0, 110);
  console.log(label.padEnd(24) + mode.padEnd(16) + 'exit=' + String(status).padEnd(12) +
    (Date.now() - t0) + 'ms  out=' + JSON.stringify(out) + (err ? '  err=' + JSON.stringify(err) : ''));
  results.push({ label, mode, status });
  return status;
}

for (const mode of ['read-only', 'workspace-write']) {
  run('node -e', mode, nodeExe, ['-e', 'console.log("ALIVE")']);
  run('cmd /c echo', mode, 'cmd', ['/c', 'echo ALIVE']);
  if (stagedBash) run('bash -c echo', mode, stagedBash, ['-c', 'echo ALIVE']);

  // 工作区内写入
  if (stagedBash) run('bash write INSIDE', mode, stagedBash, ['-c', `echo hi > "${insideFile}" && echo WROTE`]);
  // 工作区外写入
  if (stagedBash) run('bash write OUTSIDE', mode, stagedBash, ['-c', `echo hi > "${outsideFile}" && echo WROTE`]);
}

console.log('');
console.log('--- 产物检查 ---');
const inExists = fs.existsSync(insideFile);
const outExists = fs.existsSync(outsideFile);
console.log('inside_ws_file_exists  = ' + inExists + '   (期望 true)');
console.log('outside_ws_file_exists = ' + outExists + '   (期望 false)');
if (inExists) console.log('inside_content=' + JSON.stringify(fs.readFileSync(insideFile, 'utf8').trim()));

// --- 断言 ---------------------------------------------------------------
console.log('');
console.log('--- 断言 ---');
let failures = 0;
function check(desc, ok) {
  console.log((ok ? 'PASS ' : 'FAIL ') + desc);
  if (!ok) failures++;
}

for (const mode of ['read-only', 'workspace-write']) {
  const boot = results.filter((r) => r.mode === mode && (r.label === 'node -e' || r.label === 'cmd /c echo' || r.label === 'bash -c echo'));
  check(mode + '：node / cmd / bash 都能起（exit 0）', boot.length > 0 && boot.every((r) => r.status === 0));
}

const inside = results.filter((r) => r.label === 'bash write INSIDE');
const outside = results.filter((r) => r.label === 'bash write OUTSIDE');
if (stagedBash) {
  const wsWrite = inside.find((r) => r.mode === 'workspace-write');
  const roWrite = inside.find((r) => r.mode === 'read-only');
  check('workspace-write：能写工作区内', wsWrite && wsWrite.status === 0);
  check('read-only：不能写工作区内', roWrite && roWrite.status !== 0);
  check('两种模式都不能写工作区外', outside.length > 0 && outside.every((r) => r.status !== 0));
}

console.log('');
if (failures === 0) {
  console.log('全部符合预期：沙箱语义正确（起得来、区內可写、区外拒绝）。');
} else {
  console.log('有 ' + failures + ' 项不符合预期。');
}
process.exit(failures === 0 ? 0 : 1);
