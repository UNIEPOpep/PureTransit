import { readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';

export class InputError extends Error {}
export function requireInput(test, message) {
  if (!test) throw new InputError(message);
}

export async function loadCatalog() {
  const root = new URL('../../app/assets/staticpack/v1/', import.meta.url);
  const read = async name => JSON.parse(await readFile(new URL(`${name}.json`, root), 'utf8'))[name];
  const [routes, stops, links] = await Promise.all(['routes', 'stops', 'route_stops'].map(read));
  const names = new Map(stops.map(stop => [stop.id, stop.name]));
  const byName = new Map(routes.map(({ id, name }) => [name, { id, name, directions: [], labels: {} }]));
  const sequences = new Map();
  const platforms = links.map(({ line, direction, sequence, stop_id: id }) => {
    const route = byName.get(line);
    if (!route || !names.has(id)) throw new InputError('线路或站点目录缺失，请先核对内置数据包。');
    if (!['upper', 'down'].includes(direction) || !Number.isInteger(sequence) || sequence < 1) {
      throw new InputError('请核对线路方向和站序。');
    }
    if (!route.directions.includes(direction)) route.directions.push(direction);
    const key = `${line}/${direction}`;
    if (!sequences.has(key)) sequences.set(key, []);
    const platform = { id, name: names.get(id), line, direction, sequence };
    sequences.get(key).push(platform);
    return platform;
  });
  for (const route of byName.values()) {
    for (const dir of route.directions) {
      const stops = sequences.get(`${route.name}/${dir}`).sort((a, b) => a.sequence - b.sequence);
      const start = stops[0].sequence === 1 ? stops[0].name : null;
      const end = stops.at(-1).name;
      const other = sequences.get(`${route.name}/${dir === 'upper' ? 'down' : 'upper'}`);
      const sameEnd = other && other.reduce((a, b) => a.sequence > b.sequence ? a : b).name === end;
      const via = (start === end || sameEnd) && stops.find(s => s.name && s.name !== start && s.name !== end);
      route.labels[dir] = !start || !end ? '方向未知' : [start, via?.name, end].filter(Boolean).join(' → ');
    }
  }
  return { routes: [...byName.values()], stops: platforms };
}

function text(value, limit, label) {
  requireInput(typeof value === 'string' && value.trim() && value.trim().length <= limit &&
    !/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/.test(value), `请检查${label}（最多 ${limit} 字符）。`);
  return value.trim();
}

function iso(value, label) {
  const match = typeof value === 'string' && /^(\d{4}-\d\d-\d\d)T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,3})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$/.exec(value);
  const ms = Date.parse(value);
  requireInput(match && Number.isFinite(ms) && new Date(`${match[1]}T00:00:00Z`).toISOString().startsWith(match[1]),
    `请检查${label}，需要有效的日期和时区。`);
  return new Date(ms).toISOString();
}

function scope(items, directory, isRoute) {
  requireInput(Array.isArray(items) && items.length <= (isRoute ? 100 : 300), '影响范围超出上限。');
  const seen = new Set();
  const index = new Map(directory.map(item => [item.id, item]));
  return items.map(item => {
    const row = index.get(item?.id);
    requireInput(row && row.name === item.name, '线路或站台与当前目录不一致，请重新选择。');
    const id = text(row.id, isRoute ? 160 : 200, '目录标识');
    const name = text(row.name, 160, '目录名称');
    requireInput(!seen.has(id), '影响范围中有重复项，请合并方向或删除重复站台。');
    seen.add(id);
    if (!isRoute) return { id, name };
    const direction = item.direction;
    requireInput(row.directions.includes(direction) || (direction === 'both' && row.directions.length === 2),
      '所选线路没有这个方向。');
    return { id, name, direction };
  });
}

const categories = ['detour', 'suspension', 'route', 'stop', 'hours', 'holiday', 'new', 'recovery', 'other'];

function optionalSourceUrl(value) {
  if (value == null || (typeof value === 'string' && !value.trim())) return null;
  const sourceUrl = text(value, 1024, '原文链接');
  const url = URL.parse(sourceUrl);
  requireInput(url?.protocol === 'https:' && /^https:\/\//i.test(sourceUrl) && !url.port && !url.username && !url.password &&
    !/[\s\\]/.test(sourceUrl) && url.href.length <= 1024, '原文须为不含登录信息的 HTTPS 链接。');
  return url.href;
}

function buildNotice(input, catalog, previous, now) {
  const { category, priority, citywide } = input;
  requireInput(categories.includes(category) && ['urgent', 'high', 'normal'].includes(priority), '请选择分类和重要程度。');
  const routes = scope(input.routes, catalog.routes, true);
  const stops = scope(input.stops, catalog.stops, false);
  requireInput(citywide === (routes.length + stops.length === 0), '请指定线路或站台，或明确选择全市。');
  const sourceUrl = optionalSourceUrl(input.sourceUrl);
  const sourcePublishedAt = iso(input.sourcePublishedAt, '原文时间');
  requireInput(sourcePublishedAt <= now, '原文时间不能晚于当前时间。');
  const startsAt = iso(input.startsAt, '生效时间');
  const endsAt = input.endsAt == null ? null : iso(input.endsAt, '结束时间');
  requireInput(!endsAt || endsAt > startsAt, '结束时间必须晚于生效时间。');
  return {
    id: previous?.id ?? randomUUID(), revision: (previous?.revision ?? 0) + 1,
    title: text(input.title, 80, '标题'), body: text(input.body, 4000, '正文'), category, priority,
    citywide, routes, stops, startsAt, endsAt, source: text(input.source, 100, '来源单位'),
    sourceUrl, sourcePublishedAt, updatedAt: now, withdrawn: false,
    relatedId: input.relatedId || null,
  };
}

// 只在明确的关联恢复操作中结束原影响。撤回恢复公告不自行推断先前状态。
export function buildSnapshot(input, current, catalog, date = new Date()) {
  const now = date.toISOString();
  requireInput(!current.publishedAt || now >= current.publishedAt, '本机时间早于上次发布，请先校准时钟。');
  const sequence = current.sequence + 1;
  requireInput(Number.isSafeInteger(sequence) && sequence > 0, '序号超出范围。');
  requireInput(input && typeof input === 'object' && !Array.isArray(input), '请填写公告。');
  const previous = current.notices.find(n => n.id === input.id);
  if (input.id) requireInput(previous && input.revision === previous.revision, '公告已有新修订，请重新选择。');
  const action = input.action ?? (previous ? 'edit' : 'create');
  if (action === 'initialize') {
    requireInput(sequence === 1 && current.notices.length === 0, '只能在首次分发前初始化空清单。');
    return { schema: 1, sequence, publishedAt: now, notices: [] };
  }
  requireInput(previous ? ['edit', 'extend', 'withdraw', 'archive'].includes(action) : ['create', 'recover'].includes(action), '操作与公告不符。');
  let notices = current.notices.filter(n => n !== previous);
  if (action === 'archive') {
    requireInput(previous.withdrawn || (previous.endsAt && previous.endsAt <= now), '只能移除历史公告。');
    requireInput(!notices.some(n => n.relatedId === previous.id), '请先移除关联的历史公告。');
  } else if (action === 'withdraw') {
    requireInput(!previous.withdrawn, '公告已经撤回。');
    notices.unshift({ ...previous, withdrawn: true, revision: previous.revision + 1, updatedAt: now });
  } else {
    requireInput(!previous?.withdrawn, '撤回后请另发公告。');
    const next = buildNotice(input, catalog, previous, now);
    if (action === 'extend') requireInput(previous.endsAt && next.endsAt > previous.endsAt && previous.startsAt === next.startsAt,
      '延期需要保留生效时间，并填写更晚的截止时间。');
    if (action === 'recover' || previous?.relatedId) {
      requireInput(!previous || previous.relatedId === next.relatedId, '不能更换已发布的关联对象。');
      const original = notices.find(n => n.id === next.relatedId);
      requireInput(original && !original.withdrawn && !original.relatedId && next.category === 'recovery' && next.startsAt > original.startsAt,
        '请选择要关联的有效公告，核对恢复时间。');
      requireInput(!notices.some(n => !n.withdrawn && n.relatedId === original.id), '已经有关联恢复公告，请更正已有公告。');
      requireInput(JSON.stringify([original.citywide, original.routes, original.stops]) === JSON.stringify([next.citywide, next.routes, next.stops]),
        '关联恢复须覆盖原范围；部分恢复请先更正原公告。');
      if (!original.endsAt || original.endsAt > next.startsAt ||
          (previous && original.endsAt === previous.startsAt && original.endsAt !== next.startsAt)) {
        notices = notices.map(n => n === original ? { ...n, revision: n.revision + 1, endsAt: next.startsAt, updatedAt: now } : n);
      }
    } else {
      requireInput(next.relatedId === (previous?.relatedId ?? null), '请使用关联恢复操作。');
      requireInput((next.category === 'recovery') === Boolean(next.relatedId), '恢复公告需要关联原公告。');
      const recovery = notices.find(n => n.relatedId === next.id && !n.withdrawn);
      requireInput(!recovery || (next.endsAt && next.endsAt <= recovery.startsAt), '不能与已发布的恢复公告时间冲突。');
    }
    notices.unshift(next);
  }
  requireInput(notices.length <= 200, '最多保留 200 条，请先移除过期历史。');
  return { schema: 1, sequence, publishedAt: now, notices };
}
