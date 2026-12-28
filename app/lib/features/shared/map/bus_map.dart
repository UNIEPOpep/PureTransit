/// 地图复合组件。`docs/UI-DESIGN.md` §6.4。
///
/// 它把三件与业务无关、但每个用地图的页面都要做的事收在一处：
///
/// 1. **叠层顺序与底部留白**：地铁/公交类页面的浮层（底部操作胶囊、收藏 peek
///    面板）会盖住地图下缘，`bottomInset` 让「定位到我」按钮落在这块留白之上，
///    而不是压在面板底下。
/// 2. **深色瓦片滤镜**：天地图只给浅色瓦片，深色主题下用
///    [MapTileFilter] 压暗（`§5.2` 末段）。滤镜由 [TiandituMap.tileFilter]
///    施加，**只包两个瓦片层**：必须同时盖住底图与注记层（只压底图会让路名
///    保持刺眼的亮白），但**不得**盖住业务覆盖层（线路色板一被压暗就分不清
///    1 路和 2 路）。这两条边界在 `map_page_dark_tiles_test.dart` 里各有一条断言。
/// 3. **图层顺序**：先画线、再画共站、最后画车辆 —— 车辆必须压在最上层，
///    否则会被 14dp 的共线段吃掉。
///
/// 它**不认识** `RouteDirection` / `Vehicle` 这些实体（那是各 layer 的事），
/// 只接受已经排好序的 `layers`。这样 BusMap 能在 golden 里用几个色块摆出来。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../design_system/tokens/map_tile_filter.dart';
import '../../../design_system/theme/theme_context.dart';
import 'tianditu_tile_layer.dart';

/// 地图复合组件。
class BusMap extends StatelessWidget {
  const BusMap({
    required this.mapController,
    this.layers = const <Widget>[],
    this.bottomInset = 0,
    this.tileFilter,
    this.onTap,
    this.showAttribution = true,
    super.key,
  });

  /// 地图控制器，由上层持有（理由见 [TiandituMap.mapController]）。
  final MapController mapController;

  /// 覆盖层，按绘制顺序，**先画在下**。
  final List<Widget> layers;

  /// 底部留白（dp）。浮层高度从这里传进来，组件自己不去猜。
  final double bottomInset;

  /// 深色滤镜。`null` = 不滤镜（浅色主题正常走这里）。
  final MapTileFilter? tileFilter;

  /// 点地图回调，坐标是 WGS-84，调用方需过 `geoPointFromMap`。
  final void Function(LatLng point)? onTap;

  /// 是否显示来源标注。默认显示：`docs/MAP.md` §1 把它列为使用天地图的义务，
  /// 只有「地图在页面里只是缩略图、旁边已有完整标注」这种极端情况才关。
  final bool showAttribution;

  @override
  Widget build(BuildContext context) {
    final Widget map = TiandituMap(
      mapController: mapController,
      overlays: layers,
      onTap: onTap,
      tileFilter: tileFilter,
    );

    // 滤镜**不再**在这里套：它已经下沉到 `TiandituMap.tileFilter`，
    // 只包两个瓦片层。早先在外侧套一层会把业务覆盖层（线路色板、站名）
    // 一起压暗 —— 而线路身份正是靠色板与线型表达的（§5.2）。
    if (!showAttribution) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: map,
      );
    }

    return Stack(
      children: <Widget>[
        Positioned.fill(child: map),
        // 标注放在左下，但抬到 bottomInset 之上，避免被浮层压住
        // （`docs/MAP.md` §1：被盖住等于没标）。
        Positioned(left: 0, bottom: bottomInset + 4, child: const TiandituAttribution()),
      ],
    );
  }
}

/// 深色主题该用哪套滤镜。
///
/// 默认 [MapTileFilter.nightBlend]，2026-12-04 在模拟器上用真机像素量过：
/// 地图平均亮度 184（dim15）→ 58.8，与深色面板底（45）同一水平。
/// [darkPreset] 由设置页（`DarkMapFilterController`）选定后经组合根传下来；
/// 为 `null` 时仍用 [MapTileFilter.nightBlend]（首帧、测试、或还没读过偏好）。
MapTileFilter? mapTileFilterFor(BuildContext context, {MapTileFilter? darkPreset}) =>
    context.isDark ? (darkPreset ?? MapTileFilter.nightBlend) : null;
