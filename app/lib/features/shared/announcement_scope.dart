import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/route_direction.dart';
import 'route/direction_label.dart';
import 'route/route_badge.dart';

/// 列表只预览前三条线路。统计来自公告本身，不依赖当前设备的离线站表。
String scopeSummary(Announcement notice) {
  if (notice.citywide) return '全市';
  return [
    if (notice.routes.isNotEmpty) '${notice.routes.length} 条线路',
    if (notice.stops.isNotEmpty) '${notice.stops.length} 个站台',
  ].join(' · ');
}

class AnnouncementPreview extends StatelessWidget {
  const AnnouncementPreview(this.notice, {super.key});
  final Announcement notice;

  @override
  Widget build(BuildContext context) {
    final routes = notice.routes;
    final caption = switch (routes.length) {
      0 => scopeSummary(notice),
      > 3 => '等 ${scopeSummary(notice)}',
      _ when notice.stops.isNotEmpty => '${notice.stops.length} 个站台',
      _ => null,
    };
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final route in routes.take(3)) RouteBadge(routeName: route.name, compact: true),
        if (caption != null)
          Text(caption, style: context.type.label.copyWith(color: context.colors.textSecondary)),
      ],
    );
  }
}

String _directionText(RouteDirection? line, {bool sameEnd = false}) {
  if (line == null || line.stops.isEmpty) return unknownDirectionLabel;
  final start = line.stops.first.name.trim();
  final end = line.stops.last.name.trim();
  if (start.isEmpty || end.isEmpty) return unknownDirectionLabel;
  if (start == end || sameEnd) {
    final via = line.stops
        .map((s) => s.name.trim())
        .where((name) => name.isNotEmpty && name != start && name != end)
        .firstOrNull;
    if (via != null) return '$start → $via → $end';
  }
  return '$start → $end';
}

String _routeDirection(NoticeRoute route, List<RouteDirection> catalog) {
  final matches = catalog.where((d) => d.route.id == route.id && d.route.name == route.name);
  final line = matches.where((d) => d.direction.name == route.direction).firstOrNull;
  final sameEnd = sharesTerminus([for (final d in matches) d.stops.lastOrNull?.name]);
  return _directionText(line, sameEnd: sameEnd);
}

// 站台标识可能含内部方向编号。仅在当前目录的 ID 与名称都吻合时显示线路和站序。
Map<String, String> _platforms(List<NoticeStop> stops, List<RouteDirection> catalog) {
  final wanted = {for (final stop in stops) stop.id: stop.name};
  final result = <String, String>{};
  for (final line in catalog) {
    for (final (index, stop) in line.stops.indexed) {
      if (wanted[stop.id] != stop.name) continue;
      result[stop.id] =
          '${line.route.name} · ${_directionText(line)} · 第 ${stop.sequence ?? index + 1} 站';
    }
  }
  return result;
}

/// 仅在需要看方向时解析目录。折叠也保留线路号，避免乘客为了找线路先展开。
class AnnouncementScope extends StatefulWidget {
  const AnnouncementScope({required this.notice, required this.catalog, super.key});
  final Announcement notice;
  final List<RouteDirection> catalog;

  @override
  State<AnnouncementScope> createState() => _AnnouncementScopeState();
}

class _AnnouncementScopeState extends State<AnnouncementScope>
    with AutomaticKeepAliveClientMixin<AnnouncementScope> {
  bool _expanded = false;

  // 详情长文滚出屏幕后仍保留手动展开状态。公告修订时由上层的版本键重建。
  @override
  bool get wantKeepAlive => _expanded;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    updateKeepAlive();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final n = widget.notice;
    final both = n.routes.where((r) => r.direction == 'both').toList();
    final single = n.routes.where((r) => r.direction != 'both').toList();
    // 普通公告直接展示。长公告保留两组各六条线路号，额外方向和站台按需查看。
    final fold =
        both.length > 6 ||
        (n.routes.length + n.stops.length > 3 && (single.isNotEmpty || n.stops.isNotEmpty));
    final detail = !fold || _expanded;
    final platforms = detail && n.stops.isNotEmpty ? _platforms(n.stops, widget.catalog) : null;
    final action = single.isNotEmpty
        ? '方向'
        : n.stops.isNotEmpty
        ? '站台'
        : '线路';
    final label = '${_expanded ? '收起' : '展开'}$action';
    final type = context.type;
    final secondary = type.label.copyWith(color: context.colors.textSecondary);
    return BusCard(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        fold ? AppSpacing.xs : AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text('影响范围', style: type.bodyStrong)),
              ),
              if (fold)
                Semantics(
                  expanded: _expanded,
                  child: BusPressable(
                    semanticLabel: '$label，${scopeSummary(n)}',
                    excludeSemantics: true,
                    onTap: _toggle,
                    child: Text(label, style: type.label.copyWith(color: context.colors.ink)),
                  ),
                ),
            ],
          ),
          if (n.citywide) ...[const SizedBox(height: AppSpacing.sm), Text('全市', style: type.body)],
          if (both.isNotEmpty) _Group('双向 ${both.length} 条', _badges(both, detail)),
          if (single.isNotEmpty)
            _Group(
              '单向 ${single.length} 条',
              detail ? _Directions(single, widget.catalog) : _badges(single, detail),
            ),
          if (n.stops.isNotEmpty)
            _Group(
              '站台 ${n.stops.length} 个',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (platforms != null)
                    for (final stop in n.stops)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(stop.name, style: type.body),
                            Text(platforms[stop.id] ?? unknownDirectionLabel, style: secondary),
                          ],
                        ),
                      )
                  else
                    Text(
                      '${n.stops.take(3).map((s) => s.name).join('、')}${n.stops.length > 3 ? '等' : ''}',
                      style: type.body,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _badges(List<NoticeRoute> routes, bool detail) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final r in detail ? routes : routes.take(6)) _LineName(r.name),
      if (!detail && routes.length > 6)
        Text('另 ${routes.length - 6} 条', style: context.type.caption),
    ],
  );
}

class _Group extends StatelessWidget {
  const _Group(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: context.type.label.copyWith(color: context.colors.textSecondary)),
        const SizedBox(height: AppSpacing.sm),
        child,
      ],
    ),
  );
}

class _LineName extends StatelessWidget {
  const _LineName(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    // 长线路名不能因为徽标单行省略而丢失辨识信息。
    if (name.runes.length > 8) {
      return Text(name, style: context.type.bodyStrong.copyWith(color: context.colors.ink));
    }
    return RouteBadge(routeName: name, compact: true);
  }
}

class _Directions extends StatelessWidget {
  const _Directions(this.routes, this.catalog);
  final List<NoticeRoute> routes;
  final List<RouteDirection> catalog;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(15) > 21;
    final stack = large || routes.any((r) => r.name.runes.length > 5);
    final rows = [
      for (final r in routes)
        (
          badge: Align(alignment: Alignment.centerLeft, child: _LineName(r.name)),
          direction: Text(_routeDirection(r, catalog), style: context.type.body),
        ),
    ];
    if (stack) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows) ...[
            row.badge,
            row.direction,
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      );
    }
    // 两位数与三位数线路共用一列；长名和大字改为上下排列。
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth()},
      children: [
        for (final row in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md, top: AppSpacing.xs),
                child: row.badge,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: row.direction,
              ),
            ],
          ),
      ],
    );
  }
}
