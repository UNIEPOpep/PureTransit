import 'dart:async';

import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:test/test.dart';

void main() {
  late FakeClock clock;
  late RateLimiter limiter;

  setUp(() {
    clock = FakeClock();
    limiter = RateLimiter(clock: clock);
  });

  group('RateLimiter 突发容量', () {
    test('acquire: 桶满时前 3 次（burstCapacity）立即放行且不等待', () async {
      // 假时钟不推进 ⇒ 任何真实等待都会让这个测试超时；能通过即证明
      // 这三次是同步放行的，没有走 Future.delayed 分支。
      await limiter.acquire();
      await limiter.acquire();
      await limiter.acquire();
      expect(limiter.availableTokens, 0.0);
    });

    test('availableTokens: 起步等于 burstCapacity', () {
      expect(limiter.availableTokens, 3.0);
    });

    test('RateLimiter: 自定义 burstCapacity 生效', () {
      final custom = RateLimiter(clock: FakeClock(), burstCapacity: 5);
      expect(custom.availableTokens, 5.0);
    });
  });

  group('RateLimiter 令牌补充', () {
    test('availableTokens: 耗尽后推进 1 秒补回 1 个令牌（1 请求/秒）', () async {
      await limiter.acquire();
      await limiter.acquire();
      await limiter.acquire();
      expect(limiter.availableTokens, 0.0);

      clock.advance(const Duration(seconds: 1));
      expect(limiter.availableTokens, closeTo(1.0, 1e-9));
    });

    test('availableTokens: 补充上限为 burstCapacity（推进很久也只补满）', () async {
      await limiter.acquire();
      clock.advance(const Duration(hours: 1));
      expect(limiter.availableTokens, 3.0);
    });

    test('acquire: 耗尽后推进 1 秒再申请，立即放行（不真的 sleep）', () async {
      await limiter.acquire();
      await limiter.acquire();
      await limiter.acquire();

      // 先推进时钟，_refill() 会按流逝时间补满，因此走的是 `_tokens >= 1`
      // 的快路径，不会真的等 1 秒（见 rate_limiter.dart:100-101 注释）。
      clock.advance(const Duration(seconds: 1));
      await limiter.acquire();
      expect(limiter.availableTokens, 0.0);
    });

    test('acquire: 时钟回拨（负流逝）不补令牌也不抛错', () async {
      await limiter.acquire();
      await limiter.acquire();
      await limiter.acquire();
      clock.advance(const Duration(seconds: -5));
      expect(limiter.availableTokens, 0.0);
    });
  });

  group('RateLimiter 冷却', () {
    test('onRateLimited: 非零冷却后 isCoolingDown 为 true', () {
      expect(limiter.isCoolingDown, isFalse);
      limiter.onRateLimited(const Duration(seconds: 30));
      expect(limiter.isCoolingDown, isTrue);
    });

    test('acquire: 冷却期内抛 UPSTREAM_RATE_LIMITED，且不是等待后抛', () async {
      limiter.onRateLimited(const Duration(seconds: 30));
      await expectLater(
        limiter.acquire(),
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED')),
      );
    });

    test('acquire: 冷却期抛出的 Failure 带剩余秒数 hint', () async {
      limiter.onRateLimited(const Duration(seconds: 30));
      await expectLater(
        limiter.acquire(),
        throwsA(isA<Failure>().having((f) => f.hint, 'hint', contains('30 秒后'))),
      );
    });

    test('isCoolingDown: 冷却到期后自动恢复，且不需要额外调用清理', () {
      limiter.onRateLimited(const Duration(seconds: 30));
      clock.advance(const Duration(seconds: 31));
      expect(limiter.isCoolingDown, isFalse);
    });

    test('acquire: 冷却到期后可以正常申请', () async {
      limiter.onRateLimited(const Duration(seconds: 30));
      clock.advance(const Duration(seconds: 31));
      await limiter.acquire();
      expect(limiter.availableTokens, 2.0);
    });

    test('onRateLimited: 零时长不进入冷却（不编造冷却时长，R2）', () async {
      limiter.onRateLimited(Duration.zero);
      expect(limiter.isCoolingDown, isFalse);
      await limiter.acquire();
      expect(limiter.availableTokens, 2.0);
    });

    test('onRateLimited: 负时长同样不进入冷却', () async {
      limiter.onRateLimited(const Duration(seconds: -10));
      expect(limiter.isCoolingDown, isFalse);
      await limiter.acquire();
      expect(limiter.availableTokens, 2.0);
    });
  });

  group('RateLimiter 并发与等待', () {
    test('并发 acquire 串行放行：后一个必须等前一个扣完令牌再判断，不会扣成负数', () async {
      final List<Completer<void>> waits = <Completer<void>>[];
      final RateLimiter serial = RateLimiter(
        clock: clock,
        delay: (Duration _) {
          final Completer<void> wait = Completer<void>();
          waits.add(wait);
          return wait.future;
        },
      );
      await serial.acquire();
      await serial.acquire();
      await serial.acquire();
      expect(serial.availableTokens, 0.0);

      final Future<void> first = serial.acquire();
      final Future<void> second = serial.acquire();
      await Future<void>.delayed(Duration.zero);

      // 只有第一个进入等待；第二个还在队列里，不能同时算等待。
      expect(waits, hasLength(1));
      clock.advance(const Duration(seconds: 1));
      waits.removeAt(0).complete();
      await Future<void>.delayed(Duration.zero);
      expect(serial.availableTokens, 0.0);
      expect(waits, hasLength(1));

      clock.advance(const Duration(seconds: 1));
      waits.removeAt(0).complete();
      await Future.wait(<Future<void>>[first, second]);
      expect(serial.availableTokens, 0.0);
      expect(serial.availableTokens, greaterThanOrEqualTo(0.0));
    });

    test('进入冷却后新申请应立即拒绝，不等待队列中的慢请求', () async {
      final Completer<void> waitGate = Completer<void>();
      final RateLimiter queued = RateLimiter(clock: clock, delay: (Duration _) => waitGate.future);
      await queued.acquire();
      await queued.acquire();
      await queued.acquire();

      final Future<void> head = queued.acquire();
      await Future<void>.delayed(Duration.zero);
      queued.onRateLimited(const Duration(seconds: 30));

      bool incomingCompleted = false;
      Object? incomingError;
      final Future<void> incoming = queued.acquire();
      final Future<void> observed = incoming.then<void>(
        (_) {
          incomingCompleted = true;
        },
        onError: (Object error, StackTrace _) {
          incomingCompleted = true;
          incomingError = error;
        },
      );
      await Future<void>.delayed(Duration.zero);
      final bool rejectedBeforeHeadReleased = incomingCompleted;

      // 无论断言结果如何，都释放队首挂起请求，避免测试留下未完成 Future。
      waitGate.complete();
      await expectLater(
        head,
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED')),
      );
      await observed;

      expect(rejectedBeforeHeadReleased, isTrue);
      expect(incomingError, isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED'));
    });

    test('等待期间收到 429：恢复后重新检查冷却，抛 UPSTREAM_RATE_LIMITED 而不是继续放行', () async {
      final List<Completer<void>> waits = <Completer<void>>[];
      final RateLimiter limited = RateLimiter(
        clock: clock,
        delay: (Duration _) {
          final Completer<void> wait = Completer<void>();
          waits.add(wait);
          return wait.future;
        },
      );
      await limited.acquire();
      await limited.acquire();
      await limited.acquire();

      final Future<void> waiting = limited.acquire();
      await Future<void>.delayed(Duration.zero);
      expect(waits, hasLength(1));

      limited.onRateLimited(const Duration(seconds: 30));
      waits.removeAt(0).complete();

      await expectLater(
        waiting,
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED')),
      );
      // 冷却期内没有扣令牌，恢复后仍可正常申请。
      expect(limited.isCoolingDown, isTrue);
      clock.advance(const Duration(seconds: 31));
      await limited.acquire();
      expect(limited.availableTokens, 2.0);
    });

    test('搜索等前台请求优先于尚未放行的后台 ETA，但共享令牌节流', () async {
      final List<Completer<void>> waits = <Completer<void>>[];
      final RateLimiter prioritized = RateLimiter(
        clock: clock,
        delay: (Duration _) {
          final Completer<void> wait = Completer<void>();
          waits.add(wait);
          return wait.future;
        },
      );
      await prioritized.acquire();
      await prioritized.acquire();
      await prioritized.acquire();
      final List<String> completed = <String>[];

      final Future<void> background = prioritized
          .acquire(priority: RateLimitPriority.background)
          .then((_) => completed.add('background'));
      await Future<void>.delayed(Duration.zero);
      expect(waits, hasLength(1));

      final Future<void> foreground = prioritized
          .acquire(priority: RateLimitPriority.foreground)
          .then((_) => completed.add('foreground'));

      // 第四个令牌可用时，前台应越过尚未放行的后台请求；仍然只放行一个。
      clock.advance(const Duration(seconds: 1));
      waits.removeAt(0).complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(completed, <String>['foreground']);
      expect(prioritized.availableTokens, 0.0);
      expect(waits, hasLength(1));

      // 后台请求仍保留在同一队列，下一枚共享令牌才放行。
      clock.advance(const Duration(seconds: 1));
      waits.removeAt(0).complete();
      await Future.wait<void>(<Future<void>>[foreground, background]);
      expect(completed, <String>['foreground', 'background']);
    });

    test('429 后同一批没有放行的请求逐个失败，不积压到冷却结束', () async {
      final waits = <Duration>[];
      final wake = Completer<void>();
      final limited = RateLimiter(
        clock: clock,
        burstCapacity: 1,
        delay: (duration) {
          waits.add(duration);
          return waits.length == 1 ? wake.future : Completer<void>().future;
        },
      );
      await limited.acquire();
      final failures = <String>[];
      final pending = <Future<void>>[
        for (final priority in RateLimitPriority.values)
          limited
              .acquire(priority: priority)
              .then<void>(
                (_) => fail('冷却期间不应放行'),
                onError: (Object error) {
                  expect(error, isA<Failure>());
                  if (error case final Failure failure) failures.add(failure.code);
                },
              ),
      ];
      await pumpEventQueue();
      limited.onRateLimited(const Duration(minutes: 5));
      wake.complete();
      await pumpEventQueue();
      expect(waits, [const Duration(seconds: 1)]);
      // 每个服务等级都提交了一次；新增的展开和预取同样必须各失败一次。
      expect(failures, List.filled(RateLimitPriority.values.length, 'UPSTREAM_RATE_LIMITED'));
      await Future.wait(pending);
    });

    test('共享读取已发送时新订阅不另领令牌，冷却期间拒绝新订阅，结束后不复用结果', () async {
      final reads = SharedReads<String, int>(limiter);
      final gate = Completer<int>();
      int sends = 0;
      Future<int> read() => reads.run('测试', RateLimitPriority.background, () {
        sends++;
        return gate.future;
      });
      final first = read();
      await pumpEventQueue();
      final second = read();
      expect(sends, 1);
      expect(limiter.availableTokens, 2);
      limiter.onRateLimited(const Duration(seconds: 30));
      final refused = read();
      gate.complete(7);
      await expectLater(
        refused,
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED')),
      );
      expect(await Future.wait([first, second]), [7, 7]);
      clock.advance(const Duration(seconds: 31));
      expect(await read(), 7);
      expect(sends, 2);
    });

    test('共享排队被最后一人撤回后，原键立刻重订不会被之前的清理删掉', () async {
      final gate = Completer<void>();
      final bucket = RateLimiter(
        clock: clock,
        burstCapacity: 1,
        delay: (d) async {
          await gate.future;
          clock.advance(d);
        },
      );
      await bucket.acquire();
      final reads = SharedReads<String, int>(bucket);
      int sends = 0;
      Future<int> read() => reads.run('A', RateLimitPriority.background, () async => ++sends);
      final scope = RequestScope();
      final old = scope.run(read);
      scope.cancel();
      final next = read();
      expect(await old, isNull);
      final last = read();
      gate.complete();
      expect(await Future.wait([next, last]), [1, 1]);
      expect(sends, 1);
    });

    test('前一个等待抛错后，队列里的下一个仍能继续申请', () async {
      final List<Completer<void>> waits = <Completer<void>>[];
      final RateLimiter limited = RateLimiter(
        clock: clock,
        delay: (Duration _) {
          final Completer<void> wait = Completer<void>();
          waits.add(wait);
          return wait.future;
        },
      );
      await limited.acquire();
      await limited.acquire();
      await limited.acquire();

      final Future<void> failing = limited.acquire();
      final Future<void> following = limited.acquire();
      await Future<void>.delayed(Duration.zero);
      limited.onRateLimited(const Duration(seconds: 30));
      waits.removeAt(0).complete();
      await expectLater(
        failing,
        throwsA(isA<Failure>().having((f) => f.code, 'code', 'UPSTREAM_RATE_LIMITED')),
      );

      // 冷却期已过、令牌也补回来了，队列里的下一个应当继续走完并拿到令牌。
      clock.advance(const Duration(seconds: 31));
      await following;
      expect(limited.availableTokens, 2.0);
    });
  });

  group('RateLimiter 构造校验', () {
    test('RateLimiter: requestsPerSecond <= 0 触发 assert', () {
      expect(
        () => RateLimiter(clock: FakeClock(), requestsPerSecond: 0),
        throwsA(isA<AssertionError>()),
      );
    });

    test('RateLimiter: burstCapacity <= 0 触发 assert', () {
      expect(
        () => RateLimiter(clock: FakeClock(), burstCapacity: 0),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
