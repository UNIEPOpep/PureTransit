const $ = id => document.getElementById(id);
const form = $('form');
const field = name => form.elements.namedItem(name);
const actions = { initialize: '首次分发', create: '新建公告', edit: '更正公告', extend: '延期', withdraw: '撤回', recover: '关联恢复', archive: '移除历史' };
const linesByName = new Map();
const stopsById = new Map();
const priorities = { normal: '一般', high: '重要', urgent: '紧急' };
const statuses = { pending: '待核对', failed: '未同步', ok: '已核对', conflict: '版本冲突' };
const fields = ['title', 'body', 'priority', 'category', 'source', 'sourceUrl'];
const dates = ['startsAt', 'endsAt', 'sourcePublishedAt'];
let catalog, state, csrf, current, pending, dirty = false, busy = false;

function tag(name, text, className) {
  const element = document.createElement(name);
  element.textContent = text;
  if (className) element.className = className;
  return element;
}
function button(label, click) {
  const node = tag('button', label);
  node.type = 'button';
  node.onclick = click;
  return node;
}
function message(text = '', error = false) {
  $('message').textContent = text;
  $('message').hidden = !text;
  $('message').classList.toggle('error', error);
  if (text) $('message').scrollIntoView({ block: 'nearest' });
}
async function api(name, body) {
  const response = await fetch(`/api/${name}`, body === undefined ? {} : {
    method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Notice-CSRF': csrf },
    body: JSON.stringify(body),
  });
  const result = await response.json();
  if (!response.ok) throw new Error(result.error);
  return result;
}
async function run(task) {
  if (busy) return;
  busy = true;
  $('confirm').disabled = true;
  document.querySelector('main').inert = true;
  message();
  try { await task(); }
  catch (error) {
    $('dialog').close();
    message(error instanceof TypeError ? '无法连接本地编辑器，请重启后核对发布记录。' : error.message, true);
  } finally {
    document.querySelector('main').inert = false;
    busy = false;
  }
}
function page(id) {
  message();
  for (const node of document.querySelectorAll('main > section')) node.hidden = node.id !== id;
  for (const tab of document.querySelectorAll('[data-page]')) {
    if (tab.dataset.page === id) tab.setAttribute('aria-current', 'page');
    else tab.removeAttribute('aria-current');
  }
  window.scrollTo(0, 0);
}
function local(date) {
  if (!date) return '';
  const ms = Date.parse(date);
  return Number.isFinite(ms) ? new Date(ms + 8 * 3600000).toISOString().slice(0, 16) : '';
}
function time(date) { return local(date).replace('T', ' '); }
function phase(item) {
  if (item.withdrawn) return '已撤回';
  if (Date.parse(item.endsAt) <= Date.now()) return '已到期';
  return Date.parse(item.startsAt) > Date.now() ? '即将生效' : '生效中';
}
function scopeText(row) {
  if (row.direction) {
    const route = linesByName.get(row.name);
    const label = row.direction === 'both' ? '双向' : route?.id === row.id && route.labels[row.direction];
    return `${row.name} · ${label || '方向未知'}`;
  }
  const stop = stopsById.get(row.id);
  if (!stop || stop.name !== row.name) return `${row.name} · 方向未知`;
  const label = linesByName.get(stop.line)?.labels[stop.direction] || '方向未知';
  return `${row.name} · ${stop.line}（${label}）第 ${stop.sequence} 站`;
}
function renderNotice(box, n) {
  const label = [...field('category').options].find(o => o.value === n.category)?.textContent;
  const scope = n.citywide ? '全市' : [...n.routes, ...n.stops].map(scopeText).join('、');
  const start = time(n.startsAt);
  box.replaceChildren(
    tag('strong', `${label} · ${priorities[n.priority]}${start ? ` · ${phase(n)}` : ''}`),
    tag('h3', n.title || '公告标题'),
    tag('p', `影响范围：${scope || '尚未选择'}`),
    tag('small', `${start || '待填写生效时间'}${n.endsAt ? ` 至 ${time(n.endsAt)}` : ' 起，结束时间未公布'}（北京时间）`),
    tag('p', n.body || '公告正文', 'detail'),
    tag('small', `原文：${n.source || '待填写发布单位'}　${time(n.sourcePublishedAt)}`, 'credit'),
    ...(n.sourceUrl?.trim() ? [tag('small', n.sourceUrl.trim())] : []),
  );
  if (n.updatedAt) box.append(tag('small', `整理时间：${time(n.updatedAt)} · 第 ${n.revision} 版`));
  if (n.relatedId) box.append(tag('small', `关联：${state.current.notices.find(p => p.id === n.relatedId)?.title || n.relatedId}`));
  box.append(tag('small', '由项目维护者独立整理，非官方发布。请以运营企业最新通知为准。'));
}
function input() {
  const n = { ...current, citywide: field('citywide').checked };
  if (n.citywide) { n.routes = []; n.stops = []; }
  for (const key of fields) n[key] = field(key).value;
  for (const key of dates) n[key] = field(key).value ? `${field(key).value}:00+08:00` : null;
  return n;
}
function preview() {
  const n = input();
  $('targeting').hidden = n.citywide;
  renderNotice($('phone'), n);
  $('exposure').textContent = n.priority === 'normal' ? '一般公告只在公告中心和相关详情页展示。' :
    n.citywide ? '首页提示所有尚未阅读本修订的乘客。' : '仅向收藏匹配且未读的乘客显示首页提示。';
}
function changed() {
  pending = null;
  dirty = true;
  message();
  preview();
}
function renderSelection() {
  $('selection').replaceChildren();
  for (const kind of ['routes', 'stops']) {
    for (const row of current[kind]) {
      $('selection').append(button(`${scopeText(row)}　移除`, () => {
        current[kind] = current[kind].filter(v => v !== row);
        renderSelection(); changed();
      }));
    }
  }
}
function search() {
  const kind = $('kind').value;
  const q = $('search').value.trim().toLowerCase();
  $('search').placeholder = kind === 'routes' ? '输入线路名或编号' : '输入站名、线路名或站台标识';
  $('results').replaceChildren();
  if (!q) {
    $('hint').textContent = `本地目录：${catalog.routes.length} 条线路、${catalog.stops.length} 个站台。可多选。`;
    return;
  }
  const found = catalog[kind].filter(row => [row.name, row.id, row.line].some(text => text?.toLowerCase().includes(q)));
  for (const row of found.slice(0, 40)) {
    const { id, name } = row;
    const group = tag('div', '', 'choice');
    const buttons = tag('div', '', 'actions');
    group.append(tag('span', kind === 'routes' ? name : scopeText({ id, name })), buttons);
    const select = direction => {
      const remaining = current[kind].filter(v => v.id !== id);
      remaining.push(direction ? { id, name, direction } : { id, name });
      current[kind] = remaining;
      renderSelection(); changed();
    };
    if (kind === 'routes') {
      group.classList.add('line-choice');
      for (const dir of row.directions) buttons.append(button(row.labels[dir], () => select(dir)));
      if (row.directions.length === 2) buttons.append(button('双向', () => select('both')));
    } else buttons.append(button('选取', () => select()));
    $('results').append(group);
  }
  $('results').scrollTop = 0;
  $('hint').textContent = found.length ? `共 ${found.length} 项${found.length > 40 ? '，显示前 40 项，请缩小搜索范围' : ''}。` : '没有匹配项，请更换关键词。';
}
function start(data = {}, action = data.action || 'create') {
  if (dirty && !window.confirm('当前更改未保存，放弃并切换？')) return;
  form.reset();
  pending = null;
  dirty = false;
  current = { action, id: data.id, revision: data.revision, relatedId: data.relatedId,
    routes: [...(data.routes || [])], stops: [...(data.stops || [])] };
  for (const key of fields) if (data[key] != null) field(key).value = data[key];
  for (const key of dates) field(key).value = local(data[key]);
  field('citywide').checked = Boolean(data.citywide);
  field('category').disabled = Boolean(current.relatedId);
  $('operation').textContent = actions[action];
  $('kind').value = 'routes'; $('search').value = '';
  renderSelection(); search(); preview(); page('compose');
}
function recover(n) {
  start({ ...n, category: 'recovery', relatedId: n.id, title: '', body: '', sourceUrl: '',
    id: undefined, revision: undefined, startsAt: null, endsAt: null, sourcePublishedAt: null }, 'recover');
}
function management() {
  const box = $('notices');
  box.replaceChildren();
  if (!state.current.sequence) {
    const line = tag('div', '', 'item');
    line.append(tag('span', '首次分发时还没有公告？可先发布签名空清单。'),
      button('核对初始空清单', () => review({ action: 'initialize' })));
    box.append(line);
  }
  if (state.draft) {
    const line = tag('div', '', 'item');
    line.append(tag('h3', `草稿 · ${state.draft.title || '未命名'}`), button('继续编辑', () => start(state.draft)));
    box.append(line);
  }
  for (const n of state.current.notices) {
    const line = tag('div', '', 'item');
    const name = tag('div', '');
    name.append(tag('h3', n.title), tag('small', `${phase(n)} · 第 ${n.revision} 版 · ${time(n.updatedAt)} 整理`));
    const buttons = tag('div', '', 'actions');
    if (!n.withdrawn) {
      buttons.append(button('更正', () => start(n, 'edit')));
      if (n.endsAt) buttons.append(button('延期', () => start(n, 'extend')));
      if (!n.relatedId) buttons.append(button('关联恢复', () => recover(n)));
      buttons.append(button('撤回', () => review({ ...n, action: 'withdraw' })));
    }
    if (n.withdrawn || phase(n) === '已到期') buttons.append(button('移除历史', () => review({ ...n, action: 'archive' })));
    line.append(name, buttons); box.append(line);
  }
  if (!box.children.length) box.append(tag('p', '暂时没有公告。新建后可保存草稿，核对后再发布。'));
}
function history() {
  const last = state.history.at(-1);
  const notice = $('sync');
  notice.hidden = !last || Object.values(last.status).every(s => s === 'ok');
  if (!notice.hidden) {
    notice.textContent = last.status.r2 !== 'ok' && last.status.oss === 'ok' ?
      '仅 OSS 同步。R2 主站仍可能返回旧公告，乘客可能看不到本次变更，请尽快补传主站。' : '最近一次发布尚未完成双端核对，请查看发布记录。';
    notice.append(button('查看发布记录', () => page('history')));
  }
  const receipts = $('receipts');
  receipts.replaceChildren();
  if (!last) receipts.append(tag('p', '尚无发布记录。保存草稿不会触发上传。'));
  for (const record of state.history.toReversed()) {
    const line = tag('div', '', 'item');
    const name = tag('div', '');
    const revision = record.revision ? ` · 第 ${record.revision} 版` : '';
    name.append(tag('h3', `第 ${record.sequence} 期 · ${record.title}`), tag('small', `${time(record.at)} · ${actions[record.action]}${revision}`));
    const status = record.status;
    line.append(name, tag('span', `R2 ${statuses[status.r2]}　OSS ${statuses[status.oss]}`));
    if (last === record && !notice.hidden) {
      const retry = button('补传未同步端', () => {
        if (window.confirm(`确认补传第 ${record.sequence} 期的原始签名快照？不会生成新版本。`)) run(async () => {
          await api('retry', { sequence: record.sequence, approved: true });
          await reload();
        });
      });
      retry.disabled = !state.configured;
      line.append(retry);
    }
    receipts.append(line);
  }
}
async function reload() {
  ({ csrf, state } = await api('state'));
  $('mode').textContent = state.configured ? '已配置双端发布' : '仅本地编辑';
  management(); history();
}
function review(data) {
  if (dirty && ['withdraw', 'archive', 'initialize'].includes(data.action) && !window.confirm('当前表单有未保存的更改，继续操作后将丢弃。确定继续？')) return;
  run(async () => {
    pending = await api('preview', data);
    const { snapshot, action, previous } = pending;
    const notice = action === 'archive' ? previous : snapshot.notices[0];
    $('dialogTitle').textContent = `${actions[action]} · 第 ${snapshot.sequence} 期`;
    const article = tag('article', '');
    if (action === 'initialize') article.textContent = '尚无公告。首次分发后，乘客将看到已核对的空清单，本机草稿不会公开。';
    else renderNotice(article, notice);
    $('proof').replaceChildren(article);
    if (previous && ['edit', 'extend'].includes(action)) {
      const detail = tag('details', '');
      const prior = tag('article', '');
      renderNotice(prior, previous);
      detail.append(tag('summary', '对照上一修订'), prior);
      $('proof').append(detail);
    }
    const impact = { withdraw: '本条将退出提醒，并标为已撤回。', archive: '本条将从乘客历史中移除。',
      recover: '原公告最迟在恢复开始时结束，恢复情况以本条为准。' }[action] || '';
    $('confirmation').textContent = `${impact}完整快照共 ${snapshot.notices.length} 条，将签名并上传至 R2 主站和 OSS 备站。` +
      (state.configured ? '请核对原文、范围、时间和更改。' : '未配置签名或存储，仅能预览。');
    $('confirm').disabled = !state.configured;
    $('dialog').showModal();
    $('dialog').scrollTop = 0;
  });
}
$('confirm').onclick = () => run(async () => {
  if (!pending) throw new Error('内容有变动，请重新核对。');
  const { token } = pending;
  pending = null;
  $('dialog').close();
  message('正在签名、上传并回读两个存储桶，请勿关闭编辑器。');
  await api('confirm', { token, approved: true });
  await reload();
  dirty = false;
  start(state.draft || {}); page('history');
});
$('back').onclick = () => $('dialog').close();
$('dialog').onclose = () => { pending = null; };
$('new').onclick = $('create').onclick = () => start();
$('save').onclick = () => run(async () => {
  await api('save', input()); dirty = false; await reload(); message('已在本机保存草稿。');
});
$('review').onclick = () => { if (form.reportValidity()) review(input()); };
$('reload').onclick = () => run(reload);
$('kind').onchange = () => { $('search').value = ''; search(); };
$('search').oninput = search;
form.oninput = event => { if (!['search', 'kind'].includes(event.target.id)) changed(); };
form.onsubmit = event => event.preventDefault();
for (const tab of document.querySelectorAll('[data-page]')) tab.onclick = () => page(tab.dataset.page);
window.onbeforeunload = event => { if (dirty || busy) event.preventDefault(); };
await run(async () => {
  catalog = await api('catalog');
  for (const line of catalog.routes) linesByName.set(line.name, line);
  for (const stop of catalog.stops) stopsById.set(stop.id, stop);
  await reload();
  start(state.draft || {});
  if (state.draft) message('已打开本机草稿。');
});
