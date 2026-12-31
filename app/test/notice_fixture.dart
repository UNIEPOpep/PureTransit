Map<String, Object?> noticeJson({String id = 'demo-1', int revision = 1}) => {
  'id': id,
  'revision': revision,
  'title': '示例线临时绕行',
  'body': '施工期间暂停停靠示例站。',
  'category': 'detour',
  'priority': 'high',
  'citywide': false,
  'routes': [
    {'id': 'R1', 'name': '示例线', 'direction': 'upper'},
  ],
  'stops': [
    {'id': 'A', 'name': '同名站'},
  ],
  'startsAt': '2027-01-01T08:00:00+08:00',
  'endsAt': '2027-01-02T08:00:00+08:00',
  'source': '示例公交',
  'sourceUrl': Uri.https('example.invalid', '/notice').toString(),
  'sourcePublishedAt': '2026-12-31T01:00:00Z',
  'updatedAt': '2026-12-31T01:10:00Z',
  'withdrawn': false,
  'relatedId': null,
};

Map<String, Object?> feedJson({int sequence = 1}) => {
  'schema': 1,
  'sequence': sequence,
  'publishedAt': '2026-12-31T01:10:00Z',
  'notices': [noticeJson()],
};
