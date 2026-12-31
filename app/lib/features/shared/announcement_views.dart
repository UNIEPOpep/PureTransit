import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/route_direction.dart';
import 'announcement_controller.dart';
import 'project_actions.dart';
import 'route/direction_label.dart';

String _time(DateTime value) {
  // 贵阳公交统一使用北京时间，与设备漫游后的系统时区无关。
  final date = value.toUtc().add(const Duration(hours: 8));
  return date.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
}

String _period(Announcement n) => switch (n.endsAt) {
  final end? => '${_time(n.startsAt)} 至 ${_time(end)}',
  null => '${_time(n.startsAt)} 起，结束时间未公布',
};
String _label(AnnouncementPhase p) => switch (p) {
  AnnouncementPhase.active => '生效中',
  AnnouncementPhase.upcoming => '即将生效',
  AnnouncementPhase.history => '历史',
};
String _priority(Announcement n) => switch (n.priority) {
  NoticePriority.normal => '一般',
  NoticePriority.high => '重要',
  NoticePriority.urgent => '紧急',
};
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

String _scope(Announcement n, List<RouteDirection> catalog) {
  if (n.citywide) return '全市';
  final labels = <String>[];
  for (final r in n.routes) {
    if (r.direction == 'both') {
      labels.add('${r.name}（双向）');
      continue;
    }
    final matches = catalog.where((d) => d.route.id == r.id && d.route.name == r.name);
    final line = matches.where((d) => d.direction.name == r.direction).firstOrNull;
    final sameEnd = sharesTerminus([for (final d in matches) d.stops.lastOrNull?.name]);
    labels.add('${r.name}（${_directionText(line, sameEnd: sameEnd)}）');
  }
  // 站台标识可能含内部方向编号。仅在当前目录的 ID 与名称都吻合时显示线路和站序。
  final wanted = {for (final stop in n.stops) stop.id: stop.name};
  final platforms = <String, String>{};
  if (wanted.isNotEmpty) {
    for (final line in catalog) {
      for (final (index, stop) in line.stops.indexed) {
        if (wanted[stop.id] != stop.name) continue;
        platforms[stop.id] =
            '${line.route.name} · ${_directionText(line)} · 第 ${stop.sequence ?? index + 1} 站';
      }
    }
  }
  for (final s in n.stops) {
    labels.add('${s.name}（${platforms[s.id] ?? unknownDirectionLabel}）');
  }
  return labels.join('、');
}

void _open(BuildContext context, Widget page) {
  unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page)));
}

void _details(BuildContext context, AnnouncementController c, Announcement n) {
  unawaited(c.markRead(n));
  _open(context, _Detail(controller: c, id: n.id));
}

class AnnouncementEntry extends StatelessWidget {
  const AnnouncementEntry({required this.controller, super.key});
  final AnnouncementController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => TextButton(
      onPressed: () => _open(context, AnnouncementCenter(controller: controller)),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [const Text('出行公告'), if (controller.unread > 0) Text(' ${controller.unread} 未读')],
      ),
    ),
  );
}

/// 只有首页需要收藏。目录随静态包刷新而替换，避免每次 ETA 刷新重建站点索引。
class AnnouncementSummary extends StatelessWidget {
  AnnouncementSummary({
    required this.controller,
    required this.favorites,
    required this.keys,
    required List<RouteDirection> catalog,
    super.key,
  }) : _routes = {for (final d in catalog) d.route.id: d.route.name},
       _stops = {
         for (final d in catalog)
           for (final s in d.stops) s.id: s.name,
       };
  final AnnouncementController controller;
  final Listenable favorites;
  final Iterable<FavoriteKey> Function() keys;
  final Map<String, String> _routes, _stops;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, favorites]),
    builder: (context, _) {
      final n = controller.bannerFor(keys(), routes: _routes, stops: _stops);
      if (n == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Material(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => _details(context, controller, n),
                  child: Text(
                    '${_priority(n)} · ${_label(controller.phase(n))}　${n.title}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              TextButton(onPressed: () => controller.markRead(n), child: const Text('关闭')),
            ],
          ),
        ),
      );
    },
  );
}

/// 线路与站点保留一行入口，不挤占到站列表；多条命中时可以一次查看全部。
class RelatedAnnouncements extends StatelessWidget {
  const RelatedAnnouncements({required this.controller, required this.matches, super.key});
  final AnnouncementController controller;
  final bool Function(Announcement) matches;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final related = controller.items
          .where((n) => matches(n) && controller.phase(n) != AnnouncementPhase.history)
          .toList();
      if (related.isEmpty) return const SizedBox.shrink();
      final first = related.first;
      return TextButton(
        onPressed: () => related.length == 1
            ? _details(context, controller, first)
            : _open(context, AnnouncementCenter(controller: controller, matches: matches)),
        child: Text(
          '${related.length == 1 ? _label(controller.phase(first)) : '${related.length} 条公告'} · ${first.title}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    },
  );
}

class AnnouncementCenter extends StatelessWidget {
  const AnnouncementCenter({required this.controller, this.matches, super.key});
  final AnnouncementController controller;
  final bool Function(Announcement)? matches;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final items = c.items.where((n) => matches?.call(n) ?? true);
      final message = switch (c.status) {
        AnnouncementStatus.disabled => '此版本未配置公告公钥，无法同步。',
        AnnouncementStatus.unchecked => c.checking ? '正在首次同步…' : '尚未成功同步，可手动刷新。',
        AnnouncementStatus.offline => '暂时无法连接公告源。',
        AnnouncementStatus.invalid => '公告未通过校验，未采用这次更新。',
        AnnouncementStatus.storage => '无法读写本机公告记录，请稍后重试。',
        AnnouncementStatus.ready => items.isEmpty ? '暂无公告' : '',
      };
      return Scaffold(
        appBar: AppBar(
          title: Text(matches == null ? '出行公告' : '相关公告'),
          actions: [
            TextButton(
              onPressed: c.checking || !c.port.configured ? null : c.refresh,
              child: Text(c.checking ? '同步中' : '刷新'),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
            children: [
              if (message.isNotEmpty) Text(message),
              if (c.syncedAt case final at?)
                Text(
                  '${c.status == AnnouncementStatus.ready ? '上次同步' : '本机缓存，可能已过时'}：${_time(at)}（北京时间）',
                ),
              if (c.readFailed) const Text('已读记录未能保存或读取。'),
              for (final phase in AnnouncementPhase.values)
                if (items.any((n) => c.phase(n) == phase)) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(_label(phase), style: Theme.of(context).textTheme.titleLarge),
                  for (final n in items.where((n) => c.phase(n) == phase))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _details(context, c, n),
                      title: Text(n.title),
                      subtitle: Text(
                        '${n.withdrawn ? '已撤回' : _priority(n)} · ${noticeCategories[n.category]}${c.isUnread(n) ? ' · 未读' : ''}\n${_period(n)}',
                      ),
                    ),
                ],
              const SizedBox(height: AppSpacing.md),
              const Text('由项目维护者根据公开信息整理，非官方发布。未收录公告不代表运营正常，请以运营企业最新通知为准。'),
            ],
          ),
        ),
      );
    },
  );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.controller, required this.id});
  final AnnouncementController controller;
  final String id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final n = controller.items.where((n) => n.id == id).firstOrNull;
      final type = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(title: const Text('公告详情')),
        body: SafeArea(
          child: n == null
              ? const Center(child: Text('这条公告已下架'))
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
                  children: [
                    Text(n.title, style: type.headlineSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '${n.withdrawn ? '已撤回' : _label(controller.phase(n))} · ${noticeCategories[n.category]} · ${_priority(n)} · 第 ${n.revision} 版',
                    ),
                    if (controller.status != AnnouncementStatus.ready)
                      const Text('当前为本机缓存，信息可能已过时。'),
                    if (controller.phase(n) == AnnouncementPhase.history)
                      const Text('仅供查阅，不能据此判断是否恢复运营。'),
                    const SizedBox(height: AppSpacing.md),
                    Text('影响范围：${_scope(n, controller.catalog)}'),
                    Text('${_period(n)}（北京时间）'),
                    const SizedBox(height: AppSpacing.lg),
                    SelectableText(n.body, style: type.bodyLarge),
                    for (final other in controller.items.where(
                      (other) => other.id == n.relatedId || other.relatedId == n.id,
                    ))
                      TextButton(
                        onPressed: () => _details(context, controller, other),
                        child: Text('关联公告：${other.title}'),
                      ),
                    const Divider(height: AppSpacing.xl),
                    Text('原文：${n.source} · ${_time(n.sourcePublishedAt)}'),
                    Text('整理时间：${_time(n.updatedAt)}'),
                    if (n.sourceUrl case final url?) ...[
                      SelectableText(url.toString()),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => copyText(context, url.toString(), '原文链接已复制'),
                          child: const Text('复制原文链接'),
                        ),
                      ),
                    ],
                    const Text('由项目维护者独立整理，非官方发布。请以运营企业最新通知为准。'),
                  ],
                ),
        ),
      );
    },
  );
}
