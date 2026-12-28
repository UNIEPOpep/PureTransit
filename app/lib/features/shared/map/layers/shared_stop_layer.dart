// L4 共站高亮层。见 `docs/MAP.md` §4.1（「共站用脉冲圆环」）与 T2.2。
//
// 这一层**必须独立于线路层**（`docs/MAP.md` §4.1「为什么必须分层」第三条）：
// 同一个共站会同时属于 2–5 条线路，若跟着线路层走就会被画 N 次，而且每次
// 都带着「这条线的颜色」这个不该有的归属。这里一律画成中性色的脉冲环，
// 环的位置取自 `SharedStop.anchor`。
//
// **为什么用 `SharedStop.anchor` 而不是各条线的坐标平均**：
// 中点是上游从未给过的坐标，等于凭空造事实（R2）；`anchor` 是上游原值，
// 两站相差在 50 米容差内，视觉上看不出差别，但来源可追溯。
//
// 脉冲的数学在 `shared_stop_pulse.dart`（纯 Dart，可测）。这里只负责按帧
// 把 `controller.value` 变成相位，再交给那些函数。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../../../domain/entities/shared_stop.dart';
import '../../../../design_system/tokens/map_overlay_colors.dart';
import 'shared_stop_pulse.dart';
import '../tianditu_tile_layer.dart';

/// 共站脉冲环的中性色。
///
/// 刻意不取线路色：共站的价值是「几条线在这里交汇」，用任何一条线的颜色
/// 都会把这份信息读成「这条线的站」。用中性色还顺带避免了撞色问题。
///
/// 曾经是 `#FF6F00`（橙）—— 248 路的线路色是 `#E65100`，两者并排几乎分不出，
/// 用户 2026-12-18 的原话是「你这高亮颜色和 248 自己颜色有什么区别？？？」。
/// 现在取 `MapOverlayColors.sharedStop`（蓝灰 900），与共线段通道同一色系。
const Color sharedStopPulseColor = MapOverlayColors.sharedStop;

/// L4 共站高亮层。
///
/// 有共站时才动画。没有共站时返回空 `CircleLayer` 且**不启动 ticker** ——
/// 空转的 `AnimationController` 会让整个地图每秒重绘 60 次，白耗电
/// （`docs/MAP.md` §4.5 的帧率预算不该被「什么都没画」吃掉）。
class SharedStopLayer extends StatefulWidget {
  const SharedStopLayer({super.key, required this.sharedStops});

  /// `RouteLayerManager.computeSharedStops` 的结果（已按 `routeCount` 过滤）。
  final List<SharedStop> sharedStops;

  @override
  State<SharedStopLayer> createState() => _SharedStopLayerState();
}

class _SharedStopLayerState extends State<SharedStopLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: sharedStopPulsePeriod);
    _syncTicker();
  }

  @override
  void didUpdateWidget(SharedStopLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 从「无共站」变成「有共站」时要补启动；反向则要停，否则空转。
    if (oldWidget.sharedStops.isEmpty != widget.sharedStops.isEmpty) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.sharedStops.isEmpty) {
      _controller.stop();
      return;
    }
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sharedStops.isEmpty) {
      return const CircleLayer(circles: <CircleMarker>[]);
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final circles = <CircleMarker>[];
        for (var i = 0; i < widget.sharedStops.length; i++) {
          final shared = widget.sharedStops[i];
          // 错开相位：所有共站同时脉冲会让整张图一起亮一起灭，像屏幕坏了。
          // `repeat()` 让 `value` 在 `[0, 1)` 内随时间是线性的，所以它本身
          // 就是一个合法相位，不需要再过一遍 `sharedStopPulsePhase`。
          final phase = (_controller.value + sharedStopPulseStagger(i)) % 1.0;
          final pulse = sharedStopPulseAtPhase(phase);
          final point = mapLatLng(shared.anchor.position);
          circles.add(
            CircleMarker(
              point: point,
              radius: pulse.radiusPx,
              color: sharedStopPulseColor.withValues(alpha: pulse.opacity),
              borderStrokeWidth: sharedStopPulseStrokeWidthPx,
              borderColor: sharedStopPulseColor.withValues(alpha: pulse.opacity),
            ),
          );
          // 环心实心圆：**不闪烁**的常驻标记，用来定位（闪烁只用来吸引注意）。
          circles.add(
            CircleMarker(
              point: point,
              radius: sharedStopPulseCoreRadiusPx,
              color: sharedStopPulseColor.withValues(alpha: sharedStopPulseCoreOpacity),
            ),
          );
        }
        return CircleLayer(circles: circles);
      },
    );
  }
}
