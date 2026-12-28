import 'package:flutter/material.dart';

import '../design_system/design_system.dart';

/// 启动装配尚未有结论时的等待画面。
///
/// 只负责加载，不决定何时离开：打开数据库、读取离线包仍由组合根调度。
/// 用原有 P 标志里的薄荷色站点，沿一小段轨道驶入再停靠；循环不代表进度。
/// 不设最短停留时间，也不在动画结束后阻塞首页。开启移除动画时只保留静态标志。
class StartupLoadingPage extends StatefulWidget {
  const StartupLoadingPage({super.key});

  @override
  State<StartupLoadingPage> createState() => _StartupLoadingPageState();
}

class _StartupLoadingPageState extends State<StartupLoadingPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = context.motion.isReduced;
    if (reduced) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  image: true,
                  label: '问津净途',
                  child: ExcludeSemantics(
                    child: SizedBox.square(
                      dimension: 144,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Image.asset(
                            'assets/brand_launcher.png',
                            width: 112,
                            height: 112,
                            filterQuality: FilterQuality.high,
                          ),
                          Positioned(
                            left: 38,
                            bottom: 6,
                            child: ExcludeSemantics(
                              child: AnimatedBuilder(
                                animation: _motion,
                                builder: (context, child) {
                                  final double t = _motion.value;
                                  // 行进、停靠、回位分三段；回位时淡出，不从终点倒着开回起点。
                                  final double progress = Curves.easeOutCubic.transform(
                                    (t / 0.56).clamp(0.0, 1.0),
                                  );
                                  final double opacity = t < 0.72
                                      ? 1.0
                                      : (1 - (t - 0.72) / 0.16).clamp(0.0, 1.0);
                                  return Opacity(
                                    opacity: opacity,
                                    child: Transform.translate(
                                      offset: Offset(68 * progress, 0),
                                      child: child,
                                    ),
                                  );
                                },
                                child: _ArrivalMarker(color: colors.go),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text('问津净途', style: context.type.title, textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '正在打开本地数据…',
                  style: context.type.body.copyWith(color: colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 小站点标记：浅色外环 + 实心圆点，跟主色一起随明暗主题切换。
class _ArrivalMarker extends StatelessWidget {
  const _ArrivalMarker({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('arrival-marker'),
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.colors.bg,
        border: Border.all(color: color, width: AppStrokes.focus),
      ),
      alignment: Alignment.center,
      child: DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        child: const SizedBox.square(dimension: 8),
      ),
    );
  }
}
