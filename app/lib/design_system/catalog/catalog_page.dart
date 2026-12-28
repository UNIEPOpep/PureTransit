// 设计系统陈列页（§6.1 的 `catalog/`）。
//
// 两个用途，都只在 debug 里有意义：
// 1. **视觉回归的载体**。golden 测试（`test/design_system/golden_test.dart`）
//    就渲染这一页：浅色/深色 × 字号 1.0/2.0 四张图，任何原语改了外观都会
//    在这四张图上显形。所以这一页必须把**全部**原语摆出来，漏摆一个就等于
//    那个原语没有 golden 保护。
// 2. **地图滤镜调参**。§5.2 的瓦片滤镜目前是近似值（Flutter 的
//    `ColorFilter.matrix` 做不了真 HSV 色相旋转），要在真机上换不同的
//    matrix 试效果。这里放滑杆，改完把参数抄回 `map_tile_filter.dart`。
//
// **不进 release 包**：入口用 `assert` 拦住，`main.dart` 不会引用它。
// 它也不 import `features/` 或 `domain/` —— 陈列页只认设计系统自己。

import 'package:flutter/material.dart';

import '../design_system.dart';

/// 陈列页入口。只在 debug 构建可用。
class DesignSystemCatalogPage extends StatefulWidget {
  const DesignSystemCatalogPage({super.key});

  @override
  State<DesignSystemCatalogPage> createState() => _DesignSystemCatalogPageState();
}

class _DesignSystemCatalogPageState extends State<DesignSystemCatalogPage> {
  bool _chipSelected = true;
  int _segment = 0;
  String _tab = '样本 A';
  final TextEditingController _field = TextEditingController(text: '喷水池');
  bool _bannerVisible = true;
  final List<String> _reorderable = <String>['甲', '乙', '丙', '丁'];
  MapTileFilter _filter = MapTileFilter.dim15;
  double _saturation = 0.85;

  static const List<String> _tabs = <String>['样本 A', '样本 B'];

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(title: const Text('设计系统陈列')),
      body: ListView(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.pageHorizontalFor(MediaQuery.sizeOf(context).width),
          vertical: AppSpacing.lg,
        ),
        children: <Widget>[
          _section(context, '语义色'),
          _colorGrid(context),
          _section(context, '线路色板（FNV-1a 五槽）'),
          _routePaletteRow(context),
          _section(context, '字阶'),
          _typeScaleColumn(context),
          _section(context, '按钮'),
          _buttonRow(context),
          _iconButtonRow(context),
          _section(context, 'Chip 与徽标'),
          _chipRow(context),
          _section(context, '分段与标签页'),
          BusSegmented<String>(
            options: _tabs,
            selected: _tabs[_segment],
            labelOf: (String v) => v,
            onChanged: (String v) => setState(() => _segment = _tabs.indexOf(v)),
          ),
          const SizedBox(height: AppSpacing.md),
          BusTabBar<String>(
            options: _tabs,
            selected: _tab,
            labelOf: (String v) => v,
            onChanged: (String v) => setState(() => _tab = v),
          ),
          _section(context, '卡片与列表行'),
          const BusCard(header: Text('头'), body: Text('正文。卡片圆角 md、内边距 16。'), footer: Text('尾')),
          const SizedBox(height: AppSpacing.md),
          BusCard(
            variant: Variant.outlined,
            onTap: () {},
            header: const Text('可点击的描边卡片'),
            body: const Text('按下时背景变 surfaceMuted。'),
          ),
          const SizedBox(height: AppSpacing.md),
          BusListTile(
            title: '1 路',
            subtitle: '开往 火车站',
            leading: const BusBadge(label: '1'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {},
          ),
          const BusListTile(
            title: '已选中的行',
            subtitle: 'selected = true',
            selected: true,
            trailing: Icon(Icons.check),
          ),
          _section(context, '输入'),
          BusTextField(
            controller: _field,
            hint: '搜索线路或站点',
            clearable: true,
            onClear: () => _field.clear(),
            prefix: const Icon(Icons.search),
          ),
          const SizedBox(height: AppSpacing.md),
          const BusTextField(controller: null, hint: '禁用态', enabled: false),
          _section(context, '反馈'),
          if (_bannerVisible)
            BusBanner(
              message: '数据包尚未导入，当前只能看到内置线路。',
              actions: <Widget>[
                BusButton(label: '去设置', variant: Variant.text, size: Size.small, onPressed: () {}),
              ],
              onDismiss: () => setState(() => _bannerVisible = false),
            ),
          const SizedBox(height: AppSpacing.md),
          BusEmpty(
            title: '还没有收藏',
            description: '点线路卡片上的星标即可收藏。',
            icon: const Icon(Icons.star_border),
            action: BusButton(label: '随便看看', onPressed: () {}),
          ),
          _section(context, '骨架屏'),
          const BusSkeleton(
            loaded: false,
            child: Text('内容'),
            placeholder: BusListTile(title: '——', subtitle: '——', enabled: false),
          ),
          _section(context, '折叠面板'),
          BusAccordion(
            items: const <BusAccordionItem>[
              BusAccordionItem(
                id: 'a',
                title: '首末班',
                subtitle: '6:00 – 23:00',
                content: Text('工作日与周末时刻略有差别。'),
              ),
              BusAccordionItem(id: 'b', title: '票价', content: Text('2 元一票制。')),
            ],
          ),
          _section(context, '动效'),
          Row(
            children: <Widget>[
              BusRollingNumber(value: _segment == 0 ? 7 : 12, style: context.type.etaInline),
              const SizedBox(width: AppSpacing.lg),
              const BusLiveDot(label: '实时'),
              const SizedBox(width: AppSpacing.lg),
              BusPulse(child: BusColorSwatch(color: c.go)),
            ],
          ),
          _section(context, '可排序列表（长按拖动，读屏有置顶/上移/下移）'),
          BusReorderableList<String>(
            // 嵌在外层 ListView 里，必须收缩，否则视口无界。
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            items: _reorderable,
            itemKey: (String v) => v,
            onReorder: (int from, int to) => setState(() {
              final String moved = _reorderable.removeAt(from);
              _reorderable.insert(to, moved);
            }),
            itemBuilder: (BuildContext context, String v, int index) =>
                BusListTile(title: v, trailing: const Icon(Icons.drag_handle)),
          ),
          _section(context, '地图滤镜调参'),
          _filterControls(context),
          _section(context, '浮条'),
          BusFloatingBar(
            actions: <Widget>[BusButton(label: '刷新', size: Size.small, onPressed: () {})],
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.md),
      child: Text(title, style: context.type.title),
    );
  }

  Widget _colorGrid(BuildContext context) {
    final AppColors c = context.colors;
    final Map<String, Color> named = <String, Color>{
      'bg': c.bg,
      'surface': c.surface,
      'surfaceMuted': c.surfaceMuted,
      'surfaceRaised': c.surfaceRaised,
      'borderSubtle': c.borderSubtle,
      'border': c.border,
      'borderStrong': c.borderStrong,
      'textPrimary': c.textPrimary,
      'textSecondary': c.textSecondary,
      'textMuted': c.textMuted,
      'ink': c.ink,
      'inkContainer': c.inkContainer,
      'go': c.go,
      'goContainer': c.goContainer,
      'warn': c.warn,
      'warnContainer': c.warnContainer,
      'danger': c.danger,
      'dangerContainer': c.dangerContainer,
      'railPassive': c.railPassive,
    };
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: named.entries.map((MapEntry<String, Color> e) {
        final bool darkSwatch = e.value.computeLuminance() < 0.4;
        return Container(
          width: 96,
          height: 56,
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: e.value,
            borderRadius: AppRadiiShape.allSm,
            border: Border.all(color: c.borderSubtle),
          ),
          child: Text(
            e.key,
            style: context.type.caption.copyWith(color: darkSwatch ? c.onInk : c.textPrimary),
          ),
        );
      }).toList(),
    );
  }

  Widget _routePaletteRow(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        for (int slot = 0; slot < RoutePaletteRaw.slotCount; slot++)
          for (int variant = 0; variant < 3; variant++)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                BusColorSwatch(
                  color: RoutePalette.colorOf(slot: slot, variant: variant),
                  size: 28,
                ),
                Text('$slot/$variant', style: context.type.caption),
              ],
            ),
      ],
    );
  }

  Widget _typeScaleColumn(BuildContext context) {
    final AppTypography t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('ETA 7', style: t.etaHero),
        Text('分钟', style: t.etaUnit),
        Text('还有 3 站', style: t.etaStops),
        Text('约 12 分钟', style: t.etaInline),
        Text('1 路', style: t.routeTitle),
        Text('标题', style: t.title),
        Text('正文强', style: t.bodyStrong),
        Text('正文。中文 15/22，行高显式指定。', style: t.body),
        Text('轨线站名', style: t.railStop),
        Text('当前候车站', style: t.railStopActive),
        Text('07:30', style: t.timeGrid),
        Text('BADGE', style: t.badge),
        Text('标签', style: t.label),
        Text('2026-12-03 06:00 · 样本 12', style: t.caption),
      ],
    );
  }

  Widget _buttonRow(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        BusButton(label: '主要', onPressed: () {}),
        BusButton(label: '描边', variant: Variant.outlined, onPressed: () {}),
        BusButton(label: '文字', variant: Variant.text, onPressed: () {}),
        BusButton(label: '次要', tone: Tone.neutral, onPressed: () {}),
        BusButton(label: '危险', tone: Tone.danger, onPressed: () {}),
        BusButton(label: '进行中', loading: true, onPressed: () {}),
        const BusButton(label: '禁用', onPressed: null),
        BusButton(label: '小号', size: Size.small, onPressed: () {}),
        BusButton(
          label: '带图标',
          leading: const Icon(Icons.refresh, size: AppSizes.iconSmall),
          onPressed: () {},
        ),
      ],
    );
  }

  Widget _iconButtonRow(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      children: <Widget>[
        BusIconButton(
          icon: const Icon(Icons.star),
          semanticLabel: '收藏',
          selected: true,
          onPressed: () {},
        ),
        BusIconButton(icon: const Icon(Icons.star_border), semanticLabel: '未收藏', onPressed: () {}),
        BusIconButton(
          icon: const Icon(Icons.more_horiz),
          semanticLabel: '更多',
          variant: Variant.ghost,
          onPressed: () {},
        ),
      ],
    );
  }

  Widget _chipRow(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        BusChip(
          label: '已选中',
          selected: _chipSelected,
          onTap: () => setState(() => _chipSelected = !_chipSelected),
        ),
        BusChip(label: '未选中', selected: false, onTap: () {}),
        const BusBadge(label: '1 路', tone: Tone.accent),
        const BusBadge(label: '即将到站', tone: Tone.go, solid: true),
        const BusBadge(label: '延误', tone: Tone.warn),
        const BusBadge(label: '停运', tone: Tone.danger),
      ],
    );
  }

  Widget _filterControls(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('当前：${_filter.id}（${_filter.label}）', style: context.type.body),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: <Widget>[
            Text('对角线', style: context.type.label),
            Expanded(
              child: Slider(
                value: _saturation,
                min: 0.5,
                max: 1.0,
                onChanged: (double v) => setState(() {
                  _saturation = v;
                  _filter = MapTileFilter(
                    id: 'custom',
                    label: '自定义',
                    matrix: <double>[
                      v, 0, 0, 0, 0, //
                      0, v, 0, 0, 0, //
                      0, 0, v, 0, 0, //
                      0, 0, 0, 1, 0,
                    ],
                    // 亮度是 **亮度因子**（1.0 = 原样），不是 `Brightness` 枚举。
                    brightness: 1.0,
                  );
                }),
              ),
            ),
            Text(_saturation.toStringAsFixed(2), style: context.type.caption),
          ],
        ),
        Container(
          height: 72,
          decoration: BoxDecoration(
            color: context.colors.mapFallback,
            borderRadius: AppRadiiShape.allSm,
          ),
          child: Center(child: Text('瓦片滤镜效果需真机验，这里只演示参数', style: context.type.caption)),
        ),
      ],
    );
  }
}
