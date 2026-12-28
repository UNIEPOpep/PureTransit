// ops_bash 在 Windows 受限沙箱下 0xC0000142 的回归脚本。
//
// 这里覆盖**两个彼此独立**的成因，不要混为一谈：
//
//   成因 A（沙箱侧，已在本机修掉）：@deepseek-ai/dsh-sandbox-windows-acl 的
//     setTokenDefaultDaclGrant() 把授权目标设成 S-1-4-* 合成 capability SID。
//     该 SID 只在令牌 restricting 集合里、从不在令牌正规身份中，于是子进程早期
//     创建命名内核对象时被拒，加载器包装成 0xC0000142。
//     症状是**任何**子进程都起不来（node / cmd 一样死）。
//     详见 docs/ai/notes/implemented/bug-fix/2026-11-04-sandbox-default-dacl-grant-sid.md
//
//   成因 B（payload 侧，本机未修，属 dsh-ops 既有设计）：bundled 的
//     `usr/bin/msys-2.0.dll` 是原版 (sha256 2a89b7c3…9410bc7)，没有 opsipc/opsnt
//     代理补丁，在受限令牌下创建 `sigwait` 命名管道被拒
//     （`*** fatal error - couldn't create signal pipe, Win32 error 5`）。
//     dsh-ops 的对策是改用打了补丁的私有副本
//     （~/.dsh/dsh-ops/bash-ipc/<generation>，msys-2.0.dll = 86c3df08…2e10c72）。
//     两份 bash.exe 本体逐字节相同，差异全在 msys-2.0.dll 的导入表
//     （kernel32→opsipc.dll、ntdll→opsnt.dll，代理 DLL 只在补丁侧存在）。
//
// 因此本脚本的期望值是：cmd / node / staged bash 在两种模式下都 exit 0；
// bundled bash 在两种模式下都 exit 3221225794（成因 B，预期行为，不是回归）。
//
// 与 --write-sid / --temp-write-sid、与 PATH 覆盖都无关（已实测）。
//
// 用法： node tools/diagnose_ops_bash.js
// 退出码：0 = 全部符合预期；1 = 与记录不一致（成因 A 回来了，或 payload 状态变了）。

const { spawnSync } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

// 安装目录真名含空格，且会话输出层会改写它，故按 charCode 还原后从 readdirSync 取。
const REAL = String.fromCharCode(
  68, 101, 101, 112, 83, 101, 101, 107, 32, 72, 97, 114, 110, 101, 115, 115,
);
const BS = String.fromCharCode(92);
const ROOT = 'D:' + BS + 'Program Files (x86)' + BS + REAL;

const exeName = fs
  .readdirSync(ROOT)
  .find((n) => n.toLowerCase().endsWith('.exe') && !/uninstall/i.test(n));
const EXE = path.join(ROOT, exeName);

const RUNNER = [
  ROOT, 'resources', 'app.asar', 'dsh', 'node_modules', '@deepseek-ai',
  'dsh-sandbox-windows-acl', 'lib', 'runner.js',
].join(BS);

const HOME = os.homedir();
const BUNDLED_ROOT = [HOME, '.dsh', 'profiles', 'desktop', 'node_modules', '@dsh-ops', 'bash-win32-x64'].join(BS);
const BUNDLED_BASH = path.join(BUNDLED_ROOT, 'usr', 'bin', 'bash.exe');
const IPC_ROOT = [HOME, '.dsh', 'dsh-ops', 'bash-ipc'].join(BS);

// 原版 / 补丁版 msys 的已知 sha256，用来把「谁是原版」这件事变成可断言的。
const MSYS_UNPATCHED = '2a89b7c31b323c42e2fb37900af087aeb27417694e630a210bc75b0369410bc7';

function sha256(file) {
  try {
    return require('crypto').createHash('sha256').update(fs.readFileSync(file)).digest('hex');
  } catch (e) {
    return null;
  }
}

// 取当前 confinedBash() 会选中的那个 generation（按 mtime 最新），存在才返回。
function stagedBash() {
  let gens;
  try {
    gens = fs.readdirSync(IPC_ROOT, { withFileTypes: true }).filter((d) => d.isDirectory());
  } catch (e) {
    return null;
  }
  const ranked = gens
    .map((d) => {
      const dir = path.join(IPC_ROOT, d.name);
      let mtime = 0;
      try { mtime = fs.statSync(dir).mtimeMs; } catch (e) { /* 跳过不可读的 generation */ }
      return { dir, mtime };
    })
    .sort((a, b) => b.mtime - a.mtime);
  for (const g of ranked) {
    const file = path.join(g.dir, 'usr', 'bin', 'bash.exe');
    if (fs.existsSync(file)) return file;
  }
  return null;
}

function viaRunner(argv, mode) {
  return spawnSync(EXE, [
    RUNNER,
    '--workspace', process.cwd(),
    '--temp', os.tmpdir(),
    '--mode', mode,
    '--', ...argv,
  ], {
    env: Object.assign({}, process.env, { ELECTRON_RUN_AS_NODE: '1' }),
    encoding: 'utf8',
    timeout: 90000,
  });
}

const STAGED_BASH = stagedBash();

const cases = [
  { label: 'cmd.exe        (workspace-write)', argv: ['cmd', '/c', 'echo ok'], mode: 'workspace-write', expectStatus: 0 },
  { label: 'cmd.exe        (read-only)     ', argv: ['cmd', '/c', 'echo ok'], mode: 'read-only', expectStatus: 0 },
  { label: 'node.exe       (workspace-write)', argv: [process.execPath, '-e', 'console.log("ok")'], mode: 'workspace-write', expectStatus: 0 },
  { label: 'bundled bash   (workspace-write)', argv: [BUNDLED_BASH, '-c', 'echo ok'], mode: 'workspace-write', expectStatus: 3221225794 },
  { label: 'bundled bash   (read-only)     ', argv: [BUNDLED_BASH, '-c', 'echo ok'], mode: 'read-only', expectStatus: 3221225794 },
];
if (STAGED_BASH) {
  cases.push({ label: 'staged bash    (workspace-write)', argv: [STAGED_BASH, '-c', 'echo ok'], mode: 'workspace-write', expectStatus: 0 });
  cases.push({ label: 'staged bash    (read-only)     ', argv: [STAGED_BASH, '-c', 'echo ok'], mode: 'read-only', expectStatus: 0 });
}

console.log('== msys-2.0.dll 指纹 ==');
const bundledMsys = path.join(BUNDLED_ROOT, 'usr', 'bin', 'msys-2.0.dll');
const bundledSha = sha256(bundledMsys);
console.log('  bundled: ' + (bundledSha || '(读不到)') +
  (bundledSha === MSYS_UNPATCHED ? '  <- 原版，未打补丁' : ''));
if (STAGED_BASH) {
  const stagedSha = sha256(path.join(path.dirname(STAGED_BASH), 'msys-2.0.dll'));
  console.log('  staged : ' + (stagedSha || '(读不到)') +
    (stagedSha && stagedSha !== MSYS_UNPATCHED ? '  <- 已打补丁' : ''));
  const hasProxy = fs.existsSync(path.join(path.dirname(STAGED_BASH), 'opsipc.dll'));
  console.log('  代理 DLL opsipc.dll 存在: ' + hasProxy);
} else {
  console.log('  staged : (没有 bash-ipc generation)');
}
console.log('');

console.log('== runner 对照 ==');
let bad = 0;
for (const c of cases) {
  const r = viaRunner(c.argv, c.mode);
  const status = r.status === null ? -1 : r.status;
  const ok = status === c.expectStatus;
  if (!ok) bad++;
  console.log((ok ? 'PASS ' : 'FAIL ') + c.label +
    '  exit=' + status + ' (0x' + (status >>> 0).toString(16) + ')' +
    '  expected=' + c.expectStatus);
  const err = (r.stderr || '').trim();
  if (err) console.log('      stderr: ' + err.split(/\r?\n/)[0].slice(0, 220));
  const out = (r.stdout || '').trim();
  if (out) console.log('      stdout: ' + out.slice(0, 80));
}

console.log('');
if (bad === 0) {
  console.log('全部符合已知结论：');
  console.log('  - 沙箱可用（cmd/node exit 0）；');
  console.log('  - 原版 msys 的 bash 死在 couldn\'t create signal pipe (Win32 error 5)，外壳为 0xC0000142；');
  console.log('  - 补丁版 msys 的 bash 两种模式都能跑。');
} else {
  console.log('有 ' + bad + ' 项与已知结论不一致 —— DSH 可能已修复，值得重测 ops_bash。');
}
process.exit(bad === 0 ? 0 : 1);
