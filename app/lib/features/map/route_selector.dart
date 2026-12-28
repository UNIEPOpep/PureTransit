// 线路选择面板。见 `docs/ai/TASKS.md` T2.2 与 `docs/MAP.md` §4.3。
//
// 选择上限由 `routeSelectMaxCount` 决定。超限时 `MultiRouteController.toggle`
// 会把 `Failure` 存进 `lastRejection`，本控件把它显示出来 ——
// **不静默丢弃**是 T2.2 的验收条款之一（AGENTS.md R2 的另一面：不得把拒绝
// 包装成无事发生）。
//
// 提示刻意显示在控件内部而不是用 `SnackBar`：`SnackBar` 需要
// `ScaffoldMessenger`，本控件就可能挂在没有它的测试里；而且一条飘几秒就没了
// 的提示，正好不适合「为什么点不动」这种需要反复看的信息。
//
// 2026-11-17 重构（真机截图回归）：此前本控件把全部可用线路（现网 383 条）
// 平铺成 `Wrap` 直接摆在首页，撑满整屏、压住地图与收藏面板。现在它只在
// **底部弹层**里出现，并且自带过滤框 —— 383 条必须能被缩小到看得见的几条，
// 否则「可滚动」等于「要滑 20 屏找一条线」。
library;

import 'package:flutter/material.dart';

import '../../domain/entities/route_direction.dart';
import '../../domain/entities/stop.dart';
import 'multi_route_controller.dart';
import 'route_labels.dart';

/// 线路面板的默认高度。
///
/// 为什么给固定高度而不是让内容决定：本控件在底部弹层里用 `Expanded` 撑开
/// 滚动区，父级必须有确定高度。测试里直接 pump 它时也靠这个默认值立住布局，
/// 否则会报 `RenderFlex children have non-zero flex but incoming height
/// constraints are unbounded`。
const double routeSelectorDefaultHeight = 420;

/// 线路选择面板：过滤框 + 可选线路，点击加入/移出选择。
class RouteSelector extends StatefulWidget {
  const RouteSelector({
    super.key,
    required this.controller,
    this.hasPack = true,
    this.height = routeSelectorDefaultHeight,
  });

  final MultiRouteController controller;

  /// 是否已导入静态包。
  ///
  /// `false` 时空态写成「还没有数据包，请先导入」，而不是「暂无线路」——
  /// 后者会让人以为这座城市没有公交（AGENTS.md R2）。默认 `true` 是为了让
  /// 只关心控件本身的测试不必构造包状态。
  final bool hasPack;

  /// 面板高度。弹层里传实际可用高度，测试里用默认值。
  final double height;

  @override
  State<RouteSelector> createState() => _RouteSelectorState();
}

class _RouteSelectorState extends State<RouteSelector> {
  final TextEditingController _filter = TextEditingController();

  /// 过滤词（已 trim、已小写）。空串 = 不过滤。
  String _query = '';

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (BuildContext context, _) {
        final MultiRouteController controller = widget.controller;
        if (controller.available.isEmpty) {
          return _Notice(
            icon: Icons.route_outlined,
            // 说清「没有数据」而不是「加载中」：写「加载中」会让人一直等一个
            // 不会来的东西（R2）。两种情况要分开：包没导 vs 包导了但目录空。
            text: widget.hasPack ? '数据包里没有线路目录' : '还没有数据包，导入后才有线路可选',
          );
        }
        final List<RouteDirection> matched = _match(controller.available);
        return SizedBox(
          height: widget.height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Header(
                selected: controller.selection.length,
                maxCount: controller.selection.maxCount,
                onClear: controller.selection.isEmpty ? null : controller.clearSelection,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _filter,
                onChanged: (String raw) {
                  final String next = raw.trim().toLowerCase();
                  if (next == _query) return;
                  setState(() => _query = next);
                },
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '筛选线路号，如 3、K3',
                  prefixIcon: const Icon(Icons.filter_list, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: '清空筛选',
                          onPressed: () {
                            _filter.clear();
                            setState(() => _query = '');
                          },
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              if (controller.lastRejection != null) ...[
                _Rejection(
                  message: controller.lastRejection!.message,
                  hint: controller.lastRejection!.hint,
                  onDismiss: controller.clearRejection,
                ),
                const SizedBox(height: 8),
              ],
              Expanded(
                child: matched.isEmpty
                    // 过滤后为空 ≠ 城市里没有这条线，也不是「数据包坏了」。
                    // 这是三种不同的事，文案必须分开（R2）。
                    ? _Notice(icon: Icons.search_off, text: '没有匹配「${_filter.text.trim()}」的线路')
                    : SingleChildScrollView(
                        child: Wrap(spacing: 8, runSpacing: 8, children: _chips(matched)),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 按线路号过滤。
  ///
  /// 同时匹配 `displayName`（去「路」的展示名）与 `name`（带「路」的请求值）：
  /// 用户可能输入「3」也可能输入「3路」，两种都该命中同一条线。
  /// 用 `contains` 而不是前缀匹配：上游有「花溪13路」「腾龙湾专线（4635路）」
  /// 这类名字，只认前缀会让它们永远搜不到。
  List<RouteDirection> _match(List<RouteDirection> all) {
    if (_query.isEmpty) return all;
    return <RouteDirection>[
      for (final RouteDirection route in all)
        if (route.route.displayName.toLowerCase().contains(_query) ||
            route.route.name.toLowerCase().contains(_query))
          route,
    ];
  }

  List<Widget> _chips(List<RouteDirection> available) {
    // 同一个线路号出现两次（同线的上行与下行）时必须让两者可区分，
    // 否则用户看到两个一模一样的「3」，无从选择。见 `route_labels.dart`。
    //
    // 计数用**全部可用线路**而不是当前过滤结果：过滤到只剩「3 上行」时，
    // 它的标签不该因为「3 下行」暂时没显示就少掉方向后缀 —— 那会让同一条线
    // 在过滤前后显示成两个不同名字。
    final labelCounts = <String, int>{};
    for (final route in widget.controller.available) {
      labelCounts.update(route.route.displayName, (count) => count + 1, ifAbsent: () => 1);
    }
    return <Widget>[
      for (final route in available)
        _RouteChip(
          route: route,
          selected: widget.controller.isSelected(route.key),
          label: disambiguatedRouteLabel(
            route.route.displayName,
            duplicated: (labelCounts[route.route.displayName] ?? 0) > 1,
            toward: _terminusOf(route),
          ),
          onPressed: () => widget.controller.toggle(route),
        ),
    ];
  }

  /// 该方向的终点站名。站表为空时只能承认不知道，不猜一个（AGENTS.md R2）。
  static String? _terminusOf(RouteDirection route) {
    final List<Stop> stops = route.stops;
    return stops.isEmpty ? null : stops.last.name;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.selected, required this.maxCount, this.onClear});

  final int selected;
  final int maxCount;

  /// `null` = 没有可清空的选择（不显示按钮，而不是显示一个点了没反应的）。
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text('选择线路', style: theme.textTheme.titleMedium),
        const SizedBox(width: 8),
        Text(
          '$selected/$maxCount',
          style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const Spacer(),
        // 清空只在有选择时出现；关闭按钮**始终存在** —— 选完线路后没有
        // 关闭入口会让人只能靠系统返回键或下滑手势，那是隐式的。
        if (onClear != null) TextButton(onPressed: onClear, child: const Text('清空')),
        IconButton(
          icon: const Icon(Icons.close, size: 20),
          tooltip: '收起',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}

class _RouteChip extends StatelessWidget {
  const _RouteChip({
    required this.route,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final RouteDirection route;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      // 已满时仍可点击：点已选中的线路要能取消，点未选中的才由控制器拒绝。
      // 这里不 disable，是因为 disable 之后既不能取消也没提示，
      // 用户只会觉得界面卡住了。
      onSelected: (_) => onPressed(),
      tooltip: _tooltip,
    );
  }

  /// 读屏与长按提示：线路名 + 终点站。**不再用「上行/下行」**——
  /// 那是上游编号（`GLOSSARY.md:16`），对用户没有意义。
  String get _tooltip {
    final List<Stop> stops = route.stops;
    final String toward = stops.isEmpty
        ? unknownDirectionLabel
        : directionTowardLabel(stops.last.name);
    return '${route.route.name} · $toward';
  }
}

class _Rejection extends StatelessWidget {
  const _Rejection({required this.message, required this.hint, required this.onDismiss});

  final String message;
  final String? hint;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                // 只拼 message + hint：`Failure.raw` 含上游原文，展示前必须
                // 脱敏，而这里连脱敏后的原文都不需要（AGENTS.md R6）。
                hint == null ? message : '$message（$hint）',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close, size: 18),
              tooltip: '知道了',
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
