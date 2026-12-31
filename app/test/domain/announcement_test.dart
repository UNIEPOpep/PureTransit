import 'package:puretransit/domain/entities/announcement.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:test/test.dart';

import '../notice_fixture.dart';

void main() {
  test('线路与方向按标识核对，站台合并及三类收藏匹配，不靠同名推测', () {
    final n = Announcement.fromJson(noticeJson());
    expect(n.matchesRoute('R1', Direction.upper), isTrue);
    expect(n.matchesRoute('R1', Direction.down), isFalse);
    expect(n.matchesRoute('示例线', Direction.upper), isFalse);
    expect(n.matchesStops({'B', 'A'}), isTrue);
    expect(n.matchesStops({'同名站'}), isFalse);
    expect(n.matchesStops({'A'}, names: {'A': '站序调整后的另一站'}), isFalse);
    expect(n.matchesRoute('R1', Direction.upper, name: '新线路'), isFalse);
    expect(
      n.matchesFavorites(const [
        FavoriteKey(kind: FavoriteKind.stop, targetId: 'A'),
      ], stopNames: const {}),
      isFalse,
    );
    expect(
      n.matchesFavorites(const [
        FavoriteKey(kind: FavoriteKind.direction, targetId: 'R1', direction: Direction.upper),
      ], routeNames: const {}),
      isFalse,
    );
    expect(n.matchesFavorites(const [FavoriteKey(kind: FavoriteKind.stop, targetId: 'A')]), isTrue);
    expect(
      n.matchesFavorites(const [FavoriteKey(kind: FavoriteKind.route, targetId: 'R1')]),
      isTrue,
    );
    expect(
      n.matchesFavorites(const [
        FavoriteKey(kind: FavoriteKind.direction, targetId: 'R1', direction: Direction.down),
      ]),
      isFalse,
    );
    final all = Announcement.fromJson(
      noticeJson()..addAll({'citywide': true, 'routes': [], 'stops': []}),
    );
    expect(all.matchesRoute('R2', Direction.down), isTrue);
    expect(all.matchesStops({'B'}), isTrue);
  });

  test('开始含边界、结束不含；无截止时间保持有效，撤回始终退出提醒', () {
    final n = Announcement.fromJson(noticeJson());
    expect(n.phaseAt(DateTime.utc(2026, 12, 31, 23, 59)), AnnouncementPhase.upcoming);
    expect(n.phaseAt(DateTime.utc(2027, 1, 1)), AnnouncementPhase.active);
    expect(n.phaseAt(DateTime.utc(2027, 1, 2)), AnnouncementPhase.history);
    final data = noticeJson()..['endsAt'] = null;
    expect(Announcement.fromJson(data).phaseAt(DateTime.utc(2040)), AnnouncementPhase.active);
    data['withdrawn'] = true;
    expect(
      Announcement.fromJson(data).phaseAt(DateTime.utc(2027, 1, 1)),
      AnnouncementPhase.history,
    );
  });

  test('原文链接可以缺失或留空，填写时拒绝不安全或非字符串的值', () {
    expect(Announcement.fromJson(noticeJson()..remove('sourceUrl')).sourceUrl, isNull);
    for (final value in [null, '', '   ']) {
      expect(Announcement.fromJson(noticeJson()..['sourceUrl'] = value).sourceUrl, isNull);
    }
    for (final value in [
      false,
      'http://example.invalid/n',
      'https://user@example.invalid/n',
      '随便写',
      'https://example.invalid/a b',
    ]) {
      expect(
        () => Announcement.fromJson(noticeJson()..['sourceUrl'] = value),
        throwsFormatException,
      );
    }
    expect(() => Announcement.fromJson(noticeJson()..['source'] = ''), throwsFormatException);
  });

  test('拒绝模糊时间、空范围、失效原文和重复 ID，避免局部错误被当成正常空公告', () {
    for (final diff in <Map<String, Object?>>[
      {'startsAt': '2027-01-01T08:00'},
      {'startsAt': '2027-02-30T00:00:00Z'},
      {'endsAt': '2026-12-01T00:00:00Z'},
      {'revision': 0},
      {'sourceUrl': 'javascript:void(0)'},
      {'routes': [], 'stops': []},
      {'priority': 'unknown'},
      {'title': ' '},
      {'citywide': true},
      {
        'routes': [
          {'id': 'X', 'name': 'Y', 'direction': 'side'},
        ],
      },
      {'relatedId': 'demo-1'},
    ]) {
      expect(
        () => Announcement.fromJson(noticeJson()..addAll(diff)),
        throwsFormatException,
        reason: '$diff',
      );
    }
    expect(
      () => AnnouncementFeed.fromJson(feedJson()..['notices'] = [noticeJson(), noticeJson()]),
      throwsFormatException,
    );
  });
}
