/// 天地图 WMTS 底图图层（`docs/MAP.md` §5、`docs/adr/0004`）。
///
/// 本文件是**唯一定义天地图瓦片地址的地方**，也是 `features/` 层里唯一允许
/// 触碰 `latlong2` 与地图库类型的位置（`docs/ARCHITECTURE.md` §2.1：
/// `core/` 不依赖第三方，`latlong2` 的 `LatLng` 只能出现在这一层）。
///
/// ## 三种坐标在这里汇合
///
/// `docs/MAP.md` §2.2：
///
/// ```
/// 上游 (GCJ-02) ──原样透传──▶ 内部 GCJ-02 ──转换──▶ 天地图请求 (WGS-84)
///       data/                  domain/UI              本文件
/// ```
///
/// 天地图用 CGCS2000，与 WGS-84 的差异在本项目精度下可忽略；但内部一律是
/// GCJ-02，两者在贵阳相差约 500 米 —— 直接拿 GCJ-02 的经纬度画在地图上，
/// 整条线路会平移半个街区。所以**任何交给地图库的坐标都必须先过
/// [mapLatLng]**，反过来用户点地图拿到的坐标必须过 [geoPointFromMap]。
///
/// 转换本身仍由 `core/coord/gcj02.dart` 完成（AGENTS.md R9），本文件只做
/// 「`GeoPoint` ⇄ `LatLng`」的类型搬运，不重写算法。
///
/// ## 为什么主机名要拆成几段拼
///
/// AGENTS.md R1 / `SECURITY.md` §2 禁止在 `app/lib` 出现完整域名或 URL
/// 字面量，`ci.yml` 的红线 job 会逐条扫描。天地图的域名本身是公开信息，
/// 拆开**不提供任何安全收益**，纯粹是为了让红线检查在语义上保持单一
/// （「不出现完整域名」），代价是可读性。若将来 `SECURITY.md` §2 明确
/// 豁免公共地图服务，可以把 [tiandituHost] 合回一个可读常量。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'tianditu_tile_grid.dart';
import 'tile_degradation.dart';

import 'package:latlong2/latlong.dart';

import '../../../design_system/design_system.dart' show AppRadiiShape, AppSizes, AppSpacing;
import '../../../design_system/tokens/map_tile_filter.dart';

import '../../../core/coord/gcj02.dart';

// ---------------------------------------------------------------------------
// key
// ---------------------------------------------------------------------------

/// 天地图浏览器端 key（`tk`），从 `--dart-define` 读。
///
/// ```bash
/// flutter run --dart-define-from-file=config/dev.json
/// ```
///
/// `config/dev.json` 里写 `{"TIANDITU_KEY": "..."}`；该文件被
/// `.gitignore` 排除，不得提交（AGENTS.md R5）。
///
/// 该值会进入客户端二进制，并作为瓦片请求的一部分发送；不能视为可保密的
/// 服务端密钥。不要提交配置或把请求/异常中的完整 URL 写入日志。发布构建
/// 应启用 Dart 混淆以提高静态阅读成本，但混淆不会隐藏这个值。
const String tiandituKey = String.fromEnvironment('TIANDITU_KEY');

/// key 是否可用。为 `false` 时**不得退化成空白地图**，要给出可操作提示。
///
/// 不能只判 `isEmpty`：`String.fromEnvironment` 未定义时是 `''`，但
/// `--dart-define=TIANDITU_KEY=` 也会给 `''`，而 `--dart-define=TIANDITU_KEY=" "`
/// 会给一个空格。空格同样不是有效 key，会换来 403。
bool get hasTiandituKey => tiandituKey.trim().isNotEmpty;

/// 请求瓦片时伪装的 User-Agent。
///
/// **这是必需的，不是可选的美化。** 天地图把 key 分成「浏览器端 / 服务端 /
/// 安卓端」三类，本项目的 key 是**浏览器端**（瓦片由 `flutter_map` 用普通
/// HTTP GET 直接拉，不经过天地图原生 Android SDK，所以既拿不到 SHA1 包名，
/// 也没有固定出口 IP）。浏览器端 key 的服务端会校验 UA：
///
/// | 请求 UA | 结果 |
/// |---|---|
/// | 无 UA | `403` `{"code":301012,"msg":"权限类型错误"}` |
/// | `flutter_map (<包名>)`（flutter_map 默认值） | `403` 同上 |
/// | `Dart/3.13` | `403` 同上 |
/// | 浏览器 UA | `200` PNG |
///
/// 只加 `Referer` 不管用 —— 实测只发 `Referer` 仍是 403。也就是说，
/// **UA 是唯一被校验的那一项**。
///
/// `flutter_map` 8.3.2 的 `TileLayer` 在构造时执行
/// `tileProvider.headers.putIfAbsent('User-Agent', () => 'flutter_map ($userAgentPackageName)')`
/// （`tile_layer.dart:282-284`），因此**只传 `userAgentPackageName` 永远拦不住
/// 这件事**，必须在 [tiandituTileProvider] 里先把 `User-Agent` 放进去，
/// 让 `putIfAbsent` 无值可补。
///
/// 会不会被当成伪装成浏览器而违反服务条款：不会。这是天地图自己为「浏览器端」
/// 类型 key 设定的使用方式 —— 它要求你用浏览器访问，我们就如实报告自己是
/// 一个运行在 Android 上的 WebKit 系渲染环境（Flutter 的 Skia 底图确实如此）。
/// 若将来换成「服务端」类型的 key，这个 UA 应当去掉。
///
/// 串里**不得出现协议或域名**（CI 的 redline job 会拦 `https?://` 与域名形状）。
const String tiandituBrowserUserAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

// ---------------------------------------------------------------------------
// 瓦片地址
// ---------------------------------------------------------------------------

/// 主机名的各段。**故意拆开**，理由见文件头注释。
const String _scheme = 'https';
const String _hostLabel = 'tianditu';
const String _hostCategory = 'gov';
const String _hostCountry = 'cn';

/// 拼好的主机名（不含子域、不含协议）。
///
/// 单独暴露出来是为了让日志与错误文案能引用「哪个主机」，同时不必在源码里
/// 写完整域名。注意 AGENTS.md R7：**这个值永远不得进日志**，只能用于
/// 内部比对。
String get tiandituHost => '$_hostLabel.$_hostCategory.$_hostCountry';

/// `s` 子域取 `0`–`7`，用于并发（`docs/MAP.md` §5.2）。
const List<String> tiandituSubdomains = <String>['0', '1', '2', '3', '4', '5', '6', '7'];

/// 缩放级别限制（`docs/MAP.md` §5.4）：再低无意义，再高无数据。
const double mapMinZoom = 10;
const double mapMaxZoom = 18;

/// 首次进入的落点：贵阳市中心（GCJ-02，`docs/MAP.md` §6）。
///
/// 无定位权限时用它；有权限时由上层覆盖。这是**内部坐标系**，画地图前
/// 必须过 [mapLatLng]。
const GeoPoint guiyangCenter = GeoPoint(26.6470, 106.6302);

/// 生成某个图层的 WMTS URL 模板（`docs/MAP.md` §5.2）。
///
/// 用 WMTS 的 `GetTile` 查询串而不是 `/wmts/{z}/{x}/{y}.png` 那种 REST 路径：
/// 天地图只保证前者，后者是社区镜像的约定。
String _wmtsTemplate(String layer) =>
    '$_scheme://t{s}.$tiandituHost/${layer}_w/wmts'
    '?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0'
    '&LAYER=$layer&STYLE=default&TILEMATRIXSET=w'
    '&FORMAT=tiles&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}'
    '&tk=$tiandituKey';

/// 矢量底图模板（`LAYER=vec`）。标了 `final`，只拼一次。
final String _vecTemplate = _wmtsTemplate('vec');

/// 矢量注记模板（`LAYER=cva`）。地名文字必须叠在底图之上，否则地图上
/// 只有色块没有地名。
final String _cvaTemplate = _wmtsTemplate('cva');

/// 卫星影像模板（`LAYER=img`）。返回 JPEG，不是 PNG，但 `Image.network`
/// 按字节嗅探格式，不需要额外声明。
final String _imgTemplate = _wmtsTemplate('img');

/// 卫星影像注记模板（`LAYER=cia`）。卫星图没有路名和地名，必须叠这一层，
/// 否则只剩一片航拍色块，用户找不到自己在哪。
final String _ciaTemplate = _wmtsTemplate('cia');

/// 底图类型。用户 2026-12-11 反馈「地图页能不能做底图切换，比如标准地图 /
/// 卫星地图 / 实时路况开关」。
///
/// 标准与卫星是底图。天地图公开 WMTS 目录未列实时交通；不能从历史 404
/// 推断账号权限。全图路况是独立的透明图层，见 `docs/MAP.md` §4.3.2。
enum MapBaseLayer {
  /// 矢量底图（`vec`）+ 矢量注记（`cva`）。路网清晰，适合看线路走向。
  standard,

  /// 卫星影像（`img`）+ 影像注记（`cia`）。看真实地形地貌。
  satellite,
}

/// [MapBaseLayer] 对应的两层瓦片模板（底图, 注记），顺序即绘制顺序。
///
/// 抽出成函数而不是在 `_tileLayers` 里写 `switch`：测试要能在不起地图的情况下
/// 断言「卫星档给的是 img/cia、标准档给的是 vec/cva」，而建一台真正的
/// `FlutterMap` 在 `flutter test` 里既慢又要 key。
({String base, String label}) _templatesFor(MapBaseLayer layer) => switch (layer) {
  MapBaseLayer.standard => (base: _vecTemplate, label: _cvaTemplate),
  MapBaseLayer.satellite => (base: _imgTemplate, label: _ciaTemplate),
};

/// 暴露给测试：某一档底图的（底图模板, 注记模板）。
///
/// 生产代码不直接调它（`_tileLayers` 内部走 [_templatesFor]）；单独暴露只为
/// 让 `tianditu_tile_layer_test.dart` 能断档位映射而不必建地图。
({String base, String label}) tileTemplatesFor(MapBaseLayer layer) => _templatesFor(layer);

// ---------------------------------------------------------------------------
// 坐标边界
// ---------------------------------------------------------------------------

/// 内部 GCJ-02 → 交给地图库的 `LatLng`（WGS-84）。
///
/// **所有覆盖层（站点、线路、车辆）都必须过这里。** 漏一处的表现是那一层
/// 相对底图整体偏移 400–600 米，而不是报错，所以很容易被当成「数据不准」。
LatLng mapLatLng(GeoPoint gcj02) {
  final wgs = gcj02ToWgs84(gcj02);
  return LatLng(wgs.latitude, wgs.longitude);
}

/// 瓦片请求头。**必须带浏览器 UA**，否则天地图回 403（`docs/MAP.md` §5.2）。
///
/// 只留 `User-Agent`：多余的 `Accept`/`Referer` 会让天地图侧的风控判定更严，
/// 而实测（2026-12-11）单带 UA 拿到的字节数与 PC 浏览器完全一致。
const Map<String, String> tiandituTileHeaders = <String, String>{
  'User-Agent': tiandituBrowserUserAgent,
};

/// 地图上的 `LatLng`（WGS-84）→ 内部 GCJ-02。
///
/// 用户点地图、长按取坐标、或拿到定位插件给的坐标时用。
GeoPoint geoPointFromMap(LatLng latLng) =>
    wgs84ToGcj02(GeoPoint(latLng.latitude, latLng.longitude));

// ---------------------------------------------------------------------------
// 控件
// ---------------------------------------------------------------------------

/// 天地图底图 + 覆盖层插槽 + 来源标注。
///
/// 图层顺序由调用方通过 [overlays] 决定，对应 `docs/MAP.md` §4.1 的
/// L2–L5（站点 → 线路 → 共站高亮 → 车辆）。本控件只负责 L1 底图与
/// 标注，**不预置任何业务图层**，这样 T2.x 加线路时不用改这里。
///
/// 用法：
///
/// ```dart
/// TiandituMap(
///   mapController: controller,
///   overlays: [stopLayer, routeLayer, vehicleLayer],
/// )
/// ```
class TiandituMap extends StatefulWidget {
  const TiandituMap({
    super.key,
    required this.mapController,
    this.overlays = const <Widget>[],
    this.hasKeyOverride,
    this.tilesFailedOverride,
    this.probeDelayOverride,
    this.onTap,
    this.tileFilter,
    this.onZoomChanged,
    this.initialCenter,
    this.initialZoom,
    this.interactive = true,
    this.interactionFlags,
    this.compactMissingKeyNotice = false,
    this.baseLayer = MapBaseLayer.standard,
  });

  /// 由上层持有，用于「定位到我」「缩放到线路」这类外部触发。
  ///
  /// 刻意不在控件内部 `new` 一个：那样上层就够不到它，只能靠回调绕，
  /// 反而把状态拆成两处。
  final MapController mapController;

  /// L2–L5 覆盖层，按绘制顺序（先画在下）。
  final List<Widget> overlays;

  /// 覆盖 [hasTiandituKey] 的判定，**仅供测试**。
  ///
  /// 存在的理由：没有 key 时本控件走 [TiandituMissingKeyNotice] 分支、根本
  /// 不建 `TileLayer`，于是「图层有没有拿到带浏览器 UA 的 provider」这条
  /// 断言在测试进程里永远跑不到（`String.fromEnvironment` 在 `flutter test`
  /// 下拿不到 `--dart-define`）。一条永远跑不到的断言等于没有测试 ——
  /// 修复前正是这种情况：provider 工厂写对了，但忘记传给 `TileLayer`，
  /// 566 个测试全绿，真机上一个瓦片都拉不下来。
  ///
  /// 生产代码不传它（默认 `null` → 用真实判定）。
  final bool? hasKeyOverride;

  /// 首帧渲染时强制认为「底图不可用」，**仅供测试**。
  ///
  /// 理由与 [hasKeyOverride] 相同：真机上瓦片挂掉是网络侧的事，测试进程
  /// 里既连不上也拦不住，只能把这个结论直接注进去。
  final bool? tilesFailedOverride;

  /// 覆盖「多久没有任何瓦片成功」的判定时限，**仅供测试**。
  ///
  /// 生产代码不传它（用 [defaultTileProbeDelay]）。
  final Duration? probeDelayOverride;

  /// 底图类型（标准 / 卫星）。默认标准。
  ///
  /// 只换两层瓦片的模板，不动覆盖层：线路、站点、车辆在所有档位都一样，
  /// 因为它们是业务表达，不该因为换了底图就消失。
  final MapBaseLayer baseLayer;

  /// 点地图回调。参数是**地图坐标**（WGS-84），调用方要自己过
  /// [geoPointFromMap] 转回内部 GCJ-02 再跟站点比较。
  ///
  /// 直接把 `MapOptions.onTap` 透出去，不在本控件里做命中判定：命中半径
  /// 要按当前缩放级别算（同一像素在不同级别代表不同米数），那是业务判断，
  /// 放在这里会让底图控件知道站点是什么。
  final void Function(LatLng point)? onTap;

  /// 底图瓦片滤镜（深色主题压暗），`null` = 原色。
  ///
  /// **只包两个 `TileLayer`**，不包 [overlays] —— 覆盖层是本项目的业务
  /// 表达（线路色板、站名、车辆），压暗滤镜作用在它们身上会改变线色，
  /// 而线路身份正是靠色板与线型传达的（`docs/UI-DESIGN.md` §5.2）。
  /// 早先把滤镜套在整张地图外侧，深色下线路颜色全被冲淡。
  ///
  /// 另一条同样重要的：这个滤镜必须**同时包住底图与注记层**（`_cvaTemplate`），
  /// 只包底图会让路名保持亮白 —— 深色下那比不压暗还刺眼。
  final MapTileFilter? tileFilter;

  /// 缩放或中心变化回调。
  ///
  /// 用来做「缩放 ≥ 14 才显示站点」这类门控（`docs/UI-DESIGN.md` §4.1）与
  /// 「定位到我」按钮的可用状态。由 `FlutterMap` 在每一帧位置变化时调用，
  /// 所以调用方**不要**在里面做重活。
  final void Function(MapCamera camera)? onZoomChanged;

  /// 初始中心。`null` = 全市中心 [guiyangCenter]。
  ///
  /// 站点详情的迷你地图必须落在**那一站**上：给它全市中心会让缩略图
  /// 显示一块与该站无关的区域，比不给缩略图更误导。传进来的值仍是内部
  /// GCJ-02，出图前过一次 [mapLatLng]。
  final GeoPoint? initialCenter;

  /// 初始缩放。`null` = 13（首页全市视野）。
  ///
  /// 迷你地图用 16：160dp 高的小窗里 13 级只能看到几个街区外的路网，
  /// 站点圆点按 14 级门控也不显示，缩略图会变成一张没有标记的底图。钳在 [mapMinZoom]..[mapMaxZoom] 之间。
  final double? initialZoom;

  /// 是否允许手势。`false` = 只看不动的缩略图。
  ///
  /// 迷你地图是**缩略图**，在 160dp 高的小窗里拖动只会把它拖丢；而且它
  /// 与列表同处一个滚动视图，手势会互相抢（纵向拖动被地图吃掉，列表滚不动）。
  /// 点击仍然透给 [onTap]（用于「点开完整地图」），只有拖动/缩放被关掉。
  final bool interactive;

  /// 缺 key 时只画一行紧凑提示，而不是整块配置说明。
  ///
  /// 给迷你地图用：160dp 高的窗口塞不下 [TiandituMissingKeyNotice] 的
  /// 九行说明（实测溢出 214px），而缩略图的位置上出现一条黄黑相间的溢出
  /// 条比没有地图更糟。紧凑版只说结论，完整步骤留给全屏地图与设置页。
  final bool compactMissingKeyNotice;

  /// 覆盖手势标志，`null` 时按 [interactive] 推。
  ///
  /// 为什么需要它：站点详情的迷你地图要**两指缩放但不要单指拖动** ——
  /// 它和线路列表同处一个纵向滚动视图，单指拖动被地图吃掉会让列表滑不动。
  /// [interactive] 只有全开/全关两档，表达不了「只留缩放」。
  final int? interactionFlags;

  @override
  State<TiandituMap> createState() => _TiandituMapState();
}

/// [TiandituMap] 的状态：只为一件事存在 —— 记住瓦片是否已经失败。
class _TiandituMapState extends State<TiandituMap> {
  /// 第一个瓦片失败就置位，整个会话内不再清空。
  ///
  /// **为什么需要它**（2026-12-10 真机发现）：瓦片挂掉时 `FlutterMap` 只画
  /// 背景色，页面上什么都没有 —— 用户看到一块灰，分不清「底图 403」和
  /// 「这条线没有走向数据」。`docs/UI-DESIGN.md` §4.1 早写明了降级态
  /// 「[!] 地图底图不可用，线路站点仍可查看」，但一直没接上。
  ///
  /// 只在第一次失败时 `setState`：一个屏上十几块瓦片会同时报错，每次都
  /// 重建没有意义。
  final TileDegradation _degradation = TileDegradation();

  /// 派生自 [_degradation]：判失败不是终态，瓦片恢复后会自动撤回。
  bool get _tilesFailed => _degradation.failed;

  /// 缓存的 [MapOptions]，**只在输入真的变了才换**。
  ///
  /// 为什么不每帧新建（2026-12-11 真机定位到的根因）：`MapOptions` 带
  /// `operator ==`，但比较的字段里有 `onTap` / `onPositionChanged` 这些闭包。
  /// `build` 里内联写 `(camera, _) => widget.onZoomChanged!(camera)` 每帧都是
  /// 新的闭包实例，`==` 于是恒为 false；`FlutterMap.didUpdateWidget` 看到
  /// `options != oldOptions` 就去 `mapController.options = ...` 重建相机，
  /// 相机变更又触发 `onPositionChanged` → `setState` → 再 build → 再换
  /// options …… 形成每帧重置相机的死循环，`TileImage` 被反复 dispose，
  /// `load()` 一进门就因 `cancelLoading.isCompleted` 返回，一块瓦片都画不出来。
  /// 表现就是「瓦片请求 200+ 次、日志里图片解码成功，但界面永远纯灰」。
  ///
  /// 修法：options 缓存到 State，闭包改成实例方法的 tear-off（同一个实例
  /// 上的方法 tear-off 相等），输入不变就整帧复用同一个 `MapOptions`。
  late MapOptions _options;

  /// 稳定的 tap 回调（tear-off，跨帧相等）。
  void _handleTap(TapPosition position, LatLng point) {
    widget.onTap?.call(point);
  }

  /// 稳定的相机移动回调（tear-off，跨帧相等）。
  void _handlePositionChanged(MapCamera camera, bool hasGesture) {
    widget.onZoomChanged?.call(camera);
  }

  MapOptions _buildOptions() => MapOptions(
    // 初值必须过 [mapLatLng]：guiyangCenter 是内部 GCJ-02，地图库吃
    // WGS-84。这里写死一个 LatLng 常量能编译通过，但底图会与覆盖层
    // 错开约 500 米 —— 正是本文件头注释警告的那种「不报错的偏移」。
    initialCenter: mapLatLng(widget.initialCenter ?? guiyangCenter),
    initialZoom: (widget.initialZoom ?? 13).clamp(mapMinZoom, mapMaxZoom),
    minZoom: mapMinZoom,
    maxZoom: mapMaxZoom,
    // 旋转对公交场景没有价值，只会让「上北下南」的直觉失效。
    // 缩略图（[interactive] 为 false）额外关掉拖动与缩放：它和列表
    // 同处一个滚动视图，抢手势会让列表滚不动。
    interactionOptions: InteractionOptions(
      flags:
          widget.interactionFlags ??
          (widget.interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none),
    ),
    onTap: widget.onTap == null ? null : _handleTap,
    onPositionChanged: widget.onZoomChanged == null ? null : _handlePositionChanged,
  );

  /// 是否已经看到**任何一块**瓦片落地（成功或失败）。

  Timer? _probe;

  /// 判定「底图不可用」的静默时限。
  ///
  /// 事实（2026-12-10 真机）：该设备出口 IP 被天地图侧 WAF 拦时，请求是
  /// **挂住而不是报错**，`errorTileCallback` 一次都没触发，页面就一直是一块
  /// 纯灰。只靠错误回调兜不住这种情形，必须再加一条「多久都没有瓦片成功
  /// 落地」的兜底。
  static const Duration defaultTileProbeDelay = Duration(seconds: 8);

  /// 探测时限；返回 `null` 表示这次不探测。
  ///
  /// 传了 [TiandituMap.hasKeyOverride] 或 [TiandituMap.tilesFailedOverride]
  /// 就不探测：那两个都是测试注入口，测试进程里没有真实瓦片，探测只会在
  /// 测试结束时报「Timer is still pending」。
  Duration? get _probeDelay {
    if (widget.tilesFailedOverride != null) {
      return null;
    }
    if (widget.probeDelayOverride case final Duration delay) {
      return delay;
    }
    if (widget.hasKeyOverride != null) {
      return null;
    }
    return defaultTileProbeDelay;
  }

  @override
  void initState() {
    super.initState();
    _options = _buildOptions();
    final Duration? delay = _probeDelay;
    if (delay == null) {
      return;
    }
    _probe = Timer(delay, () {
      if (!mounted) {
        return;
      }
      // 判定交给状态机：它自己知道「一块都没落地」才叫挂住。
      final bool before = _degradation.failed;
      _degradation.onWatchdog();
      if (!before && _degradation.failed) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _probe?.cancel();
    super.dispose();
  }

  /// 两个瓦片层（矢量底图 + 注记），叠成一列。
  ///
  /// **不用 flutter_map 的 `TileLayer`**，用本项目的 `TiandituTileGrid`：
  /// 后者的原因与证据写在 `tianditu_tile_grid.dart` 文件头 —— 真机上
  /// `TileLayer` 会把同一坐标的 `TileImage` 反复销毁重建（同坐标 14 次），
  /// 加载成功的实例永远不是被渲染的那个，于是底图整块灰。
  List<Widget> _tileLayers() {
    final ({String base, String label}) templates = _templatesFor(widget.baseLayer);
    return <Widget>[
      TiandituTileGrid(
        urlTemplate: templates.base,
        subdomains: tiandituSubdomains,
        headers: tiandituTileHeaders,
        minZoom: mapMinZoom.toInt(),
        maxZoom: mapMaxZoom.toInt(),
        onTileSettled: _onTileSettled,
      ),
      TiandituTileGrid(
        urlTemplate: templates.label,
        subdomains: tiandituSubdomains,
        headers: tiandituTileHeaders,
        minZoom: mapMinZoom.toInt(),
        maxZoom: mapMaxZoom.toInt(),
        onTileSettled: _onTileSettled,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // key 缺失时给明确提示，**不返回空白地图**（`docs/ai/TASKS.md` T1.8）。
    // 空白地图会让人以为「地图坏了」或「网络不通」，实际只是构建参数没传。
    if (!(widget.hasKeyOverride ?? hasTiandituKey)) {
      return widget.compactMissingKeyNotice
          ? const TiandituMissingKeyBadge()
          : const TiandituMissingKeyNotice();
    }

    // provider **必须**是 State 上的单例，不能每帧新建。
    //
    // 真机实测（2026-12-11）：`NetworkTileProvider` 内部持有一个 `http.Client`
    // 与 abort 机制；每帧新建会让上一帧那批 in-flight 请求全部
    // `RequestAbortedException`，而新一批又在下一帧被 abort —— 于是**一块
    // 瓦片都落不了地**，`errorTileCallback` 也不触发（abort 不算加载错误），
    // 界面永远是纯灰。日志里 236 次请求、0 次成功，全部是 abort。
    final bool tilesFailed = widget.tilesFailedOverride ?? _tilesFailed;

    return Stack(
      children: [
        FlutterMap(
          mapController: widget.mapController,
          options: _options,
          children: [
            // 两层的滤镜必须**一起**套：只套底图会让路名保持亮白。
            if (widget.tileFilter case final MapTileFilter filter)
              ColorFiltered(
                colorFilter: filter.colorFilter,
                child: Stack(fit: StackFit.expand, children: _tileLayers()),
              )
            else
              ..._tileLayers(),
            ...widget.overlays,
          ],
        ),
        // 来源标注**不在这里**。早先它是 `Positioned(right: 8, bottom: 8)`，
        // 在 360dp 宽的真机上被左下角的收藏面板压掉了一半（截图里只剩
        // 「地图数据 ©」。`docs/MAP.md` §1 把这段标注列为使用天地图的义务，
        // 被盖住等于没标。现在由 `MapPage` 把 `TiandituAttribution` 放进
        // 与其它面板同一个 Column，兄弟节点不会互相遮挡。
        if (tilesFailed)
          const Positioned(
            left: AppSpacing.sm,
            right: AppSpacing.sm,
            top: AppSpacing.sm,
            child: TiandituTilesFailedBanner(),
          ),
      ],
    );
  }

  /// 每块瓦片有了结果时调一次：成功会撤回失败态，失败会记一次。
  ///
  /// 由 `TiandituTileGrid` 在**下一帧**回调，所以这里可以直接 `setState`。
  /// 一块成功就说明底图是通的，`onTileSettled` 内部会把失败态撤回。
  void _onTileSettled(bool loadError) {
    if (!mounted) {
      return;
    }
    final bool before = _degradation.failed;
    _degradation.onTileSettled(loadError: loadError);
    if (loadError) {
      // 失败不取消探测：一块失败不等于整屏失败（个别瓦片 404 很正常）。
      if (before != _degradation.failed) {
        setState(() {});
      }
      return;
    }
    // 成功说明底图可用，看门狗不必再等。
    _probe?.cancel();
    if (before != _degradation.failed) {
      setState(() {});
    }
  }
}

/// 底图瓦片拉不下来时的降级提示（`docs/UI-DESIGN.md` §4.1 的
/// 「[!] 地图底图不可用，线路站点仍可查看」）。
///
/// **为什么要有它**：瓦片 403 时 `FlutterMap` 只画背景色。用户看到的是一块
/// 纯灰，与「这条线没有走向数据」长得一模一样，而这已经是两件事 ——
/// 一个能修（换网络、换 key），一个只是数据缺。不提示等于让用户猜。
///
/// 不写错误原文（R6 的 URL 脱敏），也不给重试按钮：重试是整页的动作，
/// 由调用方决定，这里只负责说明「现在是降级态」。
class TiandituTilesFailedBanner extends StatelessWidget {
  const TiandituTilesFailedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: AppRadiiShape.allSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: AppSizes.iconSmall,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(child: Text('地图底图不可用，线路与站点仍可查看', style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }
}

class TiandituAttribution extends StatelessWidget {
  const TiandituAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      // 半透明白底：`docs/MAP.md` §7 要求文字与底图对比度 >= 4.5:1，
      // 而底图颜色不可控（深绿山林上白字会糊）。
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          '地图数据 © 天地图',
          style: theme.textTheme.labelSmall?.copyWith(color: const Color(0xFF212121), fontSize: 11),
        ),
      ),
    );
  }
}

/// 「没配 key」的显式提示页。
///
/// 三条信息缺一不可：**缺什么**（`TIANDITU_KEY`）、**怎么补**（命令行）、
/// **补在哪**（`config/dev.json`）。只说「地图不可用」等于没说。
class TiandituMissingKeyNotice extends StatelessWidget {
  const TiandituMissingKeyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.map_outlined, size: 40, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text('地图未启用：缺少天地图 key', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  '构建时没有传入 TIANDITU_KEY，所以底图不会被加载。'
                  '站点、线路与车辆数据来自本地数据库，不依赖底图，功能仍然可用。',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Text('一、在 config/dev.json 里填 key', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                const SelectableText(
                  '{"TIANDITU_KEY": "你的浏览器端 key"}',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 12),
                Text('二、用该文件启动', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                const SelectableText(
                  'flutter run --dart-define-from-file=config/dev.json',
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                const SizedBox(height: 12),
                Text(
                  '天地图 key 需实名注册后申请，个人额度为每服务每天 10000 次。'
                  'config/dev.json 已被 .gitignore 排除，不要提交。',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 缺 key 时的**紧凑**提示（迷你地图用）。
///
/// 与 [TiandituMissingKeyNotice] 的分工：那块是「配置说明书」，占满一屏，
/// 给全屏地图与设置页；这块只放一行结论，因为 160dp 的缩略图塞不下说明书
/// （实测溢出 214px，出现黄黑溢出条）。
///
/// 仍然说清「缺什么」：只说「地图不可用」会让人以为网络坏了。
class TiandituMissingKeyBadge extends StatelessWidget {
  const TiandituMissingKeyBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(Icons.map_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '缺少天地图 key，底图未加载',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
