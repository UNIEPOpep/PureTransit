import 'package:flutter/material.dart';

import '../../design_system/theme/theme_context.dart';
import '../../design_system/tokens/spacing.dart';
import '../../domain/entities/route_direction.dart';
import '../shared/route/route_badge.dart';

/// 详情和地图共用一份线路名。起终点独占下一行，不再与同一线路的简称争宽度。
class RouteDirectionTitle extends StatelessWidget {
  const RouteDirectionTitle({required this.direction, super.key});

  // 两行随系统字号放大后，默认工具栏会裁掉第二行的下沿。
  static const double toolbarHeight = kToolbarHeight + AppSpacing.sm;

  final RouteDirection direction;

  @override
  Widget build(BuildContext context) {
    final stops = direction.stops;
    final endpoints = switch (stops.length) {
      0 => '这个方向的站表为空',
      1 => stops.first.name,
      _ => '${stops.first.name} → ${stops.last.name}',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        RouteBadge(routeName: direction.route.name),
        Text(
          endpoints,
          style: context.type.caption.copyWith(color: context.colors.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
