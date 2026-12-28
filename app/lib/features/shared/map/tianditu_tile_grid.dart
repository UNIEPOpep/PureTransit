// 天地图瓦片格：自己按 `MapCamera` 算位置、自己摆 `Image`。
//
// ## 为什么不用 flutter_map 的 `TileLayer`
//
// 事实（2026-12-11 真机，Android 12 / HONOR BRQ-AN00，flutter_map 8.3.2
// 与 8.4.0 都一样）：`TileLayer` 里每一块瓦片的 `TileImage` 会被
// `TileImageManager` 反复销毁重建 —— 同一个坐标
// `TileCoordinate(26090, 13890, 15)` 在十几秒内 `load()` 了 14 次，
// 而 `getTilesToRender()` 返回的 `TileImage` 与真正 `load()` 成功的
// `TileImage` **实例交集为空**。结果是：图片确实下载并解码成功
// （另挂 `ImageStreamListener` 能拿到 256×256），但 `Tile` widget 绑的是
// 已被 dispose 的旧实例，listener 不再触发 `setState`，于是一块都画不出来，
// 界面只剩 `MapOptions.backgroundColor` 的灰。
//
// 已排除：网络（PC 与设备浏览器同 URL 均 200）、UA（App 内
// `NetworkImage.resolve()` 拿到 256×256）、ImageCache（live=0 不是瓶颈）、
// `MapOptions` 每帧重建（已修，`didUpdateWidget` 日志全 false）、
// `Stack(fit: StackFit.expand)` 包裹（已拆）。
//
// 因此这里**不复用**它的 `TileImage` 生命周期，只复用它的相机：
// `MapCamera.of(context)`（公开 API，相机变化时会让本 widget 重建）。
// 位置完全由相机决定、由本文件自己算，`Image` 的 element 由 Flutter 按
// `ValueKey(coordinates)` 复用 —— 不会出现「渲染的和加载的不是同一个」。

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

/// 一块瓦片在屏幕上的落点（逻辑像素，相对地图左上角）。
@immutable
class TilePlacement {
  const TilePlacement({
    required this.x,
    required this.y,
    required this.z,
    required this.left,
    required this.top,
    required this.size,
  });

  /// 瓦片列号。
  final int x;

  /// 瓦片行号。
  final int y;

  /// 瓦片层级。
  final int z;

  /// 左上角横坐标。
  final double left;

  /// 左上角纵坐标。
  final double top;

  /// 绘制边长（含小数缩放）。
  final double size;

  /// 同一坐标只有一项，用它做 key 让 `Image` 的 element 在重建时被复用。
  String get key => '$z/$x/$y';

  @override
  bool operator ==(Object other) =>
      other is TilePlacement &&
      other.x == x &&
      other.y == y &&
      other.z == z &&
      other.left == left &&
      other.top == top &&
      other.size == size;

  @override
  int get hashCode => Object.hash(x, y, z, left, top, size);

  @override
  String toString() => 'TilePlacement($z/$x/$y at $left,$top size $size)';
}

/// 算出当前相机下该画哪些瓦片、各自画在哪。
///
/// 纯函数，不碰 Flutter 的绘制，便于单测（真机上的绘制问题只能靠这层把
/// 复杂度压到最低）。
///
/// - [centerPx] 是**相机缩放级别下**地图中心的世界像素坐标
///   （`MapCamera.projectAtZoom(camera.center)`）。
/// - [zoom] 是相机的小数缩放级别；瓦片层级取 [tileZoom]。
/// - [size] 是地图视口尺寸。
/// - [tileSize] 是瓦片原始边长（天地图为 256）。
///
/// 返回顺序即绘制顺序（自上而下），不做去重 —— 同一坐标不会重复出现。
List<TilePlacement> computeTileGrid({
  required Offset centerPx,
  required Size size,
  required double zoom,
  required int tileZoom,
  int tileSize = 256,
  int buffer = 1,
}) {
  // 相机在小数级别上，每个瓦片像素被放大 [scale] 倍。
  final double scale = math.pow(2, zoom - tileZoom).toDouble();
  // 换到瓦片层级的世界像素。
  final Offset centerAtTile = centerPx / scale;
  final Offset half = Offset(size.width / 2, size.height / 2) / scale;
  final Offset topLeft = centerAtTile - half;
  final Offset bottomRight = centerAtTile + half;

  final int firstX = (topLeft.dx / tileSize).floor() - buffer;
  final int lastX = (bottomRight.dx / tileSize).floor() + buffer;
  final int firstY = (topLeft.dy / tileSize).floor() - buffer;
  final int lastY = (bottomRight.dy / tileSize).floor() + buffer;

  // 纬度方向的世界像素只覆盖 0..tileSize*2^z；越界的行没有瓦片。
  final int maxIndex = (1 << tileZoom) - 1;
  final double drawSize = tileSize * scale;

  final List<TilePlacement> out = <TilePlacement>[];
  for (int y = math.max(0, firstY); y <= math.min(maxIndex, lastY); y += 1) {
    for (int x = firstX; x <= lastX; x += 1) {
      // 经度方向循环（跨 180° 时列号会绕回来），用取模而不是丢弃。
      final int wrapped = x % (maxIndex + 1);
      final int column = wrapped < 0 ? wrapped + (maxIndex + 1) : wrapped;
      out.add(
        TilePlacement(
          x: column,
          y: y,
          z: tileZoom,
          left: x * tileSize * scale - topLeft.dx * scale,
          top: y * tileSize * scale - topLeft.dy * scale,
          size: drawSize,
        ),
      );
    }
  }
  return out;
}

/// 瓦片 URL 模板里只有 `{z}/{x}/{y}/{s}` 四个占位符。
///
/// 自己替换而不是调 flutter_map 的 `getTileUrl`：那个函数要一个
/// `TileLayer` 实例当参数，为了拼一个 URL 去造一个从不显示的图层，
/// 只会让「为什么没有瓦片」这种排查更难。
String tiandituTileUrl(
  String template,
  TilePlacement placement, {
  required List<String> subdomains,
}) {
  // 子域按坐标哈希轮转：同一块瓦片每次都是同一个子域，避免重复下载。
  final int index = (placement.x + placement.y) % subdomains.length;
  return template
      .replaceAll('{z}', '${placement.z}')
      .replaceAll('{x}', '${placement.x}')
      .replaceAll('{y}', '${placement.y}')
      .replaceAll('{s}', subdomains[index]);
}

/// 一层透明或不透明的 XYZ 瓦片。路网与底图共用相机，不共用凭证或请求头。
///
/// 必须放在 [FlutterMap] 的 `children` 里：它靠 `MapCamera.of(context)`
/// 拿到相机，并在相机变化时被重建。
class TiandituTileGrid extends StatelessWidget {
  const TiandituTileGrid({
    required this.urlTemplate,
    required this.subdomains,
    required this.headers,
    required this.minZoom,
    required this.maxZoom,
    this.buffer = 1,
    this.onTileSettled,
    super.key,
  });

  /// 带 `{z}/{x}/{y}/{s}` 的模板。
  final String urlTemplate;

  /// 子域列表（天地图为 `0`..`7`）。
  final List<String> subdomains;

  /// 仅由当前图源提供的请求头。
  final Map<String, String> headers;

  /// 静态层多预取一圈；分时图层不加载视口外的瓦片。
  final int buffer;

  /// 瓦片层级下限。
  final int minZoom;

  /// 瓦片层级上限。
  final int maxZoom;

  /// 每块瓦片有了结果（成功或失败）时回调一次。
  ///
  /// 只用来驱动「底图不可用」的判定；**不参与绘制**，所以回调里不要
  /// `setState` 本层。
  final void Function(bool loadError)? onTileSettled;

  @override
  Widget build(BuildContext context) {
    final MapCamera camera = MapCamera.of(context);
    final int tileZoom = camera.zoom.floor().clamp(minZoom, maxZoom);
    final List<TilePlacement> placements = computeTileGrid(
      centerPx: camera.projectAtZoom(camera.center),
      size: camera.nonRotatedSize,
      zoom: camera.zoom,
      tileZoom: tileZoom,
      buffer: buffer,
    );

    return Stack(
      // 只用 Positioned 子项会把 Stack 撑到父约束；这里显式铺满视口，
      // 免得父级给的约束是 unbounded 时退化成 0×0。
      fit: StackFit.expand,
      children: <Widget>[
        for (final TilePlacement placement in placements)
          Positioned(
            left: placement.left,
            top: placement.top,
            width: placement.size,
            height: placement.size,
            child: _TileImage(
              key: ValueKey<String>('${placement.key}/${urlTemplate.hashCode}'),
              url: tiandituTileUrl(urlTemplate, placement, subdomains: subdomains),
              headers: headers,
              onSettled: onTileSettled,
            ),
          ),
      ],
    );
  }
}

/// 一块瓦片图。
///
/// 用 `Image` 而不是自己管 `ui.Image`：`ImageCache` 会按 URL 去重，
/// 连续重建不会重复下载；element 靠 `ValueKey` 复用，加载完成后一定能
/// 触发重绘 —— 这正是 flutter_map 那条路径做不到的事。
class _TileImage extends StatefulWidget {
  const _TileImage({required this.url, required this.headers, this.onSettled, super.key});

  final String url;
  final Map<String, String> headers;
  final void Function(bool loadError)? onSettled;

  @override
  State<_TileImage> createState() => _TileImageState();
}

class _TileImageState extends State<_TileImage> {
  /// 每块瓦片只报一次，避免重建时把「已有结果」当成新结果反复上报。
  bool _reported = false;

  void _report({required bool loadError}) {
    if (_reported) {
      return;
    }
    _reported = true;
    final void Function(bool)? callback = widget.onSettled;
    if (callback == null) {
      return;
    }
    // 在 build/image 回调里不能 setState 上层，推到下一帧。
    WidgetsBinding.instance.addPostFrameCallback((_) => callback(loadError));
  }

  @override
  Widget build(BuildContext context) {
    return Image(
      image: NetworkImage(widget.url, headers: widget.headers),
      fit: BoxFit.fill,
      // 同一坐标换 URL（换子域）时不要闪白。
      gaplessPlayback: true,
      // 加载中就留空（下面是底图的背景色），不要画占位方块。
      frameBuilder: (BuildContext context, Widget child, int? frame, bool sync) {
        if (frame != null) {
          _report(loadError: false);
        }
        return child;
      },
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) {
        _report(loadError: true);
        return const SizedBox.shrink();
      },
    );
  }
}
