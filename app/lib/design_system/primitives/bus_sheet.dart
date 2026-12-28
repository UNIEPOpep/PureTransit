/// 底部面板。`docs/UI-DESIGN.md` §6.3。
///
/// [BusSheet] 是**简单**底部弹层（固定高度、一次开合）；[BusDraggableSheet]
/// 是带停留档位的可拖拽面板。两者都基于同一个 `SheetShell`，保证圆角、
/// 手柄、安全区处理一致 —— 设计里这两处看起来一样，分开写迟早会走形。
library;

import 'package:flutter/material.dart';

import '../theme/theme_context.dart';
import '../tokens/radii.dart';
import '../tokens/spacing.dart';

/// 面板外壳：顶部圆角、拖拽手柄、底部安全区。
class SheetShell extends StatelessWidget {
  const SheetShell({
    required this.child,
    this.showHandle = true,
    this.maxHeightFactor = 0.9,
    super.key,
  });

  /// 内容。
  final Widget child;

  /// 是否显示顶部手柄。
  final bool showHandle;

  /// 最大高度占屏比。
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final double maxHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.surfaceRaised,
          borderRadius: AppRadiiShape.sheetTop,
          boxShadow: context.shapes.sheetShadow,
        ),
        child: ClipRRect(
          borderRadius: AppRadiiShape.sheetTop,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (showHandle)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.colors.border,
                      borderRadius: AppRadiiShape.pill,
                    ),
                  ),
                ),
              Flexible(child: child),
              SizedBox(height: MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }
}

/// 简单底部弹层。
abstract final class BusSheet {
  /// 弹出。[dismissible] 为 `false` 时必须由内容自己提供关闭入口。
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool dismissible = true,
    bool showHandle = true,
    double maxHeightFactor = 0.9,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      backgroundColor: Colors.transparent,
      barrierColor: context.colors.scrim,
      useSafeArea: true,
      builder: (BuildContext ctx) {
        return SheetShell(
          showHandle: showHandle,
          maxHeightFactor: maxHeightFactor,
          // 不要再套一层 `Flexible`：`SheetShell` 已经用 `Flexible`
          // 包住了 child，叠两层会在 debug 下报
          // "Incorrect use of ParentDataWidget" 并直接不渲染。
          child: Builder(builder: builder),
        );
      },
    );
  }
}

/// 可拖拽面板，带停留档位。
///
/// 用 `DraggableScrollableSheet` 而不是自己写手势：它已经处理了「列表滚到
/// 顶才允许拖面板」这类边界，自己写会在真机上各种漏事件。
class BusDraggableSheet extends StatelessWidget {
  const BusDraggableSheet({
    required this.bodyBuilder,
    this.header,
    this.snaps = const <double>[0.4, 0.9],
    this.initialSnap = 0.4,
    this.controller,
    this.onSnapChanged,
    this.gesturesEnabled = true,
    this.showHandle = true,
    super.key,
  });

  /// 头部（固定在面板顶部，不随列表滚动）。
  final Widget? header;

  /// 内容，参数是必须交给 `ScrollView` 的控制器。
  final Widget Function(BuildContext, ScrollController) bodyBuilder;

  /// 停留档位（占屏比）。
  final List<double> snaps;

  /// 初始档位。
  final double initialSnap;

  /// 外部控制器。
  final DraggableScrollableController? controller;

  /// 档位变化。
  final ValueChanged<double>? onSnapChanged;

  /// 是否允许拖拽。
  final bool gesturesEnabled;

  /// 是否显示手柄。
  final bool showHandle;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      controller: controller,
      snap: true,
      snapSizes: snaps,
      initialChildSize: initialSnap,
      minChildSize: snaps.isEmpty ? 0.3 : snaps.first,
      maxChildSize: snaps.isEmpty ? 0.9 : snaps.last,
      expand: true,
      builder: (BuildContext ctx, ScrollController scrollController) {
        return SheetShell(
          showHandle: showHandle,
          maxHeightFactor: 1,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (header != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    0,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: header,
                ),
              Flexible(child: bodyBuilder(ctx, scrollController)),
            ],
          ),
        );
      },
    );
  }
}
