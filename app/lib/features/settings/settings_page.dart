// 设置页（`docs/UI-DESIGN.md` §4.6）。
//
// 外观、深色地图（D5）、离线数据包，以及独立关于页入口。
// 设计里还有「地图缓存大小 / 清除」一块 —— 项目里还没有瓦片缓存层，先不画：
// 给一个按钮却什么都不做，比没有这个按钮更糟（`AGENTS.md` R2 的同一逻辑）。
//
// 深色地图方式给的是 `MapTileFilter.presets` 全集（三档），而 §4.6 的稿子只
// 画了「滤镜 / 降亮」两档示意。取全集的理由：预设已经定型、每档都有可复现的
// 实测亮度，多给一档不增加维护面；稿子的两档只是示意，不是上限。

import 'package:flutter/material.dart';

import '../../core/app_info.dart';
// `design_system` 的 `Size` 是按钮尺寸枚举，与 `dart:ui` 的几何 `Size` 同名；
// 与 `route_detail_page.dart` 同一处理方式：hide 掉再用 `ds.` 前缀取。
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import 'app_update_card.dart';
import '../shared/app_update_controller.dart';
import 'dark_map_filter_controller.dart';
import 'pack_update_controller.dart';
import 'theme_mode_controller.dart';

/// 设置页。
///
/// [activePackVersion] 为 `null` 表示**这台设备上还没导入过任何静态包**
/// （`composition/app_composition.dart` 的同名字段），此时如实写「尚未安装」，
/// 不拿「0 条线路」冒充已安装的空包。
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    required this.theme,
    required this.darkMap,
    this.activePackVersion,
    this.routeCount,
    this.onOpenStats,
    this.onOpenAbout,
    this.packUpdate,
    this.appUpdate,
    super.key,
  });

  /// 主题模式控制器（`AppRoot` 持有，改完立刻作用到 `MaterialApp.themeMode`）。
  final ThemeModeController theme;

  /// 深色地图方式控制器（`AppRoot` 持有，改完立刻作用到地图瓦片滤镜）。
  final DarkMapFilterController darkMap;

  /// 当前生效的静态包版本。
  final String? activePackVersion;

  /// 当前数据包里的线路方向条数（上下行分开）。
  final int? routeCount;

  /// 「查看统计」出口（T5.3）。`null` = 宿主没接统计页，就不画这个按钮 ——
  /// 给一个点了没反应的入口比没有更糟。
  final VoidCallback? onOpenStats;
  final VoidCallback? onOpenAbout;

  /// 离线包在线检查更新控制器（ADR-0013 阶段二）。为 `null` 表示宿主未接入远端来源。
  final PackUpdateController? packUpdate;
  final AppUpdateController? appUpdate;

  static const List<ThemeMode> _themeOptions = <ThemeMode>[
    ThemeMode.system,
    ThemeMode.light,
    ThemeMode.dark,
  ];

  static String _themeLabel(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => '跟随系统',
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
    };
  }

  /// 深色地图方式直接用它自己的 `label`（`MapTileFilter` 里已定型）。
  static String _darkMapLabel(MapTileFilter filter) => filter.label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: AnimatedBuilder(
        animation: Listenable.merge(<Listenable?>[theme, darkMap, packUpdate]),
        builder: (BuildContext context, Widget? _) {
          final version = packUpdate?.installed?.version ?? activePackVersion;
          final count = packUpdate?.installed?.routeCount ?? routeCount;
          return ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.pageHorizontal,
              vertical: AppSpacing.lg,
            ),
            children: <Widget>[
              if (darkMap.failure ?? theme.failure case final failure?)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: BusBanner(message: '没能读写本机偏好：${failure.message}', tone: Tone.warn),
                ),
              if (appUpdate case final updater?) ...[
                const _SectionLabel('应用更新'),
                AppUpdateCard(controller: updater),
                const SizedBox(height: AppSpacing.xl),
              ],
              const _SectionLabel('外观'),
              BusCard(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    BusSegmented<ThemeMode>(
                      options: _themeOptions,
                      selected: theme.mode,
                      labelOf: _themeLabel,
                      onChanged: theme.select,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      theme.canPersist ? '选择会保存在本机。' : '本地数据还没打开，这次选择只在本次运行有效。',
                      style: context.type.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SectionLabel('深色模式地图'),
              BusCard(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    BusSegmented<MapTileFilter>(
                      options: MapTileFilter.presets,
                      selected: darkMap.filter,
                      labelOf: _darkMapLabel,
                      onChanged: darkMap.select,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      // 只影响深色主题下的地图：浅色主题本来就不套滤镜。
                      darkMap.canPersist
                          ? '深色主题下地图瓦片套用的滤镜，选择会保存在本机。'
                          : '深色主题下地图瓦片套用的滤镜。本地数据还没打开，这次选择只在本次运行有效。',
                      style: context.type.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const _SectionLabel('离线数据包'),
              BusCard(
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      version == null ? '尚未安装离线数据包' : '$version 版',
                      style: context.type.bodyStrong,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(count == null ? '线路条数未知' : '$count 条线路方向', style: context.type.caption),
                    const SizedBox(height: AppSpacing.md),
                    if (packUpdate case final PackUpdateController updater) ...[
                      if (updater.isConfigured)
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: Text('自动更新离线数据包', style: context.type.body),
                            subtitle: Text(
                              '每天最多自动检查一次，有新版会自动下载并更新，可能使用移动流量。',
                              style: context.type.caption,
                            ),
                            value: updater.automatic,
                            onChanged: updater.canToggle ? updater.setAutomatic : null,
                          ),
                        ),
                      if (updater.preferenceError case final message?)
                        BusBanner(message: message, tone: Tone.warn),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              BusButton(
                                label: updater.busy ? '检查中…' : '检查更新',
                                // 设计 §4.7：无版本清单来源时禁用，不装「点了没反应」的假按钮。
                                onPressed: updater.isConfigured && !updater.busy
                                    ? () {
                                        updater.checkNow();
                                      }
                                    : null,
                                variant: Variant.outlined,
                                size: ds.Size.small,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Flexible(
                                child: Text(
                                  '状态：${updater.statusLabel}',
                                  style: context.type.caption,
                                ),
                              ),
                            ],
                          ),
                          if (updater.note case final String note) ...<Widget>[
                            const SizedBox(height: AppSpacing.sm),
                            Text(note, style: context.type.caption),
                          ],
                        ],
                      ),
                    ] else ...<Widget>[
                      Row(
                        children: <Widget>[
                          const BusButton(
                            label: '检查更新',
                            onPressed: null,
                            variant: Variant.outlined,
                            size: ds.Size.small,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Text('状态：未检查', style: context.type.caption),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text('当前没有版本清单来源，暂时无法检查更新。', style: context.type.caption),
                    ],
                    if (onOpenStats != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      const Divider(height: 1),
                      const SizedBox(height: AppSpacing.md),
                      BusButton(
                        label: '查看准点率与出勤统计',
                        onPressed: onOpenStats,
                        variant: Variant.outlined,
                        size: ds.Size.small,
                        expand: false,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text('统计来自离线管道采集的历史数据；包内没有统计时整页说明缺失。', style: context.type.caption),
                    ],
                  ],
                ),
              ),
              if (onOpenAbout case final VoidCallback open) ...[
                const SizedBox(height: AppSpacing.xl),
                BusButton(
                  label: '关于$kAppName',
                  variant: Variant.outlined,
                  onPressed: open,
                  expand: true,
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
            ],
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: AppSpacing.sm),
      child: Semantics(header: true, child: Text(text, style: context.type.caption)),
    );
  }
}
