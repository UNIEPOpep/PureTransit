import 'dart:async';
import 'dart:math' show Random;

import '../error/error_codes.dart';
import '../error/failure.dart';
import '../time/clock.dart';

/// 请求在共享令牌桶中的服务等级。
///
/// 前台操作只改变排队顺序，不改变令牌速率、突发容量或 429 冷却。
enum RateLimitPriority { foreground, expanded, background, prefetch }

/// 一组有相同生命周期的请求。只撤回还在等令牌的请求，不打断已发出的网络操作。
/// 作用域随异步调用链传递，仓储不需要知道页面、路由或限流器的存在。
final class RequestScope {
  RequestScope({this.priority});

  /// 仅影响尚未放行的请求。展开附近站时原地调整，不撤队再发。
  RateLimitPriority? priority;

  static final Object _key = Object();
  static RequestScope? get _current => Zone.current[_key] as RequestScope?;
  static bool get cancelled => _current?._cancelled ?? false;

  bool _cancelled = false;
  final Set<void Function()> _waiting = <void Function()>{};

  Future<T?> run<T>(Future<T> Function() work) async {
    if (_cancelled) return null;
    try {
      final T value = await runZoned(work, zoneValues: <Object, Object>{_key: this});
      return _cancelled ? null : value;
    } on _Withdrawn {
      // 调用方主动撤回，不是上游失败，不该触发退避或覆盖已有数据。
      return null;
    }
  }

  void cancel() {
    _cancelled = true;
    for (final withdraw in _waiting) {
      withdraw();
    }
    _waiting.clear();
  }
}

final class _Withdrawn {
  const _Withdrawn();
}

/// 全局令牌桶限流器。见 `docs/ARCHITECTURE.md` §4.3。
///
/// 契约（原文）：
/// ```
/// final class RateLimiter {
///   /// 全局令牌桶：默认 1 请求/秒，突发容量 3
///   /// 遇 429 进入冷却，冷却期拒绝一切请求
///   Future<void> acquire({RateLimitPriority priority = RateLimitPriority.foreground});
///   void onRateLimited(Duration cooldown);
/// }
/// ```
///
/// **红线：任何绕过 `RateLimiter` 的直接请求都是缺陷。**
///
/// 实现说明：
/// - 令牌按 [Clock] 流逝时间连续补充，不做定时器 —— 定时器在 App 切后台时
///   会被节流，导致补令牌不准；按需计算 `elapsed * rate` 则永远正确。
/// - [acquire] 在需要等待时用 `Future.delayed`。**这是限流器的正当用法**，
///   不是 `docs/ai/CONVENTIONS.md` §6.3 禁止的「轮询等待」：那里禁的是
///   用 `Future.delayed` 反复查询状态，这里是等一个已知的、有限的时长。
/// - 冷却期内直接抛 [ErrorCodes.upstreamRateLimited]，不排队 —— 排队会让
///   用户在冷却结束后收到一串积压请求，反而更容易再次触发 429。
/// - 并发调用串行处理：同一优先级按到达顺序，前台请求可以越过尚未放行的
///   后台请求。等待结束后重新检查冷却与令牌，避免短时超速或 429 后继续放行。
final class RateLimiter {
  /// [clock] 必须可注入，否则测试要真实等待（CONVENTIONS §6.3）。
  /// [requestsPerSecond] / [burstCapacity] 取 `docs/ARCHITECTURE.md` §4.3 的默认值。
  /// [delay] 等待实现，默认 `Future.delayed`；测试注入假等待以免真实等待。
  /// [staggerStarts] 开启时仅随机错开相邻请求的启动时刻（50–500ms），
  /// 不再使用每秒令牌或突发配额。默认的令牌桶模式留给显式传入的旧调用方。
  RateLimiter({
    Clock? clock,
    bool staggerStarts = false,
    this.requestsPerSecond = 1,
    this.burstCapacity = 3,
    Future<void> Function(Duration duration)? delay,
  }) : assert(requestsPerSecond > 0, 'requestsPerSecond 必须为正'),
       assert(burstCapacity > 0, 'burstCapacity 必须为正'),
       _spacing = staggerStarts ? Random() : null,
       _clock = clock ?? const SystemClock(),
       _delay = delay ?? _defaultDelay {
    // 起步时桶是满的，允许第一次突发立刻放行。
    _tokens = burstCapacity.toDouble();
    _lastRefill = _clock.now();
  }

  static Future<void> _defaultDelay(Duration duration) => Future<void>.delayed(duration);

  final Clock _clock;
  final Random? _spacing;
  final Stopwatch _sinceStart = Stopwatch();
  Duration _gap = Duration.zero;

  /// 等待实现。测试注入假等待，避免真实等待（CONVENTIONS §6.4）。
  final Future<void> Function(Duration duration) _delay;

  /// 每秒补充的令牌数。
  final int requestsPerSecond;

  /// 桶容量，也是允许的瞬时突发数。
  final int burstCapacity;

  double _tokens = 0;
  DateTime _lastRefill = DateTime.utc(2026);

  /// 冷却截止时刻；`null` 表示未在冷却。
  DateTime? _cooldownUntil;

  /// 当前可用令牌数（已按流逝时间补充）。仅供测试与诊断读取。
  double get availableTokens {
    _refill();
    return _tokens;
  }

  /// 是否处于冷却期。
  bool get isCoolingDown {
    final until = _cooldownUntil;
    if (until == null) {
      return false;
    }
    if (!_clock.now().isBefore(until)) {
      _cooldownUntil = null;
      return false;
    }
    return true;
  }

  /// 等待本次请求可以启动。随机间隔模式下只错开相邻启动时刻，不等待响应。
  ///
  /// 冷却期内**直接抛** `UPSTREAM_RATE_LIMITED`，不等待。
  ///
  /// 冷却期内的新调用立即失败。排队时同一等级保持 FIFO，前台请求可越过
  /// 尚未放行的后台请求；每次等待结束都复查冷却。
  Future<void> acquire({RateLimitPriority priority = RateLimitPriority.foreground}) {
    final scope = RequestScope._current;
    return _acquire(scope, () => scope?.priority ?? priority);
  }

  Future<void> _acquire(RequestScope? scope, RateLimitPriority Function() priority) async {
    // 已经进入冷却的新调用不应被队列里的令牌等待者延迟；仍在队列中
    // 等待的调用会在轮到自己及每次等待醒来时再次检查。
    if (scope?._cancelled == true) throw const _Withdrawn();
    _throwIfCoolingDown();
    final Completer<void> result = Completer<void>();
    final request = _QueuedRequest(priority: priority, completer: result);
    void withdraw() {
      if (_queue.remove(request)) result.completeError(const _Withdrawn());
    }

    scope?._waiting.add(withdraw);
    _queue.add(request);
    try {
      unawaited(_drain());
      await result.future;
      if (scope?._cancelled == true) throw const _Withdrawn();
    } finally {
      scope?._waiting.remove(withdraw);
    }
  }

  final List<_QueuedRequest> _queue = <_QueuedRequest>[];
  bool _draining = false;

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (_queue.isNotEmpty) {
        if (isCoolingDown) {
          _queue.removeAt(0).completer.completeError(_cooldownFailure());
          // 先让调用方处理失败，再独立判断下一项；不把旧请求攒到冷却结束后重放。
          if (_queue.isNotEmpty) await Future<void>.delayed(Duration.zero);
          continue;
        }
        final Random? spacing = _spacing;
        if (spacing != null) {
          final Duration remaining = _gap - _sinceStart.elapsed;
          if (remaining > Duration.zero) {
            await _delay(remaining);
            continue;
          }
        } else {
          _refill();
          if (_tokens < 1) {
            final double missing = 1 - _tokens;
            final int waitMs = (missing / requestsPerSecond * 1000).ceil();
            await _delay(Duration(milliseconds: waitMs < 1 ? 1 : waitMs));
            continue;
          }
        }

        // 每次放行才决定顺序。只在更高等级时替换，保留同级 FIFO。
        int index = 0;
        int best = _queue.first.priority().index;
        for (int i = 1; i < _queue.length && best > 0; i++) {
          final rank = _queue[i].priority().index;
          if (rank < best) {
            best = rank;
            index = i;
          }
        }
        final _QueuedRequest request = _queue.removeAt(index);
        if (spacing != null) {
          // 仅错开相邻请求的启动时刻，不等待在途响应；每次放行只抽取一次。
          _gap = Duration(milliseconds: 50 + spacing.nextInt(451));
          _sinceStart
            ..reset()
            ..start();
        } else {
          _tokens -= 1;
        }
        request.completer.complete();
      }
    } finally {
      _draining = false;
      if (_queue.isNotEmpty) unawaited(_drain());
    }
  }

  /// 冷却期内抛 `UPSTREAM_RATE_LIMITED`，带剩余秒数。
  void _throwIfCoolingDown() {
    if (isCoolingDown) throw _cooldownFailure();
  }

  Failure _cooldownFailure() {
    final Duration left = _cooldownUntil?.difference(_clock.now()) ?? Duration.zero;
    return Failure.of(ErrorCodes.upstreamRateLimited, hint: '已进入冷却，请在 ${left.inSeconds} 秒后再试');
  }

  /// 上游返回 429 时调用，进入冷却。
  ///
  /// 冷却期内所有 [acquire] 都会抛错，见类注释。
  void onRateLimited(Duration cooldown) {
    if (cooldown <= Duration.zero) {
      // 上游给了 0 或负值，说明它自己也没想清楚；不因此放行，
      // 也不编造一个时长，只记录不冷却（R2：不把未知包装成已知）。
      return;
    }
    _cooldownUntil = _clock.now().add(cooldown);
  }

  /// 按流逝时间补充令牌，上限为 [burstCapacity]。
  void _refill() {
    final now = _clock.now();
    final elapsed = now.difference(_lastRefill);
    if (elapsed <= Duration.zero) {
      return;
    }
    _lastRefill = now;
    final gained = elapsed.inMicroseconds / Duration.microsecondsPerSecond * requestsPerSecond;
    _tokens = (_tokens + gained).clamp(0.0, burstCapacity.toDouble());
  }
}

final class _QueuedRequest {
  const _QueuedRequest({required this.priority, required this.completer});

  final RateLimitPriority Function() priority;
  final Completer<void> completer;
}

/// 对同一客户端的相同读取只付一次令牌。没有结果缓存，成功、失败都在结束时移除。
/// 每个调用方只持有自己的订阅，最后一个订阅离开才撤销排队。
final class SharedReads<K, V> {
  SharedReads(this._limiter);

  final RateLimiter _limiter;
  final _pending = <K, _SharedRead<V>>{};

  Future<V> run(K key, RateLimitPriority priority, Future<V> Function() send) async {
    final scope = RequestScope._current;
    if (RequestScope.cancelled) throw const _Withdrawn();
    // 即使已有在途读取，冷却期也不接受新调用。
    _limiter._throwIfCoolingDown();
    final read = _pending.putIfAbsent(key, _SharedRead<V>.new);
    RateLimitPriority rank() => scope?.priority ?? priority;
    read.subscribers.add(rank);

    void leave() {
      if (!read.subscribers.remove(rank) || read.subscribers.isNotEmpty || read.sent) return;
      if (identical(_pending[key], read)) _pending.remove(key);
      read.queueScope.cancel();
    }

    scope?._waiting.add(leave);
    try {
      return await (read.result ??= _send(key, read, send));
    } finally {
      scope?._waiting.remove(leave);
      leave();
    }
  }

  Future<V> _send(K key, _SharedRead<V> read, Future<V> Function() send) async {
    try {
      await _limiter._acquire(read.queueScope, read.highestPriority);
      if (read.subscribers.isEmpty) throw const _Withdrawn();
      _limiter._throwIfCoolingDown();
      read.sent = true;
      return await send();
    } finally {
      // 撤回后同键可能已开始新一轮，不能清掉新请求。
      if (identical(_pending[key], read)) _pending.remove(key);
    }
  }
}

final class _SharedRead<V> {
  final queueScope = RequestScope();
  final subscribers = <RateLimitPriority Function()>[];
  Future<V>? result;
  bool sent = false;

  RateLimitPriority highestPriority() {
    var best = RateLimitPriority.prefetch;
    for (final rank in subscribers) {
      final candidate = rank();
      if (candidate.index < best.index) best = candidate;
    }
    return best;
  }
}
