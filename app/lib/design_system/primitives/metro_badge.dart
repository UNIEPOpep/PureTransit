/// 地铁换乘标志。`docs/UI-DESIGN.md` §4.2「换乘」、`docs/PROTOCOL.md` §3.4。
///
/// 为什么单独做一个 primitive 而不是复用 [BusBadge]：地铁标志的**颜色是城市
/// 官方线色**（1 号线绿 `39c547`、2 号线紫蓝 `220eb9`、3 号线红 `f11b04`），
/// 不跟着本项目的五色线路板走 —— 改了用户就认不出是哪条地铁（用户
/// 2026-12-11：「那他妈是地铁3号线换乘标志」）。[BusBadge] 的语义色来自主题，
/// 表达不了「这个色是数据给的」。
///
/// 色值以六位十六进制字符串从数据层传来（`MetroLink.metroColor`），在这里转
/// `Color`。**不用十六进制颜色字面量**（那只能出现在 tokens 层，会被
/// `architecture_test` 拦），改用 `int.parse(..., radix: 16)` 拼出来。
library;

import 'package:flutter/material.dart';

import '../tokens/radii.dart';
import '../tokens/spacing.dart';
import '../theme/theme_context.dart';

/// 一个小圆角块：地铁官方色底 + 线路短名（如「3号线」）。
///
/// [metroLine] 是上游短名（`3号线`），不是包内线路名（`地铁3号线`）——标志上
/// 只画得下「3号线」，且「地铁」二字在换乘标志上是冗余的（颜色已说明）。
class MetroBadge extends StatelessWidget {
  const MetroBadge({
    required this.metroLine,
    required this.hexColor,
    this.vertical = false,
    super.key,
  });

  /// 地铁线路短名，如 `3号线`。
  final String metroLine;

  /// 逐字竖排（2026-12-13 用户：「地铁徽标也给我竖着排」）。
  ///
  /// 横向轨线的站名是逐字竖排的，徽标若是横条，两者基线不同源 —— 竖排后
  /// 徽标变成站名右侧一条同高的窄条，与站名共用同一条纵向文字节奏。
  final bool vertical;

  /// 六位十六进制线色（不含 `#`）。空串或非法值 → 用中性灰兜底，不崩。
  final String hexColor;

  /// 把六位十六进制转成不透明 `Color`。非法输入返回 `null`，由调用方兜底。
  static Color? colorOf(String hex) {
    if (hex.length != 6) {
      return null;
    }
    final int? value = int.tryParse(hex, radix: 16);
    if (value == null) {
      return null;
    }
    // 用 `fromARGB` 拼，而不是十六进制字面量：字面量只允许出现在
    // `tokens/raw_colors.dart`（`architecture_test` 会拦）。
    return Color.fromARGB(255, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF);
  }

  @override
  Widget build(BuildContext context) {
    final Color background = colorOf(hexColor) ?? context.colors.borderStrong;
    // 官方线色里绿色（`39c547`，相对亮度约 0.41）比白字亮、却比纯白暗；白字
    // 压在它上面只有约 2.3:1，读不清。阈值取 0.35（WCAG 分界的近似值）：
    // 绿 → 深字（约 7.7:1），红 `f11b04` / 紫蓝 `220eb9` → 白字。
    final Color foreground = background.computeLuminance() > 0.35
        ? const Color.fromARGB(255, 26, 26, 26)
        : Colors.white;

    final TextStyle textStyle = context.type.badge.copyWith(
      color: foreground,
      // 地铁标志上的字比正文更紧：`badge` 默认 13/16 在 64dp 列宽里刚好。
      height: 1.1,
    );

    return Semantics(
      label: '换乘地铁$metroLine',
      excludeSemantics: true,
      child: Container(
        padding: vertical
            ? const EdgeInsets.symmetric(horizontal: 2, vertical: AppSpacing.xs)
            : const EdgeInsets.symmetric(horizontal: AppSpacing.xs, vertical: 1),
        decoration: BoxDecoration(color: background, borderRadius: AppRadiiShape.allXs),
        child: vertical
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (final String glyph in metroLine.split(''))
                    Text(
                      glyph,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: textStyle,
                    ),
                ],
              )
            : Text(metroLine, maxLines: 1, overflow: TextOverflow.clip, style: textStyle),
      ),
    );
  }
}
