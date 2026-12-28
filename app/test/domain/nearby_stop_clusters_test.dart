// 附近站簇合并的纯函数测试（用户 2026-12-13 第 10 条）。
//
// 上游 CMD=106 把本向/对向站台各算一条记录，不合并的话「附近」会出现两行
// 同名站。合并口径必须与 `StopTransferIndex` 一致：规范化站名相同且相距
// ≤ 50 m（`docs/MAP.md` §4.4）—— 两处漂开会让首页说「同一站」、详情页拆两个。

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/nearby_stop_clusters.dart';
import 'package:test/test.dart';

NearbyStop _nearby(String name, double lat, double lng, int meters) => NearbyStop(
  stop: Stop(id: 'nearby:$name@$lat,$lng', name: name, position: GeoPoint(lat, lng)),
  distanceMeters: meters,
);

void main() {
  group('groupNearbyStops', () {
    test('同名且 ≤ 50 m 的两行合成一簇，代表取更近的那条', () {
      // 本向站台 35 m、对向站台 55 m（都在用户附近，彼此隔一条马路）。
      final List<NearbyStopGroup> groups = groupNearbyStops(<NearbyStop>[
        _nearby('明珠大道', 26.58, 106.71, 35),
        _nearby('明珠大道', 26.58, 106.7104, 55),
      ]);

      expect(groups, hasLength(1));
      expect(groups.single.platformCount, 2);
      expect(groups.single.representative.distanceMeters, 35);
      // 成员按距离升序（输入升序，天然满足）。
      expect(groups.single.members.first.distanceMeters, 35);
      expect(groups.single.memberIds, hasLength(2));
    });

    test('同名但相距 > 50 m 不合并（大十字 / 大十字① 是两站）', () {
      // 0.0018 度纬度 ≈ 200 m。
      final List<NearbyStopGroup> groups = groupNearbyStops(<NearbyStop>[
        _nearby('大十字', 26.58, 106.71, 90),
        _nearby('大十字', 26.5818, 106.71, 210),
      ]);

      expect(groups, hasLength(2));
      expect(groups.every((NearbyStopGroup g) => g.platformCount == 1), isTrue);
    });

    test('不同名的相邻站不合并', () {
      final List<NearbyStopGroup> groups = groupNearbyStops(<NearbyStop>[
        _nearby('甲站', 26.58, 106.71, 40),
        _nearby('乙站', 26.58, 106.7101, 45),
      ]);

      expect(groups, hasLength(2));
    });

    test('簇合并只与代表比较，链式传递不把走廊卷进一个簇', () {
      // A—B 45 m、B—C 45 m，但 A—C 90 m。B 与谁比都该是同一站名，
      // 这里三站同名：A 代表簇，B 距 A 45 m 入簇；C 距 A 90 m —— 即使
      // 距 B 只有 45 m 也必须另起一簇（与代表比较，不与成员比）。
      final List<NearbyStopGroup> groups = groupNearbyStops(<NearbyStop>[
        _nearby('长廊站', 26.58, 106.70, 100),
        _nearby('长廊站', 26.58, 106.7004, 130), // 距上一条 ≈ 42 m
        _nearby('长廊站', 26.58, 106.7008, 160), // 距代表 ≈ 84 m，距第二条 ≈ 42 m
      ]);

      expect(groups, hasLength(2));
      expect(groups[0].platformCount, 2, reason: '前两条入同一簇');
      expect(groups[1].platformCount, 1, reason: '第三条超代表的 50 m 窗口，另起一簇');
    });

    test('空列表进空列表出', () {
      expect(groupNearbyStops(<NearbyStop>[]), isEmpty);
    });

    test('三个站台（本向、对向、BRT 侧）合成一簇', () {
      final List<NearbyStopGroup> groups = groupNearbyStops(<NearbyStop>[
        _nearby('火车站', 26.58, 106.71, 120),
        _nearby('火车站', 26.58, 106.7102, 140),
        _nearby('火车站（BRT）', 26.58, 106.7101, 150),
      ]);

      expect(groups, hasLength(1));
      expect(groups.single.platformCount, 3);
      expect(groups.single.representative.distanceMeters, 120);
    });
  });
}
