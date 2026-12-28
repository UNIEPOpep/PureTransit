/// 第 6 步的占位页集合。
///
/// **这些不是最终页面**。`docs/UI-DESIGN.md` §8 第 7 步才逐个实现
/// （线路详情 → 首页 → 搜索 → 站点详情 → 分析页 → 设置）。
///
/// 为什么占位页要把参数原样列出来，而不是渲染一个「建设中」：
/// §2.2 的参数回退规则（`seq` 越界怎么办、`dir` 缺省取谁、`also` 怎么拆）
/// 是本步的**交付物**。把解析结果打在屏幕上，真机点一遍就能验收；
/// 写成「建设中」则要等到第 7 步页面写完才发现某条规则错了。
library;

import 'package:flutter/material.dart';

import '../core/error/failure.dart';
import '../design_system/design_system.dart';
import '../domain/entities/direction.dart';
import 'bootstrap_status.dart';
import 'route_args.dart';

/// 占位页共用的外壳：标题 + 参数清单。
class PlaceholderScaffold extends StatelessWidget {
  const PlaceholderScaffold({required this.title, required this.rows, this.footnote, super.key});

  final String title;

  /// 参数名 → 已解析的值（已格式化好，不再二次解释）。
  final List<(String, String)> rows;

  /// 底部补充说明（例如参数被回退的原因）。
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      appBar: AppBar(
        backgroundColor: context.colors.surface,
        title: Text(title, style: context.type.title),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
        children: <Widget>[
          BusCard(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final (String, String) row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(width: 96, child: Text(row.$1, style: context.type.caption)),
                        Expanded(child: Text(row.$2, style: context.type.body)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (footnote case final String note) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            BusBanner(message: note, tone: Tone.warn),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text('本页是 §8 第 6 步的占位实现，第 7 步替换为真实页面。', style: context.type.caption),
        ],
      ),
    );
  }
}

/// `/search` 的占位页。
class SearchPlaceholderPage extends StatelessWidget {
  const SearchPlaceholderPage({required this.args, super.key});

  final SearchArgs args;

  @override
  Widget build(BuildContext context) {
    return PlaceholderScaffold(
      title: '搜索',
      rows: <(String, String)>[
        ('模式', args.mode == SearchMode.compare ? '对比选择' : '普通搜索'),
        ('初值 q', args.initialQuery ?? '（空）'),
      ],
      footnote: args.mode == SearchMode.compare ? '对比选择模式：返回时把选中的线路方向交回首页（§2.2）。' : null,
    );
  }
}

/// `/settings` 的占位页。
class SettingsPlaceholderPage extends StatelessWidget {
  const SettingsPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScaffold(title: '设置', rows: <(String, String)>[]);
  }
}

/// `/route/:routeId` 的占位页。
class RouteDetailPlaceholderPage extends StatelessWidget {
  const RouteDetailPlaceholderPage({required this.args, super.key});

  final RouteDetailArgs args;

  @override
  Widget build(BuildContext context) {
    return PlaceholderScaffold(
      title: '线路详情',
      rows: <(String, String)>[
        ('routeId', args.routeId.isEmpty ? '（空，应为非法）' : args.routeId),
        ('方向', _directionLabel(args.direction)),
        ('呈现', args.view == RouteDetailView.map ? '地图' : '轨线'),
        ('候车站 0 基', args.stationIndex?.toString() ?? '（默认规则）'),
        ('seq 原文', args.requestedSequence ?? '（未提供）'),
        ('seq 处理', _adjustmentLabel(args.sequenceAdjustment)),
      ],
      footnote: _adjustmentLabel(args.sequenceAdjustment),
    );
  }
}

/// `/route/:routeId/insights` 的占位页。
class RouteInsightsPlaceholderPage extends StatelessWidget {
  const RouteInsightsPlaceholderPage({required this.args, super.key});

  final RouteInsightsArgs args;

  @override
  Widget build(BuildContext context) {
    return PlaceholderScaffold(
      title: '线路分析',
      rows: <(String, String)>[
        ('routeId', args.routeId.isEmpty ? '（空，应为非法）' : args.routeId),
        ('方向', _directionLabel(args.direction)),
        (
          '标签',
          switch (args.tab) {
            InsightsTab.eta => '到站分析',
            InsightsTab.history => '历史发车',
            InsightsTab.overview => '线路概况',
          },
        ),
        ('候车站 0 基', args.stationIndex?.toString() ?? '（默认规则）'),
        ('seq 处理', _adjustmentLabel(args.sequenceAdjustment)),
      ],
    );
  }
}

/// `/stop/:stopId` 的占位页。
class StopDetailPlaceholderPage extends StatelessWidget {
  const StopDetailPlaceholderPage({required this.args, super.key});

  final StopDetailArgs args;

  @override
  Widget build(BuildContext context) {
    return PlaceholderScaffold(
      title: '站点详情',
      rows: <(String, String)>[
        ('stopId', args.stopId.isEmpty ? '（空，应为非法）' : args.stopId),
        ('also', args.alsoStopIds.isEmpty ? '（无共站）' : args.alsoStopIds.join(', ')),
        ('共站条数', args.alsoStopIds.length.toString()),
      ],
    );
  }
}

/// `/startup-failure`。
///
/// §2.2 要求它「说明失败阶段，并区分『重试』与『重置离线数据』」。
/// 本轮只做骨架：**两个按钮都还没有接后端动作**（重试要重跑启动装配、
/// 重置要清静态包目录，两者都属第 7 步）。所以这里明确写「尚未接入」，
/// 不画一个按了没反应的按钮（那比没有按钮更糟）。
class StartupFailurePage extends StatelessWidget {
  const StartupFailurePage({
    required this.bootstrap,
    this.onRetry,
    this.onResetOfflineData,
    this.resetting = false,
    super.key,
  });

  final BootstrapStatus bootstrap;

  /// 点「重试」：重新走一遍启动装配。
  ///
  /// 何时给由 [BootstrapStatus.allowsRetry] 决定 —— 首次无包时重试没有意义
  /// （本机没有包，再试一次也不会凭空出现一个），那一支只给「重置」。
  final VoidCallback? onRetry;

  /// 点「重置离线数据」。调用方负责先弹二次确认，这里只放结果。
  final Future<void> Function()? onResetOfflineData;

  /// 重置进行中：按钮转圈并置灰，防止连点。
  final bool resetting;

  @override
  Widget build(BuildContext context) {
    final Failure? failure = bootstrap.failure;
    final StartupFailureStage? stage = bootstrap.failureStage;
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
          child: BusEmpty(
            icon: const Icon(Icons.error_outline),
            title: failure?.message ?? '启动失败',
            description: <String>[
              if (stage case final StartupFailureStage s) _stageLabel(s),
              if (failure?.hint case final String hint) hint,
            ].join('\n'),
            action: Column(
              children: <Widget>[
                if (bootstrap.allowsRetry) BusButton(label: '重试', expand: true, onPressed: onRetry),
                if (bootstrap.allowsReset) ...<Widget>[
                  if (bootstrap.allowsRetry) const SizedBox(height: AppSpacing.sm),
                  BusButton(
                    label: '重置离线数据',
                    variant: Variant.outlined,
                    expand: true,
                    loading: resetting,
                    onPressed: resetting ? null : onResetOfflineData,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  // \u8bbe\u8ba1\u660e\u5199\u8fd9\u53e5\uff1a\u7528\u6237\u6562\u70b9\u8fd9\u4e2a\u6309\u94ae\uff0c\u662f\u56e0\u4e3a\u4ed6\u77e5\u9053\u4e0d\u4f1a\u4e22\u6536\u85cf\u3002
                  Text('重置只清空离线数据包，不会删除你的收藏和偏好。', style: context.type.caption),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _stageLabel(StartupFailureStage stage) {
  switch (stage) {
    case StartupFailureStage.database:
      return '失败阶段：本地数据库无法打开。';
    case StartupFailureStage.missingPack:
      return '失败阶段：还没有可用的离线数据包。';
    case StartupFailureStage.unknown:
      return '失败阶段：未能确定。';
  }
}

String _directionLabel(Direction direction) {
  // 这里只标出**枚举值**，不写「上行/下行」：那是上游 `upperOrDown` 的编号，
  // 不是地理方向，乘客读不懂（`docs/UI-DESIGN.md` §4.2「方向文案」、
  // `app/lib/features/shared/route/direction_label.dart`）。骨架页没有站序，
  // 推不出终点站，所以也不假装知道「往哪开」（R2）。
  return switch (direction) {
    Direction.upper => 'upper（上游编号，不代表地理方向）',
    Direction.down => 'down（上游编号，不代表地理方向）',
  };
}

String _adjustmentLabel(RouteSequenceAdjustment adjustment) {
  return switch (adjustment) {
    RouteSequenceAdjustment.asRequested => '按 URL 采纳',
    RouteSequenceAdjustment.missing => '未提供 seq，走默认候车站规则',
    RouteSequenceAdjustment.invalid => 'seq 不是正整数（站序 1 基），已回退到默认候车站',
    RouteSequenceAdjustment.outOfRange => 'seq 超出该方向站数，已回退到默认候车站',
  };
}
