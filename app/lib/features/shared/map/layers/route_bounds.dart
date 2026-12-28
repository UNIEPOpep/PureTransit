// 计算「把相机移到这条线路该看哪里」的坐标集合。
//
// 为什么单独成文件：`MapPage` 里那一步（选中线路后 `fitCamera`）在
// widget 测试里没法观察 —— `MapController` 在 `FlutterMap` 尚未完成首次
// 布局时不可用，测试里断言不到相机真正移动。把「给定线路列表，该框哪些
// 点」这一步抽成纯函数后，它可以被 `package:test` 直接覆盖（不 import
// flutter 之外的东西，也不需要真实地图）。
//
// 剩下的「调用 fitCamera」这一步由真机截图验收（2026-11-16：
// 搜 3 路 → 点上行 → 地图移到 3 路沿线）。
library;

import 'package:latlong2/latlong.dart';

import '../../../../domain/entities/route_direction.dart';
import '../../../../domain/entities/stop.dart';
import '../tianditu_tile_layer.dart';

/// 选中线路所有站点的地图坐标（WGS-84，已过 [mapLatLng]）。
///
/// 空列表的含义分两种，都必须如实表达（AGENTS.md R2）：
/// - 没有任何线路被选中 → 无从框定，调用方保持当前视野；
/// - 选中了但站序为空（静态包缺站表）→ 同样不能猜一个中心，
///   画不出线的原因是「没有站」，不是「没有选中」。
List<LatLng> selectionBoundsPoints(List<RouteDirection> routes) => <LatLng>[
  for (final RouteDirection route in routes)
    for (final Stop stop in route.stops) mapLatLng(stop.position),
];
