// 车辆图层。见 `docs/MAP.md` §4.1（图层栈的 L5）与 `docs/ai/TASKS.md` T1.9。
//
// 本文件只做三件事：
// 1. 把 `Vehicle` 画成 Marker（坐标经 `mapLatLng` 走 GCJ-02 → WGS-84）；
// 2. 每 15 秒刷新一次，**离开页面就停**（`VehicleRefreshController`）；
// 3. 按 `docs/DATA-CONTRACT.md` §7.2 显示数据新鲜度。
//
// **为什么不在这里 import `data/mygolbs/`**：
// 红线 R3 规定 `features/` 不得依赖 `data/` 的具体实现。所以本文件只认
// `VehicleFetcher` 这个函数类型，真正的 `MygolbsClient` 由组合根（页面层）
// 注入。这样测试可以注入一个立即返回的假 fetcher，不需要网络也不需要 dio。
//
// **为什么车辆坐标不走 `core/coord/` 的转换**：
// 上游坐标已是 GCJ-02（`DATA-CONTRACT.md` §6.1，实测中位偏差 11.57 m），
// `Vehicle.position` 原样透传。这里唯一的转换是「内部 GCJ-02 → 天地图请求
// 的 WGS-84」，由 `mapLatLng` 完成（`MAP.md` §2.2 的第二层）。
// 若整层出现约 50–230 米量级的同向偏移，说明有人在这里多转了一次。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../../core/coord/gcj02.dart';

import '../../../../core/error/error_codes.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/net/rate_limiter.dart';
import '../../../../core/time/clock.dart';
import '../../../../domain/entities/realtime_result.dart';
import '../../../../domain/entities/road_traffic.dart';
import '../../../../domain/entities/vehicle.dart';
import '../../../../domain/policies/vehicle_motion.dart';
import '../../refresh/refresh_scheduler.dart';
import '../tianditu_tile_layer.dart';

/// 拉一次实时车辆。由组合根注入 `MygolbsClient.fetchRealtimeVehicles` 的偏函数。
typedef VehicleFetcher = Future<RealtimeResult> Function();

/// 刷新间隔。`docs/ai/TASKS.md` T1.9 规定 15 秒。
///
/// 不再调小的理由：上游是共享接口，1 秒级轮询既不礼貌也会自己撞限流
/// （`RateLimiter` 默认 1 req/s、突发 3）。15 秒已足够覆盖公交 300–600 米
/// 的站距 —— 市区平均车速下，15 秒约走 100–200 米。
const Duration vehicleRefreshInterval = Duration(seconds: 15);

/// 新鲜度分档。严格对应 `docs/DATA-CONTRACT.md` §7.2 的四行表格。
enum DataFreshness {
  /// ≤ 30 s：正常。
  fresh,

  /// 30–90 s：标注「稍旧」。
  slightlyStale,

  /// > 90 s：标注「数据较旧」**并显示具体时间**。
  stale,

  /// > 5 min：视为过期，**不展示为实时**。
  expired,
}

/// 新鲜度阈值。集中成常量便于测试与文案对齐表格。
const Duration freshnessFreshLimit = Duration(seconds: 30);
const Duration freshnessStaleLimit = Duration(seconds: 90);
const Duration freshnessExpiredLimit = Duration(minutes: 5);

/// 按数据龄分档。
///
/// 负数（`observedAt` 在未来，通常是设备时钟被调回）当 [DataFreshness.fresh]
/// 处理，而不是当成「负的新鲜」：真按负数走，`elapsed > 90s` 之类的判断会
/// 全部落空，最后落到「过期」分支，反而把最新数据标成最旧。
DataFreshness classifyFreshness(Duration age) {
  if (age <= freshnessFreshLimit) {
    return DataFreshness.fresh;
  }
  if (age <= freshnessStaleLimit) {
    return DataFreshness.slightlyStale;
  }
  if (age <= freshnessExpiredLimit) {
    return DataFreshness.stale;
  }
  return DataFreshness.expired;
}

/// 该车的数据龄。用 `Vehicle.observedAt`（上游 `_recTime`）而不是本地拉取时间。
Duration vehicleAge(Vehicle vehicle, DateTime now) => now.difference(vehicle.observedAt);

/// 新鲜度短标签，用于单车的角标。
String freshnessShortLabel(Duration age) {
  switch (classifyFreshness(age)) {
    case DataFreshness.fresh:
      return '实时';
    case DataFreshness.slightlyStale:
      return '稍旧';
    case DataFreshness.stale:
    case DataFreshness.expired:
      return '较旧';
  }
}

/// 整体新鲜度文案（顶部横幅）。`docs/DATA-CONTRACT.md` §7.2 要求
/// 「> 90 s」时必须给出**具体时间**，所以这里带 `hh:mm:ss`。
String freshnessBannerText(Duration age, DateTime newestObservedAt) {
  final clock = _hhmmss(newestObservedAt);
  switch (classifyFreshness(age)) {
    case DataFreshness.fresh:
      return '实时更新（$clock）';
    case DataFreshness.slightlyStale:
      return '数据稍旧（$clock）';
    case DataFreshness.stale:
      return '数据较旧，最后更新 $clock';
    case DataFreshness.expired:
      // §7.2 最后一行：视为过期，**不展示为实时**。
      return '数据已过期（最后更新 $clock），请下拉刷新';
  }
}

/// 车辆状态文案。`statusType` 除 `"0"`/`"2"` 外一律「状态未知」，
/// 且**保留上游原值**供调试（`DATA-CONTRACT.md` §2.4.2）。
String vehicleStatusLabel(Vehicle vehicle) {
  switch (vehicle.status) {
    case VehicleStatus.arrived:
      return '已到站';
    case VehicleStatus.moving:
      return '行驶中';
    case VehicleStatus.unknown:
      return '状态未知';
  }
}

String _hhmmss(DateTime value) {
  final local = value.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final ss = local.second.toString().padLeft(2, '0');
  return '$hh:$mm:$ss';
}

/// 刷新控制器：持有定时器与最近一次结果。
///
/// 用 `ChangeNotifier` 而不是 `StatefulWidget` 内部状态，是因为
/// 「15 秒刷新」这件事的生命周期应当由页面持有，而不是由某个 Marker
/// 容器的 `State` 顺手持有 —— 后者一旦因为 `key` 变化被重建，
/// 定时器就会重复叠加，变成 2 个、4 个并行请求。
final class VehicleRefreshController extends ChangeNotifier {
  VehicleRefreshController({
    required VehicleFetcher fetch,
    this.interval = vehicleRefreshInterval,
    Clock? clock,
    DateTime Function()? clockNow,
    PageVisibility? visibility,
  }) : _fetch = fetch,
       _visibility = visibility,
       _clockNow = clockNow ?? clock?.now ?? DateTime.now {
    _visibility?.addListener(_onVisibility);
  }

  final VehicleFetcher _fetch;
  final PageVisibility? _visibility;
  RequestScope _scope = RequestScope();
  bool _started = false;

  /// 读「现在」。测试用 `FakeClock` 或固定时刻注入，生产走 `DateTime.now()`。
  ///
  /// 存在两个入口（`Clock` 与纯函数）是因为本文件历史上不依赖 `core/time/`，
  /// 保留 `clockNow` 让已有测试与调用方不必改动。
  final DateTime Function() _clockNow;

  /// 刷新间隔，默认 [vehicleRefreshInterval]。
  final Duration interval;

  Timer? _timer;
  bool _disposed = false;
  bool _inFlight = false;

  RealtimeResult? _lastResult;

  /// 当前这一轮的成功快照（补间的终点）。
  VehicleSnapshot? _currentSnapshot;

  /// 上一轮成功快照（补间的起点）。**只在成功时推进** —— 失败的一轮没有
  /// 坐标，若拿它当起点会把车往回拉。
  VehicleSnapshot? _previousSnapshot;

  /// 最近一次成功拿到车辆的时间（本地时钟）。仅用于「多久没刷新成功」，
  /// **不参与新鲜度判断**（新鲜度用 `Vehicle.observedAt`）。
  DateTime? _lastFetchedAt;

  /// 端点未生成等**配置问题**的说明。与网络错误分开显示，见 R2。
  String? _configProblem;

  /// 最近一次结果。[RealtimeResult] 三态，`null` 表示还没拉过。
  RealtimeResult? get lastResult => _lastResult;

  DateTime? get lastFetchedAt => _lastFetchedAt;

  /// 配置问题（端点未生成）。非 null 时 UI 应显示这条而不是「网络失败」。
  String? get configProblem => _configProblem;

  /// 是否有请求在飞。
  bool get isRefreshing => _inFlight;

  /// 是否正在定时。
  bool get isRunning => _timer != null;

  /// 当前车辆列表（可能为空）。
  List<Vehicle> get vehicles {
    final result = _lastResult;
    if (result is RealtimeSuccess) {
      return result.vehicles;
    }
    return const <Vehicle>[];
  }

  /// 当前逐路段路况。`null` = 这一轮没拿到（或已过期）。
  ///
  /// 与 [vehicles] **同生命周期**：失败/unavailable 时一起变成 null，
  /// 因为 10 分钟前的拥堵色和 10 分钟前的位置一样过期
  /// （`docs/DATA-CONTRACT.md` §2.4.6 规则②：没有路况不是畅通）。
  RoadTrafficSegments? get traffic {
    final result = _lastResult;
    if (result is RealtimeSuccess) {
      return result.traffic;
    }
    return null;
  }

  /// 这一轮数据的观测时刻（上游 `_n` 的最大值）。没有成功结果时为 `null`。
  DateTime? get observedAt => _currentSnapshot?.observedAt;

  /// 当前车辆该画在哪（含两轮之间的插值）。
  ///
  /// [now] 由图层每帧传入。返回空列表的时机与 [vehicles] 一致。
  List<VehicleMotion> motionsAt(DateTime now) {
    final result = _lastResult;
    if (result is! RealtimeSuccess) {
      return const <VehicleMotion>[];
    }
    final current = _currentSnapshot;
    if (current == null) {
      return const <VehicleMotion>[];
    }
    return interpolateVehicles(
      previous: _previousSnapshot,
      current: current,
      now: now,
      maxAge: interval,
    );
  }

  /// 开始定时。**幂等**：重复调用不会叠加定时器。
  void start() {
    if (_disposed || _started) return;
    _started = true;
    _onVisibility();
  }

  void _onVisibility() {
    if (_disposed || !_started) return;
    if (_visibility?.isVisible == false) {
      _pause();
      return;
    }
    _timer = Timer.periodic(interval, (_) => unawaited(refreshNow()));
    final last = _lastFetchedAt;
    if (_visibility?.resumed == true || last == null || _clockNow().difference(last) >= interval) {
      unawaited(refreshNow());
    }
  }

  /// 停止定时。可重复调用。
  void stop() {
    _started = false;
    _pause();
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    _scope.cancel();
    _scope = RequestScope();
  }

  /// 立刻拉一次。返回后 `lastResult` 已更新。
  ///
  /// 不抛异常：`RateLimiter` 冷却抛出的 `Failure` 会被折成
  /// [RealtimeError]，与网络失败同样待遇；`EndpointVault` 未生成抛出的
  /// `StateError` 折成 [configProblem]（**不伪装成网络错误**，R2）。
  Future<void> refreshNow() async {
    if (_disposed || _visibility?.isVisible == false || _inFlight) {
      return;
    }
    final scope = _scope;
    _inFlight = true;
    notifyListeners();
    try {
      final result = await scope.run(_fetch);
      if (_disposed || scope != _scope || result == null) {
        return;
      }
      if (result is RealtimeSuccess) {
        final VehicleSnapshot? snapshot = VehicleSnapshot.fromVehicles(
          result.vehicles,
          receivedAt: _clockNow(),
        );
        if (snapshot != null) {
          // 上一轮的当前快照变成这一轮的起点。
          _previousSnapshot = _currentSnapshot;
          _currentSnapshot = snapshot;
        }
      }
      _lastResult = result;
      _lastFetchedAt = _clockNow();
      _configProblem = null;
    } on Failure catch (failure) {
      if (_disposed || scope != _scope) {
        return;
      }
      // 冷却中或输入非法：仍然是一个有意义的「结果」，交给 UI 展示文案。
      _lastResult = RealtimeError(failure);
    } on StateError catch (error) {
      if (_disposed || scope != _scope) {
        return;
      }
      // 端点未生成 —— 构建问题，不是网络问题（`AGENTS.md` R2）。
      _configProblem = error.message;
      _lastResult = null;
    } finally {
      if (!_disposed) {
        _inFlight = false;
        if (scope != _scope && isRunning) {
          unawaited(refreshNow());
        } else {
          notifyListeners();
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _visibility?.removeListener(_onVisibility);
    stop();
    super.dispose();
  }
}

/// L5 车辆层。放进 `FlutterMap.children` 里。
///
/// 对比线路共用同一时刻和避让空间，不能每条线各自排版。
class VehicleLayerGroup extends StatelessWidget {
  const VehicleLayerGroup({required this.layers, super.key});

  final List<VehicleLayer> layers;

  @override
  Widget build(BuildContext context) => _AnimatingVehicleLayer(
    builder: (context, current) {
      final layout = _LabelLayout(MapCamera.of(context));
      final frames = [for (final layer in layers) layer._project(current, layout)];
      return Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < layers.length; i++) layers[i]._atFrame(current, layout, frames[i]),
        ],
      );
    },
  );
}

/// 地图不允许旋转。按屏幕逻辑像素分配气泡位置，车图标和经纬度始终不动。
typedef _ProjectedVehicle = ({Vehicle vehicle, LatLng point, Offset anchor});

class _LabelLayout {
  _LabelLayout(this.camera) {
    // TransitMapView 的署名占左下半幅，右下为路况和底图按钮。
    // 给文字预留边距；不能靠隐藏署名来腾位置。
    final size = camera.nonRotatedSize;
    _occupied.add(Rect.fromLTWH(0, size.height - 58, size.width / 2, 58));
    _occupied.add(Rect.fromLTWH(size.width - 110, size.height - 246, 110, 246));
  }
  final MapCamera camera;
  final _occupied = <Rect>[];

  void reserveIcon(Offset center) {
    _occupied.add(Rect.fromCenter(center: center, width: 18, height: 18));
  }

  Offset place(Offset point, double width, double height) {
    final viewport = Offset.zero & camera.nonRotatedSize;
    if (!viewport.contains(point) || viewport.width < width || viewport.height < 23) {
      return Offset.zero;
    }
    final origin = point - Offset(width / 2, height / 2);
    final left = origin.dx.clamp(0.0, viewport.width - width);
    final top = origin.dy.clamp(0.0, viewport.height - 23);
    // 优先贴近原车；向下时跳过原图标。极密视口不隐藏车辆或改变地理位置。
    for (var row = 0; row <= 9; row++) {
      for (final dy in [
        if (row == 0) 0.0 else ...[-26.0 * row, 26.0 * row + 18],
      ]) {
        for (final dx in [0.0, -width / 2 - 11, width / 2 + 11, -width - 3, width + 3]) {
          final candidate = Rect.fromLTWH(
            (left + dx).clamp(0.0, viewport.width - width),
            top + dy,
            width,
            23,
          );
          if (candidate.top < 0 ||
              candidate.bottom > viewport.height ||
              _occupied.any(candidate.overlaps)) {
            continue;
          }
          _occupied.add(candidate.inflate(2));
          return candidate.topLeft - origin;
        }
      }
    }
    return Offset.zero;
  }
}

/// 只画有坐标的车 —— `Vehicle.position` 是必填字段，解析阶段已经把
/// 「缺坐标」挡在外面（`docs/DATA-CONTRACT.md` §7.3：「车辆坐标缺失 →
/// 不画该车」）。所以这里不会出现 `null` 坐标的点。
class VehicleLayer extends StatelessWidget {
  const VehicleLayer({
    super.key,
    required this.controller,
    this.now,
    this.markerSize = const Size(64, 44),
    this.tint,
    this.routeName,
  }) : _frame = null;

  VehicleLayer._atFrameSource(VehicleLayer source, DateTime time, List<Marker> markers)
    : controller = source.controller,
      markerSize = source.markerSize,
      tint = source.tint,
      routeName = source.routeName,
      now = time,
      _frame = markers,
      super(key: source.key);

  final List<Marker>? _frame;
  final VehicleRefreshController controller;

  /// 供测试注入的「现在」。生产环境走 `DateTime.now()`。
  final DateTime? now;

  final Size markerSize;

  /// 车辆标记的主色。`null` = 单线路页面的默认蓝。
  ///
  /// 对比地图上同时跑着 2–5 条线，一个颜色会让用户读不出「这辆车是哪条线的」
  /// （用户 2026-12-18：「记得做不同线路的车辆标识区分」）。传这条线的线路色，
  /// 标记与线路同色，一眼能对上。
  final Color? tint;

  /// 线路名。非空时写进气泡与读屏，让标记自己说明归属。
  final String? routeName;

  @override
  Widget build(BuildContext context) {
    if (_frame case final markers?) return MarkerLayer(markers: markers);
    if (now case final time?) return _buildAt(context, time);
    // 两轮数据之间按上游观测时刻补间，让车「开过去」而不是闪现。
    // 用 `Ticker` 而不是 `Timer`：每帧一次，且页面不可见时 Flutter 自动暂停，
    // 不会在后台白烧 CPU。
    return _AnimatingVehicleLayer(builder: _buildAt);
  }

  Widget _buildAt(BuildContext context, DateTime current) {
    final layout = _LabelLayout(MapCamera.of(context));
    return MarkerLayer(markers: _markers(current, layout, _project(current, layout)));
  }

  VehicleLayer _atFrame(DateTime time, _LabelLayout layout, List<_ProjectedVehicle> frame) =>
      VehicleLayer._atFrameSource(this, time, _markers(time, layout, frame));

  // 先为所有方向的车图标留位，再排文字，避免先画的标签遮住后来的车。
  List<_ProjectedVehicle> _project(DateTime current, _LabelLayout layout) {
    final frame = <_ProjectedVehicle>[];
    final bounds = Offset.zero & layout.camera.nonRotatedSize;
    for (final motion in controller.motionsAt(current)) {
      final point = mapLatLng(GeoPoint(motion.latitude, motion.longitude));
      final anchor = layout.camera.getOffsetFromOrigin(point);
      if (!bounds.contains(anchor)) continue;
      layout.reserveIcon(anchor + Offset(0, 33 - markerSize.height / 2));
      frame.add((vehicle: motion.vehicle, point: point, anchor: anchor));
    }
    return frame;
  }

  List<Marker> _markers(DateTime current, _LabelLayout layout, List<_ProjectedVehicle> frame) {
    final width = routeName == null ? markerSize.width : 100.0;
    final markers = <Marker>[];
    for (final item in frame) {
      final offset = layout.place(item.anchor, width, markerSize.height);
      final expired = classifyFreshness(vehicleAge(item.vehicle, current)) == DataFreshness.expired;
      final color = expired ? const Color(0xFF757575) : tint ?? const Color(0xFF1E88E5);
      final icon = Offset(0, 33 - markerSize.height / 2);
      // 让命中框跟随气泡，不只平移绘制结果。车图标仍在原始地图锚点。
      final label = offset + Offset(0, 11.5 - markerSize.height / 2);
      markers.add(
        Marker(
          point: item.point,
          width: 16,
          height: 16,
          alignment: Alignment(0, icon.dy / 8),
          child: CustomPaint(
            painter: offset == Offset.zero ? null : _Leader(label - icon, color),
            child: Icon(Icons.directions_bus, size: 16, color: color),
          ),
        ),
      );
      markers.add(
        Marker(
          point: item.point,
          width: width,
          height: 23,
          alignment: Alignment(2 * label.dx / width, 2 * label.dy / 23),
          child: _VehicleMarker(
            vehicle: item.vehicle,
            expired: expired,
            tint: tint,
            routeName: routeName,
          ),
        ),
      );
    }
    return markers;
  }
}

class _Leader extends CustomPainter {
  const _Leader(this.delta, this.color);
  final Offset delta;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final start = size.center(Offset.zero);
    canvas.drawLine(
      start,
      start + delta,
      Paint()
        ..color = color
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_Leader oldDelegate) =>
      oldDelegate.delta != delta || oldDelegate.color != color;
}

/// 每帧重建一次车辆层。只在补间窗口内有实际变化，`t` 到 1 后位置恒定。
class _AnimatingVehicleLayer extends StatefulWidget {
  const _AnimatingVehicleLayer({required this.builder});
  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<_AnimatingVehicleLayer> createState() => _AnimatingVehicleLayerState();
}

class _AnimatingVehicleLayerState extends State<_AnimatingVehicleLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  DateTime _frameAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((Duration _) {
      final DateTime next = DateTime.now();
      if (!mounted) {
        return;
      }
      setState(() => _frameAt = next);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _frameAt);
}

/// 单车 Marker。过期的车画成灰底空心圈，**不冒充实时**（§7.2 最后一行）。
class _VehicleMarker extends StatelessWidget {
  const _VehicleMarker({required this.vehicle, required this.expired, this.tint, this.routeName});

  final Vehicle vehicle;
  final bool expired;

  /// 线路色。`null` = 默认蓝（单线路页）。
  final Color? tint;

  /// 线路名。非空时气泡与读屏里写明「哪条线的车」。
  final String? routeName;

  @override
  Widget build(BuildContext context) {
    final Color live = tint ?? const Color(0xFF1E88E5);
    final background = expired ? const Color(0xFF9E9E9E) : live;
    final foreground = ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : Colors.black;
    final String prefix = routeName == null ? '' : '$routeName ';

    return Tooltip(
      message:
          '$prefix${vehicle.busNumber} · ${vehicleStatusLabel(vehicle)}'
          '${vehicle.distanceToNextStopMeters == null ? '' : ' · 距站 ${vehicle.distanceToNextStopMeters!.round()} 米'}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white, width: 1.5),
          // 过期车不发光：视觉上就不该抢「实时」的注意力。
          boxShadow: expired
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
        ),
        child: SizedBox(
          height: 16,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$prefix${vehicle.busNumber}',
              maxLines: 1,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: foreground, fontWeight: FontWeight.w600, height: 1.2),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶部状态横幅：新鲜度 + 车辆数 + 失败文案。
///
/// 文案分三路，因为三件事的处置完全不同（`docs/ERRORS.md` §3 的分组逻辑）：
/// - 有车 → 新鲜度；
/// - [RealtimeUnavailable] → 「该线路暂无实时数据」（**不是错误**，info）；
/// - [RealtimeError] / [VehicleRefreshController.configProblem] → 真的出问题了。
class VehicleStatusBanner extends StatelessWidget {
  const VehicleStatusBanner({super.key, required this.controller, this.now});

  final VehicleRefreshController controller;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final (text, color) = _describe();
        return Material(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(text, style: TextStyle(color: color, fontSize: 12)),
          ),
        );
      },
    );
  }

  (String, Color) _describe() {
    final problem = controller.configProblem;
    if (problem != null) {
      // 端点未生成属构建配置缺失，用警示色但与「网络失败」文案区分。
      return ('端点尚未生成：$problem', const Color(0xFFFFCC80));
    }

    final result = controller.lastResult;
    switch (result) {
      case null:
        return ('正在获取…', Colors.white70);
      case RealtimeUnavailable():
        // 落在这里的是「正常但没车」，`docs/ERRORS.md:85` 明确不许当错误。
        return ('该线路暂无实时数据（可能尚未发车或已收班）', Colors.white70);
      case RealtimeError(:final failure):
        return (_errorText(failure), const Color(0xFFFFAB91));
      case RealtimeSuccess(:final vehicles):
        if (vehicles.isEmpty) {
          // 空列表仍是 success（`classify_realtime.dart` 只看 list 键在不在），
          // 文案与 unavailable 区分：数据源给了列表，只是里面没车。
          return ('暂未获取到车辆', Colors.white70);
        }
        final current = now ?? DateTime.now();
        // 新鲜度按**车队里最新的一辆**算，因为整体横幅要回答
        // 「这份数据有多新」，而不是「最旧那辆有多旧」。
        var newest = vehicles.first.observedAt;
        for (final vehicle in vehicles) {
          if (vehicle.observedAt.isAfter(newest)) {
            newest = vehicle.observedAt;
          }
        }
        final age = current.difference(newest);
        return (
          '${vehicles.length} 辆车 · ${freshnessBannerText(age, newest)}',
          classifyFreshness(age) == DataFreshness.expired ? const Color(0xFFFFCC80) : Colors.white,
        );
    }
  }

  String _errorText(Failure failure) {
    // 只拼 `message` 与 `hint`：两者都不含 `raw`（`Failure` 构造器已
    // 强制 `redact`，且 `toString` 刻意不输出 raw），可安全上屏（R6）。
    final hint = failure.hint;
    if (hint == null || hint.isEmpty) {
      return failure.message;
    }
    return '${failure.message}：$hint';
  }
}

/// 供页面判断「要不要显示重试按钮」。
///
/// 只有可重试的失败才给按钮 —— 给一个注定失败的按钮比不给更糟
/// （`docs/ERRORS.md` §3 的 `retryable` 列）。
bool shouldOfferRetry(RealtimeResult? result) {
  if (result is RealtimeError) {
    return result.failure.retryable && result.failure.code != ErrorCodes.upstreamDenied.code;
  }
  return false;
}
