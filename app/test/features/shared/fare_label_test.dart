/// 票价文案的三态（`docs/PROTOCOL.md` §3.5）。
///
/// 这三态必须分开，因为它们在界面上是三种不同的东西（AGENTS.md R2）：
/// 认出金额、有说明但认不出、连说明都没有。
library;

import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/features/shared/route/fare_label.dart';
import 'package:test/test.dart';

RouteDirection _direction({double? fareYuan, String fareRaw = ''}) {
  return RouteDirection(
    route: const Route(id: '248路', name: '248路', displayName: '248', idIsFallback: false),
    direction: Direction.upper,
    stops: const <Stop>[],
    fareYuan: fareYuan,
    fareRaw: fareRaw,
  );
}

void main() {
  group('fareLabel', () {
    test('认出整数金额：2.0 显示为「票价2元」，不带 .0', () {
      expect(fareLabel(_direction(fareYuan: 2)), '票价2元');
    });

    test('分段计价的 2.5 元照实显示，不四舍五入成 3 元', () {
      expect(fareLabel(_direction(fareYuan: 2.5)), '票价2.5元');
    });

    test('有说明但认不出金额 → 「票价未知」，不是 0 元也不是 2 元', () {
      final RouteDirection direction = _direction(fareRaw: '本线路票价待定');
      expect(fareLabel(direction), fareUnknownLabel);
      expect(fareLabel(direction), '票价未知');
    });

    test('连说明都没有（旧静态包）→ 返回 null，这行不出现', () {
      expect(fareLabel(_direction()), isNull);
    });

    test('金额优先于原话：两者都有时显示金额', () {
      expect(fareLabel(_direction(fareYuan: 1, fareRaw: '票价1元，普通卡9折')), '票价1元');
    });
  });
}
