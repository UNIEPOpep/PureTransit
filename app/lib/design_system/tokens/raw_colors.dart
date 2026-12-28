/// 原始色值。**只允许本文件出现 `Color(0x…)`**（`docs/UI-DESIGN.md` §6.2 规则 5）。
///
/// 这一层是「调色板」，不是「语义」。任何地方想用颜色都应当去找
/// `theme/app_colors.dart` 里的语义 token（`bg`、`surface`、`go`…），
/// 而不是这里的 `rawGrey50` 之类。原始色存在的唯一理由是：
/// 语义 token 需要一个字面量来源，而这个字面量必须在全仓库只有一处。
///
/// 命名用 `raw<Hue><Shade>`，数值就是设计稿上量到的值。**不要**在这里
/// 引入没被语义层用到的颜色——那是死代码，且会被误用成「临时强调色」。
library;

import 'dart:ui' show Color;

/// 原始色板。
abstract final class RawColors {
  // ── 中性 ────────────────────────────────────────────────────────────
  /// `#FFFFFF`
  static const Color rawNeutral0 = Color(0xFFFFFFFF);

  /// `#F5F6F8`
  static const Color rawNeutral25 = Color(0xFFF5F6F8);

  /// `#EDF0F4`
  static const Color rawNeutral50 = Color(0xFFEDF0F4);

  /// `#E9ECF0`
  static const Color rawNeutral75 = Color(0xFFE9ECF0);

  /// `#E4E7EC`
  static const Color rawNeutral100 = Color(0xFFE4E7EC);

  /// `#E3E7EC`
  static const Color rawNeutral150 = Color(0xFFE3E7EC);

  /// `#DDE1E6`
  static const Color rawNeutral200 = Color(0xFFDDE1E6);

  /// `#D6DBE2`
  static const Color rawNeutral250 = Color(0xFFD6DBE2);

  /// `#8A929D`
  static const Color rawNeutral500 = Color(0xFF8A929D);

  /// `#687080`
  static const Color rawNeutral600 = Color(0xFF687080);

  /// `#5B6470`
  static const Color rawNeutral650 = Color(0xFF5B6470);

  /// `#15181D`
  static const Color rawNeutral950 = Color(0xFF15181D);

  // ── 深色中性（不是上表的取反，是单独调过的一组） ──────────────────────
  /// `#0F1115`
  static const Color rawDark0 = Color(0xFF0F1115);

  /// `#181B21`
  static const Color rawDark25 = Color(0xFF181B21);

  /// `#1A1D22`
  static const Color rawDark40 = Color(0xFF1A1D22);

  /// `#1C1F25`
  static const Color rawDark50 = Color(0xFF1C1F25);

  /// `#22262E`
  static const Color rawDark100 = Color(0xFF22262E);

  /// `#23272E`
  static const Color rawDark110 = Color(0xFF23272E);

  /// `#2A2F37`
  static const Color rawDark150 = Color(0xFF2A2F37);

  /// `#2C313A`
  static const Color rawDark200 = Color(0xFF2C313A);

  /// `#343A44`
  static const Color rawDark250 = Color(0xFF343A44);

  /// `#6B7380`
  static const Color rawDark500 = Color(0xFF6B7380);

  /// `#8A93A0`
  static const Color rawDark600 = Color(0xFF8A93A0);

  /// `#9AA3AF`
  static const Color rawDark650 = Color(0xFF9AA3AF);

  /// `#E7EAEE`
  static const Color rawDark900 = Color(0xFFE7EAEE);

  // ── 品牌靛蓝（`ink` / `onInk` / `inkContainer`） ─────────────────────
  //
  // 2026-12-11 引入。原基线用中性墨色 `#15181D` 当唯一强调色，真机验收被
  // 用户否掉（「黑灰色」）—— 纯黑白灰在手机上既没有层级也没有品牌感。
  // 这是一族**界面 chrome 用的强调色**：它**不上地图线**，也不参与到站语义
  // （`go` / `warn` / `danger`）。对比度全部实测写进 `docs/UI-DESIGN.md` §5.1。
  /// `#1F3D7A`。浅色强调色。白底 10.46:1、`#F6F7FB` 底 9.77:1。
  static const Color rawIndigo700 = Color(0xFF1F3D7A);

  /// `#DAE2FF`。浅色强调容器（选中 Chip、分段控件底）。
  static const Color rawIndigo50 = Color(0xFFDAE2FF);

  /// `#A8BCEF`。深色强调色。`#0F1115` 上 9.99:1。
  static const Color rawIndigo300 = Color(0xFFA8BCEF);

  /// `#1E2A45`。深色强调容器。与 `#A8BCEF` 7.54:1。
  static const Color rawIndigo950 = Color(0xFF1E2A45);

  // ── 冷调灰紫（浅色 bg / surfaceMuted，配靛蓝） ──────────────────────
  //
  // 原 `bg #F5F6F8` / `surfaceMuted #EDF0F4` 是纯中性灰，与靛蓝强调放在
  // 一起会显得「蓝是贴上去的」。这两个值把底色往蓝紫偏移一两个点，
  // 让强调色像是从界面里长出来的（照 Trackr 的 `#FAF8FF` / `#F1F0F9` 思路，
  // 但压得更淡，避免整页发紫）。
  /// `#F6F7FB`。浅色页面底。
  static const Color rawCool25 = Color(0xFFF6F7FB);

  /// `#EDEFF7`。浅色次级容器。
  static const Color rawCool50 = Color(0xFFEDEFF7);

  // ── 语义色（go / warn / danger） ────────────────────────────────────
  /// `#0E7A41`
  static const Color rawGreen700 = Color(0xFF0E7A41);

  /// `#DDF5E7`
  static const Color rawGreen50 = Color(0xFFDDF5E7);

  /// `#4CD38A`
  static const Color rawGreen300 = Color(0xFF4CD38A);

  /// `#13361F`
  static const Color rawGreen950 = Color(0xFF13361F);

  /// `#9A5000`
  static const Color rawAmber800 = Color(0xFF9A5000);

  /// `#FFF1DB`
  static const Color rawAmber50 = Color(0xFFFFF1DB);

  /// `#FFB547`
  static const Color rawAmber300 = Color(0xFFFFB547);

  /// `#3D2A00`
  static const Color rawAmber950 = Color(0xFF3D2A00);

  /// `#EF6C00`。**路况「缓行」专用橙**。
  ///
  /// 与 [rawAmber800] 分开是因为两者约束不同：`warn` 是**文字**色，要 4.5:1
  /// 的可读性，压到 `#9A5000` 才够；而路况色带是 10dp 的**图形**，只需
  /// 3:1（WCAG 1.4.11），压那么深就变成棕色了 —— 2026-12-14 用户第 5 条：
  /// 「橘色你怎么搞成棕色了？」。掌上公交的缓行段是亮橙。
  ///
  /// 对白底 3.08:1（达标），对 `#F6F7FB` 底 2.99:1 —— 色带压在浅灰底上，
  /// 相邻的畅通绿 `#0E7A41` 与拥堵红 `#B3261E` 都远高于它，不靠底色也能分辨。
  static const Color rawOrange600 = Color(0xFFEF6C00);

  /// `#B3261E`
  static const Color rawRed700 = Color(0xFFB3261E);

  /// `#FCE8E6`
  static const Color rawRed50 = Color(0xFFFCE8E6);

  /// `#FF8A80`
  static const Color rawRed300 = Color(0xFFFF8A80);

  /// `#4A1612`
  static const Color rawRed950 = Color(0xFF4A1612);

  // ── 遮罩 ────────────────────────────────────────────────────────────
  /// 纯黑。遮罩透明度由语义层给（浅 32% / 深 56%）。
  static const Color rawBlack = Color(0xFF000000);

  /// 全透明。用于「无背景 / 无描边」。
  static const Color rawTransparent = Color(0x00000000);

  /// 黑色 32%（`0x52`）。浅色主题的模态遮罩。
  static const Color rawBlack32 = Color(0x52000000);

  /// 黑色 56%（`0x8F`）。深色主题的模态遮罩。
  static const Color rawBlack56 = Color(0x8F000000);

  /// `#E7EAEE` 的 85%（`0xD9`）。深色地图的线路衬底。
  static const Color rawDark900At85 = Color(0xD9E7EAEE);

  // ── 阴影基色 rgba(16,24,40,α)（§5.4） ──────────────────────────────
  /// 阴影基色 6%（`0x0F`）。`e1` 卡片。
  static const Color rawShadow06 = Color(0x0F101828);

  /// 阴影基色 8%（`0x14`）。`e2` 浮层。
  static const Color rawShadow08 = Color(0x14101828);

  /// 阴影基色 10%（`0x1A`）。`e3` 面板。
  static const Color rawShadow10 = Color(0x1A101828);

  // ── 线路 5 色板（`docs/MAP.md` §4.3，`docs/UI-DESIGN.md` §5.2） ──────
  //
  // **刻意避开地铁官方四色**：1 号线绿 `39c547`、2 号线紫蓝 `220eb9`、
  // 3 号线红 `f11b04`、S1 线品红。原来这里是红 / 蓝 / 绿 / 紫 / 橙，
  // 与地铁线**同屏时无法区分**哪条是地铁、哪条是公交（用户 2026-12-13
  // 第 7 条：「之前跟你讲的和地铁撞色怎么还没改？」——上一轮只改了
  // `features/shared/map/layers/route_palette.dart`，这条色板没动，
  // 而地图页用的是这条）。
  //
  // 新五色是 **橙 / 橄榄 / 青绿 / 品红 / 石墨**，与地铁四色的最小色相距离
  // 21° / 54° / 37° / 26°（石墨是无彩度中性灰，不参与色相冲突）。
  // 与 `features/shared/map/layers/route_palette.dart` 的 `routeColorValues`
  // 同值 —— 两处必须一致，`route_palette_metro_separation_test.dart` 会断言。
  /// 槽位 0 橙 `#E65100`
  static const Color rawRouteOrange = Color(0xFFE65100);

  /// 槽位 1 橄榄 `#827717`
  static const Color rawRouteOlive = Color(0xFF827717);

  /// 槽位 2 青绿 `#00695C`
  static const Color rawRouteTeal = Color(0xFF00695C);

  /// 槽位 3 品红 `#AD1457`
  static const Color rawRouteMagenta = Color(0xFFAD1457);

  /// 槽位 4 石墨 `#424242`（中性灰，不参与色相冲突）
  static const Color rawRouteGraphite = Color(0xFF424242);

  /// 撞色深色变体 0 `#8D4E00`
  static const Color rawRouteOrangeDark = Color(0xFF8D4E00);

  /// 撞色深色变体 1 `#4E4A0F`
  static const Color rawRouteOliveDark = Color(0xFF4E4A0F);

  /// 撞色深色变体 2 `#00363A`
  static const Color rawRouteTealDark = Color(0xFF00363A);

  /// 撞色深色变体 3 `#78002E`
  static const Color rawRouteMagentaDark = Color(0xFF78002E);

  /// 撞色深色变体 4 `#212121`
  static const Color rawRouteGraphiteDark = Color(0xFF212121);
}
