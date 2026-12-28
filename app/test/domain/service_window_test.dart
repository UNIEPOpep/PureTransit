import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/domain/policies/service_window.dart';

/// 2026-12-13 23:09 的真机场景：末班 21:00 的 100 路，界面却写
/// 「车辆在途但无预测数据」（`docs/ETA.md` §5.3）。这条测试钉住判据。
void main() {
  DateTime at(int hour, int minute) => DateTime(2026, 12, 13, hour, minute);

  group('parseClockMinutes', () {
    test('解析 HH:MM 与 H:MM', () {
      expect(parseClockMinutes('06:00'), 360);
      expect(parseClockMinutes('6:00'), 360);
      expect(parseClockMinutes('21:05'), 1265);
      expect(parseClockMinutes(' 07:30 '), 450);
    });

    test('跨零点用超过 24 的小时数表达，不夹回当天', () {
      expect(parseClockMinutes('24:30'), 1470);
    });

    test('缺失或格式不对一律 null，不猜成 0 点', () {
      expect(parseClockMinutes(null), isNull);
      expect(parseClockMinutes(''), isNull);
      expect(parseClockMinutes('6点'), isNull);
      expect(parseClockMinutes('06:00:00'), isNull);
      expect(parseClockMinutes('06:75'), isNull);
      expect(parseClockMinutes('48:00'), isNull);
    });
  });

  group('serviceWindowOf', () {
    test('末班之后是 closed（真机 100 路 23:09 / 末班 21:00）', () {
      expect(
        serviceWindowOf(now: at(23, 9), firstTime: '06:00', lastTime: '21:00'),
        ServiceWindow.closed,
      );
    });

    test('首班之前也是 closed：此刻没有车会来', () {
      expect(
        serviceWindowOf(now: at(5, 30), firstTime: '06:00', lastTime: '21:00'),
        ServiceWindow.closed,
      );
    });

    test('首末班两端点都算在运营时段内', () {
      expect(
        serviceWindowOf(now: at(6, 0), firstTime: '06:00', lastTime: '21:00'),
        ServiceWindow.inService,
      );
      expect(
        serviceWindowOf(now: at(21, 0), firstTime: '06:00', lastTime: '21:00'),
        ServiceWindow.inService,
      );
    });

    test('运营时段中间是 inService', () {
      expect(
        serviceWindowOf(now: at(12, 30), firstTime: '06:00', lastTime: '21:00'),
        ServiceWindow.inService,
      );
    });

    test('末班 `24:30` 跨零点时当晚 23:50 仍在运营', () {
      expect(
        serviceWindowOf(now: at(23, 50), firstTime: '06:00', lastTime: '24:30'),
        ServiceWindow.inService,
      );
    });

    test('末班 `00:30` 的跨零点线路，次日凌晨仍在运营', () {
      expect(
        serviceWindowOf(now: at(22, 30), firstTime: '22:00', lastTime: '00:30'),
        ServiceWindow.inService,
      );
      expect(
        serviceWindowOf(now: at(0, 30), firstTime: '22:00', lastTime: '00:30'),
        ServiceWindow.inService,
      );
      expect(
        serviceWindowOf(now: at(3, 0), firstTime: '22:00', lastTime: '00:30'),
        ServiceWindow.closed,
      );
    });

    test('首末班缺失或读不懂返回 unknown，不归到任何一边', () {
      expect(
        serviceWindowOf(now: at(23, 9), firstTime: null, lastTime: '21:00'),
        ServiceWindow.unknown,
      );
      expect(
        serviceWindowOf(now: at(23, 9), firstTime: '06:00', lastTime: null),
        ServiceWindow.unknown,
      );
      expect(
        serviceWindowOf(now: at(23, 9), firstTime: '首班', lastTime: '末班'),
        ServiceWindow.unknown,
      );
    });
  });
}
