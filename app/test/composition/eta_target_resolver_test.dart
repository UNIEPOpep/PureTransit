/// `etaTargetResolverForStopFavorites` 的测试：把收藏记录翻成「查哪一站」。
///
/// 这一段是整个 v0.3.0 首屏验算的接缝：上游 `CMD=104` 只认
/// `(LINENAME, DIRECTION, STATIONORDER)`，而收藏记录里存的是
/// `(targetId, direction, stationSequence)`。翻错一位的后果是**显示上一站
/// 或者下一站的到站时间**——数字看着完全正常，用户不会察觉，只会偶尔觉得
/// 「这车怎么老是不准」。
///
/// 所以这里横竖都要钉住：站序 1 基 → 0 基、方向不能丢、缺站序必须返 null
/// 而不是拿首站顶上（AGENTS.md R2）。
library;

import 'package:puretransit/composition/app_composition.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/features/favorites/favorites_controller.dart'
    show EtaTarget, EtaTargetResolver;
import 'package:test/test.dart';

Favorite _favorite(FavoriteKey key, {String displayName = '3路'}) => Favorite(
  id: Favorite.notPersistedId,
  key: key,
  displayName: displayName,
  createdAt: DateTime.utc(2026, 11, 16, 9),
);

/// 收成非空。
///
/// 不用 `!`：analyzer 对 `expect(x, isNotNull)` 不做流分析，于是同一份文件里
/// 有的 `!` 被判为多余、有的被判为缺失。一个 unwrap 助手把两种噪音一起消掉，
/// 而且失败信息比 `Null check operator used on a null value` 有用得多。
EtaTarget _require(EtaTarget? target) {
  expect(target, isNotNull, reason: '这一段应该解析出 ETA 目标');
  return target!;
}

void main() {
  late EtaTargetResolver resolve;

  setUp(() {
    resolve = etaTargetResolverForStopFavorites();
  });

  Future<EtaTarget?> resolveKey(FavoriteKey key) => resolve(_favorite(key));

  group('方向收藏（focus station）', () {
    test('站序 1 → stationIndex 0（1 基转 0 基，最容易错一位的地方）', () async {
      final EtaTarget target = _require(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 1,
          ),
        ),
      );
      expect(target.stationIndex, 0);
    });

    test('站序 7 → stationIndex 6', () async {
      final EtaTarget target = _require(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 7,
          ),
        ),
      );
      expect(target.stationIndex, 6);
    });

    test('routeName 用 targetId（上游 103 的入参就是带「路」的线路名）', () async {
      final EtaTarget target = _require(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '253路大站快车',
            direction: Direction.down,
            stationSequence: 3,
          ),
        ),
      );
      expect(target.directionKey.routeName, '253路大站快车');
      expect(target.directionKey.direction, Direction.down);
      expect(target.directionKey.value, '253路大站快车/down');
    });

    test('上行与下行是两条不同的查询（方向不能丢）', () async {
      final EtaTarget up = _require(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 5,
          ),
        ),
      );
      final EtaTarget down = _require(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.down,
            stationSequence: 5,
          ),
        ),
      );

      expect(up.directionKey.direction, Direction.upper);
      expect(down.directionKey.direction, Direction.down);
      expect(up.directionKey.value, isNot(down.directionKey.value));
    });

    test('没有站序时返回 null（不拿首站 0 顶上）', () async {
      // 这是 R2 的核心用例：收藏时地图上没点过站，我们**确实不知道**
      // 用户等哪一站。返回首站会让首屏显示一个看似正常的分钟数，
      // 而它对应的是另一站的车 —— 比显示「未选择具体站点」糟得多。
      expect(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
          ),
        ),
        isNull,
      );
    });

    test('站序 0 是非法值，同样返回 null（不当作首站）', () async {
      expect(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.upper,
            stationSequence: 0,
          ),
        ),
        isNull,
      );
    });

    test('负数站序返回 null', () async {
      expect(
        await resolveKey(
          const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '3路',
            direction: Direction.down,
            stationSequence: -3,
          ),
        ),
        isNull,
      );
    });

    test('方向为 null 时返回 null（只有站序不成）', () async {
      expect(
        await resolveKey(
          const FavoriteKey(kind: FavoriteKind.direction, targetId: '3路', stationSequence: 5),
        ),
        isNull,
      );
    });
  });

  group('站点收藏（合成键）', () {
    test('解析 `线路:方向:站序` 并转成 0 基站序', () async {
      final EtaTarget target = _require(
        await resolveKey(const FavoriteKey(kind: FavoriteKind.stop, targetId: '3路:1:9')),
      );
      expect(target.directionKey.routeName, '3路');
      expect(target.directionKey.direction, Direction.upper);
      expect(target.stationIndex, 8);
    });

    test('下行方向参数 2 → Direction.down', () async {
      final EtaTarget target = _require(
        await resolveKey(const FavoriteKey(kind: FavoriteKind.stop, targetId: '1路:2:1')),
      );
      expect(target.directionKey.direction, Direction.down);
      expect(target.stationIndex, 0);
    });

    test('非合成键的 targetId 返回 null（不猜）', () async {
      expect(await resolveKey(const FavoriteKey(kind: FavoriteKind.stop, targetId: '紫林庵')), isNull);
    });

    test('方向参数无法识别时返回 null', () async {
      expect(
        await resolveKey(const FavoriteKey(kind: FavoriteKind.stop, targetId: '3路:9:1')),
        isNull,
      );
    });

    test('站点收藏自己的站序优先，与方向收藏互不影响', () async {
      // 同一个站可以既是 stop 收藏（键里带站序）又有 stationSequence 字段；
      // stop 分支只看 targetId，不应被 stationSequence 干扰。
      final EtaTarget target = _require(
        await resolveKey(
          const FavoriteKey(kind: FavoriteKind.stop, targetId: '3路:1:9', stationSequence: 99),
        ),
      );
      expect(target.stationIndex, 8, reason: 'stop 分支用 targetId 里的 9，不是 99');
    });
  });

  group('线路收藏', () {
    test('线路收藏永远返回 null（它连方向都没有）', () async {
      expect(
        await resolveKey(
          const FavoriteKey(kind: FavoriteKind.route, targetId: '3路', stationSequence: 5),
        ),
        isNull,
      );
    });
  });
}
