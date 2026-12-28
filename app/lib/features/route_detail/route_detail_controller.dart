// 线路详情页的状态机（`docs/UI-DESIGN.md` §4.2）。
//
// 为什么单独一个控制器而不是把状态塞进 `State`：
// 1. **刷新节奏有硬约束**。详情页每个周期要发两次请求（候车站 ETA + 本方向
//    车辆，串行），周期 15 秒（`docs/UI-DESIGN.md` §3.1）。手写
//    `Timer.periodic` 会绕过 `RefreshScheduler` 的失败退避、可见性停表和
//    手动刷新去重 —— `AGENTS.md` §8.2 明确禁止手拼轮询。
// 2. **可测**。ETA 与车辆的到达顺序、失败先后、换站竞态都在这里用假仓储
//    驱动，不需要真机也不需要网络（R4）。
//
// 本文件不 import `data/`（R3）：ETA 走 `GetEtaForStops` 用例，车辆走
// 组合根注入的 `VehicleFetcher` 回调，拿不到上游客户端。

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/error/failure.dart';
import '../../core/net/rate_limiter.dart';
import '../../core/time/clock.dart';
import '../../domain/entities/realtime_result.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/entities/metro_link.dart';
import '../../domain/entities/road_traffic.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/policies/service_window.dart';
import '../../domain/entities/stop.dart';
import '../../domain/entities/stop_eta.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/policies/stop_transfers.dart';
import '../../domain/usecases/get_eta_for_stops.dart';
import '../shared/map/layers/vehicle_layer.dart' show VehicleFetcher;
import '../shared/refresh/refresh_policy.dart';
import '../shared/refresh/refresh_scheduler.dart';
import '../shared/route/rail_model.dart';

/// 换站追赶的最大次数。连续换 3 次站还不收敛说明有别的问题，交给下个周期。
///
/// 3 而不是无限：每追一次都是一个真实请求，无限循环会变成用户狂点时的请求风暴。
const int maxStationCatchUp = 3;

/// 「同站其它线路」块最多取几条线路的实时 ETA（用户 2026-12-13 第 5 条）。
///
/// 候车站常在走廊上（同站 5–8 条线很常见），全部拉实时会把一个周期从 2 个
/// 请求放大到 8–10 个 —— `RateLimiter` 1 req/s 下要占掉大半个周期。4 条是
/// 掌上公交在这块实际显示的密度，超过的线路仍列出（可点进详情页看），只是
/// 不给实时分钟数。
const int maxSameStationEtaRoutes = 4;

/// 同站其它线路 ETA 的独立刷新节奏。
///
/// 比主周期的 15 秒长：这一块是辅助信息，而每多一条线路就多一个请求，
/// 上游限流只有 1 请求/秒（`docs/ARCHITECTURE.md` §4.3）。辅助信息占掉
/// 一半以上的配额，正是用户实测「刷新太慢」的直接原因。
const Duration sameStationEtaTtl = Duration(seconds: 45);

/// 按候车站解析「同站其它线路」。返回 `null` = 宿主没有换乘索引（不知道），
/// 空列表 = 确认没有其它线路（R2：两义不得混）。
typedef SameStationRoutesResolver = List<SameStationRoute>? Function(Stop boarding);

/// `_loadEta` 的返回值。三个状态必须是三种类型，不能用 `null` 兼表两义
/// （「没给站」与「这站不在方向里」的 UI 文案完全不同）。
final class _EtaLoad {
  const _EtaLoad.ok(this.eta) : failure = null, missing = false;
  const _EtaLoad.missingStation() : eta = null, failure = null, missing = true;
  const _EtaLoad.failed(Failure this.failure) : eta = null, missing = false;

  final StopEta? eta;
  final Failure? failure;
  final bool missing;
}

/// 线路详情页的状态机。
///
/// 常规周期先取候车站 ETA、再取本方向车辆。期间换站可复用在途车辆请求，
/// 不必等它回包才查新站。所有请求仍经过全局令牌桶。
final class RouteDetailController extends ChangeNotifier {
  RouteDetailController({
    required this.direction,
    required GetEtaForStops getEtaForStops,
    required VehicleFetcher fetchVehicles,
    int? initialStationIndex,
    Map<int, List<MetroLink>> metroLinks = const <int, List<MetroLink>>{},
    SameStationRoutesResolver? sameStationResolver,
    PageVisibility? visibility,
    Clock clock = const SystemClock(),
    math.Random? random,
    RefreshPolicy? policy,
  }) : _getEtaForStops = getEtaForStops,
       _fetchVehicles = fetchVehicles,
       _metroLinks = metroLinks,
       _sameStationResolver = sameStationResolver,
       _clock = clock,
       _visibility = visibility ?? MutablePageVisibility(),
       _boardingIndex = _validIndex(initialStationIndex, direction.stops.length) {
    _scheduler = RefreshScheduler(
      task: _refresh,
      scene: RefreshScene.routeDetail,
      visibility: _visibility,
      clock: clock,
      random: random,
      policy: policy,
    )..addListener(_onSchedulerChanged);
  }

  /// 本页展示的线路方向。换向由路由重建整个页面，不在控制器里改。
  final RouteDirection direction;

  final GetEtaForStops _getEtaForStops;
  final VehicleFetcher _fetchVehicles;
  final Clock _clock;
  final PageVisibility _visibility;

  /// 本方向此刻是否还在运营时段。
  ///
  /// 只给 `noPrediction` 的说明文字用：末班之后上游照样返回空车队，
  /// 界面若还说「车辆在途」就是在陈述一件不存在的事（`docs/ETA.md` §5.3）。
  /// 每次读取都现算 —— 运营时段会在页面停留期间翻边（21:00 整点收车）。
  /// 本页的「现在」。与 [serviceWindow] 同源，界面上的时刻判断只从一个
  /// 时钟取（`docs/ai/CONVENTIONS.md` §2.4）。
  DateTime get now => _clock.now();

  ServiceWindow get serviceWindow =>
      serviceWindowOf(now: now, firstTime: direction.firstTime, lastTime: direction.lastTime);

  /// 本方向各地铁接驳，按 1 基站序分组。空表 = 这一版包没有接驳数据或这条
  /// 方向不接地铁（轨线不画换乘标志，R2）。
  final Map<int, List<MetroLink>> _metroLinks;

  /// 候车站上其它线路的解析器（组合根注入，`null` = 宿主没有换乘索引）。
  ///
  /// 每轮刷新按**当前**候车站解析：换站后同站线路跟着换（明珠大道和
  /// 山水公园是完全两组线路），构造时算一次的做法换站就废了。
  final SameStationRoutesResolver? _sameStationResolver;

  /// 同站其它线路的最新 ETA，键是 `SameStationRoute.direction.key`。
  ///
  /// 与 [_vehicles] 同生命周期：主请求失败时不动（这是**别的线路**的实时，
  /// 与本线路的失败无关）；主线路 unavailable 也照常 —— 别的线有车不代表
  /// 这条线有车，反之亦然。
  Map<String, StopEta> get sameStationEtas => Map<String, StopEta>.of(_sameStationEtas);
  Map<String, StopEta> _sameStationEtas = <String, StopEta>{};

  /// 上一次真正发请求取同站 ETA 的时刻，配合 [sameStationEtaTtl] 节流。
  DateTime? _sameStationFetchedAt;

  /// 同站块的「线路集合 + 站序」指纹。变了说明换了候车站，旧数字全部作废。
  String _sameStationSignature = '';

  /// 同站块的代次。换站时 +1，让在飞的那一轮结果自己作废
  /// （否则慢回来的旧站数字会盖在新站上）。
  int _sameStationEpoch = 0;

  /// 最近一次解析出的同站其它线路（页面渲染用）。`null` = 没解析过
  /// （宿主没给解析器 / 还没选候车站），空列表 = 确认没有其它线路 ——
  /// 两者在 R2 下不能混。
  List<SameStationRoute>? get sameStationRoutes => _sameStationRoutes;
  List<SameStationRoute>? _sameStationRoutes;

  late final RefreshScheduler _scheduler;

  int? _boardingIndex;
  StopEta? _eta;
  List<Vehicle> _vehicles = const <Vehicle>[];

  /// 最近一次成功响应里的逐段路况（`docs/DATA-CONTRACT.md` §2.4.6）。
  ///
  /// 与 [_vehicles] **同生命周期**：失败或 unavailable 时一起清空。理由相同
  /// —— 10 分钟前的拥堵颜色和 10 分钟前的位置一样是过期信息（§7.2）。
  RoadTrafficSegments? _traffic;
  Failure? _failure;
  bool _boardingUnavailable = false;
  String? _configProblem;
  bool _hasLoadedOnce = false;
  bool _disposed = false;

  /// 每换一次站就 +1。回包时代数不一致说明用户已经切到别的站了。
  int _stationEpoch = 0;
  bool _waitingForVehicles = false;
  Future<void>? _stationChange;

  /// 当前候车站（0 基）。`null` 表示这条收藏/入口没有带站序，需要用户选。
  ///
  /// 0 基是 `docs/ETA.md` §5.1 的口径；UI 上显示时加 1。
  int? get boardingIndex => _boardingIndex;

  /// 候车站对象。未选或越界时为 `null`。
  ///
  /// **不抛异常**：旧收藏里的站序可能在新静态包里越界（线路改线），
  /// 那是「候车站已变更」而不是程序错误（`docs/UI-DESIGN.md` §4.1）。
  Stop? get boardingStop {
    final int? index = _boardingIndex;
    if (index == null || index < 0 || index >= direction.stops.length) return null;
    return direction.stops[index];
  }

  /// 候车站的 ETA。未选站或还没拉到时为 `null`。
  StopEta? get eta => _eta;

  /// 本方向在途车辆。
  List<Vehicle> get vehicles => _vehicles;

  /// 最近一次失败。成功一次后清空。
  Failure? get failure => _failure;

  /// 上游明确回答「这个站序在这条方向里不存在」。
  ///
  /// 与 [failure] 分开：这不是网络错误，重试也不会好，文案固定是
  /// 「候车站已变更，请重新选择」（`docs/UI-DESIGN.md` §4.1）。
  bool get boardingUnavailable => _boardingUnavailable;

  /// 端点未生成这类**构建问题**的说明。非 null 时 UI 显示它而不是
  /// 「网络失败」（R2：不把未知包装成已知）。
  String? get configProblem => _configProblem;

  /// 是否已经跑完至少一个周期。用来区分「首次加载中」与「从未加载」。
  bool get hasLoadedOnce => _hasLoadedOnce;

  /// 最近一次成功的时刻（本地时钟）。新鲜度胶囊用它。
  DateTime? get lastSuccessAt => _scheduler.lastSuccessAt;

  /// 定时器是否在跑。测试与页面生命周期用。
  bool get isRunning => _scheduler.isScheduled;

  /// 轨线模型。站序、车辆落位、①/② 序号、逐段路况全在这里算，页面只管画。
  ///
  /// 路况的对齐在 [buildRailModel] 里做（用 `direction.stops.length`）：
  /// 网络层拿不到站数，不能在那边猜（`docs/DATA-CONTRACT.md` §2.4.6 规则 3）。
  RailModel get railModel => buildRailModel(
    stops: direction.stops,
    boardingIndex: _boardingIndex,
    now: _clock.now(),
    routeName: direction.route.name,
    boardingEta: _eta,
    vehicles: _vehicles,
    metroLinks: _metroLinks,
    traffic: _traffic,
  );

  /// 换候车站（点轨线上的站）。
  ///
  /// 清掉旧 ETA 再拉新的：留着上一个站的分钟数会让人以为车已经到新站了。
  /// 竞态由 [_stationEpoch] 兜住 —— 换站后旧的请求回来直接丢弃。
  void selectStation(int stationIndex) {
    if (_disposed) return;
    final int? next = _validIndex(stationIndex, direction.stops.length);
    if (next == _boardingIndex) return;
    _boardingIndex = next;
    _eta = null;
    _failure = null;
    _boardingUnavailable = false;
    _stationEpoch += 1;
    _sameStationEpoch += 1;
    _sameStationEtas.clear();
    _sameStationRoutes = null;
    _sameStationFetchedAt = null;
    _hasLoadedOnce = false;
    notifyListeners();
    if (_waitingForVehicles) {
      // 车辆与候车站无关。在途只补查 ETA，多次换站由同一个请求追到最新站。
      _stationChange ??= _scheduler.runAuxiliary(_refreshBoarding).whenComplete(() {
        _stationChange = null;
      });
    } else {
      unawaited(_scheduler.refreshNow(targetChanged: true));
    }
  }

  /// 开始轮询。幂等由调度器保证。
  void start() {
    if (_disposed) return;
    _scheduler.start();
  }

  /// 停止轮询（页面不可见时由可见性驱动，一般不用手动调）。
  void stop() => _scheduler.stop();

  /// 手动刷新（新鲜度胶囊 / 重试按钮）。
  Future<void> refreshNow() => _scheduler.refreshNow();

  /// ETA 到达就发布。只追最后选中的站，不能把慢回包写给新站。
  Future<void> _refreshBoarding() async {
    for (var attempt = 0; attempt < maxStationCatchUp; attempt += 1) {
      final int epoch = _stationEpoch;
      final _EtaLoad loaded;
      try {
        loaded = await _loadEta(_boardingIndex);
      } on StateError catch (error) {
        // 与车辆相同，端点未生成是构建问题，不伪装成网络失败。
        if (_disposed || RequestScope.cancelled) return;
        _configProblem = error.message;
        notifyListeners();
        return;
      }
      if (_disposed || RequestScope.cancelled) return;
      if (epoch != _stationEpoch) continue;
      _failure = loaded.failure;
      _eta = loaded.eta;
      _boardingUnavailable = loaded.missing;
      notifyListeners();
      if (epoch == _stationEpoch) return;
    }
  }

  /// 一个刷新周期。返回 `false` 表示这一轮有请求失败（调度器据此退避）。
  Future<bool> _refresh() async {
    _configProblem = null;
    await _refreshBoarding();
    if (_disposed || RequestScope.cancelled) return false;
    _waitingForVehicles = true;
    Failure? vehicleFailure;
    try {
      final RealtimeResult result = await _fetchVehicles();
      if (_disposed || RequestScope.cancelled) return false;
      switch (result) {
        case RealtimeSuccess(:final List<Vehicle> vehicles, :final RoadTrafficSegments? traffic):
          _vehicles = vehicles;
          // 路况与车辆同源同轮，一起换。`null`（上游没给 speedlist）如实
          // 保留为 null，轨线画灰（§2.4.6 规则 2）。
          _traffic = traffic;
        case RealtimeUnavailable():
          // 上游明确说「这条线暂时没有实时数据」。不是失败，也不退避。
          _vehicles = const <Vehicle>[];
          // 路况也是同一份实时数据的一部分，一起清掉：没有车的时段留一条
          // 上轮的绿色会让人以为刚查过路况。
          _traffic = null;
        case RealtimeError(failure: final Failure error):
          // 失败态不沿用上一轮的车辆：那些位置已经过期（R2）。
          _vehicles = const <Vehicle>[];
          _traffic = null;
          vehicleFailure = error;
      }
    } on Failure catch (error) {
      vehicleFailure = error;
    } on StateError catch (error) {
      // 端点未生成属于构建问题，不是网络问题（R2）。保留旧车辆列表，
      // 只把这句话交给 UI 显示。
      if (_disposed || RequestScope.cancelled) return false;
      _configProblem = error.message;
    } finally {
      _waitingForVehicles = false;
    }

    // 只合并当前站的失败，不能用本轮开始时的旧站结果覆盖换站后的状态。
    if (_stationChange case final pending?) await pending;
    if (_disposed || RequestScope.cancelled) return false;
    unawaited(_scheduler.runAuxiliary(_refreshSameStationEtas));
    _failure ??= vehicleFailure;
    _hasLoadedOnce = true;
    notifyListeners();
    return _failure == null && !_boardingUnavailable && _configProblem == null;
  }

  /// 拉同站其它线路的实时 ETA。
  ///
  /// 失败不标记主周期失败：别的线路查询失败不该把本线路的 ETA 与车辆也标成
  /// 「失败」，块内逐行降级即可。
  ///
  /// **两条与「刷新太慢」直接相关的设计**（用户实测：详情页半分钟才变）：
  ///
  /// 1. **分层 TTL**。这一块只是辅助信息（每条一行「约 N 分钟」），却要在
  ///    每个 15 秒周期里占掉最多 [maxSameStationEtaRoutes] 个请求。上游限流
  ///    是 1 请求/秒（`docs/ARCHITECTURE.md` §4.3），一块辅助信息把一轮拉长
  ///    到 5–6 秒，用户看到的就是「半天不动」。所以这一块按
  ///    [sameStationEtaTtl] 单独节流，主线路的 ETA 与车辆仍是 15 秒。
  /// 2. **逐条到达即通知**。以前是等 4 条全部回来才一次性写入，前 3 条已经
  ///    到手也看不见。现在每取到一条就 `notifyListeners()`，用户先看到最近
  ///    的那条，其余陆续补上。
  ///
  /// 不用 [maxStationCatchUp] 那套 epoch 追赶：换站只影响**哪几条线路**与
  /// **哪个站序** —— 下一轮自然取新站的，这一轮多花几个请求不算错误答案，
  /// 只是浪费。真正要紧的竞态（用户切页/换向）由 [_disposed] 与
  /// [_sameStationEpoch] 兜住。
  Future<void> _refreshSameStationEtas() async {
    final SameStationRoutesResolver? resolver = _sameStationResolver;
    final Stop? boarding = boardingStop;
    if (resolver == null || boarding == null) return;
    final List<SameStationRoute>? resolved = resolver(boarding);
    if (resolved == null) return;

    final List<SameStationRoute> routes = resolved
        .where((SameStationRoute r) => r.stationIndex >= 0)
        .take(maxSameStationEtaRoutes)
        .toList(growable: false);

    // 线路集合或站序变了（换站/换向）→ 旧的一行都不再属于当前站，立刻清掉，
    // 否则用户会看到「上一站」的分钟数挂在新站名下。
    final String signature = routes
        .map((SameStationRoute r) => '${r.direction.key}/${r.stationIndex}')
        .join(',');
    final bool changed = signature != _sameStationSignature;
    if (changed) {
      _sameStationSignature = signature;
      _sameStationEpoch += 1;
      _sameStationFetchedAt = null;
      _sameStationRoutes = List<SameStationRoute>.unmodifiable(routes);
      if (_sameStationEtas.isNotEmpty) {
        _sameStationEtas = <String, StopEta>{};
        notifyListeners();
      }
    } else {
      _sameStationRoutes = List<SameStationRoute>.unmodifiable(routes);
    }
    if (routes.isEmpty) return;

    // TTL 内不重复取。换站（signature 变了）时 `_sameStationFetchedAt` 已被清空。
    final DateTime now = _clock.now();
    final DateTime? fetchedAt = _sameStationFetchedAt;
    if (fetchedAt != null && now.difference(fetchedAt) < sameStationEtaTtl) {
      return;
    }
    final int epoch = _sameStationEpoch;

    // 一起提交，谁先拿到令牌谁先回来（2026-12-16 修订）：逐条 `await`
    // 会多等 (N−1) × 往返。令牌等待本来就由 `RateLimiter` 串行，并发提交
    // 不改变上游压力，只让往返重叠。`docs/ETA.md` §5.1 记录了这次修订。
    await Future.wait(<Future<void>>[
      for (final SameStationRoute route in routes)
        _refreshSameStationRow(route: route, epoch: epoch),
    ]);
    if (!_disposed && !RequestScope.cancelled && epoch == _sameStationEpoch) {
      _sameStationFetchedAt = now;
    }
  }

  /// 取同站一条线路的 ETA，到达即写入并通知。
  ///
  /// 逐条写入（而不是等全部回来统一写）是有意的：用户先看到最近的那条，
  /// 其余陆续补上。「逐条到达即通知」这条设计没有被并发提交破坏 ——
  /// 并发只改「什么时候发请求」，不改「什么时候能看到」。
  Future<void> _refreshSameStationRow({required SameStationRoute route, required int epoch}) async {
    if (_disposed || epoch != _sameStationEpoch) return;
    try {
      final GetEtaForStopsResult result = await _getEtaForStops(
        directionKey: RouteDirectionKey.of(route.direction),
        stationIndexes: <int>[route.stationIndex],
      );
      if (_disposed || RequestScope.cancelled || epoch != _sameStationEpoch) return;
      final StopEta? eta = result.estimates[route.stationIndex];
      if (eta == null) {
        // 这条线在这一站查不到（不属于该方向）→ 不能留着上一轮的数字
        // 冒充，删掉让页面画「暂无预测」（R2）。
        if (_sameStationEtas.remove(route.direction.key) != null) {
          notifyListeners();
        }
        return;
      }
      _sameStationEtas[route.direction.key] = eta;
      notifyListeners();
    } on Failure {
      // 逐行降级：这条线拉不到就不出现在 `_sameStationEtas` 里，页面画
      // 「暂无预测」。不让一条线路的失败拖死整块（R10：吞异常必须写清为什么）。
      return;
    }
  }

  /// 取一个站的 ETA。[index] 为 `null` 表示用户还没选候车站。
  Future<_EtaLoad> _loadEta(int? index) async {
    if (index == null) return const _EtaLoad.ok(null);
    final GetEtaForStopsResult result = await _getEtaForStops(
      directionKey: RouteDirectionKey(
        routeName: direction.route.name,
        direction: direction.direction,
      ),
      stationIndexes: <int>[index],
      foreground: true,
    );
    final Failure? etaFailure = result.failures[index];
    if (etaFailure != null) return _EtaLoad.failed(etaFailure);
    final StopEta? eta = result.estimates[index];
    // `null` = 该站不属于当前方向（越界）。上游没给就是没给（R2）。
    return eta == null ? const _EtaLoad.missingStation() : _EtaLoad.ok(eta);
  }

  void _onSchedulerChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  static int? _validIndex(int? index, int length) {
    if (index == null || index < 0 || index >= length) return null;
    return index;
  }

  @override
  void dispose() {
    _disposed = true;
    _scheduler
      ..removeListener(_onSchedulerChanged)
      ..dispose();
    super.dispose();
  }
}
