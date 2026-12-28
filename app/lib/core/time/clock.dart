/// 时钟抽象。见 `docs/ai/TASKS.md` T1.5：`Clock` 必须可注入，否则限流器测试
/// 只能靠真实等待，违反 `docs/ai/CONVENTIONS.md` §6.3「禁真实等待」。
///
/// 为什么用 `abstract interface class` 而不是函数类型：实现方通常还要暴露
/// `now` 之外的东西（如测试用的 `advance`），接口比裸函数更好扩展，也符合
/// `docs/GLOSSARY.md` 的命名约定。
library;

/// 单调可注入时钟。
abstract interface class Clock {
  /// 当前时刻。生产实现取系统时间，测试实现由用例控制。
  DateTime now();

  /// 从现在起 [duration] 之后。等价于 `now().add(duration)`，
  /// 单独成方法是因为限流器只关心「未来某刻」，语义更清晰。
  DateTime after(Duration duration) => now().add(duration);
}

/// 生产用实现：直接取系统时钟。
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();

  // `implements` 不继承默认实现，所以这里必须显式给出。
  @override
  DateTime after(Duration duration) => now().add(duration);
}

/// 测试用假时钟。只依赖它，测试才能不真实等待。
///
/// 放在 `lib/` 而非 `test/` 是因为 `data/` 层也要在集成测试里注入它，
/// 而测试目录不能被 `lib/` import。
final class FakeClock implements Clock {
  FakeClock([DateTime? start]) : _current = start ?? DateTime.utc(2026);

  DateTime _current;

  /// 当前被冻结的时刻。
  @override
  DateTime now() => _current;

  @override
  DateTime after(Duration duration) => _current.add(duration);

  /// 把时钟向前拨 [duration]。
  void advance(Duration duration) {
    _current = _current.add(duration);
  }

  /// 直接设定时刻。
  void set(DateTime value) {
    _current = value;
  }
}
