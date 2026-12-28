// 搜索面板。见 `docs/ai/TASKS.md` T3.1（搜索 UI：即时搜索 + 防抖）与
// `docs/DATA-CONTRACT.md` §2.6.2（**必须**自己排名，不得按上游顺序展示；
// 2026-11-16 起改为「按匹配等级排名」而不是「只留精确匹配」）。
//
// 三条**刻意不做**的事：
// 1. 不在这里做排名。排名在 `domain/policies/line_search_filter.dart`，由
//    `MygolbsClient._searchVia` 调用。UI 再排一遍会得到两份规则，改一处忘
//    一处时会出现「有时准有时不准」，而这类 bug 用户说不清、我们也复现不了。
// 2. 不在这里判断「上游给了几条、留下几条」。那句话由控制器算好放在
//    `SearchSuccess.rawCount` 里 —— UI 只需要显示。
// 3. 不做「点结果就跳转」。选中后交给回调，由地图页决定加哪条线路；
//    搜索面板不该知道地图控制器存在。
library;

// 类名刻意叫 `RouteSearchController` 而不是 `SearchController`：Material 里已有
// 一个 `SearchController`（`search_anchor.dart`），同名会让每个同时 import
// `flutter/material.dart` 与本文件的文件都报 `ambiguous_import`。加 `as` 前缀或
// `hide` 只是把冲突挪到下一次，改个名字才是根治。
import 'package:flutter/material.dart';

import '../../domain/entities/direction.dart';
import '../../domain/entities/line_entry.dart';
import '../../domain/entities/route_direction.dart';
import '../shared/route/direction_label.dart';
import 'search_controller.dart';

/// 搜索面板：输入框 + 结果列表。
///
/// [onDirectionPicked] 收到已解析好的 [RouteDirection]（含站序），由调用方
/// 塞给 `MultiRouteController.toggle`。之所以不让本控件直接调控制器：那会把
/// 「搜索」与「多线路选择」两个特性绑在一起，而它们各自都有测试。
class SearchView extends StatefulWidget {
  const SearchView({
    super.key,
    required this.controller,
    required this.onDirectionPicked,
    this.maxResultHeight = 260,
  });

  final RouteSearchController controller;

  final void Function(RouteDirection direction) onDirectionPicked;

  /// 结果列表最大高度。超出时滚动，避免盖满地图。
  final double maxResultHeight;

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final SearchState state = widget.controller.state;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _text,
              // 中文输入法组词期间要发请求吗？不要。`onChanged` 在组词过程中
              // 也会触发（部分输入法），但防抖会把它们合并成一次；真正提交由
              // `onSubmitted` 兜住。
              onChanged: widget.controller.updateQuery,
              onSubmitted: (_) => widget.controller.submit(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isDense: true,
                hintText: '输入线路号，如 3、K3',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        tooltip: '清空',
                        onPressed: () {
                          _text.clear();
                          widget.controller.clear();
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            // `Flexible` 是必须的：本面板被放在别的 `Column` 里当子项时，
            // 父级可能只给到比「输入框 + maxResultHeight」更小的高度。
            // 没有它时内层 Column 会**溢出**而不是让结果列表变矮（实测
            // 360x640 下溢 28dp），而溢出是渲染层的黄黑条，用户看到的是
            // 一个坏掉的界面。有了它，空间不够时结果列表自己缩，界面永远
            // 是完整的；`maxResultHeight` 退回成「最多这么高」的语义。
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.maxResultHeight),
                child: switch (state) {
                  SearchIdle() => const SizedBox.shrink(),
                  SearchInFlight(:final String query) => _Hint(
                    icon: Icons.hourglass_bottom,
                    text: '正在搜索「$query」…',
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  SearchSuccess(
                    :final List<LineEntry> entries,
                    :final int rawCount,
                    :final String query,
                  )
                      when entries.isEmpty =>
                    _Hint(
                      icon: Icons.search_off,
                      // 说清「上游给了 rawCount 条、但没一条与查询相关」而不是笼统
                      // 的「没找到」：用户看到 473 条被滤成 0 条时，才知道不是
                      // 网络坏了（R2 的另一面：把事实说全）。
                      //
                      // 措辞不再说「精确匹配」：2026-11-16 起搜索是按匹配等级
                      // 排名展示（`docs/DATA-CONTRACT.md` §2.6.2），`13路` 会
                      // 出现在搜 `3` 的结果里，此时一条都没有意味着连「号码包含」
                      // 都不成立，说「精确」会让用户以为 `13路` 也该出现。
                      text: rawCount > 0
                          ? '「$query」没有相关线路（上游返回 $rawCount 条，均已排除）'
                          : '「$query」没有匹配的线路',
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  SearchSuccess(:final List<LineEntry> entries) when entries.length == 1 =>
                    _SingleResult(entry: entries.first, onPick: _pick),
                  SearchSuccess(:final List<LineEntry> entries) => ListView.builder(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    itemBuilder: (context, index) =>
                        _ResultTile(entry: entries[index], onPick: _pick),
                  ),
                  SearchFailure(:final String query, :final failure) => _Hint(
                    icon: Icons.error_outline,
                    // 只拼 message + hint，绝不碰 raw（AGENTS.md R6）。
                    text:
                        '搜索「$query」失败：${failure.message}${failure.hint == null ? '' : '（${failure.hint}）'}',
                    color: theme.colorScheme.error,
                  ),
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _pick(LineEntry entry, int directionIndex) async {
    final RouteDirection? direction = await widget.controller.resolveDirection(
      entry: entry,
      directionIndex: directionIndex,
    );
    if (direction == null) {
      // 失败原因已在控制器里存成 `lastFailure`；这里不额外弹窗，
      // 由面板底部的提示条统一显示（避免一次点击弹两个 UI）。
      return;
    }
    widget.onDirectionPicked(direction);
  }
}

/// 一条结果。点它时若有两个方向，展开让用户选；只有一个方向直接加上。
class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.entry, required this.onPick});

  final LineEntry entry;
  final Future<void> Function(LineEntry entry, int directionIndex) onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final List<Direction> directions = entry.directions;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(entry.route.displayName, style: theme.textTheme.bodyMedium),
      subtitle: entry.route.firstLast == null
          ? null
          : Text(entry.route.firstLast!, style: theme.textTheme.labelSmall),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < directions.length; i++)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                label: Text(_directionLabel(entry, directions[i])),
                onPressed: () => onPick(entry, i),
              ),
            ),
          if (directions.isEmpty)
            // 上游给了线路却没给可识别方向：如实说，不默认成上行（R2）。
            Text('方向未知', style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}

/// 只有一个方向时省掉那一次点击。
class _SingleResult extends StatelessWidget {
  const _SingleResult({required this.entry, required this.onPick});

  final LineEntry entry;
  final Future<void> Function(LineEntry entry, int directionIndex) onPick;

  @override
  Widget build(BuildContext context) {
    return _ResultTile(entry: entry, onPick: onPick);
  }
}

/// 方向的 chip 文案。
///
/// **不是「上行/下行」**：那两个词是上游 `upperOrDown` 的编号
/// （`docs/GLOSSARY.md:125`），乘客读不出「这班车往哪开」。改成终点站名 ——
/// 那是 `buslines[].to` 给的事实（`DATA-CONTRACT.md` §2.6.3），缺了就说
/// 「方向未知」，不猜（R2）。
///
/// 环线的两个方向终点同名，chip 会显示成两个一样的「方向 火车站」；这时
/// 区分交给点击后的站序（与 `disambiguatedRouteLabel` 的取舍一致）。
String _directionLabel(LineEntry entry, Direction direction) {
  return directionTowardLabel(entry.terminusOf(direction));
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color)),
        ),
      ],
    );
  }
}
