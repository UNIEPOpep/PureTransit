import 'direction.dart';
import 'favorite.dart';

enum AnnouncementPhase { active, upcoming, history }

enum NoticePriority { normal, high, urgent }

const noticeCategories = <String, String>{
  'detour': '临时绕行',
  'suspension': '临时停运',
  'route': '线路调整',
  'stop': '站点调整',
  'hours': '运营时间',
  'holiday': '节假日安排',
  'new': '新增线路',
  'recovery': '恢复运营',
  'other': '其他重要信息',
};

typedef NoticeRoute = ({String id, String name, String direction});
typedef NoticeStop = ({String id, String name});
typedef _Json = Map<String, Object?>;

Never _bad() => throw const FormatException('公告格式不符合约定');
String _text(Object? value, int limit) {
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > limit ||
      RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]').hasMatch(value))
    _bad();
  return value.trim();
}

Uri? _sourceUrl(Object? value) {
  if (value == null || (value is String && value.trim().isEmpty)) return null;
  final raw = _text(value, 1024);
  if (RegExp(r'[\s\\]').hasMatch(raw)) _bad();
  final url = Uri.parse(raw);
  if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty || url.port != 443) {
    _bad();
  }
  return url;
}

String _id(Object? raw) {
  final id = _text(raw, 64);
  if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) _bad();
  return id;
}

int _positive(Object? value) =>
    value is int && value > 0 && value <= 9007199254740991 ? value : _bad();
DateTime _date(Object? raw) {
  final text = _text(raw, 40);
  final match = RegExp(
    r'^(\d{4})-(\d\d)-(\d\d)T([01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,3})?(?:Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)$',
  ).firstMatch(text);
  if (match == null) _bad();
  final year = int.parse(text.substring(0, 4));
  final month = int.parse(text.substring(5, 7));
  final day = int.parse(text.substring(8, 10));
  final check = DateTime.utc(year, month, day);
  if (check.year != year || check.month != month || check.day != day) _bad();
  return DateTime.parse(text).toUtc();
}

List<T> _rows<T>(Object? data, int max, T Function(_Json) parse) {
  if (data is! List<Object?> || data.length > max) _bad();
  return List<T>.unmodifiable(data.map((item) => item is _Json ? parse(item) : _bad()));
}

/// 按目录标识匹配；名称用于显示和复核标识是否已被复用，不按同名推断。
final class Announcement {
  Announcement._(_Json json)
    : id = _id(json['id']),
      revision = _positive(json['revision']),
      title = _text(json['title'], 80),
      body = _text(json['body'], 4000),
      category = _text(json['category'], 24),
      priority = NoticePriority.values.firstWhere((p) => p.name == json['priority'], orElse: _bad),
      citywide = json['citywide'] as bool,
      withdrawn = json['withdrawn'] as bool,
      source = _text(json['source'], 100),
      sourceUrl = _sourceUrl(json['sourceUrl']),
      sourcePublishedAt = _date(json['sourcePublishedAt']),
      updatedAt = _date(json['updatedAt']),
      startsAt = _date(json['startsAt']),
      endsAt = json['endsAt'] == null ? null : _date(json['endsAt']),
      relatedId = json['relatedId'] == null ? null : _id(json['relatedId']),
      routes = _rows(json['routes'], 100, (item) {
        final direction = _text(item['direction'], 5);
        if (!const {'upper', 'down', 'both'}.contains(direction)) _bad();
        return (id: _text(item['id'], 160), name: _text(item['name'], 160), direction: direction);
      }),
      stops = _rows(
        json['stops'],
        300,
        (item) => (id: _text(item['id'], 200), name: _text(item['name'], 160)),
      );

  factory Announcement.fromJson(_Json json) {
    if (json['citywide'] is! bool || json['withdrawn'] is! bool) _bad();
    final n = Announcement._(json);
    if (!noticeCategories.containsKey(n.category) ||
        n.relatedId == n.id ||
        (n.category == 'recovery') != (n.relatedId != null) ||
        n.routes.map((r) => r.id).toSet().length != n.routes.length ||
        n.stops.map((s) => s.id).toSet().length != n.stops.length ||
        n.citywide != (n.routes.isEmpty && n.stops.isEmpty) ||
        n.sourcePublishedAt.isAfter(n.updatedAt) ||
        n.endsAt?.isAfter(n.startsAt) == false)
      _bad();
    return n;
  }

  final String id, title, body, category, source;
  final Uri? sourceUrl;
  final int revision;
  final NoticePriority priority;
  final bool citywide, withdrawn;
  final DateTime startsAt, sourcePublishedAt, updatedAt;
  final DateTime? endsAt;
  final String? relatedId;
  final List<NoticeRoute> routes;
  final List<NoticeStop> stops;

  AnnouncementPhase phaseAt(DateTime now) {
    if (withdrawn || endsAt?.isAfter(now) == false) return AnnouncementPhase.history;
    return startsAt.isAfter(now) ? AnnouncementPhase.upcoming : AnnouncementPhase.active;
  }

  bool matchesRoute(String id, Direction direction, {String? name}) =>
      citywide ||
      routes.any(
        (r) =>
            r.id == id &&
            (name == null || r.name == name) &&
            (r.direction == 'both' || r.direction == direction.name),
      );
  // 站序生成的站台 ID 可能在数据包更新后复用。知道名称时同时校对，不能只凭名称命中。
  bool matchesStops(Set<String> ids, {Map<String, String>? names}) =>
      citywide || stops.any((s) => ids.contains(s.id) && (names == null || names[s.id] == s.name));
  bool matchesFavorites(
    Iterable<FavoriteKey> keys, {
    Map<String, String>? routeNames,
    Map<String, String>? stopNames,
  }) =>
      citywide ||
      keys.any(
        (k) => switch (k.kind) {
          FavoriteKind.route => routes.any(
            (r) => r.id == k.targetId && (routeNames == null || routeNames[r.id] == r.name),
          ),
          FavoriteKind.direction => switch (k.direction) {
            final direction? =>
              (routeNames == null || routeNames.containsKey(k.targetId)) &&
                  matchesRoute(k.targetId, direction, name: routeNames?[k.targetId]),
            null => false,
          },
          FavoriteKind.stop => matchesStops({k.targetId}, names: stopNames),
        },
      );
}

final class AnnouncementFeed {
  const AnnouncementFeed._(this.sequence, this.publishedAt, this.notices);
  final int sequence;
  final DateTime publishedAt;
  final List<Announcement> notices;

  factory AnnouncementFeed.fromJson(_Json json) {
    if (json['schema'] is! int || json['schema'] != 1) _bad();
    final published = _date(json['publishedAt']);
    final notices = _rows(json['notices'], 200, Announcement.fromJson);
    final ids = notices.map((n) => n.id).toSet();
    if (ids.length != notices.length ||
        notices.any(
          (n) =>
              n.updatedAt.isAfter(published) || (n.relatedId != null && !ids.contains(n.relatedId)),
        ))
      _bad();
    return AnnouncementFeed._(_positive(json['sequence']), published, notices);
  }
}
