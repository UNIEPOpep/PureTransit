// `RailModelBuilder` 的单测。`docs/UI-DESIGN.md` §6.4 要求纯函数层 100% 覆盖。
//
// 这一层的每个断言都在防一件具体的说谎方式：
// - 车辆位置过期了还在画（§4.2 / DATA-CONTRACT §7.2）；
// - 区间算不出来时把车钉在站点上（R2）；
// - 车号没匹配上 ETA 栏却强行挂 ①/②（§4.2「匹配不到就不做联动」）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/metro_link.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/features/shared/route/rail_model.dart';

/// 造一个纬度方向等距排列的站表，便于手算区间比例。
///
/// 每站相隔约 111.19 m（0.001° 纬度）。用真实坐标而不是假值，是为了让
/// `distanceMeters` 真的被调用 —— 用假的 `GeoPoint` 测不出「区间长度算不出来」。
List<Stop> _stops(int count) => <Stop>[
  for (int i = 0; i < count; i++)
    Stop(id: 's$i', name: '站点$i', position: GeoPoint(26.5 + i * 0.001, 106.7), sequence: i + 1),
];

void main() {
  final DateTime now = DateTime.utc(2026, 12, 3, 12);

  group('buildRailModel 站点', () {
    test('按站表顺序生成轨线，站序缺省时用 1 基下标兜底', () {
      final List<Stop> stops = <Stop>[
        const Stop(id: 'a', name: '头桥②', position: GeoPoint(26.5, 106.7)),
        const Stop(id: 'b', name: '市西路', position: GeoPoint(26.501, 106.7)),
      ];
      final RailModel model = buildRailModel(stops: stops, boardingIndex: null, now: now);

      expect(model.stations, hasLength(2));
      expect(model.stations[0].name, '头桥②');
      expect(model.stations[0].sequence, 1, reason: 'sequence 缺失时展示序号用 1 基下标');
      expect(model.stations[1].sequence, 2);
      expect(model.stations[0].isBoarding, isFalse);
    });

    test('候车站标记与读屏整句', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        etaLabels: <int, String>{1: '6 分钟'},
      );

      expect(model.stations[1].isBoarding, isTrue);
      expect(model.stations[1].etaLabel, '6 分钟');
      expect(model.stations[1].semanticLabel, '第 2 站 站点1，当前候车站');
      expect(model.stations[0].semanticLabel, '第 1 站 站点0');
      expect(model.boardingIndex, 1);
    });

    test('boardingIndex 越界时降级为「未选候车站」，不抛异常', () {
      final RailModel model = buildRailModel(stops: _stops(2), boardingIndex: 9, now: now);

      expect(model.boardingIndex, isNull);
      expect(model.stations.any((RailStation s) => s.isBoarding), isFalse);
    });

    test('空站表不崩', () {
      final RailModel model = buildRailModel(stops: const <Stop>[], boardingIndex: 0, now: now);

      expect(model.stations, isEmpty);
      expect(model.boardingIndex, isNull);
      expect(model.vehicles, isEmpty);
    });

    test('上游段只覆盖候车站及其之前', () {
      final RailModel model = buildRailModel(stops: _stops(4), boardingIndex: 1, now: now);

      expect(model.isUpstreamOfBoarding(0), isTrue);
      expect(model.isUpstreamOfBoarding(1), isTrue, reason: '候车站本身属于上游段末尾');
      expect(model.isUpstreamOfBoarding(2), isFalse);
    });

    test('没选候车站时整条都是下游', () {
      final RailModel model = buildRailModel(stops: _stops(3), boardingIndex: null, now: now);

      expect(model.isUpstreamOfBoarding(0), isFalse);
    });
  });

  group('buildRailModel 车辆位置', () {
    test('已到站画在站点上', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: '00712', index: 2, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.placement, isA<RailAtStop>());
      expect((model.vehicles.single.placement! as RailAtStop).stationIndex, 2);
      expect(model.vehicles.single.placementNote, isNull);
    });

    test('在途按车辆坐标在区间连线上的投影插值出比例', () {
      // 站 0 = 26.500，站 1 = 26.501（纬度方向约 111 m）。
      // 车放在 26.50025 → 区间 25% 处。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.50025, 106.7),
          ),
        ],
      );

      final RailVehiclePlacement? placement = model.vehicles.single.placement;
      expect(placement, isA<RailInSegment>());
      final RailInSegment segmentPlacement = placement! as RailInSegment;
      expect(segmentPlacement.fromIndex, 0);
      expect(segmentPlacement.ratio, closeTo(0.25, 0.02));
    });

    test('区间比例只看坐标，不看 distanceToNextStopMeters（沿路里程与弦长不同口径）', () {
      // 同一个坐标，给一个明显矛盾的沿路里程：比例必须仍由坐标决定。
      // 用户 2026-12-14 第 4 条：车图标位置与 ETA 数显对不上，根因是
      // 拿「沿路里程 ÷ 两站直线距离」当比例。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.50025, 106.7),
            toNext: 5000,
          ),
        ],
      );

      final RailVehiclePlacement? placement = model.vehicles.single.placement;
      expect(placement, isA<RailInSegment>());
      expect((placement! as RailInSegment).ratio, closeTo(0.25, 0.02));
    });

    test('坐标偏离区间走廊太远时降级未知，不硬投影', () {
      // 纬度方向区间，车横向偏出去 0.01°（约 1 km）→ 投影没有意义。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5005, 106.71),
          ),
        ],
      );

      expect(model.vehicles.single.placement, isA<RailUnknownInSegment>());
    });

    test('坐标投影落在区间之外（已开过下一站）不裁剪，降级未知', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5035, 106.7),
          ),
        ],
      );

      expect(model.vehicles.single.placement, isA<RailUnknownInSegment>());
    });

    test('车辆贴着下一站（刚越过站心几米）仍画在区间里，不跳到中点', () {
      // 用户 2026-12-15 第 5 条「车辆横轴错位现象仍在车辆距离候车站非常近的
      // 时候会出现」：旧实现 ratio > 1 就整体降级成「区间未知」，而区间未知
      // 在轨线上画在**区间中点** —— 车快到站时反而从站边弹到两站正中。
      //
      // 这里给 4 站（每站 111 m）：index=1 的区间是 [站0, 站1] = 26.5000 → 26.5010。
      // 车在 26.5011（刚越过站心约 11 m，站口尺度内）→ 应钳到 1.0 落在站1上。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5011, 106.7),
          ),
        ],
      );

      final RailVehiclePlacement? placement = model.vehicles.single.placement;
      expect(placement, isA<RailInSegment>());
      expect((placement! as RailInSegment).ratio, 1.0);
    });

    test('越过站心超过站口容差（30 m）才降级未知', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5015, 106.7),
          ),
        ],
      );

      expect(model.vehicles.single.placement, isA<RailUnknownInSegment>());
    });

    test('负距离不影响位置：位置由坐标决定', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.50025, 106.7),
            toNext: -5,
          ),
        ],
      );

      expect(model.vehicles.single.placement, isA<RailInSegment>());
    });

    test('站序越界 → 不显示位置并说明原因', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: '00712', index: 99, status: VehicleStatus.moving)],
      );

      expect(model.vehicles.single.placement, isNull);
      expect(model.vehicles.single.placementNote, '所在区间未知');
      expect(model.hasAnyPlacement, isFalse);
    });

    test('站序缺失 → 不显示位置', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: '00712', status: VehicleStatus.moving, toNext: 10)],
      );

      expect(model.vehicles.single.placement, isNull);
      expect(model.vehicles.single.placementNote, '所在区间未知');
    });

    test('在途 index=0：没有上一站，位置未知（不是首站）', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(bus: '00712', index: 0, status: VehicleStatus.moving, toNext: 10),
        ],
      );

      expect(model.vehicles.single.placement, isNull);
      expect(model.vehicles.single.placementNote, '已在首站附近，区间无法确定');
    });

    test('真机回归：index 是「正驶向的下一站」，在途区间取 [index-1, index]', () {
      // 用户 2026-12-15：「车地图上在 2、3 站之间，横轴上怎么跑到 3、4 之间了？」
      // 上游 index 是下一站（实测：探针 _g_1路 index=15、站名次南门、坐标在
      // [14,15] 段投影 0.65；day.db 3948/4000 条 stationName == stops[index]）。
      // 车在 0→1 段 25% 处，上游应给 index=1；旧代码把它当成 [1,2] 段。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.50025, 106.7),
          ),
        ],
      );

      final RailVehiclePlacement? placement = model.vehicles.single.placement;
      expect(placement, isA<RailInSegment>());
      final RailInSegment seg = placement! as RailInSegment;
      expect(seg.fromIndex, 0, reason: '区间必须是 [index-1, index]');
      expect(seg.ratio, closeTo(0.25, 0.02));
      expect(model.vehicles.single.semanticLabel, '车辆00712，位于 站点0 与 站点1 之间');
    });

    test('在途 index 指向末站时区间仍有效（[n-2, n-1]）', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 0,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 2,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5015, 106.7),
          ),
        ],
      );

      final RailVehiclePlacement? placement = model.vehicles.single.placement;
      expect(placement, isA<RailInSegment>());
      expect((placement! as RailInSegment).fromIndex, 1);
    });

    test('观测超过 5 分钟的车辆不再作为实时位置展示', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 0,
            status: VehicleStatus.moving,
            toNext: 50,
            observedAt: now.subtract(const Duration(minutes: 7)),
          ),
        ],
      );

      expect(model.vehicles.single.placement, isNull);
      expect(model.vehicles.single.placementNote, '位置已过期（7 分钟前）');
      expect(model.hasAnyPlacement, isFalse);
    });

    test('正好 5 分钟仍算实时（边界取「不超过」）', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: '00712',
            index: 0,
            status: VehicleStatus.arrived,
            observedAt: now.subtract(railVehiclePositionMaxAge),
          ),
        ],
      );

      expect(model.vehicles.single.placement, isA<RailAtStop>());
    });

    test('开过候车站的车辆标记为已过站', () {
      final RailModel model = buildRailModel(
        stops: _stops(5),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(bus: 'A1', index: 0, status: VehicleStatus.arrived),
          _vehicle(bus: 'A2', index: 3, status: VehicleStatus.arrived),
        ],
      );

      expect(model.vehicles[0].hasPassedBoarding, isFalse);
      expect(model.vehicles[1].hasPassedBoarding, isTrue);
    });

    test('没选候车站时所有车辆都不算已过站', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: null,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: 'A1', index: 3, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.hasPassedBoarding, isFalse);
    });
  });

  group('buildRailModel 车号联动', () {
    test('车号精确匹配 ETA 两栏时挂 1/2', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        boardingEta: _eta(<String?>['A1', 'A2']),
        vehicles: <Vehicle>[
          _vehicle(bus: 'A2', index: 1, status: VehicleStatus.arrived),
          _vehicle(bus: 'A1', index: 0, status: VehicleStatus.arrived),
        ],
      );

      expect(model.vehicles[0].etaRank, 2);
      expect(model.vehicles[1].etaRank, 1);
    });

    test('车号没匹配上的车辆不挂序号', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        boardingEta: _eta(<String?>['A1', 'A2']),
        vehicles: <Vehicle>[_vehicle(bus: 'B9', index: 1, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.etaRank, isNull);
    });

    test('ETA 车号为 null 时不把 null 车号车辆当成匹配', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        boardingEta: _eta(<String?>[null, 'A2']),
        vehicles: <Vehicle>[_vehicle(bus: 'A2', index: 1, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.etaRank, 2, reason: '①是空车号，②才是 A2');
    });

    test('超过两班时只联动前两班', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        boardingEta: _eta(<String?>['A1', 'A2', 'A3']),
        vehicles: <Vehicle>[_vehicle(bus: 'A3', index: 0, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.etaRank, isNull);
    });

    test('没有 boardingEta 时全部不联动', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: 1,
        now: now,
        vehicles: <Vehicle>[_vehicle(bus: 'A1', index: 0, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.etaRank, isNull);
    });
  });

  group('buildRailModel 读屏整句', () {
    test('到站车辆报「已到某站」并带班次', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        routeName: '248路',
        boardingEta: _eta(<String?>['A1', 'A2']),
        vehicles: <Vehicle>[_vehicle(bus: 'A1', index: 3, status: VehicleStatus.arrived)],
      );

      expect(model.vehicles.single.semanticLabel, '248路车辆A1，下一班，已到 站点3');
    });

    test('区间内车辆报「位于 A 与 B 之间」', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: 'A1',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5005, 106.7),
          ),
        ],
      );

      expect(model.vehicles.single.semanticLabel, '车辆A1，位于 站点0 与 站点1 之间');
    });

    test('位置未知时读屏也说位置未知', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: 2,
        now: now,
        vehicles: <Vehicle>[
          _vehicle(
            bus: 'A1',
            index: 1,
            status: VehicleStatus.moving,
            position: const GeoPoint(26.5005, 106.71),
          ),
        ],
      );

      expect(model.vehicles.single.semanticLabel, '车辆A1，位于 站点0 与 站点1 之间，区间内位置未知');
    });
  });

  group('buildRailModel 地铁换乘', () {
    test('按 1 基站序把接驳挂到对应站上', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: null,
        now: now,
        metroLinks: <int, List<MetroLink>>{
          // 第 2 站（1 基站序 2）接 3 号线。
          2: <MetroLink>[
            const MetroLink(stationSequence: 2, metroLine: '3号线', metroColor: 'f11b04'),
          ],
        },
      );

      expect(model.stations[1].hasMetro, isTrue);
      expect(model.stations[1].metroLinks.single.metroLine, '3号线');
      expect(model.stations[0].hasMetro, isFalse);
      expect(model.stations[2].hasMetro, isFalse);
    });

    test('同一站接两条地铁，两条都在，读屏把它们念出来', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: null,
        now: now,
        metroLinks: <int, List<MetroLink>>{
          3: <MetroLink>[
            const MetroLink(stationSequence: 3, metroLine: '1号线', metroColor: '39c547'),
            const MetroLink(stationSequence: 3, metroLine: '2号线', metroColor: '220eb9'),
          ],
        },
      );

      expect(model.stations[2].metroLinks.map((MetroLink l) => l.metroLine), <String>[
        '1号线',
        '2号线',
      ]);
      expect(model.stations[2].semanticLabel, contains('可换乘1号线、2号线'));
    });

    test('没有接驳数据时不画标志，读屏也不提地铁', () {
      final RailModel model = buildRailModel(stops: _stops(2), boardingIndex: null, now: now);

      expect(model.stations.every((RailStation s) => !s.hasMetro), isTrue);
      expect(model.stations[0].semanticLabel, isNot(contains('换乘')));
    });

    test('站表缺 sequence 时用 1 基下标兜底查接驳', () {
      final List<Stop> noSeq = <Stop>[
        const Stop(id: 'a', name: '甲', position: GeoPoint(26.5, 106.7)),
        const Stop(id: 'b', name: '乙', position: GeoPoint(26.501, 106.7)),
      ];
      final RailModel model = buildRailModel(
        stops: noSeq,
        boardingIndex: null,
        now: now,
        metroLinks: <int, List<MetroLink>>{
          1: <MetroLink>[
            const MetroLink(stationSequence: 1, metroLine: '1号线', metroColor: '39c547'),
          ],
        },
      );

      expect(model.stations[0].hasMetro, isTrue);
    });
  });

  // 逐段路况（`docs/DATA-CONTRACT.md` §2.4.6）。这一组钉住「对齐」这件事：
  // 网络层不知道站数，只能原样带回；真正判「能不能用」的是这里。
  group('buildRailModel 路况', () {
    test('段数与站数对齐时逐段可读', () {
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: null,
        now: now,
        traffic: RoadTrafficSegments.fromRaw(<Object?>[
          <String, Object?>{'co': 'red', 'speed': 180.0},
          <String, Object?>{'co': 'orange', 'speed': 380.0},
          <String, Object?>{'co': 'green', 'speed': 700.0},
        ]),
      );

      expect(model.hasAnyTraffic, isTrue);
      expect(model.trafficAt(0), RoadTraffic.congested);
      expect(model.trafficAt(1), RoadTraffic.slow);
      expect(model.trafficAt(2), RoadTraffic.smooth);
    });

    test('段数对不上时整条丢弃，全部返回 unknown', () {
      // 上游另一方向的段数（4 站要 3 段，这里给 4 段）。
      final RailModel model = buildRailModel(
        stops: _stops(4),
        boardingIndex: null,
        now: now,
        traffic: RoadTrafficSegments.fromRaw(<Object?>[
          <String, Object?>{'co': 'red', 'speed': 180.0},
          <String, Object?>{'co': 'red', 'speed': 180.0},
          <String, Object?>{'co': 'green', 'speed': 700.0},
          <String, Object?>{'co': 'green', 'speed': 700.0},
        ]),
      );

      expect(model.traffic, isNull);
      expect(model.hasAnyTraffic, isFalse);
      expect(model.trafficAt(0), RoadTraffic.unknown);
    });

    test('没有路况时 trafficAt 给 unknown，不是 smooth', () {
      // 这是最关键的一条：默认绿等于告诉用户「全线畅通」（R2）。
      final RailModel model = buildRailModel(stops: _stops(3), boardingIndex: null, now: now);
      expect(model.traffic, isNull);
      expect(model.trafficAt(0), RoadTraffic.unknown);
      expect(model.trafficAt(0), isNot(RoadTraffic.smooth));
      expect(model.hasAnyTraffic, isFalse);
    });

    test('越界段返回 unknown，不抛', () {
      final RailModel model = buildRailModel(
        stops: _stops(3),
        boardingIndex: null,
        now: now,
        traffic: RoadTrafficSegments.fromRaw(<Object?>[
          <String, Object?>{'co': 'green', 'speed': 700.0},
          <String, Object?>{'co': 'green', 'speed': 700.0},
        ]),
      );
      expect(model.trafficAt(-1), RoadTraffic.unknown);
      expect(model.trafficAt(2), RoadTraffic.unknown);
      expect(model.trafficAt(99), RoadTraffic.unknown);
    });

    test('单站线路没有路段，路况丢弃', () {
      final RailModel model = buildRailModel(
        stops: _stops(1),
        boardingIndex: null,
        now: now,
        traffic: RoadTrafficSegments.fromRaw(<Object?>[
          <String, Object?>{'co': 'green', 'speed': 700.0},
        ]),
      );
      expect(model.traffic, isNull);
    });
  });
}

Vehicle _vehicle({
  required String bus,
  required VehicleStatus status,
  int? index,
  double? toNext,
  DateTime? observedAt,
  GeoPoint position = const GeoPoint(26.5005, 106.7),
}) => Vehicle(
  busNumber: bus,
  status: status,
  statusTypeRaw: status == VehicleStatus.arrived ? '0' : '2',
  position: position,
  observedAt: observedAt ?? DateTime.utc(2026, 12, 3, 12),
  distanceToNextStopMeters: toNext,
  stationIndex: index,
);

StopEta _eta(List<String?> busNumbers) {
  final List<ArrivalEstimate> estimates = <ArrivalEstimate>[
    for (int i = 0; i < busNumbers.length; i++)
      ArrivalEstimate(
        p10: Duration(minutes: 1 + i * 2),
        p50: Duration(minutes: 1 + i * 2),
        p90: Duration(minutes: 2 + i * 2),
        confidence: Confidence.medium,
        basis: EtaBasis.upstreamPoint,
        computedAt: DateTime.utc(2026, 12, 3, 12),
        busNumber: busNumbers[i],
      ),
  ];
  return StopEta(stationIndex: 0, estimates: estimates, availability: EtaAvailability.available);
}
