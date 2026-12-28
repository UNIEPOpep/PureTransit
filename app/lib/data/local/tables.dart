/// 本地 Drift 表定义。15 张表，与 `docs/ARCHITECTURE.md` §5.1 一一对应。
///
/// 来源分工（不要混）：
/// - 静态包：`routes` / `route_directions` / `stops` / `route_stops` / `route_polylines` /
///   `metro_links` / `pack_meta`
/// - 本地用户数据：`favorites` / `compare_entries` / `app_prefs`
/// - 实时请求缓存：`vehicle_cache`
/// - 本机观测增量：`eta_history`（**不承担历史统计职责**，那是静态包的事，见 ADR-0012）
///
/// 两个贯穿全表的约定：
///
/// 1. **时间一律存毫秒整数**（`*_ms`），不用 drift 的 `dateTime()`。
///    drift 默认把 `DateTime` 按**秒**存成 int，会静默丢掉 `_recTime` 的毫秒位；
///    上游给的就是毫秒，丢精度属于「把已知改写成近似」（AGENTS.md R2）。
///    读取侧统一用 `DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)`。
///
/// 2. **缺失一律 nullable，不用 0 占位**（AGENTS.md R2）。
///    `distance_to_next_stop_m` 为 `null` 表示「上游没给距离」，不是「距离是 0 米」。
library;

import 'package:drift/drift.dart';

/// 线路目录（静态包 `data-dist/v1/routes.json`）。
///
/// `id` 用上游 `routeId`（字符串，保留原样）；**`routeId` 可能缺失**，
/// 缺失时由导入侧用 `name` 兜底填进 `id`（见 `docs/DATA-CONTRACT.md` §5.1）。
/// 兜底值是推测出来的标识，因此 `id_is_fallback` 记录下来，供排障时区分。
class Routes extends Table {
  TextColumn get id => text()();

  /// 原名，带「路」后缀，如 `3路`。
  TextColumn get name => text()();

  /// 去掉后缀的展示名，如 `3`。
  TextColumn get displayName => text()();

  /// 首末班时间原文（如 `06:20-23:00`）。上游常缺，缺就是 null。
  TextColumn get firstLast => text().nullable()();

  /// `id` 是否为「用线路名兜底」得到的推测值。
  BoolColumn get idIsFallback => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 线路方向（静态包 `route_stops.json` 的父级）。
///
/// 业务唯一键是 `(线路名, 方向)`（`docs/DATA-CONTRACT.md` §5.2），
/// 这里落成 `(route_id, direction)`：`route_id` 已经蕴含线路身份。
class RouteDirections extends Table {
  TextColumn get routeId => text().references(Routes, #id, onDelete: KeyAction.cascade)();

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  TextColumn get direction => text()();

  /// 站数。与 `route_stops` 的行数一致，便于不 join 就能判断包是否完整。
  IntColumn get stopCount => integer()();

  /// 该方向的首班运营时间，`HH:MM`。没有就是 `null`（不是 `00:00`）。
  ///
  /// **为什么按方向存而不是挂在 `routes` 上**：首末班是「这条线路这个方向」
  /// 的属性。实测 308 条双方向线路里 175 条两个方向不同（B272 上行
  /// 07:40-20:00、下行 08:00-19:00）。存到线路级就只能留一个值，另一个
  /// 方向必然显示错的班次 —— 用户照着走到不了车（R2）。
  ///
  /// 上游原文是 `[{"first":"06:30","last":"22:30"}]`，打包侧已校验成
  /// `HH:MM` 且 `first < last` 才进包（`pipeline/validate.py`
  /// 的 `_check_first_last`），所以这里拿到的一定是可信时间串。
  TextColumn get firstTime => text().nullable()();

  /// 该方向的末班运营时间，`HH:MM`。语义同 [firstTime]。
  TextColumn get lastTime => text().nullable()();

  /// 运营段数。`1` 表示全天一段，`2` 表示早/晚分两段（实测 12 条方向）。
  ///
  /// 存它而不是只存首末班：`首 06:40 · 末 16:50` 单独看会让人以为这条线
  /// 从早跑到晚，而它实际只跑早晚两段。界面必须能说清「分 N 段」。
  ///
  /// 默认 `0` 而不是 `1`：`0` 表示「这一行没带分段信息」（旧包、或该方向
  /// 没有首末班），`1` 表示「上游明确说是一段」。用 `1` 当默认会把未知
  /// 说成已知（R2）。
  IntColumn get segmentCount => integer().withDefault(const Constant<int>(0))();

  @override
  Set<Column> get primaryKey => {routeId, direction};
}

/// 线路形状折线（静态包 `data-dist/v1/polylines.json`）。
///
/// 一个方向一行，`encoded` 是上游 `nihelist` 经 Google polyline 算法编码后的
/// 字符串（`pipeline/mygolbs_pipeline/polyline.py`）。**不存点表**：383 条线路
/// × 2 方向约 38 万个点，逐行入库会让静态包导入从几百毫秒涨到几十秒，
/// 而地图每次只用一条方向的折线。
///
/// 坐标是 **GCJ-02**（`docs/DATA-CONTRACT.md` §2.10，已用 OSM 道路几何验证
/// 折线压在道路上）。**不得在此做任何偏移转换**（AGENTS.md R9）。
///
/// 为什么主键是 `(route_id, direction)` 而不是只 `route_id`：同一条线两个方向
/// 走的路不同（单行道、绕行），拿一个方向的折线画另一个方向会指向没走过的路。
class RoutePolylines extends Table {
  TextColumn get routeId => text().references(Routes, #id, onDelete: KeyAction.cascade)();

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  TextColumn get direction => text()();

  /// 编码后的折线。**空串不允许入库** —— 空串在客户端是「没有折线」，
  /// 而「没有折线」这个事实由「这一行不存在」表达，两套表达会打架。
  TextColumn get encoded => text()();

  /// 点的数量。存它是为了让「这条折线有多密」不 join 就能看到，
  /// 也方便地图侧预估解码成本；解码本身不需要它。
  IntColumn get pointCount => integer()();

  @override
  Set<Column> get primaryKey => {routeId, direction};
}

/// 公交站 ↔ 地铁站接驳（静态包 `metro_links.json`）。
///
/// 来自 CMD=103 的 `StationRelatedRouteName[]`（`docs/PROTOCOL.md` §3.4），
/// 是**唯一**精确的关联途径：站名会撞（「贵州大学」公交站与地铁站相距 720 m），
/// 坐标邻近也不可靠，按名字猜一定张冠李戴（AGENTS.md R2）。
///
/// 为什么主键带 `station_sequence` 而不是只按 `(route_id, direction)`：
/// 接驳是**具体某一站**的事实，一条线路上行 44 站里可能只有 4 站接地铁。
/// 一个站也可能接两条线（「喷水池」接 1、2 号线），所以 `metro_line` 也在键上。
///
/// `direction` 存 `upper` / `down`，与 `route_stops` 同口径；`station_sequence`
/// 是 **1 基**站序，与 `route_stops.sequence` 对得上，客户端据此把标志挂到
/// 轨线的第 N 站。
class MetroLinks extends Table {
  TextColumn get routeId => text().references(Routes, #id, onDelete: KeyAction.cascade)();

  TextColumn get direction => text()();

  /// 1 基站序（与 `RouteStops.sequence` 同口径）。
  IntColumn get stationSequence => integer()();

  /// 地铁线路短名，如 `3号线`（上游 `routename`）。
  TextColumn get metroLine => text()();

  /// 地铁官方色，六位十六进制（上游 `route_color`，如 3 号线 `f11b04`）。
  /// 保持字符串，转 `Color` 在 UI 层做 —— 色值不属于数据层。
  TextColumn get metroColor => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {routeId, direction, stationSequence, metroLine};
}

/// 线路方向票价（静态包 `route_fares.json`）。
///
/// 来自 CMD=103 的 `commonts` 第 0 段（`docs/PROTOCOL.md` §3.5）。上游没有
/// 独立字段，票价只以「☆票价2元，…」这句自然语言存在，打包侧用
/// `pipeline/tools/build_builtin_pack.py:parse_fare` 认出金额。
///
/// `fareYuan` 可空，且 **NULL 才是「认不出」的唯一表达**（R2）：写 0 会被
/// 当成「查到了且免费」，写 2 会被当成「全城统一两块」，都是编造。
/// `fareRaw` 保留原话（去掉 ☆），界面认不出金额时显示它比显示「未知」
/// 信息量大。
///
/// 主键 `(route_id, direction)`：票价是线路方向的属性，同 `route_first_last`。
class RouteFares extends Table {
  TextColumn get routeId => text().references(Routes, #id, onDelete: KeyAction.cascade)();

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  TextColumn get direction => text()();

  /// 票价（元）。`null` = 上游有说明但认不出金额，**不是**免费、不是 0 元。
  RealColumn get fareYuan => real().nullable()();

  /// 上游段 0 原话（去 ☆）。空串 = 上游没给这段说明。
  TextColumn get fareRaw => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {routeId, direction};
}

/// 站点（静态包 `data-dist/v1/stops.json`）。
///
/// 坐标是 **GCJ-02**，`docs/DATA-CONTRACT.md` §6.1。**不得在此做任何偏移转换。**
class Stops extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  RealColumn get lat => real()();

  RealColumn get lng => real()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 线路-站点关联（静态包 `data-dist/v1/route_stops.json`，约 9000 行）。
///
/// **`sequence` 是 1 基**，与上游请求参数 `STATIONORDER` 对齐；
/// 注意实时车辆元素里的 `index` 是 **0 基**，两者不能直接互换
/// （`docs/DATA-CONTRACT.md` §2.4.2 末段）。
class RouteStops extends Table {
  TextColumn get routeId => text().references(Routes, #id, onDelete: KeyAction.cascade)();

  TextColumn get direction => text()();

  TextColumn get stopId => text().references(Stops, #id, onDelete: KeyAction.cascade)();

  /// 1 基站序。
  IntColumn get sequence => integer()();

  @override
  Set<Column> get primaryKey => {routeId, direction, sequence};
}

/// 用户收藏（本地，唯一不可再生的用户数据）。
///
/// `created_at_ms` 是**必需**的：`docs/ai/TASKS.md` T1.7 明确要求，
/// 收藏列表默认按收藏时间排序，没有这一列就无法稳定排序。
///
/// `target_id` 指向 `routes.id` 或 `stops.id`，由 `kind` 决定，
/// 因此**不加外键**（指向两张表，外键表达不了）。
class Favorites extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// `route` / `direction` / `stop`。
  TextColumn get kind => text()();

  /// `kind == route` 时是 `routes.id`；`stop` 时是 `stops.id`；
  /// `direction` 时是 `routes.id`（方向另存 `route_direction`）。
  TextColumn get targetId => text()();

  /// 展示名快照。收藏时把名字抄一份，避免静态包换版后收藏项变成一串 id。
  TextColumn get displayName => text()();

  /// 仅 `kind == direction` 时非空：`upper` / `down`。
  TextColumn get routeDirection => text().nullable()();

  /// 收藏那一刻地图上的**焦点站站序**（1 基，`STATIONORDER` 口径）。
  ///
  /// 为什么需要它：ETA 只能按站序查（`CMD=104` 的 `STATIONORDER` 是 1 基），
  /// 而项目里没有任何别的办法从「3路上行」这两个字推出用户要等哪一站。
  /// 没有这一列时，方向收藏只能显示「未关联线路」—— 那等于 v0.3.0 的
  /// 「首页显示收藏线路的下一班」这条验收永远做不到。
  ///
  /// `null` 的含义必须与「站序 0」区分开：`null` 是**收藏时地图上没有焦点站**
  /// （用户还没点过任何站），此时如实显示「未选择具体站点」；0 是非法值
  /// （站序 1 基），不允许写进来。
  IntColumn get stationSequence => integer().nullable()();

  /// 收藏时刻（毫秒）。
  IntColumn get createdAtMs => integer()();

  /// 用户在收藏列表里排出来的位置，**升序**即展示顺序。
  ///
  /// 为什么需要它：`created_at_ms` 只能表达「什么时候收藏的」，表达不了
  /// 「用户把它拖到第几位」。没有这一列时，拖动排序只能存在内存里，
  /// 关掉 App 就退回按时间排（`docs/UI-DESIGN.md` D2 与 §8 第 2 步）。
  ///
  /// 语义（与设计一致，别自己发明）：
  /// - 连续整数，0 是最上面那条；迁移时按 `created_at_ms DESC, id ASC` 回填 0..n-1。
  /// - 新收藏取 `max + 1`，追加到末尾。
  /// - 删除**不重排**，允许出现间隙；下一次拖动时由控制器统一重写 0..n-1。
  ///
  /// `NOT NULL DEFAULT 0` 而不是 nullable：`sort_order` 为 null 与 0 是两种
  /// 含义（「没有顺序」与「排第一」），而列表必须有一个确定的顺序。默认值
  /// 只服务于 `ALTER TABLE ADD COLUMN` 这条路径，迁移事务随后立刻回填真实值。
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    // `stationSequence` 必须在唯一键里：同一方向的站 1 与站 5 是两条不同行程
    // （`domain/entities/favorite.dart` 的 `FavoriteKey.stationSequence` 说明了理由）。
    // 少放这一列的表现是「收藏第二站时把第一站覆盖掉」，而 insert 会静默成功。
    {kind, targetId, routeDirection, stationSequence},
  ];
}

/// 实时车辆快照（每次 CMD=104 请求后覆盖写）。
///
/// 这是一份**缓存**，不是事实来源：`fetched_at_ms` 记录本地落库时刻，
/// `observed_at_ms` 记录上游 `_recTime`（车辆数据自身的采集时刻）。
/// 两者可能相差很多，UI 必须显示 `observed_at_ms`——那是「车在哪一刻在这」，
/// `fetched_at_ms` 只说明「我们在哪一刻去问的」。
///
/// 一行一个 `(线路, 方向, 车牌)`，因此用唯一键 + upsert，
/// 不清空整表：上游偶尔只返回部分车，清表会让列表闪一下变空。
class VehicleCache extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get lineName => text()();

  TextColumn get direction => text()();

  /// 车牌，字符串保留前导零（如 `004657`）。
  TextColumn get busNumber => text()();

  /// `arrived` / `moving` / `unknown`（`VehicleStatus.name`）。
  TextColumn get status => text()();

  /// 上游 `statusType` 原值。`status` 归一成三态后会丢掉「到底返回了什么」，
  /// 排障与「状态未知」文案都需要原文。
  TextColumn get statusTypeRaw => text()();

  /// GCJ-02，原样落库不做偏移。
  RealColumn get lat => real()();

  RealColumn get lng => real()();

  /// 关注站名称（上游 `stationName`）。上游可能不给。
  TextColumn get focusStationName => text().nullable()();

  /// 距下一站的直线距离（米）。**null = 上游没给，不是 0 米。**
  RealColumn get distanceToNextStopM => real().nullable()();

  /// 车头朝向（度，上游 `angle`）。null = 未知。
  RealColumn get headingDegrees => real().nullable()();

  /// 上游 `index`，**0 基**。null = 上游没给。
  IntColumn get stationIndex => integer().nullable()();

  /// 车型标注（如 `无障碍`）。上游空串已在解析层归一为 null。
  TextColumn get busType => text().nullable()();

  /// 上游 `_recTime`，毫秒。车辆数据自身的采集时刻。
  IntColumn get observedAtMs => integer()();

  /// 本地落库时刻，毫秒。
  IntColumn get fetchedAtMs => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {lineName, direction, busNumber},
  ];
}

/// 本机观测的 ETA 偏差（个人增量，**不是**历史统计）。
///
/// 一行 = 一次「当时预测 X，实际 Y 到」。设计上分成两步填：
/// 先写入预测（`predicted_*`，此时 `observed_*` 为 null），
/// 车真的到站后再补写实际值。**未观测到的行永远留 null，不得估算**（R2）。
class EtaHistory extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get lineName => text()();

  TextColumn get direction => text()();

  TextColumn get stopName => text()();

  /// 预测到达时刻（毫秒）。
  IntColumn get predictedArrivalAtMs => integer()();

  /// 预测的「还有多少秒」。null = 当时就没有数值估计（如只有站数没有时间）。
  IntColumn get predictedEtaSeconds => integer().nullable()();

  /// 产生这条预测的模型标识（如 `upstream` / `p50-v1`），便于将来分模型比较。
  TextColumn get model => text()();

  /// 实际到站时刻（毫秒）。null = 还没观测到。
  IntColumn get observedArrivalAtMs => integer().nullable()();

  /// 偏差秒数 = 实际 - 预测。null = 还没观测到。
  /// 正数表示晚到，负数表示早到。
  IntColumn get deviationSeconds => integer().nullable()();

  /// 这条记录写入的时刻（毫秒）。
  IntColumn get recordedAtMs => integer()();
}

/// 静态包元信息（`manifest.json` 的本地投影）。
///
/// ADR-0010 要求「旧版包必须保留，新版导入失败时回退，`pack_meta` 保留两条记录」，
/// 所以**不删旧行**，只把 `is_active` 挪到新版本上。
class PackMeta extends Table {
  /// manifest 的 `version`。ADR-0010 用的是日期字符串 `2026.11.01`
  /// （`ARCHITECTURE.md` §6 写成数字 `1`，以 ADR-0010 为准，见 TASKS T1.7 备注）。
  TextColumn get version => text()();

  /// manifest 的 `generated_at`（毫秒）。
  IntColumn get generatedAtMs => integer()();

  /// `coverage.from`（毫秒）。null = manifest 没写覆盖区间。
  IntColumn get coverageFromMs => integer().nullable()();

  /// `coverage.to`（毫秒）。null 同上。
  IntColumn get coverageToMs => integer().nullable()();

  /// manifest 的 `signature`（base64 原文），留着是为了排障时比对。
  TextColumn get signature => text()();

  /// manifest `files[]` 的条目数，用来快速判断包是否下载完整。
  IntColumn get fileCount => integer()();

  /// 本地导入完成的时刻（毫秒）。
  IntColumn get importedAtMs => integer()();

  /// 当前生效的包。同一时刻最多一行为 true。
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {version};
}

/// 准点率分桶（静态包 `stats/punctuality.json`，`ARCHITECTURE.md` §6.2）。
///
/// 主键 `(line, direction, period)` 就是包契约里的三层归属，不需要额外的 id。
///
/// **三个统计列一律 nullable**：`samples < min_samples` 时包里必须给 `null`，
/// 客户端也**不得**把它们读成 0（R2）—— 「样本不足」与「准点率 0%」是两件事。
/// 用一个 `hasEnoughSamples` 布尔去推导同样禁止：布尔与数值可以各写一半而
/// 互相矛盾，这正是 §6.2 不用布尔的原因。
class PunctualityBuckets extends Table {
  /// 带「路」的线路名（包里的 `line`，与 `routes.name` 同源）。
  TextColumn get line => text()();

  /// `upper` / `down`。
  TextColumn get direction => text()();

  /// 时段标签原文，如 `06:00-10:00`（北京时间的固定四段）。
  TextColumn get period => text()();

  /// 已判定样本数（= 比率的**分母**）。不含下面三个排除计数。
  IntColumn get samples => integer()();

  /// 偏差区间跨过阈值、无法判定的样本数。
  IntColumn get undecidedSamples => integer().withDefault(const Constant(0))();

  /// 配对容差内没有任何候选班次的样本数。
  IntColumn get unmatchedSamples => integer().withDefault(const Constant(0))();

  /// 容差内有多个候选班次的样本数。
  IntColumn get ambiguousSamples => integer().withDefault(const Constant(0))();

  /// 准点率 0.0–1.0。null = 样本不足。
  RealColumn get onTimeRatio => real().nullable()();

  /// 偏差中位数（秒，正数=晚到）。null = 样本不足。
  IntColumn get medianDeviationSeconds => integer().nullable()();

  /// 偏差 P90（秒）。null = 样本不足。
  IntColumn get p90DeviationSeconds => integer().nullable()();

  @override
  Set<Column> get primaryKey => {line, direction, period};
}

/// 出勤统计的每日行（静态包 `stats/attendance.json`，§6.3）。
///
/// `days[].vehicles` 是当天该方向**被观测到的不同车号数**，不是配车数、
/// 也不是出勤率。`days` 只列确实有观测的日期 —— **缺的日期不补 0**，
/// 补 0 等于断言那天没车（`reference/README.md` 的两条判据）。
class AttendanceDays extends Table {
  TextColumn get line => text()();

  TextColumn get direction => text()();

  /// 日历日期，`yyyy-mm-dd`。**不用毫秒**：这是一个没有时区的日历日，
  /// 存成毫秒就必须选一个时区来解释它，而「2026-10-01 这一天」在任何时区
  /// 都是同一天。表里其它 `*_ms` 列都是**时刻**，不是日历日。
  TextColumn get date => text()();

  /// 当天被观测到的不同车号数。
  IntColumn get vehicles => integer()();

  /// 当天该方向的观测条数。
  IntColumn get observations => integer()();

  @override
  Set<Column> get primaryKey => {line, direction, date};
}

/// 出勤统计的线路级汇总（`stats/attendance.json` 的 `median_vehicles_per_day`）。
///
/// 单独一张表而不是把它复制到每个 `AttendanceDays` 行上：复制会让同一线路
/// 的两行出现两个不同的「中位数」，谁对谁错无从判断。空 `days` 时它是 null。
class AttendanceSummaries extends Table {
  TextColumn get line => text()();

  TextColumn get direction => text()();

  /// 有观测日期上取的中位数。null = 该方向没有任何有观测的日期。
  IntColumn get medianVehiclesPerDay => integer().nullable()();

  @override
  Set<Column> get primaryKey => {line, direction};
}

/// 对比集合（本地用户数据，`docs/UI-DESIGN.md` D7）。
///
/// 一条记录 = 首页「对比」面板里的一行：哪条线路的哪个方向，占第几个槽位，
/// 用哪种颜色变体，现在是不是被眼睛图标隐藏了。
///
/// **为什么要持久化**：对比是「我正在同时看这几条线路」这个跨会话的意图。
/// 存在内存里时，杀进程回来就空了，用户每次都要重新加一遍——那 P5
/// （多线路同屏）就只剩一次性的演示价值。
///
/// 三个字段的语义边界：
/// - `slot` 是**用户看得见的顺序**，0..4，与线型（①实线 ②[12,6] …）一一对应。
///   它不等于 `color_variant`：槽位决定线型，颜色变体决定撞色时用哪档深色。
/// - `color_variant` 持久化的原因：底色槽位由 `FNV-1a(routeId) mod 5` 决定，
///   两条线路可能算到同一个槽位；撞色时的深色变体一旦每次重新分配，用户
///   关掉 App 再回来会发现「同一条线路换了个颜色」，图例对不上。
/// - `visible` 是「隐藏」不是「移除」（`docs/UI-DESIGN.md` §5 对比标签：
///   👁 只隐藏，✕ 才移除并弹撤销 Toast）。隐藏的行必须留在表里，
///   否则撤销 Toast 无对象可撤。
class CompareEntries extends Table {
  /// 线路 id。与 `Routes.id` 同一口径（上游 `routeId`，缺失时是线路名兜底值）。
  TextColumn get routeId => text()();

  /// 方向，存 `Direction` 的枚举名（`upper` / `down`）。
  ///
  /// 不存上游的 `"1"` / `"2"`：那是请求参数的编码，不是本项目的值域；
  /// 读取侧用 `Direction.values.byName` 严格解析，表外值直接抛错而不是
  /// 悄悄回落到上行（AGENTS.md R2）。
  TextColumn get direction => text()();

  /// 槽位 0..4。0 是最上面那条，同时决定线型。
  IntColumn get slot => integer()();

  /// 撞色时用的深色变体序号：0 = 基础色，1..3 = 第 1/2/3 档加深。
  ///
  /// 存序号而不是 `#B71C1C` 这样的色值：色值属于设计系统，改配色时不应该
  /// 需要迁移数据；序号是「这条线路在它那个槽位里是第几个撞上来的」这个
  /// 稳定事实。
  IntColumn get colorVariant => integer().withDefault(const Constant(0))();

  /// 是否可见。false = 被 👁 隐藏，仍在对比集合里。
  BoolColumn get visible => boolean().withDefault(const Constant(true))();

  /// 加入对比的时刻（毫秒）。只用于排障与「最近加入」的稳定顺序，
  /// **不是**展示顺序 —— 展示顺序看 `slot`。
  IntColumn get addedAtMs => integer()();

  /// 同一条线路的同一个方向只能有一行。对比两次没有意义，而且会让
  /// 图例出现两条一模一样的记录。
  @override
  Set<Column> get primaryKey => {routeId, direction};
}

/// 通用 key-value 偏好（本地用户数据，`docs/UI-DESIGN.md` §4.5 / D7）。
///
/// 为什么是表而不是 `shared_preferences`：项目此前**没有任何**设置存储
/// （已核实 `pubspec.yaml` 无该依赖），而设计要求主题模式、深色地图方式、
/// 轨线方向偏好、每条线路的上次方向这些偏好跨会话保留。再引一个插件会
/// 多一套平台通道、多一份「两个地方都存偏好」的分裂；Drift 已经是本机
/// 唯一持久层，偏好跟着它走最省事，也天然与 D2/D7 在同一次迁移里落地。
///
/// 用 TEXT 存 value 而不是分列：偏好项的形状各不相同（枚举名、布尔、
/// 线路 id），一张窄表能容纳全部；代价是读取侧要自己解析，所以每个 key
/// 的解析规则必须有唯一出口（不要在多处 `bool.parse`）。
class AppPrefs extends Table {
  /// 偏好键，全项目唯一。建议用 `<域>.<项>` 形式（如 `theme.mode`）。
  TextColumn get key => text()();

  /// 偏好值的文本形式。**缺失就是没有这一行**，不要写空字符串当默认值：
  /// 「没设置过」与「设置成空」是两件事（AGENTS.md R2）。
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
