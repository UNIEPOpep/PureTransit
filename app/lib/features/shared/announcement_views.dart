import 'dart:async';

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/route_direction.dart';
import 'announcement_controller.dart';
import 'announcement_scope.dart';
import 'project_actions.dart';

// 贵阳公交统一使用北京时间，与设备漫游后的系统时区无关。
DateTime _beijing(DateTime time) => time.toUtc().add(const Duration(hours: 8));
String _date(DateTime date) => '${date.year}年${date.month}月${date.day}日';
String _clock(DateTime date) => date.toIso8601String().substring(11, 16);
String _stamp(DateTime date) => '${_date(date)} ${_clock(date)}';

String _period(Announcement n) {
  final start = _beijing(n.startsAt);
  final end = n.endsAt;
  if (end == null) return '${_stamp(start)} 起，结束时间未公布';
  final until = _beijing(end);
  if (DateUtils.isSameDay(start, until)) return '${_stamp(start)}–${_clock(until)}';
  return '${_stamp(start)} 至 ${_stamp(until)}';
}

String _label(AnnouncementPhase phase) => switch (phase) {
  AnnouncementPhase.active => '生效中',
  AnnouncementPhase.upcoming => '即将生效',
  AnnouncementPhase.history => '历史',
};

String _priority(Announcement n) => switch (n.priority) {
  NoticePriority.normal => '一般',
  NoticePriority.high => '重要',
  NoticePriority.urgent => '紧急',
};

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
        spacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [const Text('出行公告'), if (controller.unread > 0) _Tag('${controller.unread} 未读')],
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
      final phase = _label(controller.phase(n));
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: BusCard(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
          body: Row(
            children: [
              Expanded(
                child: BusPressable(
                  semanticLabel: '${_priority(n)}，$phase，${n.title}',
                  excludeSemantics: true,
                  onTap: () => _details(context, controller, n),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${_priority(n)} · $phase',
                        style: context.type.label.copyWith(
                          color: n.priority == NoticePriority.urgent
                              ? context.colors.danger
                              : context.colors.warn,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        n.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.bodyStrong,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              BusPressable(
                semanticLabel: '关闭这条公告提醒',
                excludeSemantics: true,
                onTap: () => controller.markRead(n),
                child: Text('关闭', style: context.type.label.copyWith(color: context.colors.ink)),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 每个方向、站台仍只占一行，不挤占到站信息。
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
      final label = related.length == 1 ? _label(controller.phase(first)) : '${related.length} 条公告';
      return BusPressable(
        semanticLabel: '$label，${first.title}',
        excludeSemantics: true,
        onTap: () => related.length == 1
            ? _details(context, controller, first)
            : _open(context, AnnouncementCenter(controller: controller, matches: matches)),
        child: Row(
          children: [
            _Tag(label),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                first.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.type.body,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {this.priority});
  final String label;
  final NoticePriority? priority;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (fill, ink) = switch (priority) {
      NoticePriority.high => (c.warnContainer, c.warn),
      NoticePriority.urgent => (c.dangerContainer, c.danger),
      NoticePriority.normal => (c.surfaceMuted, c.textSecondary),
      null => (c.inkContainer, c.ink),
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: AppRadiiShape.allSm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        child: Text(label, style: context.type.badge.copyWith(color: ink)),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.notice, {this.phase, this.unread = false});
  final Announcement notice;
  final AnnouncementPhase? phase;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final secondary = context.type.label.copyWith(color: context.colors.textSecondary);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        if (n.withdrawn)
          const _Tag('已撤回', priority: NoticePriority.normal)
        else ...[
          if (phase case final p?)
            Text(_label(p), style: context.type.badge.copyWith(color: context.colors.ink)),
          if (n.priority != NoticePriority.normal || phase != null)
            _Tag(_priority(n), priority: n.priority),
        ],
        Text(noticeCategories[n.category] ?? n.category, style: secondary),
        if (unread) Text('未读', style: context.type.badge.copyWith(color: context.colors.ink)),
      ],
    );
  }
}

EdgeInsets _pagePadding(BuildContext context) {
  final inset = AppSpacing.pageHorizontalFor(MediaQuery.sizeOf(context).width);
  return EdgeInsets.fromLTRB(inset, AppSpacing.md, inset, AppSpacing.xl);
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.body, this.action});
  final String title;
  final Widget body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.bg,
    appBar: AppBar(
      title: Text(title, style: context.type.title),
      backgroundColor: context.colors.surface,
      actions: [
        if (action case final button?)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: button,
          ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: body),
      ),
    ),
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
      final groups = <AnnouncementPhase, List<Announcement>>{};
      for (final n in c.items) {
        if (matches?.call(n) ?? true) (groups[c.phase(n)] ??= []).add(n);
      }
      final enabled = c.port.configured;
      final message = switch (c.status) {
        AnnouncementStatus.disabled => '此版本未配置公告公钥，无法同步。',
        AnnouncementStatus.unchecked => c.checking ? '正在首次同步…' : '尚未成功同步，可手动刷新。',
        AnnouncementStatus.offline => '暂时无法连接公告源。',
        AnnouncementStatus.invalid => '公告未通过校验，未采用这次更新。',
        AnnouncementStatus.storage => '无法读写本机公告记录，请稍后重试。',
        AnnouncementStatus.ready => groups.isEmpty ? '暂无公告' : '',
      };
      final list = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _pagePadding(context),
        children: [
          if (c.syncedAt case final at?)
            Text(
              '${c.status == AnnouncementStatus.ready ? '上次同步' : '本机缓存，可能已过时'}  ${_stamp(_beijing(at))}（北京时间）',
              style: context.type.caption.copyWith(color: context.colors.textSecondary),
            ),
          if (message.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            if (groups.isEmpty)
              BusCard(body: BusEmpty(title: message))
            else
              BusBanner(message: message),
          ],
          if (c.readFailed)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: BusBanner(message: '已读记录未能保存或读取。'),
            ),
          for (final phase in AnnouncementPhase.values)
            if (groups[phase] case final items?) ...[
              const SizedBox(height: AppSpacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(_label(phase), style: context.type.bodyStrong),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('${items.length} 条', style: context.type.caption),
                ],
              ),
              for (final n in items)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: BusCard(
                    semanticLabel: '查看公告，${_label(phase)}',
                    onTap: () => _details(context, c, n),
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Meta(n, unread: c.isUnread(n)),
                        const SizedBox(height: AppSpacing.sm),
                        Text(n.title, style: context.type.bodyStrong),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _period(n),
                          style: context.type.label.copyWith(color: context.colors.textSecondary),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AnnouncementPreview(n),
                      ],
                    ),
                  ),
                ),
            ],
          const SizedBox(height: AppSpacing.xl),
          Text('由项目维护者根据公开信息整理，非官方发布。未收录公告不代表运营正常，请以运营企业最新通知为准。', style: context.type.caption),
        ],
      );
      return _Page(
        title: matches == null ? '出行公告' : '相关公告',
        action: TextButton(
          onPressed: c.checking || !enabled ? null : c.refresh,
          child: Text(c.checking ? '同步中' : '刷新'),
        ),
        body: enabled ? RefreshIndicator(onRefresh: c.refresh, child: list) : list,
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
      if (n == null) {
        return const _Page(
          title: '公告详情',
          body: Center(child: Text('这条公告已下架')),
        );
      }
      final phase = controller.phase(n);
      final type = context.type;
      return _Page(
        title: '公告详情',
        body: ListView(
          padding: _pagePadding(context),
          children: [
            BusCard(
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Meta(n, phase: phase),
                  const SizedBox(height: AppSpacing.md),
                  Semantics(header: true, child: Text(n.title, style: type.cityTitle)),
                  const SizedBox(height: AppSpacing.sm),
                  Text(_period(n), style: type.label.copyWith(color: context.colors.ink)),
                  if (controller.status != AnnouncementStatus.ready) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '当前为本机缓存，信息可能已过时。',
                      style: type.label.copyWith(color: context.colors.warn),
                    ),
                  ],
                  if (phase == AnnouncementPhase.history) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '仅供查阅，不能据此判断是否恢复运营。',
                      style: type.label.copyWith(color: context.colors.warn),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  const Divider(),
                  const SizedBox(height: AppSpacing.lg),
                  _NoticeBody(n.body),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AnnouncementScope(
              key: ValueKey((n.id, n.revision)),
              notice: n,
              catalog: controller.catalog,
            ),
            for (final other in controller.items.where(
              (other) => other.id == n.relatedId || other.relatedId == n.id,
            )) ...[
              const SizedBox(height: AppSpacing.md),
              BusCard(
                semanticLabel: '查看关联公告',
                onTap: () => _details(context, controller, other),
                body: Text(
                  '关联公告：${other.title}',
                  style: type.bodyStrong.copyWith(color: context.colors.ink),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            _Source(n),
            const SizedBox(height: AppSpacing.lg),
            Text('所有时间均为北京时间。由项目维护者独立整理，非官方发布。请以运营企业最新通知为准。', style: type.caption),
          ],
        ),
      );
    },
  );
}

/// 仅给原文中明确写出的时间加字重，不推导运营时段，不改变选中或复制的文本。
class _NoticeBody extends StatelessWidget {
  const _NoticeBody(this.text);
  final String text;
  static final _time = RegExp(r'(?<![0-9:：])(?:[01]?[0-9]|2[0-3])[:：][0-5][0-9](?![0-9:：])');

  @override
  Widget build(BuildContext context) {
    final emphasis = context.type.bodyStrong.copyWith(
      color: context.colors.ink,
      fontWeight: FontWeight.w700,
      height: 1.65,
    );
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in _time.allMatches(text)) {
      if (match.start > offset) spans.add(TextSpan(text: text.substring(offset, match.start)));
      spans.add(TextSpan(text: match.group(0), style: emphasis));
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    return SelectableText.rich(
      TextSpan(children: spans),
      style: context.type.body.copyWith(height: 1.65),
    );
  }
}

class _Source extends StatelessWidget {
  const _Source(this.notice);
  final Announcement notice;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final url = n.sourceUrl;
    final secondary = context.type.label.copyWith(color: context.colors.textSecondary);
    return BusCard(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('来源：${n.source}', style: context.type.bodyStrong),
          const SizedBox(height: AppSpacing.sm),
          Text('原文发布  ${_stamp(_beijing(n.sourcePublishedAt))}', style: secondary),
          const SizedBox(height: AppSpacing.xs),
          Text('整理时间  ${_stamp(_beijing(n.updatedAt))} · 第 ${n.revision} 版', style: secondary),
        ],
      ),
      footer: url == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(),
                // 页脚保持整行可点，但不能用固定高度裁掉放大后的文字。
                BusPressable(
                  semanticLabel: '复制原文链接',
                  excludeSemantics: true,
                  onTap: () => copyText(context, url.toString(), '原文链接已复制'),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Text(
                      '复制原文链接',
                      textAlign: TextAlign.center,
                      style: context.type.bodyStrong.copyWith(color: context.colors.ink),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
