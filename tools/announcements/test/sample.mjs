export const catalog = {
  routes: [{ id: 'R1', name: '示例线', directions: ['upper', 'down'] }],
  stops: [{ id: 'A', name: '示例站', line: '示例线', direction: 'upper', sequence: 1 },
    { id: 'B', name: '示例站', line: '示例线', direction: 'down', sequence: 2 }],
};

export function draft() {
  return {
    title: '示例线临时绕行', category: 'detour', priority: 'high',
    body: '施工期间暂停停靠示例站。', citywide: false,
    routes: [{ id: 'R1', name: '示例线', direction: 'upper' }], stops: [{ id: 'A', name: '示例站' }],
    startsAt: '2026-10-01T08:00:00+08:00', endsAt: null,
    source: '示例公交', sourceUrl: 'https://example.invalid/notice',
    sourcePublishedAt: '2026-09-29T08:00:00+08:00', relatedId: null,
  };
}

export function memoryStore() {
  return {
    bytes: null, writes: 0,
    async get() { return this.mismatch && this.bytes ? Buffer.from('回读不一致') : this.bytes; },
    async put(bytes) {
      this.writes++;
      if (this.reject) throw new Error('模拟存储不可用');
      this.bytes = Buffer.from(bytes);
    },
  };
}
