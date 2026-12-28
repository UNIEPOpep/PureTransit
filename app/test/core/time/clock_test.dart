import 'package:puretransit/core/time/clock.dart';
import 'package:test/test.dart';

// `Clock.after` 曾漏实现：`abstract interface class` 的默认实现不会被
// `implements` 继承，`SystemClock`/`FakeClock` 都必须自己写。这个文件把它钉住，
// 防止以后有人删掉那两行 `@override` 又让编译挂掉。
void main() {
  group('SystemClock', () {
    test('SystemClock: now 返回当前时刻', () {
      final before = DateTime.now();
      final now = const SystemClock().now();
      final after = DateTime.now();
      expect(now.isBefore(before), isFalse);
      expect(now.isAfter(after), isFalse);
    });

    test('SystemClock: after 等于 now 加时长', () {
      const clock = SystemClock();
      final before = DateTime.now().add(const Duration(minutes: 5));
      final result = clock.after(const Duration(minutes: 5));
      final after = DateTime.now().add(const Duration(minutes: 5));
      expect(result.isBefore(before), isFalse);
      expect(result.isAfter(after), isFalse);
    });
  });

  group('FakeClock', () {
    test('FakeClock: 默认起点是 2026-01-01 UTC', () {
      expect(FakeClock().now(), DateTime.utc(2026));
    });

    test('FakeClock: 可指定起点', () {
      final start = DateTime.utc(2026, 11, 2, 4, 0, 0);
      expect(FakeClock(start).now(), start);
    });

    test('FakeClock: advance 前进且不改其他字段', () {
      final clock = FakeClock(DateTime.utc(2026, 11, 2, 4, 0, 0));
      clock.advance(const Duration(seconds: 90));
      expect(clock.now(), DateTime.utc(2026, 11, 2, 4, 1, 30));
    });

    test('FakeClock: advance 负值可回拨', () {
      final clock = FakeClock(DateTime.utc(2026, 11, 2, 4, 0, 0));
      clock.advance(const Duration(seconds: -30));
      expect(clock.now(), DateTime.utc(2026, 11, 2, 3, 59, 30));
    });

    test('FakeClock: set 直接设定时刻', () {
      final clock = FakeClock();
      final target = DateTime.utc(2030, 6, 1);
      clock.set(target);
      expect(clock.now(), target);
    });

    test('FakeClock: after 基于冻结时刻，不取系统时间', () {
      final clock = FakeClock(DateTime.utc(2026, 11, 2, 4, 0, 0));
      expect(clock.after(const Duration(hours: 2)), DateTime.utc(2026, 11, 2, 6, 0, 0));
    });

    test('FakeClock: after 不推进时钟本身', () {
      final clock = FakeClock(DateTime.utc(2026, 11, 2, 4, 0, 0));
      clock.after(const Duration(hours: 2));
      expect(clock.now(), DateTime.utc(2026, 11, 2, 4, 0, 0));
    });
  });
}
