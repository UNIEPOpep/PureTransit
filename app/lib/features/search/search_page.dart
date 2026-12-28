// 搜索页（`docs/UI-DESIGN.md` §4.5）。
//
// 与首页的搜索面板分工不同：面板只管「挑一条线路加到地图上」，这一页是
// 完整的搜索入口——带返回、带历史、带精确命中的方向展开，对比模式下还要
// 把选中结果带回上一页。
//
// 线路与站点先查本地目录。线路的两种来源共用领域排名规则，在线响应按线路名
// 整行替换，不从旧包拼出上游未返回的方向。对比模式只展示线路。
library;

import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as ui show Size;

import '../../core/coord/gcj02.dart';
import '../../core/error/failure.dart';
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import '../../domain/entities/direction.dart';
import '../../domain/entities/line_entry.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/policies/line_search_filter.dart';
import '../../domain/policies/stop_search.dart';
import '../../domain/repositories/search_history_repository.dart';
import '../shared/failure/failure_presenter.dart';
import '../shared/failure/failure_view.dart';
import '../shared/route/direction_label.dart';
import '../shared/route/route_badge.dart';
import 'search_controller.dart';

/// 搜索页选中的结果。对比模式把它带回上一页。
final class SearchPick {
  const SearchPick({required this.entry, required this.direction, required this.routeDirection});

  final LineEntry entry;
  final Direction direction;

  /// 已解析出站序的线路方向。
  final RouteDirection routeDirection;
}

/// 搜索页。
class SearchPage extends StatefulWidget {
  const SearchPage({
    required this.controller,
    required this.history,
    this.initialQuery,
    this.compareMode = false,
    this.onOpenDirection,
    this.onOpenStop,
    this.userPosition,
    this.catalog = const <RouteDirection>[],
    super.key,
  });

  final RouteSearchController controller;

  /// 历史记录存储。`null` 时这一页没有历史区（仍可搜索）。
  final SearchHistoryRepository? history;

  /// `q` 参数。只做输入框初值，**不自动发请求**（§4.5）。
  final String? initialQuery;

  /// `mode=compare`：标题改为「选择要对比的线路」，选中后 `pop` 带回结果。
  final bool compareMode;

  /// 普通模式下点方向行：跳到线路详情。为 `null` 时按对比模式处理（`pop`）。
  final ValueChanged<RouteDirection>? onOpenDirection;

  /// 站点详情的主站与同名站台，按目录 id 跳转，不按名称反查。
  final ValueChanged<List<String>>? onOpenStop;
  final GeoPoint? userPosition;

  /// 目录线路方向。用于站名检索和方向行的「首 06:00 末 21:00」。
  ///
  /// 为什么不在搜索结果里读：`CMD=102` 的返回**没有首末班字段**，那是方向
  /// 级信息，只存在静态包的 `route_directions` 表里（`ARCHITECTURE.md` §6.5）。
  /// 空表时方向行只写终点站，不写「首末班未知」——那是这一行没有的东西，
  /// 不是这一行查不到（R2）。
  final List<RouteDirection> catalog;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _text = TextEditingController(text: widget.initialQuery ?? '');
  late List<String> _recent = const <String>[];
  StopSearchIndex? _index;
  List<LineEntry>? _catalogLines;
  List<LineEntry> _matches = const [];
  List<StopSearchHit> _stops = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _matchCatalog(_text.text);
    _loadHistory();
  }

  @override
  void didUpdateWidget(SearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = !identical(widget.catalog, oldWidget.catalog);
    if (changed) {
      _index = null;
      _catalogLines = null;
    }
    if (changed ||
        widget.userPosition != oldWidget.userPosition ||
        widget.compareMode != oldWidget.compareMode) {
      _matchCatalog(_text.text);
    }
  }

  void _matchCatalog(String text) {
    _matches = text.trim().isEmpty
        ? const []
        : rankLineMatches(_catalogLines ??= _buildLines(), text, nameOf: (entry) => entry.name);
    if (widget.compareMode || text.trim().isEmpty) {
      _stops = const [];
      return;
    }
    final index = _index ??= StopSearchIndex(widget.catalog);
    _stops = index.search(text, userPosition: widget.userPosition);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final SearchHistoryRepository? history = widget.history;
    if (history == null) {
      return;
    }
    final List<String> recent = await history.recent();
    if (!mounted) {
      return;
    }
    setState(() => _recent = recent);
  }

  void _onChanged(String value) {
    _matchCatalog(value);
    widget.controller.updateQuery(value);
    setState(() {});
  }

  void _useHistory(String query) {
    _text.text = query;
    _text.selection = TextSelection.collapsed(offset: query.length);
    _onChanged(query);
  }

  Future<void> _pickStop(StopSearchHit hit) async {
    final open = widget.onOpenStop;
    if (_busy || open == null || widget.compareMode) return;
    final query = _text.text.trim();
    final history = widget.history;
    if (history != null) {
      setState(() => _busy = true);
      final recent = await history.record(query);
      if (!mounted) return;
      setState(() {
        _recent = recent;
        _busy = false;
      });
    }
    if (query == _text.text.trim()) open(hit.stopIds);
  }

  Future<void> _removeHistory(String query) async {
    final SearchHistoryRepository? history = widget.history;
    if (history == null) {
      return;
    }
    final List<String> next = await history.remove(query);
    if (!mounted) {
      return;
    }
    setState(() => _recent = next);
  }

  Future<void> _clearHistory() async {
    final SearchHistoryRepository? history = widget.history;
    if (history == null) {
      return;
    }
    final List<String> before = _recent;
    await history.clear();
    if (!mounted) {
      return;
    }
    setState(() => _recent = const <String>[]);
    // §4.5：清空不弹确认，改为带撤销的 Toast。
    BusToast.show(
      context,
      '已清空搜索历史',
      actionLabel: '撤销',
      onAction: () async {
        for (final String item in before.reversed) {
          await history.record(item);
        }
        await _loadHistory();
      },
    );
  }

  Future<void> _pickDirection(LineEntry entry, int index) async {
    if (_busy) {
      return;
    }
    final query = _text.text.trim();
    setState(() => _busy = true);
    // 本地目录已包含每个方向的站序。用户从本地候选点进来时直接复用，
    // 不必等同一条线再排一次 CMD=103；目录没有时才请求上游。
    RouteDirection? resolved;
    for (final RouteDirection candidate in widget.catalog) {
      if (candidate.route.name == entry.name &&
          candidate.direction == entry.directions[index] &&
          candidate.stops.isNotEmpty) {
        resolved = candidate;
        break;
      }
    }
    resolved ??= await widget.controller.resolveDirection(entry: entry, directionIndex: index);
    if (!mounted) {
      return;
    }
    if (query != _text.text.trim()) {
      setState(() => _busy = false);
      return;
    }
    if (resolved == null) {
      setState(() => _busy = false);
      // 失败原因已经由控制器记在 `lastFailure` 里，这里只说「没拿到站序」，
      // 不编一个「网络错误」出来（R2）。
      BusToast.show(context, '没拿到这条线路的站序，稍后再试');
      return;
    }
    final SearchHistoryRepository? history = widget.history;
    if (history != null) {
      final recent = await history.record(query);
      if (!mounted) return;
      _recent = recent;
    }
    setState(() => _busy = false);
    if (query != _text.text.trim()) return;
    final ValueChanged<RouteDirection>? open = widget.onOpenDirection;
    if (open != null) {
      open(resolved);
      return;
    }
    Navigator.of(context)
        .pop(SearchPick(entry: entry, direction: resolved.direction, routeDirection: resolved));
  }

  /// 一份目录只分组一次，避免每次键入、网络通知和页面重建都重新装配线路。
  List<LineEntry> _buildLines() {
    final Map<String, List<RouteDirection>> grouped = <String, List<RouteDirection>>{};
    for (final RouteDirection direction in widget.catalog) {
      (grouped[direction.route.name] ??= <RouteDirection>[]).add(direction);
    }
    final List<LineEntry> entries = <LineEntry>[];
    for (final List<RouteDirection> directions in grouped.values) {
      final RouteDirection first = directions.first;
      final Map<Direction, String> termini = <Direction, String>{};
      final Set<Direction> knownDirections = <Direction>{};
      for (final RouteDirection direction in directions) {
        knownDirections.add(direction.direction);
        if (direction.stops.isNotEmpty) {
          termini[direction.direction] = direction.stops.last.name;
        }
      }
      entries.add(
        LineEntry(
          route: first.route,
          directions: <Direction>[
            for (final Direction direction in Direction.values)
              if (knownDirections.contains(direction)) direction,
          ],
          terminusNames: termini,
        ),
      );
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: widget.compareMode ? const Text('选择要对比的线路') : const Text('搜索'),
        bottom: PreferredSize(
          preferredSize: const ui.Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageHorizontal,
              0,
              AppSpacing.pageHorizontal,
              AppSpacing.sm,
            ),
            child: BusTextField(
              controller: _text,
              hint: widget.compareMode ? '搜索要加入对比的线路' : '线路号或站名，如 248',
              autofocus: true,
              clearable: true,
              onChanged: _onChanged,
              onClear: () {
                _text.clear();
                _onChanged('');
              },
              textInputAction: TextInputAction.search,
            ),
          ),
        ),
        actions: <Widget>[
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(right: AppSpacing.md),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (BuildContext context, Widget? child) {
          return _body(widget.controller.state);
        },
      ),
    );
  }

  Widget _body(SearchState state) {
    final query = _text.text.trim();
    // 线路控制器由多个入口共享。再次打开空输入框时不能沿用上次的结果。
    if (query.isEmpty || widget.controller.query != query) state = const SearchIdle();
    final catalogMatches = _matches;
    Widget results(List<LineEntry> entries) => _Results(
      entries: _mergeLineEntries(catalogMatches, entries, query),
      stops: _stops,
      query: query,
      onPick: _pickDirection,
      onPickStop: widget.onOpenStop == null ? null : _pickStop,
      catalog: widget.catalog,
    );
    switch (state) {
      case SearchIdle():
        if (_stops.isNotEmpty || catalogMatches.isNotEmpty) return results(const []);
        return _History(
          recent: _recent,
          enabled: widget.history != null,
          onPick: _useHistory,
          onRemove: _removeHistory,
          onClearAll: _clearHistory,
        );
      case SearchInFlight():
        if (_stops.isEmpty && catalogMatches.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        return Column(
          children: <Widget>[
            const LinearProgressIndicator(minHeight: 2),
            Expanded(child: results(const [])),
          ],
        );
      case SearchSuccess(:final List<LineEntry> entries):
        if (entries.isEmpty && _stops.isEmpty && catalogMatches.isEmpty) {
          return _NoResult(query: query);
        }
        return results(entries);
      case SearchFailure(:final Failure failure):
        if (_stops.isNotEmpty || catalogMatches.isNotEmpty) {
          return Column(
            children: [
              BusBanner(
                message: '在线搜索失败，以下为本地结果',
                tone: Tone.warn,
                actions: [
                  if (failure.retryable)
                    BusButton(
                      label: '重试',
                      variant: Variant.text,
                      size: ds.Size.small,
                      onPressed: widget.controller.submit,
                    ),
                ],
              ),
              Expanded(child: results(const [])),
            ],
          );
        }
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.pageHorizontal),
            child: FailureView(
              presentation: presentFailure(failure, hasCachedData: false),
              onRetry: widget.controller.submit,
            ),
          ),
        );
    }
  }
}

/// 合并静态目录与上游搜索：同名结果以上游实际回答的方向为准，不补未返回的方向。
List<LineEntry> _mergeLineEntries(List<LineEntry> catalog, List<LineEntry> upstream, String query) {
  if (upstream.isEmpty) return catalog;
  if (catalog.isEmpty) return upstream;
  final Map<String, LineEntry> byName = <String, LineEntry>{
    for (final entry in catalog) entry.name: entry,
    for (final entry in upstream) entry.name: entry,
  };
  return rankLineMatches<LineEntry>(
    byName.values.toList(growable: false),
    query,
    nameOf: (LineEntry entry) => entry.name,
  );
}

class _History extends StatelessWidget {
  const _History({
    required this.recent,
    required this.enabled,
    required this.onPick,
    required this.onRemove,
    required this.onClearAll,
  });

  final List<String> recent;
  final bool enabled;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onRemove;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return const BusEmpty(
        title: '输入线路号或站名开始搜索',
        description: '这一版的搜索不带历史记录。',
        icon: Icon(Icons.search),
      );
    }
    if (recent.isEmpty) {
      return const BusEmpty(
        title: '还没有搜索记录',
        description: '搜过的线路号会留在这里，方便下次直接点。',
        icon: Icon(Icons.history),
      );
    }
    return ListView(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageHorizontal,
            AppSpacing.md,
            AppSpacing.pageHorizontal,
            0,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(header: true, child: Text('最近搜索', style: context.type.title)),
              ),
              BusButton(
                label: '清空',
                variant: Variant.text,
                size: ds.Size.small,
                onPressed: onClearAll,
              ),
            ],
          ),
        ),
        for (final String query in recent)
          ListTile(
            leading: Icon(Icons.history, color: context.colors.textMuted),
            title: Text(query, style: context.type.body),
            onTap: () => onPick(query),
            trailing: IconButton(
              tooltip: '删除这条记录',
              onPressed: () => onRemove(query),
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.entries,
    required this.stops,
    required this.onPickStop,
    required this.query,
    required this.onPick,
    required this.catalog,
  });

  final List<LineEntry> entries;
  final List<StopSearchHit> stops;
  final ValueChanged<StopSearchHit>? onPickStop;
  final String query;
  final Future<void> Function(LineEntry entry, int index) onPick;
  final List<RouteDirection> catalog;

  /// 某线路方向的首末班文案，形如 `首 06:00 末 21:00`。
  ///
  /// 在目录里按 `(线路名, 方向)` 找。**找不到就是不写**：搜索引擎给的结果
  /// 可能比包里的目录新（线路刚改名/刚开通），此时那两段时间我们确实没有，
  /// 写「首末班未知」会把「包里没有」说成「上游没给」（R2）。
  String? _firstLastOf(Direction direction, LineEntry entry) {
    for (final RouteDirection candidate in catalog) {
      if (candidate.route.name != entry.name) continue;
      if (candidate.direction != direction) continue;
      final String? first = candidate.firstTime;
      final String? last = candidate.lastTime;
      if (first == null || last == null) return null;
      return '首 $first 末 $last';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageHorizontal,
        AppSpacing.md,
        AppSpacing.pageHorizontal,
        AppSpacing.xs,
      ),
      child: Semantics(header: true, child: Text(text, style: context.type.title)),
    );
    final lineCount = entries.isEmpty ? 0 : entries.length + 1;
    final stopCount = stops.isEmpty ? 0 : stops.length + 1;
    return ListView.builder(
      key: ValueKey(query),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: lineCount + stopCount,
      itemBuilder: (context, index) {
        if (index < lineCount) {
          if (index == 0) return heading('线路');
          final entry = entries[index - 1];
          return _LineResultRow(
            key: ValueKey(entry.name),
            entry: entry,
            firstLastOf: _firstLastOf,
            exact: entry.name == query || entry.displayName == query,
            onPick: onPick,
          );
        }
        if (index == lineCount) return heading('站点');
        final hit = stops[index - lineCount - 1];
        return _StopResultRow(
          hit: hit,
          onTap: onPickStop == null ? null : () => onPickStop?.call(hit),
        );
      },
    );
  }
}

class _StopResultRow extends StatelessWidget {
  const _StopResultRow({required this.hit, required this.onTap});

  final StopSearchHit hit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const limit = 5;
    final start = hit.matchStart;
    final end = hit.matchEnd;
    return ListTile(
      onTap: onTap,
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: hit.name.substring(0, start)),
            TextSpan(
              text: hit.name.substring(start, end),
              style: context.type.bodyStrong.copyWith(
                color: context.colors.ink,
                decoration: TextDecoration.underline,
              ),
            ),
            TextSpan(text: hit.name.substring(end)),
          ],
        ),
        style: context.type.body,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hit.platformCount > 1) Text('${hit.platformCount}个站台', style: context.type.caption),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final name in hit.routeNames.take(limit))
                RouteBadge(routeName: name, compact: true),
              if (hit.routeNames.length > limit)
                Text('+${hit.routeNames.length - limit}', style: context.type.caption),
            ],
          ),
        ],
      ),
      trailing: switch (hit.metersAway) {
        final int meters => Text('$meters 米', style: context.type.caption),
        null => null,
      },
    );
  }
}

class _LineResultRow extends StatefulWidget {
  const _LineResultRow({
    required this.entry,
    required this.exact,
    required this.onPick,
    required this.firstLastOf,
    super.key,
  });

  final LineEntry entry;
  final bool exact;

  /// 给方向行补首末班。`null` 结果表示包里没有这条方向。
  final String? Function(Direction direction, LineEntry entry) firstLastOf;
  final Future<void> Function(LineEntry entry, int index) onPick;

  @override
  State<_LineResultRow> createState() => _LineResultRowState();
}

class _LineResultRowState extends State<_LineResultRow> {
  late bool _expanded = widget.exact && widget.entry.directions.length <= 2;

  @override
  Widget build(BuildContext context) {
    final LineEntry entry = widget.entry;
    return Column(
      children: <Widget>[
        ListTile(
          title: Row(
            children: <Widget>[
              RouteBadge(routeName: entry.displayName, compact: true),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(entry.name, style: context.type.bodyStrong)),
              if (widget.exact) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                const BusBadge(label: '精确', tone: Tone.accent),
              ],
            ],
          ),
          subtitle: entry.hasDirection ? null : Text('上游没给可识别的方向', style: context.type.caption),
          trailing: entry.directions.isEmpty
              ? null
              : IconButton(
                  tooltip: _expanded ? '收起方向' : '展开方向',
                  onPressed: () => setState(() => _expanded = !_expanded),
                  icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 20),
                ),
          onTap: entry.directions.isEmpty
              ? null
              : () {
                  if (entry.directions.length == 1) {
                    widget.onPick(entry, 0);
                    return;
                  }
                  setState(() => _expanded = !_expanded);
                },
        ),
        if (_expanded)
          for (int i = 0; i < entry.directions.length; i++)
            ListTile(
              contentPadding: const EdgeInsets.only(
                left: AppSpacing.pageHorizontal + AppSpacing.xl,
                right: AppSpacing.pageHorizontal,
              ),
              dense: true,
              leading: Icon(
                Icons.subdirectory_arrow_right,
                size: 18,
                color: context.colors.textMuted,
              ),
              // 首末班写在**方向行**而不是线路行（`docs/UI-DESIGN.md` §4.5 的
              // 图把它画在线路行上，2026-12-10 按实测修正）：实测 308 条双向
              // 线路里 175 条两方向首末班不同（B272 上行 07:40-20:00、下行
              // 08:00-19:00），挂在线路级只能存一个值，另一半必然是错的。
              title: Text(
                directionTowardLabel(entry.terminusOf(entry.directions[i])),
                style: context.type.body,
              ),
              subtitle: Text(
                <String>[
                  if (widget.firstLastOf(entry.directions[i], entry) case final String times) times,
                  '查看站序',
                ].join(' · '),
                style: context.type.caption.copyWith(color: context.colors.textMuted),
              ),
              trailing: Icon(Icons.chevron_right, size: 18, color: context.colors.textMuted),
              onTap: () => widget.onPick(entry, i),
            ),
      ],
    );
  }
}

class _NoResult extends StatelessWidget {
  const _NoResult({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return BusEmpty(
      title: '没有找到「$query」',
      description: '可检查线路号，如 248，或换个站名关键词。',
      icon: const Icon(Icons.search_off),
    );
  }
}
