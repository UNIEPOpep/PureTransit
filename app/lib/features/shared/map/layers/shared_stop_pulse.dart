// 共站脉冲动画的数学部分。见 `docs/MAP.md` §4.1（图层栈的 L4「共站脉冲圆环」）
// 与 `docs/ai/TASKS.md` T2.2。
//
// 本文件是纯 Dart：不 import `flutter/*`，也不碰 `dart:ui`。理由和
// `route_palette.dart` 一样 —— 纯 Dart VM 能给这一层写真测试，而任何
// 带 `Widget` 的文件只能靠用户代跑 `flutter test`（本机沙箱禁子进程）。
// 所以「环多大、多透明」这种能算的东西一律放这里，Widget 只负责把算好的
// 数字交给 `CircleMarker`。
//
// **为什么不直接用 `AnimationController`**：
// 动画控制器要 `TickerProvider`，会把这一层绑死在 Widget 生命周期上，
// 于是「第 0.4 个周期时环应该多大」这种断言就没法在纯 Dart 里写。
// 这里只描述「给定一个时刻，环长什么样」，重复播放交给外层 Widget。
library;

/// 一个完整脉冲的周期。
///
/// 选 1600 ms 的理由：共享单车的脉冲在 1–2 s 之间手感最自然，太慢看起来像
/// 卡住，太快在 50 条线路同时共站时会让整张图像在闪。1.6 s 是这两个约束的
/// 折中，且能被 60 FPS 整除得比较好看（96 帧一周期）。
const Duration sharedStopPulsePeriod = Duration(milliseconds: 1600);

/// 环的起始半径（像素）。比站点小圆点（[stopDotRadiusPx]）略大，
/// 这样脉冲一开始就能看出是「一个圈套着这个点」，而不是从点里长出来。
const double sharedStopPulseMinRadiusPx = 9.0;

/// 环的最大半径（像素）。终点是整个图层最显眼的存在，所以不宜再大：
/// 50 米容差在 15 级缩放下约合 12–20 像素，26 像素能让环覆盖到容差范围
/// 之外一点，又不至于把邻近站点一起圈进去。
const double sharedStopPulseMaxRadiusPx = 26.0;

/// 环的最大不透明度。
///
/// **刻意不到 1.0**：共站高亮是辅助信息，压过线路颜色就本末倒置了。
/// `docs/MAP.md` §7 还要求整体对比度 ≥ 4.5:1，半透明的环叠在线路之上
/// 才能保证底下的线仍然可辨。
const double sharedStopPulseMaxOpacity = 0.55;

/// 环的描边宽度（像素）。
const double sharedStopPulseStrokeWidthPx = 2.0;

/// 环心的实心圆半径（像素）。它是「这个站点有共站」的常驻标记，
/// 与脉冲环不同，它**不闪烁** —— 闪烁只用来吸引注意力，常驻标记用来定位。
const double sharedStopPulseCoreRadiusPx = 5.0;

/// 环心实心圆的不透明度。比脉冲环高，因为它要一直看得见。
const double sharedStopPulseCoreOpacity = 0.9;

/// 一个时刻的脉冲形态。
///
/// [radiusPx] 与 [opacity] 都是已经算好的**渲染值**，Widget 直接拿来用，
/// 不再做二次换算 —— 换算规则只有一处，出问题时只需要看这里。
final class SharedStopPulse {
  const SharedStopPulse({required this.radiusPx, required this.opacity});

  /// 环半径（像素）。
  final double radiusPx;

  /// 环不透明度（0–1）。
  final double opacity;

  /// 相位 0 的形态：环最小、最不透明。
  static const SharedStopPulse start = SharedStopPulse(
    radiusPx: sharedStopPulseMinRadiusPx,
    opacity: sharedStopPulseMaxOpacity,
  );

  @override
  bool operator ==(Object other) =>
      other is SharedStopPulse && other.radiusPx == radiusPx && other.opacity == opacity;

  @override
  int get hashCode => Object.hash(radiusPx, opacity);

  @override
  String toString() =>
      'SharedStopPulse(r: ${radiusPx.toStringAsFixed(1)}px, '
      'opacity: ${opacity.toStringAsFixed(2)})';
}

/// 把任意时长折算到 `[0, 1)` 的相位。
///
/// 负数（时钟回跳）**不用 `abs()`** —— `abs()` 会让时间倒着走时动画也倒着
/// 放，视觉上脉冲会「倒吸」回去，看起来像卡帧。这里直接依赖 Dart 的
/// `%` 语义：结果始终与除数同号且绝对值小于除数，所以负时长取模后落在
/// `[0, 1)`，等价于把时间轴当环面看，正反方向都连续。
double sharedStopPulsePhase(Duration elapsed, {Duration period = sharedStopPulsePeriod}) {
  if (period <= Duration.zero) {
    throw ArgumentError.value(period, 'period', '脉冲周期必须为正');
  }
  return (elapsed.inMicroseconds / period.inMicroseconds) % 1.0;
}

/// 给定相位算出环的形态。
///
/// 半径线性增长、不透明度线性衰减 —— 两者都用线性，是因为脉冲的观感来自
/// 二者的共同作用，各自再加缓动只会让「什么时候消失」变得不可预测。
/// 线性关系可以直接在测试里写成等式，将来有人改成缓动会立刻被测试拦住。
SharedStopPulse sharedStopPulseAtPhase(double phase) {
  final clamped = phase.clamp(0.0, 1.0);
  return SharedStopPulse(
    radiusPx:
        sharedStopPulseMinRadiusPx +
        (sharedStopPulseMaxRadiusPx - sharedStopPulseMinRadiusPx) * clamped,
    opacity: sharedStopPulseMaxOpacity * (1.0 - clamped),
  );
}

/// 给定「已经过去多久」算出环的形态。Widget 每帧调这一句。
SharedStopPulse sharedStopPulseAfter(Duration elapsed, {Duration period = sharedStopPulsePeriod}) =>
    sharedStopPulseAtPhase(sharedStopPulsePhase(elapsed, period: period));

/// 同一时刻各个共站的相位偏移。
///
/// 若所有共站同时脉冲，整张图会一起亮一起灭，看起来像屏幕坏了；错开之后
/// 读起来才是「这里有一个共站」，所以按索引给一个固定的错位。
/// 用整数除法（`index % k / k`）而不是随机数：**同一条线路在同一位置每次
/// 打开都必须错开到同一个角度**，否则用户无法建立空间记忆（`docs/MAP.md`
/// §4.2 对配色提出的是同一条要求，这里同理）。
double sharedStopPulseStagger(int index, {int buckets = 4}) {
  if (buckets <= 0) {
    throw ArgumentError.value(buckets, 'buckets', '错位分档数必须为正');
  }
  final normalized = index % buckets;
  // Dart 的 % 对负数返回非负值，所以这里不需要再补一轮。
  return normalized / buckets;
}
