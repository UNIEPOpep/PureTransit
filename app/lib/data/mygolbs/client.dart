/// 掌上公交上游客户端。见 `docs/ARCHITECTURE.md` §3.1 与
/// `docs/DATA-CONTRACT.md` §2。
///
/// 这一层只做「按顺序走完那 7 步，任何一步失败就变成 [Failure]」，
/// 不判断 UI 怎么显示、不写缓存（那是 `data/repositories/`）。
///
/// 步骤（`ARCHITECTURE.md:98-122`）：
/// 1. `RateLimiter.acquire()`（搜索等前台请求可优先于后台刷新）
/// 2. `EndpointVault.reveal()`
/// 3. `POST CMD=104`
/// 4. 校验 `status == "1"`
/// 5. 解析 `list[]` → `Vehicle`
/// 6. 坐标原样透传（**上游已是 GCJ-02，不转换**）
/// 7. 写 Drift 缓存（不在本文件）
library;

import 'dart:convert';

import '../../core/endpoint/endpoint_vault.dart';
import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../core/log/log.dart';
import '../../core/net/rate_limiter.dart';
import '../../core/time/clock.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/line_entry.dart';
import '../../domain/entities/line_search_result.dart';
import '../../domain/entities/nearby_stops_result.dart';
import '../../domain/entities/realtime_result.dart';
import '../../domain/entities/road_traffic.dart';
import '../../domain/entities/route_stations.dart';
import '../../domain/entities/route_stations_result.dart';
import '../../domain/entities/station_arrival.dart';
import '../../domain/entities/station_arrivals_result.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/policies/line_search_filter.dart';
import 'classify_realtime.dart';
import 'direction_param.dart';
import 'error_mapper.dart';
import 'form_poster.dart';
import 'parsers/line_entries.dart';
import 'parsers/nearby_stops.dart';
import 'parsers/route_stations.dart';
import 'parsers/station_arrivals.dart';
import 'parsers/vehicles.dart';

/// 城市名。`DATA-CONTRACT.md` §2.1 / §5：**每条命令都必须带**。
///
/// 2026-11-16 真机实测：漏掉 `CITYNAME` + `CITYCODE` 时上游回 **HTTP 500**
/// （Tomcat 错误页，不是 JSON），且**不带任何提示**。只带其中一个也不够，
/// 两个都必须在。管道侧 `pipeline/mygolbs_pipeline/api.py:152-153` 一直是对的，
/// 客户端五处字段构造全都漏了 —— 这类「两端写法不一致」只有在真机联网时
/// 才暴露，单测全用 fixture 所以全绿。
const String cityName = '贵阳市';

/// 行政区划码。见 [cityName] 的同一条说明。
const String cityCode = '520100';

/// 实时车辆读命令。`DATA-CONTRACT.md` §2.4。
const String cmdRealtimeVehicles = '104';

/// 线路搜索读命令。`DATA-CONTRACT.md` §2.6，入参 `KEYWORD`。
const String cmdLineSearch = '102';

/// 线路目录读命令。`DATA-CONTRACT.md` §2.6 / `PROTOCOL.md` §11，入参 `KEY`。
///
/// **注意入参名与 `102` 不同**：`119` 只认 `KEY`，`PROTOCOL.md` §12 明确
/// 「`102`/`110`/`114` 只认 `KEYWORD`」。写错参数名的后果是上游返回全量，
/// 于是「过滤后只剩一条」变成「过滤后剩一百条」，而不会报错。
const String cmdAllLinesIndex = '119';

/// 站表 + 数字 `routeId` 读命令。`DATA-CONTRACT.md` §2.5，入参 `LINENAME` + `DIRECTION`。
///
/// 这次请求的副产物 `routeId` 是 `CMD=116` / `207` 的**唯一**合法 `ROUTEID`：
/// 那两个命令传线路名会 HTTP 500（§2.10）。
const String cmdRouteStations = '103';

/// 站点经停线路读命令。`DATA-CONTRACT.md` §2.9 / `PROTOCOL.md` §8，入参 `STATIONNAME`。
///
/// **入参是站名不是 id**：上游没有可用的站点 id（`stationId` 恒 0）。
/// 无 `STATIONNAME` 时静默返回空数组且 `status` 仍 1，故空结果含义不明。
const String cmdStationRoutes = '115';

/// 周边站点读命令。`DATA-CONTRACT.md` §2.9 / `PROTOCOL.md` §5，入参 `LAT` + `LNG`。
///
/// 两个参数**必须成对**；缺任一返回静默空数组。半径约 ≤500 m，
/// `RADIUS` 参数被忽略（传了也不会更准）。
const String cmdNearbyStops = '106';

/// 被上游拒绝（401/403/429）后的冷却时长。
///
/// **这是一个判断值，不是实测值**（`AGENTS.md` §3.4）：
/// 文档只说「长冷却、不得重试」（`DATA-CONTRACT.md:58`），没给数字。
/// 取 5 分钟的理由：
/// - 太短（秒级）没意义 —— 上游封的是 IP，秒级重试只会让封禁延长；
/// - 太长会让「等 10 分钟后自己再试」变成唯一出路，体验上等同崩溃；
/// - 5 分钟覆盖一次典型的「停站看车」会话，且小于 429 常见的最小恢复窗口。
///
/// 如果将来实测到上游的实际封禁时长，改这里并同步 `DATA-CONTRACT.md`。
const Duration mygolbsBanCooldown = Duration(minutes: 5);

/// 掌上公交客户端。
///
/// 依赖全部可注入，因为测试不能碰真实网络（`CONVENTIONS.md` §6.3），
/// 也不能真实等待（§6.4，靠 `FakeClock`）。
final class MygolbsClient {
  MygolbsClient({required FormPoster poster, RateLimiter? rateLimiter, Clock? clock})
    : _poster = poster,
      _clock = clock ?? const SystemClock(),
      _rateLimiter = rateLimiter ?? RateLimiter(clock: clock, staggerStarts: true);

  final FormPoster _poster;
  final RateLimiter _rateLimiter;
  final Clock _clock;
  late final _arrivalReads = SharedReads<(String, String, int), StationArrivalsResult>(
    _rateLimiter,
  );

  /// 拉某条线路某个方向的实时车辆。
  ///
  /// [direction] 是上游的 `DIRECTION`：`"1"` 上行、`"2"` 下行。
  /// [stationOrder] 可选，**1 基**（与元素内的 `index` 0 基不同，别混，
  /// 见 `DATA-CONTRACT.md` §2.4.2）。
  ///
  /// 返回 [RealtimeResult] 三态之一 —— **不要把「没车」当错误**
  /// （`ERRORS.md:85`、`CONVENTIONS.md` §2.5）。
  ///
  /// 两种情况会真的抛异常，其余一律折进返回值：
  /// - `RateLimiter` 冷却中抛 `Failure`（属于调用方应提前检查的前置条件）；
  /// - `EndpointVault.reveal()` 未生成时抛 `StateError`（构建问题，
  ///   包装成「网络失败」会把问题藏起来）。
  Future<RealtimeResult> fetchRealtimeVehicles({
    required String lineName,
    required String direction,
    int? stationOrder,
  }) async {
    final trimmed = lineName.trim();
    if (trimmed.isEmpty) {
      // 用户输入问题，不是上游问题（`ERRORS.md` §3 输入组）。
      return RealtimeError(Failure.of(ErrorCodes.inputEmptyQuery));
    }

    // 1. 限流。冷却中会抛 Failure，不排队（见 rate_limiter.dart 的注释）。
    await _rateLimiter.acquire(priority: RateLimitPriority.background);

    // 2. 端点。未生成时抛 StateError，让它冒出去。
    final url = EndpointVault.reveal();

    final fields = <String, String>{
      'CMD': cmdRealtimeVehicles,
      'LINENAME': trimmed,
      'DIRECTION': direction,
      if (stationOrder != null) 'STATIONORDER': stationOrder.toString(),
      ..._cityFields,
    };

    // 3. 发请求。传输层错误在这里被折叠成 Failure。
    log.d('POST CMD=$cmdRealtimeVehicles', name: 'mygolbs.http');
    final FormResponse response;
    try {
      response = await _poster.postForm(url: url, fields: fields);
    } on TransportException catch (e) {
      return RealtimeError(mapTransportException(e));
    }

    // 4. 状态码。**非 200 一律不是「无车」**（DATA-CONTRACT.md:169）。
    if (response.statusCode != 200) {
      final failure = mapHttpStatus(response.statusCode, raw: response.body);
      // 401/403/429 要长冷却且不得重试（DATA-CONTRACT.md:56/58）。
      if (_isBanStatus(response.statusCode)) {
        _rateLimiter.onRateLimited(mygolbsBanCooldown);
      }
      return RealtimeError(failure);
    }

    // 5. 解析 JSON。
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return RealtimeError(mapNonJson(response.body));
    }

    if (decoded is! Map<String, Object?>) {
      // 顶层必须是对象。是数组或标量说明契约变了。
      return RealtimeError(mapTypeMismatch('响应顶层', decoded));
    }

    // 5a. 业务状态。HTTP 200 不代表成功（DATA-CONTRACT.md:46）。
    final status = _asString(decoded['status']);
    if (status != '1') {
      return RealtimeError(mapStatusNot1(status: status, raw: response.body));
    }

    // 5b. 三态分类。逐字对应参考实现里的 classify_realtime()。
    switch (classifyRealtime(decoded)) {
      case RealtimeKind.success:
        try {
          final List<Vehicle> vehicles = parseVehicles(decoded['list']);
          // 路况是**同一条响应**里的 `speedlist`（`DATA-CONTRACT.md` §2.4.6）。
          // 它是加分项：解析不出来就退化成「路况未知」，**不得**让整条线路
          // 变成错误 —— 车在哪仍然是有用的信息（R10 的「显式忽略并写明原因」
          // 就是这个场景：忽略的是颜色，不是数据本身）。
          final RoadTrafficSegments? traffic = RoadTrafficSegments.fromRaw(decoded['speedlist']);
          return RealtimeSuccess(vehicles, traffic: traffic);
        } on Failure catch (failure) {
          // 解析层已用的是 error_mapper 的工厂，直接复用。
          return RealtimeError(failure);
        }
      case RealtimeKind.unavailable:
        // 正常但没车（深夜/收班）。**不是错误**，不带 Failure。
        return const RealtimeUnavailable();
      case RealtimeKind.apiError:
        // status=="1" 却既没有 list，hasReal 也不是 "0"：契约变了。
        return RealtimeError(
          mapSchemaChanged(raw: response.body, hint: 'status=1 但既无 list，hasReal 也不是 0'),
        );
    }
  }

  /// 拉某一站的到站列表（`CMD=104` + `STATIONORDER`）。
  ///
  /// [stationOrder] 是 **1 基**的请求参数；元素内的 `stationIndex` 是 0 基，
  /// 差 1 的关系在 [parseStationArrivals] 里不做换算，由调用方自己保证
  /// （`DATA-CONTRACT.md:178`）。
  ///
  /// 与 [fetchRealtimeVehicles] 是**同一个命令、不同的关注点**：那个方法
  /// 解析 `list[]`（车在哪），这个方法解析 `routeOnStationRTimeInfoList[]`
  /// （车还有多久到）。合并不划算 —— 合并后返回值要同时携带两种三态，
  /// 调用方仍得分别判断，等于把两个决策点塞进一个返回值。
  Future<StationArrivalsResult> fetchStationArrivals({
    required String lineName,
    required String direction,
    required int stationOrder,
    RateLimitPriority priority = RateLimitPriority.background,
  }) async {
    final trimmed = lineName.trim();
    if (trimmed.isEmpty) {
      return StationArrivalsFailure(Failure.of(ErrorCodes.inputEmptyQuery));
    }
    if (stationOrder < 1) {
      // 1 基的序号从 1 起，0 或负数都是调用方把 0 基站序直接丢进来了。
      return StationArrivalsFailure(
        Failure.of(
          ErrorCodes.inputEmptyQuery,
          hint: '站序必须从 1 开始（请求参数 STATIONORDER 是 1 基），收到 $stationOrder',
        ),
      );
    }

    // 同一方向的不同站也必须分开；车队查询与本站到站查询不共用结果。
    return _arrivalReads.run(
      (trimmed, direction, stationOrder),
      priority,
      () => _readStationArrivals(trimmed, direction, stationOrder),
    );
  }

  Future<StationArrivalsResult> _readStationArrivals(
    String trimmed,
    String direction,
    int stationOrder,
  ) async {
    final url = EndpointVault.reveal();

    final fields = <String, String>{
      'CMD': cmdRealtimeVehicles,
      'LINENAME': trimmed,
      'DIRECTION': direction,
      'STATIONORDER': stationOrder.toString(),
      ..._cityFields,
    };

    log.d('POST CMD=$cmdRealtimeVehicles', name: 'mygolbs.http');
    final FormResponse response;
    try {
      response = await _poster.postForm(url: url, fields: fields);
    } on TransportException catch (e) {
      return StationArrivalsFailure(mapTransportException(e));
    }

    if (response.statusCode != 200) {
      final failure = mapHttpStatus(response.statusCode, raw: response.body);
      if (_isBanStatus(response.statusCode)) {
        _rateLimiter.onRateLimited(mygolbsBanCooldown);
      }
      return StationArrivalsFailure(failure);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return StationArrivalsFailure(mapNonJson(response.body));
    }

    if (decoded is! Map<String, Object?>) {
      return StationArrivalsFailure(mapTypeMismatch('响应顶层', decoded));
    }

    final status = _asString(decoded['status']);
    if (status != '1') {
      return StationArrivalsFailure(mapStatusNot1(status: status, raw: response.body));
    }

    // 与车辆那一路不同：这里**不套 classifyRealtime**。那个分类是为
    // `list[]` 设计的（「有没有车」），而本方法只关心 ETA 数组。`hasReal == "0"`
    // 在这里仍然是「没有预测」，但数组往往照样存在（可能是空的），
    // 所以直接看数组是否给出。
    if (!decoded.containsKey('routeOnStationRTimeInfoList')) {
      return StationArrivalsFailure(
        mapSchemaChanged(raw: response.body, hint: 'status=1 但没有 routeOnStationRTimeInfoList'),
      );
    }

    try {
      final List<StationArrival> arrivals = parseStationArrivals(
        decoded['routeOnStationRTimeInfoList'],
      );
      return StationArrivalsSuccess(arrivals);
    } on Failure catch (failure) {
      return StationArrivalsFailure(failure);
    }
  }

  /// 拉某条线路某个方向的站点序列（`CMD=103`，入参 `LINENAME` + `DIRECTION`）。
  ///
  /// 这一步同时给出**数字 `routeId`**（顶层字段），它是 `CMD=116` / `207` 的
  /// 唯一合法 `ROUTEID` 来源 —— 那两个命令传线路名会 HTTP 500
  /// （`DATA-CONTRACT.md` §2.10）。所以「拿班次表」必须先走这里。
  ///
  /// [direction] 是上游的 `"1"` / `"2"`，与本类其它方法一致（不用 `Direction`
  /// 枚举：那是领域概念，见 `direction_param.dart` 的说明）。
  ///
  /// 空站表是**成功**（上游给了 `data: []`），不是错误。
  Future<RouteStationsResult> fetchRouteStations({
    required String lineName,
    required String direction,
  }) async {
    final String trimmed = lineName.trim();
    if (trimmed.isEmpty) {
      return RouteStationsError(Failure.of(ErrorCodes.inputEmptyQuery));
    }

    // 搜索点选了目录缺站序的方向，页面必须拿到站表才能继续。
    await _rateLimiter.acquire();
    final String url = EndpointVault.reveal();

    final Map<String, String> fields = <String, String>{
      'CMD': cmdRouteStations,
      'LINENAME': trimmed,
      'DIRECTION': direction,
      ..._cityFields,
    };

    log.d('POST CMD=$cmdRouteStations', name: 'mygolbs.http');
    final FormResponse response;
    try {
      response = await _poster.postForm(url: url, fields: fields);
    } on TransportException catch (e) {
      return RouteStationsError(mapTransportException(e));
    }

    if (response.statusCode != 200) {
      final Failure failure = mapHttpStatus(response.statusCode, raw: response.body);
      if (_isBanStatus(response.statusCode)) {
        _rateLimiter.onRateLimited(mygolbsBanCooldown);
      }
      return RouteStationsError(failure);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return RouteStationsError(mapNonJson(response.body));
    }
    if (decoded is! Map<String, Object?>) {
      return RouteStationsError(mapTypeMismatch('响应顶层', decoded));
    }

    final String? status = _asString(decoded['status']);
    if (status != '1') {
      return RouteStationsError(mapStatusNot1(status: status, raw: response.body));
    }

    try {
      final RouteStations stations = parseRouteStations(
        decoded,
        line: trimmed,
        directionParam: direction,
      );
      return RouteStationsSuccess(
        lineName: trimmed,
        direction: directionFromUpstream(direction) ?? Direction.upper,
        stations: stations,
      );
    } on Failure catch (failure) {
      return RouteStationsError(failure);
    }
  }

  /// 拉「某个站点经停哪些线路」（`CMD=115`，入参 `STATIONNAME`）。
  ///
  /// **入参是站名，不是 id**：上游没有能用的站点 id（`stationId` 恒 0，
  /// `DATA-CONTRACT.md` §2.5），所以只能用名字问。
  ///
  /// 空结果是**成功且含义不明**：无 `STATIONNAME` 时上游静默返回空数组且
  /// `status` 仍 1（§2.9）。因此「这个站名没有线路」与「上游不认识这个站名」
  /// 在本接口里分不开 —— 调用方不得据此断言「该站没有公交经过」（R2）。
  Future<LineSearchResult> fetchStationRoutes({required String stationName}) => _searchVia(
    cmd: cmdStationRoutes,
    paramName: 'STATIONNAME',
    paramValue: stationName,
    query: stationName,
  );

  /// 拉当前位置周边的站点（`CMD=106`，入参 `LAT` + `LNG`）。
  ///
  /// **两个参数必须成对**：缺任一上游静默返回空数组（`PROTOCOL.md` §5）。
  /// 半径约 ≤500 m，`RADIUS` 参数被忽略 —— 不要传它，传了也不会更准。
  ///
  /// 结果**已按距离升序**（上游 `dis` 不保证有序，§2.9）。空列表是成功，
  /// 含义是「这个位置 500 m 内没有站」，不是错误。
  Future<NearbyStopsResult> fetchNearbyStops({
    required double latitude,
    required double longitude,
  }) async {
    if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
      return NearbyStopsError(
        Failure.of(ErrorCodes.inputEmptyQuery, hint: '坐标越界：lat=$latitude lng=$longitude'),
      );
    }

    await _rateLimiter.acquire(priority: RateLimitPriority.background);
    final String url = EndpointVault.reveal();

    final Map<String, String> fields = <String, String>{
      'CMD': cmdNearbyStops,
      // 上游解析的是 10 位小数（`PROTOCOL.md` §5），给足位数不留舍入误差。
      'LAT': latitude.toStringAsFixed(8),
      'LNG': longitude.toStringAsFixed(8),
      ..._cityFields,
    };

    log.d('POST CMD=$cmdNearbyStops', name: 'mygolbs.http');
    final FormResponse response;
    try {
      response = await _poster.postForm(url: url, fields: fields);
    } on TransportException catch (e) {
      return NearbyStopsError(mapTransportException(e));
    }

    if (response.statusCode != 200) {
      final Failure failure = mapHttpStatus(response.statusCode, raw: response.body);
      if (_isBanStatus(response.statusCode)) {
        _rateLimiter.onRateLimited(mygolbsBanCooldown);
      }
      return NearbyStopsError(failure);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return NearbyStopsError(mapNonJson(response.body));
    }
    if (decoded is! Map<String, Object?>) {
      return NearbyStopsError(mapTypeMismatch('响应顶层', decoded));
    }

    final String? status = _asString(decoded['status']);
    if (status != '1') {
      return NearbyStopsError(mapStatusNot1(status: status, raw: response.body));
    }

    try {
      return NearbyStopsSuccess(parseNearbyStops(decoded));
    } on Failure catch (failure) {
      return NearbyStopsError(failure);
    }
  }

  /// 线路搜索（`CMD=102`，入参 `KEYWORD`）。
  ///
  /// **返回的是过滤后的结果**：上游是包含匹配，搜 `3` 会连 `13路`、`23路`
  /// 一起返回（`DATA-CONTRACT.md` §2.6.2 红线：「客户端搜索必须做二次精确
  /// 过滤，不得直接展示上游结果」）。
  ///
  /// 「一条都没命中」是**成功**（[LineSearchSuccess] 的空列表），不是错误 ——
  /// `ERRORS.md` 把「没找到」归在输入提示，不属于失败。
  Future<LineSearchResult> fetchLineSearch({required String query}) =>
      _searchVia(cmd: cmdLineSearch, paramName: 'KEYWORD', paramValue: query, query: query);

  /// 拉线路目录并做同一套过滤（`CMD=119`，入参 `KEY`）。
  ///
  /// `KEY` 的语义在 `docs/PROTOCOL.md` §11 里标着 `[未知]`：只实测到「传线路名
  /// 能拿回匹配集合」，不知道它是精确 key、前缀还是包含匹配。因此这里把
  /// [key] 原样透传，**不对它做任何加工**，也不假装知道它和 [`query`] 的关系
  /// （R2）。过滤仍由客户端做，理由与 [fetchLineSearch] 相同。
  Future<LineSearchResult> fetchAllLinesIndex({required String key, String? query}) =>
      _searchVia(cmd: cmdAllLinesIndex, paramName: 'KEY', paramValue: key, query: query ?? key);

  /// 用户搜索的入口：先问搜索接口，问不到再问一次全量目录。
  ///
  /// 为什么要两次请求：`CMD=102` 的匹配由上游决定，我们**没有实测过**它对
  /// 纯数字查询（如 `3`）是否覆盖足够。若它返回的行里没有一条能过精确过滤，
  /// 直接回「没找到」的风险是「明明有 3 路却说没有」。所以只在这种情形下
  /// 再问一次 `CMD=119`；`102` 一旦有结果就不发第二次请求。
  ///
  /// 兜底自身失败时的取舍：保留 `102` 的空结果，不再把兜底的 `Failure`
  /// 抛给用户 —— 主请求已经成功且答案完整（就是没匹配），多出来的失败只说明
  /// 「我们没能多查一次」，把它变成错误会让「没找到」和「查询失败」混在一起，
  /// 反而违反 R2。**这是显式忽略，不是静默失败**（R10 允许写明原因的忽略）。
  Future<LineSearchResult> searchLines({required String query}) async {
    final LineSearchResult primary = await fetchLineSearch(query: query);
    if (primary is! LineSearchSuccess || primary.entries.isNotEmpty) {
      return primary;
    }

    final LineQuery? parsed = LineQuery.parse(query);
    if (parsed == null || !parsed.isNumeric) {
      return primary;
    }

    try {
      final LineSearchResult fallback = await fetchAllLinesIndex(key: parsed.raw);
      if (fallback is LineSearchSuccess && fallback.entries.isNotEmpty) {
        return fallback;
      }
    } on Failure {
      // 显式忽略：见上面的取舍说明。
    }
    return primary;
  }

  /// `102` / `119` 共用的七步骨架。
  ///
  /// 与 `fetchRealtimeVehicles` 分开写，而不是把两者抽象成同一个 `_post`：
  /// 实时接口有三态分类（`list` / `hasReal=="0"` / 都不是），目录接口没有，
  /// 硬合会逼着三态去迁就两态。
  Future<LineSearchResult> _searchVia({
    required String cmd,
    required String paramName,
    required String paramValue,
    required String query,
  }) async {
    final String trimmed = paramValue.trim();
    if (trimmed.isEmpty) {
      return LineSearchError(Failure.of(ErrorCodes.inputEmptyQuery));
    }

    final LineQuery? parsed = LineQuery.parse(query);
    if (parsed == null) {
      return LineSearchError(Failure.of(ErrorCodes.inputEmptyQuery));
    }

    // 1. 限流。冷却中抛 Failure，不排队。
    await _rateLimiter.acquire();

    // 2. 端点。未生成时抛 StateError，让它冒出去。
    final String url = EndpointVault.reveal();

    // 3. 发请求。
    log.d('POST CMD=$cmd', name: 'mygolbs.http');
    final FormResponse response;
    try {
      response = await _poster.postForm(
        url: url,
        fields: <String, String>{'CMD': cmd, paramName: trimmed, ..._cityFields},
      );
    } on TransportException catch (e) {
      return LineSearchError(mapTransportException(e));
    }

    // 4. 状态码。
    if (response.statusCode != 200) {
      final Failure failure = mapHttpStatus(response.statusCode, raw: response.body);
      if (_isBanStatus(response.statusCode)) {
        _rateLimiter.onRateLimited(mygolbsBanCooldown);
      }
      return LineSearchError(failure);
    }

    // 5. JSON。
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      return LineSearchError(mapNonJson(response.body));
    }
    if (decoded is! Map<String, Object?>) {
      return LineSearchError(mapTypeMismatch('响应顶层', decoded));
    }

    final String? status = _asString(decoded['status']);
    if (status != '1') {
      return LineSearchError(mapStatusNot1(status: status, raw: response.body));
    }

    // 6. 解析 + 过滤。目录接口没有三态，缺 `buslines` 就是契约变了。
    if (!decoded.containsKey('buslines')) {
      return LineSearchError(mapSchemaChanged(raw: response.body, hint: 'status=1 但没有 buslines'));
    }

    final List<LineEntry> raw;
    try {
      raw = parseLineEntries(decoded['buslines']);
    } on Failure catch (failure) {
      return LineSearchError(failure);
    }

    // 7. 按匹配等级排名（§2.6.2，2026-11-16 变更）。
    //
    // 不再是「只留精确匹配」：搜 `3` 要把 `13路`、`23路` 也列出来，否则用户
    // 想找 `13路` 只能再输一遍。`3路` 仍排最上面，所以「要的那条不用翻」
    // 这个目标没丢。`rawCount` 记过滤前条数，让「剔掉多少」可核对。
    return LineSearchSuccess(
      query: parsed.raw,
      rawCount: raw.length,
      entries: rankLineMatches<LineEntry>(raw, parsed.raw, nameOf: (LineEntry entry) => entry.name),
    );
  }

  /// 每条命令都必须带的城市字段。见 [cityName] 的注释（漏了会 HTTP 500）。
  ///
  /// 写成 getter 而不是 `const Map`：五个调用点用 `...` 展开时要求元素类型是
  /// `String`，getter 的返回类型显式写出 `Map<String, String>` 最直白。
  /// 每个调用点都手写这两行也能工作 —— 但那样就有五份重复，
  /// 将来加第三个字段又会漏掉一处（这正是本次缺陷的成因）。
  static Map<String, String> get _cityFields => <String, String>{
    'CITYNAME': cityName,
    'CITYCODE': cityCode,
  };

  static bool _isBanStatus(int statusCode) =>
      statusCode == 401 || statusCode == 403 || statusCode == 429;

  /// `str(obj.get("status"))` 的 Dart 版：数字与字符串都接受。
  ///
  /// 上游把 `status` 写成数字 `1` 还是字符串 `"1"` 并不稳定
  /// （参考实现的 Python 之所以用 `str()` 包一层就是为此）。
  static String? _asString(Object? value) {
    if (value is String) {
      return value;
    }
    if (value is num || value is bool) {
      return value.toString();
    }
    return null;
  }

  /// 供 UI 判断「端点是否生成好了」，避免把 `StateError` 当网络错误。
  ///
  /// 暴露在这里而不是让 UI 直接 import `core/endpoint/`，
  /// 是因为 `features/` 不该知道端点保护的存在（`SECURITY.md` §2）。
  bool get isEndpointReady => EndpointVault.isGenerated;

  /// 当前时钟，供上层拼「数据新鲜度」文案时取得一致的时间源。
  DateTime now() => _clock.now();
}
