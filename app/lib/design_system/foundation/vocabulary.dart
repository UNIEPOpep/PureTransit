/// 设计系统的共享词汇。`docs/UI-DESIGN.md` §6.3。
///
/// 为什么要有这几种枚举，而不是给原语开一堆布尔/字符串参数：
///
/// - 布尔开关只能表达两态，第三个变体出现时就要加第二个布尔，`isX && !isY`
///   这种组合很快无人能读懂。
/// - 字符串参数（`variant: 'primary'`）拼错了编译器不管，运行期静默降级。
///
/// 四个枚举各管一件事，互不替代：
/// - [Variant]：**形状气质**（实心 / 描边 / 文字 / 幽灵）
/// - [Tone]：**语义色**（中性 / 强调 / 成功 / 警告 / 危险 / 禁用）
/// - [Size]：**尺寸档**
/// - [Density]：**信息密度**（列表行是否紧凑）
library;

/// 控件变体：决定背景与描边的有无。
enum Variant {
  /// 实心填充。页面上最重的那一个。
  filled,

  /// 描边 + 透明底。次级操作。
  outlined,

  /// 纯文字，无背景无描边。最轻。
  text,

  /// 幽灵：无背景，悬停/按下时才出现淡底。
  ghost,
}

/// 语义色调。与 `theme/app_colors.dart` 的语义 token 一一对应。
enum Tone {
  /// 中性：用 textPrimary / surfaceMuted 一系。
  neutral,

  /// 强调：用 ink / inkContainer 一系。**页面上同类控件最多一个**。
  accent,

  /// 成功/即将到站：用 go / goContainer。
  go,

  /// 警告/估算/陈旧：用 warn / warnContainer。
  warn,

  /// 失败/删除：用 danger / dangerContainer。
  danger,

  /// 禁用：文字与描边都用弱化色，且不接受点击。
  disabled,
}

/// 尺寸档。
enum Size {
  /// 小：高 32，字号 label。用于 Chip、行内按钮。
  small,

  /// 中：高 48，字号 body。默认，也是无障碍最小触控。
  medium,

  /// 大：高 56，字号 body。用于页面主操作。
  large,
}

/// 信息密度。
enum Density {
  /// 宽松：列表行高 56 + 上下 16。
  comfortable,

  /// 紧凑：列表行高 48 + 上下 8。只在二等信息处用。
  compact,
}

/// 控件在某一尺寸下的几何参数。
///
/// 把「高度 / 水平内边距 / 字号」的对应关系收在一处，而不是让每个原语各写
/// 一份 `switch (size)`——那样改「中号高度从 44 调到 48」要改十几个文件。
extension SizeGeometry on Size {
  /// 控件高度（dp）。
  double get minHeight => switch (this) {
    Size.small => 32,
    Size.medium => 48,
    Size.large => 56,
  };

  /// 水平内边距（dp）。
  double get horizontalPadding => switch (this) {
    Size.small => 12,
    Size.medium => 16,
    Size.large => 20,
  };

  /// 图标尺寸（dp）。
  double get iconSize => switch (this) {
    Size.small => 16,
    Size.medium => 20,
    Size.large => 24,
  };

  /// 是否满足 48dp 最小触控目标。
  ///
  /// `Size.small` 的 32 是视觉高度，实际触控区由 `BusPressable` 撑到 48，
  /// 所以这里回答的是「视觉高度本身够不够」，不是「触控够不够」。
  bool get meetsTouchTarget => minHeight >= 48;
}
