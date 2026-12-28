// 首页悬浮搜索胶囊。`docs/UI-DESIGN.md` §4.1（「🔍 搜索线路或站点 ⚙」，
// 48dp 悬浮胶囊）、§2.1（「顶部悬浮搜索胶囊（内含设置入口）」）。
//
// 为什么是「胶囊 + 两个回调」而不是把真的 `TextField` 放进来：
// 首页的搜索不该是可以直接打字的地方 —— 一旦能打字，键盘会顶起地图、
// 结果列表要压在地图上面，而设计把完整的搜索交互（历史、精确徽标、
// 方向行、对比模式）都放在独立的 `/search` 页（§4.5）。首页只负责「进得去」。
// 用 `TextField` 假扮胶囊会让人以为能打字，点下去才发现是跳页。
//
// 为什么设置入口藏在这里而不是单独一个齿轮浮层：§4.1 的布局图里设置就在
// 胶囊右侧。右上角是单手最难点的位置，把它绑进已经要点的胶囊里，
// 少一个要瞄准的目标。
library;

import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';

/// 悬浮搜索胶囊：左侧放大镜 + 占位文字，右侧设置图标。
///
/// 高度固定 [height]（设计 §4.1 的 48dp）：它同时是「上组内容的顶边」与
/// 「地图可见区的起点」的基准，跟着内容自适应会让地图留白随文案浮动。
class HomeSearchCapsule extends StatelessWidget {
  const HomeSearchCapsule({
    required this.onOpenSearch,
    this.onOpenSettings,
    this.hint = defaultHint,
    super.key,
  });

  /// 占位文字（设计 §4.1 的原文）。
  static const String defaultHint = '搜索线路或站点';

  /// 高 48dp：`docs/UI-DESIGN.md` §4.1 与 §6.3 的触控下限。
  static const double height = 48;

  /// 点胶囊主体：进 `/search`。
  final VoidCallback? onOpenSearch;

  /// 点右侧图标：进 `/settings`。`null` 时图标不画。
  final VoidCallback? onOpenSettings;

  /// 占位文字。
  final String hint;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    return SizedBox(
      height: height,
      child: Material(
        color: colors.surfaceRaised,
        // 胶囊 = 全圆角（`AppRadii.full`）。
        borderRadius: AppRadiiShape.pill,
        elevation: 2,
        child: Row(
          children: <Widget>[
            // 主区：放大镜 + 占位文字。整块可点，所以点文字与点空白一致。
            Expanded(
              child: BusPressable(
                semanticLabel: hint,
                onTap: onOpenSearch,
                // 关掉子节点语义：占位文字自己也会贡献一条同名标签，
                // 两条叠在一起读屏会把这个胶囊念两遍。
                excludeSemantics: true,
                borderRadius: AppRadiiShape.pill,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.search, size: 20, color: colors.textSecondary),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.body,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onOpenSettings case final VoidCallback openSettings)
              BusPressable(
                semanticLabel: '设置',
                onTap: openSettings,
                // 同上：`Tooltip` 的提示文字也会成为一条语义标签。
                excludeSemantics: true,
                borderRadius: AppRadiiShape.pill,
                child: Tooltip(
                  message: '设置',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    child: Icon(Icons.settings_outlined, size: 20, color: colors.textSecondary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
