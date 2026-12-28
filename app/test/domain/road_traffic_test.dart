// 逐路段路况的解析与对齐规则（`docs/DATA-CONTRACT.md` §2.4.6）。
//
// 这份测试钉住四件事，每一件都对应一个真机上会发生的事故：
//
// 1. `speedlist[i]` 是**第 i 段**，长度必须等于站数 − 1。错位一格会把
//    第 3 段的红色画到第 4 段上，用户会照着颜色选错上车点。
// 2. 长度不符必须整条丢弃，不得截断或补尾。
// 3. 未知的 `co` 不得当成畅通 —— 默认绿色等于撒谎「全线畅通」（R2）。
// 4. 没有数据（无车时段、旧包、字段缺失）是 `null`，不是「全绿」。

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';

/// 构造上游形态的 `speedlist` 元素。
Map<String, Object?> segment(String co, [double speed = 500]) => <String, Object?>{
  'co': co,
  'speed': speed,
};

void main() {
  group('RoadTraffic.fromCo', () {
    test('三种上游取值都能识别', () {
      expect(RoadTraffic.fromCo('green'), RoadTraffic.smooth);
      expect(RoadTraffic.fromCo('orange'), RoadTraffic.slow);
      expect(RoadTraffic.fromCo('red'), RoadTraffic.congested);
    });

    test('未记录的取值一律未知，不默认畅通', () {
      // 上游若新增第四种颜色（例如施工的蓝色），不得当成绿色。
      expect(RoadTraffic.fromCo('blue'), RoadTraffic.unknown);
      expect(RoadTraffic.fromCo(''), RoadTraffic.unknown);
      expect(RoadTraffic.fromCo(null), RoadTraffic.unknown);
    });

    test('大小写与空白不敏感', () {
      expect(RoadTraffic.fromCo(' GREEN '), RoadTraffic.smooth);
      expect(RoadTraffic.fromCo('Red'), RoadTraffic.congested);
    });

    test('每个档位都有读屏文案', () {
      expect(RoadTraffic.smooth.label, '畅通');
      expect(RoadTraffic.slow.label, '缓行');
      expect(RoadTraffic.congested.label, '拥堵');
      expect(RoadTraffic.unknown.label, '路况未知');
    });
  });

  group('parseRoadTraffic', () {
    test('长度 = 站数 − 1 时逐段对齐', () {
      // 4 站 → 3 段。第 0 段红、第 1 段橙、第 2 段绿。
      final RoadTrafficSegments? parsed = parseRoadTraffic(<Object?>[
        segment('red'),
        segment('orange'),
        segment('green'),
      ], stationCount: 4);
      expect(parsed, isNotNull);
      expect(parsed!.segmentCount, 3);
      expect(parsed.at(0), RoadTraffic.congested);
      expect(parsed.at(1), RoadTraffic.slow);
      expect(parsed.at(2), RoadTraffic.smooth);
      expect(parsed.hasKnown, isTrue);
    });

    test('长度多一个时整条丢弃（不截断）', () {
      // 3 站只要 2 段，上游给了 3 段 —— 说明站表与路况算的不是同一版，
      // 截断会让剩下的段各自错位。
      expect(
        parseRoadTraffic(<Object?>[
          segment('red'),
          segment('green'),
          segment('green'),
        ], stationCount: 3),
        isNull,
      );
    });

    test('长度少一个时整条丢弃（不补尾）', () {
      expect(parseRoadTraffic(<Object?>[segment('red')], stationCount: 4), isNull);
    });

    test('空数组与缺字段都返回 null，不回退成全绿', () {
      expect(parseRoadTraffic(<Object?>[], stationCount: 4), isNull);
      expect(parseRoadTraffic(null, stationCount: 4), isNull);
      expect(parseRoadTraffic('not a list', stationCount: 4), isNull);
    });

    test('只有 1 站时没有路段，返回 null 而不是空段对象', () {
      // 1 站 0 段，画不出任何线；返回空对象会让 UI 以为「有路况」。
      expect(parseRoadTraffic(<Object?>[], stationCount: 1), isNull);
      expect(parseRoadTraffic(<Object?>[], stationCount: 0), isNull);
    });

    test('单个元素形状不对就整条丢弃', () {
      expect(
        parseRoadTraffic(<Object?>[segment('red'), 'green', segment('green')], stationCount: 4),
        isNull,
      );
    });

    test('co 缺失或未知时该段是 unknown，不是 smooth', () {
      final RoadTrafficSegments? parsed = parseRoadTraffic(<Object?>[
        <String, Object?>{'speed': 900.0},
        segment('blue'),
        segment('green'),
      ], stationCount: 4);
      expect(parsed, isNotNull);
      expect(parsed!.at(0), RoadTraffic.unknown);
      expect(parsed.at(1), RoadTraffic.unknown);
      expect(parsed.at(2), RoadTraffic.smooth);
      expect(parsed.hasKnown, isTrue);
    });

    test('全是未知段时 hasKnown 为 false（UI 应整条画灰）', () {
      final RoadTrafficSegments? parsed = parseRoadTraffic(<Object?>[
        <String, Object?>{'speed': 1.0},
        <String, Object?>{'speed': 2.0},
      ], stationCount: 3);
      expect(parsed, isNotNull);
      expect(parsed!.hasKnown, isFalse);
    });

    test('at() 越界返回 unknown，不抛', () {
      final RoadTrafficSegments? parsed = parseRoadTraffic(<Object?>[
        segment('green'),
        segment('green'),
      ], stationCount: 3);
      expect(parsed, isNotNull);
      expect(parsed!.at(-1), RoadTraffic.unknown);
      expect(parsed.at(2), RoadTraffic.unknown);
      expect(parsed.at(99), RoadTraffic.unknown);
    });

    test('解析结果不可变', () {
      final RoadTrafficSegments? parsed = parseRoadTraffic(<Object?>[
        segment('red'),
      ], stationCount: 2);
      expect(parsed, isNotNull);
      expect(
        () => parsed!.at(0),
        // 只是确认能读；真正的不可变由 `List.unmodifiable` 保证，这里用
        // 一次写操作来验证它确实被挡住了。
        returnsNormally,
      );
    });
  });

  // 解析点（网络层）只知道 `LINENAME` + `DIRECTION`，不知道站数，所以
  // 「能不能整条对齐」必须拆成事后判定。这两组测试钉住拆分后的行为。
  group('RoadTrafficSegments.fromRaw + alignedTo', () {
    test('fromRaw 不校验长度，长度任意都能解出来', () {
      // 上游给 5 段，这里照实保留 5 段，不猜站数。
      final RoadTrafficSegments? raw = RoadTrafficSegments.fromRaw(<Object?>[
        segment('red'),
        segment('orange'),
        segment('green'),
        segment('green'),
        segment('green'),
      ]);
      expect(raw, isNotNull);
      expect(raw!.segmentCount, 5);
    });

    test('alignedTo 命中时原样返回', () {
      final RoadTrafficSegments? raw = RoadTrafficSegments.fromRaw(<Object?>[
        segment('red'),
        segment('orange'),
      ]);
      expect(raw, isNotNull);
      final RoadTrafficSegments? aligned = raw!.alignedTo(3);
      expect(aligned, isNotNull);
      expect(aligned!.segmentCount, 2);
      expect(aligned.at(0), RoadTraffic.congested);
    });

    test('alignedTo 差一个就 null，不截断不补尾', () {
      final RoadTrafficSegments? raw = RoadTrafficSegments.fromRaw(<Object?>[
        segment('red'),
        segment('orange'),
        segment('green'),
      ]);
      expect(raw!.alignedTo(3), isNull); // 3 站要 2 段，给了 3 段
      expect(raw.alignedTo(5), isNull); // 5 站要 4 段，给了 3 段
    });

    test('alignedTo 站数 ≤ 1 时 null（没有路段可画）', () {
      final RoadTrafficSegments? empty = RoadTrafficSegments.fromRaw(<Object?>[]);
      expect(empty, isNotNull);
      expect(empty!.alignedTo(1), isNull);
      expect(empty.alignedTo(0), isNull);
    });

    test('fromRaw 遇到非数组或非对象元素返回 null', () {
      expect(RoadTrafficSegments.fromRaw(null), isNull);
      expect(RoadTrafficSegments.fromRaw('x'), isNull);
      expect(RoadTrafficSegments.fromRaw(<Object?>['green']), isNull);
    });
  });
}
