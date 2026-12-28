/// 数字滚动与交换动画。`docs/UI-DESIGN.md` §6.3、§7.2。
///
/// ETA 页的「还有 3 站 / 2 站」如果整块淡入淡出，用户会看不清哪一位变了。
/// 这三个原语把「变了什么」变成可见的：滚动数字逐位滚，交换动画只动
/// 变化的部分，脉冲只用于「正在刷新」。
///
/// **减弱动画时全部退化为直接替换**（§7.3）：滚数字变成跳数字，
/// 交换变成瞬切，脉冲变成静态外环。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/strokes.dart';

/// 逐位滚动的数字。
class BusRollingNumber extends StatelessWidget {
  const BusRollingNumber({
    required this.value,
    required this.style,
    this.duration,
    this.alignment = MainAxisAlignment.center,
    super.key,
  });

  /// 数值（会被格式化成整数串）。
  final num value;

  /// 基础文字样式。
  final TextStyle style;

  /// 滚动时长。默认 `base`。
  final Duration? duration;

  /// 水平对齐。
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final String text = value.toInt().toString();
    final bool reduced = context.motion.isReduced;
    final Duration d = duration ?? context.motion.base;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignment,
      children: <Widget>[
        for (int i = 0; i < text.length; i++)
          // 每一位用 [AnimatedSwitcher] 竖着换：`SlideTransition` 做位移，
          // 不用 `AnimatedDefaultTextStyle`，因为后者不做位移动画。
          AnimatedSwitcher(
            duration: reduced ? Duration.zero : d,
            transitionBuilder: (Widget child, Animation<double> animation) {
              return SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.4),
                  end: Offset.zero,
                ).animate(CurvedAnimation(parent: animation, curve: context.motion.enter)),
                child: FadeTransition(opacity: animation, child: child),
              );
            },
            layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
              alignment: Alignment.center,
              children: <Widget>[
                if (current != null) current,
                // 旧数字只保留一位在下面，避免长串堆叠。
                if (previous.isNotEmpty) previous.last,
              ],
            ),
            child: Text(
              text[i],
              key: ValueKey<String>('$i-${text[i]}'),
              style: style,
              // 数字等宽：`tnum` 已在字阶里开，这里再给一个显式特征宽度兜底。
              textWidthBasis: TextWidthBasis.longestLine,
            ),
          ),
      ],
    );
  }
}

/// 内容交换：旧内容立刻走、新内容立刻来，只做交叉淡变。
///
/// 用于「上行 / 下行」这种整块替换。与 [AnimatedSwitcher] 的区别是
/// 它**必须给 key**：不给 key 时 Flutter 认为是同一个 widget，什么都不动。
class BusAnimatedSwap extends StatelessWidget {
  const BusAnimatedSwap({
    required this.child,
    this.duration,
    this.axis = Axis.horizontal,
    super.key,
  });

  /// 新内容。
  final Widget child;

  /// 时长。默认 `base`。
  final Duration? duration;

  /// 换向时旧内容的退出方向轴。
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final bool reduced = context.motion.isReduced;
    final Duration d = reduced ? Duration.zero : (duration ?? context.motion.base);

    return AnimatedSwitcher(
      duration: d,
      switchInCurve: context.motion.enter,
      switchOutCurve: context.motion.exitCurve,
      transitionBuilder: (Widget child, Animation<double> animation) {
        if (reduced) return child;
        final Offset begin = axis == Axis.horizontal
            ? const Offset(0.06, 0)
            : const Offset(0, 0.06);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: begin,
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: context.motion.emphasized)),
            child: child,
          ),
        );
      },
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        alignment: Alignment.centerLeft,
        children: <Widget>[...previous, if (current != null) current],
      ),
      child: child,
    );
  }
}

/// 脉冲：正在刷新/正在实时更新的视觉提示。
///
/// 循环动画包在 `RepaintBoundary` 里，且**只在 `TickerMode` 可见时运行** ——
/// `AnimationController` 自己会随 `TickerMode` 暂停，不需要手写后台判断，
/// 但 `RepaintBoundary` 必须它来开，否则整个 ETA 卡片每帧重绘。
class BusPulse extends StatefulWidget {
  const BusPulse({required this.child, this.active = true, this.size = 8, this.color, super.key});

  /// 脉冲圆点跟随的内容。
  final Widget child;

  /// 是否激活。`false` 时只显示静点。
  final bool active;

  /// 圆点直径。
  final double size;

  /// 圆点颜色，默认 `go`。
  final Color? color;

  @override
  State<BusPulse> createState() => _BusPulseState();
}

class _BusPulseState extends State<BusPulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    // 不能在 initState 里读 `context.motion`（MediaQuery 还没就绪），
    // 所以真正的启动放在 didChangeDependencies。
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant BusPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  /// 减弱动画时**完全不启动**控制器。
  ///
  /// 只在 `build` 里换成静态圆点是不够的：控制器仍在 `repeat()`，
  /// 每一帧都排一次 tick，测试里 `pumpAndSettle` 永远不收敛，
  /// 真机上则白白耗电。
  void _syncAnimation() {
    final bool shouldRun = widget.active && !context.motion.isReduced;
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color dotColor = widget.color ?? context.colors.go;
    final bool reduced = context.motion.isReduced;

    final Widget dot = SizedBox(
      width: widget.size * 2.4,
      height: widget.size * 2.4,
      child: Center(
        child: reduced || !widget.active
            ? _staticDot(dotColor)
            : RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (BuildContext context, Widget? child) {
                    return Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        // 外环扩散 + 淡出。
                        Opacity(
                          opacity: (1 - _controller.value).clamp(0, 1),
                          child: Transform.scale(
                            scale: 1 + _controller.value * 1.4,
                            child: Container(
                              width: widget.size,
                              height: widget.size,
                              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                            ),
                          ),
                        ),
                        _staticDot(dotColor),
                      ],
                    );
                  },
                ),
              ),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[dot, const SizedBox(width: 6), widget.child],
    );
  }

  Widget _staticDot(Color color) {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: context.colors.surface, width: AppStrokes.hairline),
      ),
    );
  }
}

/// 带圆点的「实时」标签，脉冲 + 文案。
class BusLiveDot extends StatelessWidget {
  const BusLiveDot({required this.label, this.active = true, super.key});

  /// 文案（通常是「实时」）。
  final String label;

  /// 是否脉冲。
  final bool active;

  @override
  Widget build(BuildContext context) {
    return BusPulse(
      active: active,
      size: 6,
      child: Text(label, style: context.type.caption.copyWith(color: context.colors.textSecondary)),
    );
  }
}

/// 圆角的小色块，用于调色板预览。
class BusColorSwatch extends StatelessWidget {
  const BusColorSwatch({required this.color, this.size = 16, super.key});

  /// 颜色。
  final Color color;

  /// 边长。
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadiiShape.allXs,
        border: Border.all(color: context.colors.borderSubtle, width: AppStrokes.hairline),
      ),
    );
  }
}
