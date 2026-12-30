/// 静态包的事务导入。
///
/// 对应 ADR-0010「校验流程（客户端）」第 5–6 步：全部校验通过后在**单个事务**内
/// 写入 Drift，失败则回滚；成功则把 `pack_meta.is_active` 挪到新版本，**旧版本
/// 行保留**（ADR-0010 后续约束：`pack_meta` 保留两条记录，供回退与排障）。
///
/// ## 为什么回滚不是「再写一遍旧数据」
///
/// 导入会在同一个事务里 `DELETE` 旧的 `routes`/`stops`/`route_stops` 再写新的。
/// 一旦中途失败，唯一的正确处置是 `ROLLBACK` —— 让数据库回到事务开始前的样子。
/// 「先记下旧数据、失败了再写回去」是另一回事：它多一次写，而这次写本身也可能
/// 失败，于是得到一个新旧混杂的库。所以整段导入包在 `transaction()` 里，任何
/// 异常都向上抛，由 drift 回滚。
///
/// ## 为什么统计表可以整包清空
///
/// `punctuality_buckets` / `attendance_days` / `attendance_summaries` 是**静态包
/// 的投影**，不是用户数据（用户数据只有 `favorites` 与 `eta_history`）。清空它们
/// 不会丢任何不可再生的东西，所以「新包里没有统计」就等于「这三张表为空」，
/// 不需要保留上一版统计。这与 `routes` 的处理一致。
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import '../local/app_database.dart' as db;
import '../local/stats_dao.dart' show prefKeyStatsMinSamples;
import 'manifest.dart';
import 'pack_verifier.dart';

/// 各契约文件的固定路径（`ARCHITECTURE.md` §6）。
const String routesFileName = 'routes.json';
const String stopsFileName = 'stops.json';
const String routeStopsFileName = 'route_stops.json';

/// 线路形状折线（`polylines.json`）。编码串，见 `pipeline/mygolbs_pipeline/polyline.py`。
const String polylinesFileName = 'polylines.json';

/// 每个线路方向的运营首末班（`docs/ARCHITECTURE.md` §6.5）。
const String routeFirstLastFileName = 'route_first_last.json';

/// 公交站 ↔ 地铁站接驳（`docs/ARCHITECTURE.md` §6.6）。缺文件 = 旧包，不报错。
const String metroLinksFileName = 'metro_links.json';

/// 线路方向票价（`docs/PROTOCOL.md` §3.5）。缺文件 = 旧包，不报错。
const String routeFaresFileName = 'route_fares.json';
const String punctualityFileName = 'stats/punctuality.json';
const String attendanceFileName = 'stats/attendance.json';

/// 导入结果。
final class PackImportResult {
  const PackImportResult({
    required this.version,
    required this.routeCount,
    required this.directionCount,
    required this.stopCount,
    required this.routeStopCount,
    required this.punctualityBuckets,
    required this.attendanceDays,
    required this.replacedPrevious,
  });

  final String version;
  final int routeCount;
  final int directionCount;
  final int stopCount;
  final int routeStopCount;
  final int punctualityBuckets;
  final int attendanceDays;

  /// 导入前是否已有生效中的包。
  final bool replacedPrevious;
}

/// 把已校验的包导入数据库。
///
/// [verification] 必须是 `verifyPack` 的成功结果 —— 这里**不再验一遍**：重复
/// 验签会让「校验通过」与「实际导入的内容」之间出现一次可被改动的窗口。
///
/// 任何一步抛异常都会让整个事务回滚，数据库保持导入前的状态，异常变成带
/// `PACK_IMPORT_FAILED` 的 [Failure] 向上抛（R10：不允许静默失败）。
class PackImporter {
  PackImporter(this._db, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final db.AppDatabase _db;
  final DateTime Function() _now;

  /// 导入 [source] 里的包。
  Future<PackImportResult> import(
    PackSource source, {
    required PackVerification verification,
  }) async {
    final PackManifest? manifest = verification.manifest;
    if (!verification.ok || manifest == null) {
      throw Failure.of(ErrorCodes.packImportFailed, hint: '校验未通过就调用了导入', raw: verification.detail);
    }

    // 先把**所有**要写的内容读进内存再开事务：读文件失败（IO 错误、文件被删）
    // 不该发生在事务中间，否则持锁时间被 IO 拖长。解析也在事务外做 ——
    // 格式错误应当在写任何一行之前就暴露。
    final _PackContent content;
    try {
      content = await _readContent(source);
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.packImportFailed, error, stackTrace, _now());
    }

    try {
      return await _db.transaction(() async {
        final bool hadActive = await _hasActivePack();

        // 静态包投影：整包替换。顺序不能变 —— `route_stops` 有指向
        // `routes`/`stops` 的外键，必须先删子表。
        await _db.delete(_db.routePolylines).go();
        await _db.delete(_db.metroLinks).go();
        await _db.delete(_db.routeFares).go();
        await _db.delete(_db.routeStops).go();
        await _db.delete(_db.routeDirections).go();
        await _db.delete(_db.routes).go();
        await _db.delete(_db.stops).go();
        await _db.delete(_db.punctualityBuckets).go();
        await _db.delete(_db.attendanceDays).go();
        await _db.delete(_db.attendanceSummaries).go();

        await _insertRows(content);

        // `min_samples` 落一张窄偏好表：它是包给的**结论**（缺省 30 只是契约
        // 兜底），页面要如实显示「需 30」而不是猜。包里没写就删掉这个键 ——
        // 「没写」与「写成 30」是两件事，不该留一条假值（R2）。
        if (content.minSamples case final int minSamples) {
          await _db
              .into(_db.appPrefs)
              .insertOnConflictUpdate(
                db.AppPrefsCompanion.insert(key: prefKeyStatsMinSamples, value: '$minSamples'),
              );
        } else {
          await (_db.delete(_db.appPrefs)..where((t) => t.key.equals(prefKeyStatsMinSamples))).go();
        }

        // `pack_meta` 不删旧行（ADR-0010：「保留两条记录」），只把 is_active 挪走。
        await (_db.update(_db.packMeta)..where((t) => t.isActive.equals(true))).write(
          const db.PackMetaCompanion(isActive: Value<bool>(false)),
        );
        await _db
            .into(_db.packMeta)
            .insertOnConflictUpdate(
              db.PackMetaCompanion.insert(
                version: manifest.version,
                generatedAtMs: _parseTimestamp(manifest.generatedAt).millisecondsSinceEpoch,
                coverageFromMs: Value<int?>(_parseDateMsOrNull(manifest.coverageFrom)),
                coverageToMs: Value<int?>(_parseDateMsOrNull(manifest.coverageTo)),
                signature: manifest.signature,
                fileCount: manifest.files.length,
                importedAtMs: _now().millisecondsSinceEpoch,
                isActive: const Value<bool>(true),
              ),
            );

        return PackImportResult(
          version: manifest.version,
          routeCount: content.routes.length,
          directionCount: content.routeDirections.length,
          stopCount: content.stops.length,
          routeStopCount: content.routeStops.length,
          punctualityBuckets: content.punctuality.length,
          attendanceDays: content.attendance.length,
          replacedPrevious: hadActive,
        );
      });
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      // 事务已被 drift 回滚，数据库是导入前的状态。这里只负责把异常变成
      // 有错误码的 Failure。
      throw Failure.fromException(ErrorCodes.packImportFailed, error, stackTrace, _now());
    }
  }

  Future<bool> _hasActivePack() async {
    final db.PackMetaData? row = await (_db.select(
      _db.packMeta,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    return row != null;
  }

  Future<void> _insertRows(_PackContent content) async {
    // 逐条插入而不是批量 API：drift 的 `batch` 会在同一事务里合并语句，
    // 但这条路径的行数在万级（`route_stops` 约 9000），逐个 await 也够快
    // （实测 < 1s），换来的是出错时能指出**哪一行**坏了。
    if (content.routes.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.routes, content.routes);
      });
    }
    if (content.stops.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.stops, content.stops);
      });
    }
    if (content.routeDirections.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.routeDirections, content.routeDirections);
      });
    }
    if (content.routeStops.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.routeStops, content.routeStops);
      });
    }
    if (content.polylines.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.routePolylines, content.polylines);
      });
    }
    if (content.metroLinks.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.metroLinks, content.metroLinks);
      });
    }
    if (content.fares.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.routeFares, content.fares);
      });
    }
    if (content.punctuality.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.punctualityBuckets, content.punctuality);
      });
    }
    if (content.attendance.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.attendanceDays, content.attendance);
      });
    }
    if (content.attendanceSummaries.isNotEmpty) {
      await _db.batch((Batch batch) {
        batch.insertAll(_db.attendanceSummaries, content.attendanceSummaries);
      });
    }
  }

  /// 读出并解析全部契约文件。
  ///
  /// 三个目录文件**允许缺失**：`ARCHITECTURE.md` §6.4 明确「空数组表示这次
  /// 没采集目录」。但 `manifest.files[]` 已经把它们的摘要列进去了，所以包内
  /// 一定存在；缺失只可能发生在有人手工删文件，那种情况应当在 `verifyPack`
  /// 就被 `PACK_FILE_MISSING` 挡下。这里仍按「缺失 = 空数组」处理，理由是
  /// 导入阶段再报一次同样的错没有额外价值。
  Future<_PackContent> _readContent(PackSource source) async {
    final List<db.RoutesCompanion> routes = <db.RoutesCompanion>[];
    final List<db.StopsCompanion> stops = <db.StopsCompanion>[];
    final Map<String, List<_RouteStopRow>> linksByRoute = <String, List<_RouteStopRow>>{};

    // `routes.json` 与 `route_stops.json` 的关联键是**线路名**（§6.4：
    // `route_stops.line` 与 `routes.json` 的键一致）。而数据库表用
    // `route_id`。所以要先建 name → id 的映射，否则 `route_stops` 无法落库。
    final Map<String, String> idByName = <String, String>{};

    final Map<String, dynamic>? routeDoc = await _readJson(source, routesFileName);
    if (routeDoc != null) {
      final Object? rawRoutes = routeDoc['routes'];
      if (rawRoutes is! List) {
        throw const FormatException('routes.json 的 routes 不是数组');
      }
      for (final Object? raw in rawRoutes) {
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('routes.json 的 routes[] 元素不是对象');
        }
        final String id = _requireString(raw, 'id', routesFileName);
        final String name = _requireString(raw, 'name', routesFileName);
        final String displayName = _requireString(raw, 'display_name', routesFileName);
        final Object? isFallback = raw['id_is_fallback'];
        if (isFallback is! bool) {
          throw const FormatException('routes.json 的 id_is_fallback 不是布尔');
        }
        idByName[name] = id;
        routes.add(
          db.RoutesCompanion.insert(
            id: id,
            name: name,
            displayName: displayName,
            // 这里**曾经**把 `first_stop`（首站名）塞进 `firstLast`（首末班
            // 时间列），于是线路页把「新添大道南段」当首班时间显示。两者是
            // 不同字段（`docs/ARCHITECTURE.md` §6.4）：首末班按方向在
            // `route_first_last.json` 里，由 `_readFirstLast` 读进
            // `route_directions` 表。静态包路径下线路级 `firstLast` 恒为 NULL
            // ——「这一版包没在线路级给时间」是事实，不是缺失（R2）。
            firstLast: const Value<String?>(null),
            idIsFallback: Value<bool>(isFallback),
          ),
        );
      }
    }

    final Map<String, dynamic>? stopDoc = await _readJson(source, stopsFileName);
    if (stopDoc != null) {
      final Object? rawStops = stopDoc['stops'];
      if (rawStops is! List) {
        throw const FormatException('stops.json 的 stops 不是数组');
      }
      for (final Object? raw in rawStops) {
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('stops.json 的 stops[] 元素不是对象');
        }
        final Object? lat = raw['lat'];
        final Object? lng = raw['lng'];
        if (lat is! num || lng is! num) {
          throw const FormatException('stops.json 的 lat/lng 不是数字');
        }
        stops.add(
          db.StopsCompanion.insert(
            id: _requireString(raw, 'id', stopsFileName),
            name: _requireString(raw, 'name', stopsFileName),
            // GCJ-02 原样入库，不做任何偏移（R9）。这里只把 num 转 double。
            lat: lat.toDouble(),
            lng: lng.toDouble(),
          ),
        );
      }
    }

    final Map<String, dynamic>? linkDoc = await _readJson(source, routeStopsFileName);
    if (linkDoc != null) {
      final Object? rawLinks = linkDoc['route_stops'];
      if (rawLinks is! List) {
        throw const FormatException('route_stops.json 的 route_stops 不是数组');
      }
      for (final Object? raw in rawLinks) {
        if (raw is! Map<String, dynamic>) {
          throw const FormatException('route_stops.json 的元素不是对象');
        }
        final String line = _requireString(raw, 'line', routeStopsFileName);
        final String direction = _requireString(raw, 'direction', routeStopsFileName);
        final String stopId = _requireString(raw, 'stop_id', routeStopsFileName);
        final Object? sequence = raw['sequence'];
        if (sequence is! int || sequence < 1) {
          throw FormatException('route_stops.json 的 sequence 必须是 >= 1 的整数：$sequence');
        }
        final String? routeId = idByName[line];
        if (routeId == null) {
          // 包内不一致：`route_stops` 指向一条 `routes.json` 里没有的线路。
          // 不静默丢弃 —— 丢弃会让「站序少了几条」看起来像「该方向就这么少站」。
          throw FormatException('route_stops.json 的 line「$line」不在 routes.json 里');
        }
        linksByRoute
            .putIfAbsent(routeId, () => <_RouteStopRow>[])
            .add(_RouteStopRow(direction: direction, stopId: stopId, sequence: sequence));
      }
    }

    // 首末班按「线路名 + 方向」索引。晚于站序读：方向表本身由 `route_stops`
    // 聚合出来，没有站序的方向拿不到 `route_directions` 行，首末班也就无处安放。
    final Map<(String, String), _FirstLast> firstLast = await _readFirstLast(source, idByName);

    // 方向表的 `stop_count` 必须与 `route_stops` 的行数一致（表定义里写明了
    // 「便于不 join 就能判断包是否完整」）。
    final List<db.RouteDirectionsCompanion> directions = <db.RouteDirectionsCompanion>[];
    for (final MapEntry<String, List<_RouteStopRow>> entry in linksByRoute.entries) {
      final Map<String, int> countByDirection = <String, int>{};
      for (final _RouteStopRow row in entry.value) {
        countByDirection.update(row.direction, (int value) => value + 1, ifAbsent: () => 1);
      }
      for (final MapEntry<String, int> count in countByDirection.entries) {
        final _FirstLast? times = firstLast[(entry.key, count.key)];
        directions.add(
          db.RouteDirectionsCompanion.insert(
            routeId: entry.key,
            direction: count.key,
            stopCount: count.value,
            // 读不到就留 NULL / 0：界面说「首末班未知」，不填 00:00 冒充（R2）。
            firstTime: Value<String?>(times?.first),
            lastTime: Value<String?>(times?.last),
            segmentCount: Value<int>(times?.segmentCount ?? 0),
          ),
        );
      }
    }

    final List<db.RouteStopsCompanion> routeStops = <db.RouteStopsCompanion>[
      for (final MapEntry<String, List<_RouteStopRow>> entry in linksByRoute.entries)
        for (final _RouteStopRow row in entry.value)
          db.RouteStopsCompanion.insert(
            routeId: entry.key,
            direction: row.direction,
            stopId: row.stopId,
            sequence: row.sequence,
          ),
    ];

    final List<db.RoutePolylinesCompanion> polylines = await _readPolylines(source, idByName);
    final List<db.MetroLinksCompanion> metroLinks = await _readMetroLinks(source, idByName);
    final List<db.RouteFaresCompanion> fares = await _readFares(source, idByName);
    final int? minSamples = await _readMinSamples(source);
    final List<db.PunctualityBucketsCompanion> punctuality = await _readPunctuality(source);
    final _AttendanceRows attendance = await _readAttendance(source);

    return _PackContent(
      routes: routes,
      stops: stops,
      routeDirections: directions,
      routeStops: routeStops,
      polylines: polylines,
      metroLinks: metroLinks,
      fares: fares,
      punctuality: punctuality,
      attendance: attendance.days,
      attendanceSummaries: attendance.summaries,
      minSamples: minSamples,
    );
  }

  /// 读 `metro_links.json`（公交站 ↔ 地铁站接驳）。
  ///
  /// 缺文件 → 返回空表（**旧包兼容**，不是错误）：轨线不画任何换乘标志，
  /// 那正是「这一版包没有接驳数据」（AGENTS.md R2）。
  ///
  /// 校验点：`direction` 只能 upper/down，`station_sequence` 必须 **>= 1**
  /// （1 基，与 `route_stops.sequence` 同口径），`metro_line` 非空。任何一条
  /// 不合规都抛 `FormatException` 而不是跳过 —— 跳过会让换乘标志静默消失，
  /// 用户以为这条线没有地铁换乘，比包报错更危险（R2）。
  Future<List<db.MetroLinksCompanion>> _readMetroLinks(
    PackSource source,
    Map<String, String> idByName,
  ) async {
    final Map<String, dynamic>? doc = await _readJson(source, metroLinksFileName);
    if (doc == null) {
      return const <db.MetroLinksCompanion>[];
    }
    final Object? rawLinks = doc['metro_links'];
    if (rawLinks is! List) {
      throw const FormatException('metro_links.json 的 metro_links 不是数组');
    }
    final List<db.MetroLinksCompanion> rows = <db.MetroLinksCompanion>[];
    for (final Object? raw in rawLinks) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('metro_links.json 的元素不是对象');
      }
      final String line = _requireString(raw, 'line', metroLinksFileName);
      final String direction = _requireString(raw, 'direction', metroLinksFileName);
      if (direction != 'upper' && direction != 'down') {
        throw FormatException('metro_links.json 的 direction 只能是 upper / down：$direction');
      }
      final Object? rawSeq = raw['station_sequence'];
      if (rawSeq is! int || rawSeq < 1) {
        throw FormatException('metro_links.json 的 station_sequence 必须是 >= 1 的整数：$rawSeq');
      }
      final String metroLine = _requireString(raw, 'metro_line', metroLinksFileName);
      if (metroLine.isEmpty) {
        throw const FormatException('metro_links.json 的 metro_line 不能是空串');
      }
      final Object? rawColor = raw['metro_color'];
      final String metroColor = rawColor is String ? rawColor : '';
      final String? routeId = idByName[line];
      if (routeId == null) {
        throw FormatException('metro_links.json 的 line「$line」不在 routes.json 里');
      }
      rows.add(
        db.MetroLinksCompanion.insert(
          routeId: routeId,
          direction: direction,
          stationSequence: rawSeq,
          metroLine: metroLine,
          metroColor: Value<String>(metroColor),
        ),
      );
    }
    return rows;
  }

  /// 读 `route_fares.json`（每方向票价，CMD=103 的 `commonts` 第 0 段）。
  ///
  /// 缺文件 → 返回空表（**旧包兼容**，不是错误）：线路页显示「票价未知」，
  /// 那正是「这一版包没有票价数据」（AGENTS.md R2）。
  ///
  /// 校验点：`direction` 只能 upper/down；`fare_yuan` 必须是数字或 null 且
  /// **> 0**（0 元一定是解析把「免费」这类文本误当票价，宁可让包报错也
  /// 不能把 0 元当事实）；`fare_raw` 必须是字符串。不合规一律抛
  /// `FormatException` 而不是跳过 —— 跳过会让票价静默变「未知」。
  Future<List<db.RouteFaresCompanion>> _readFares(
    PackSource source,
    Map<String, String> idByName,
  ) async {
    final Map<String, dynamic>? doc = await _readJson(source, routeFaresFileName);
    if (doc == null) {
      return const <db.RouteFaresCompanion>[];
    }
    final Object? rawFares = doc['route_fares'];
    if (rawFares is! List) {
      throw const FormatException('route_fares.json 的 route_fares 不是数组');
    }
    final List<db.RouteFaresCompanion> rows = <db.RouteFaresCompanion>[];
    for (final Object? raw in rawFares) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('route_fares.json 的元素不是对象');
      }
      final String line = _requireString(raw, 'line', routeFaresFileName);
      final String direction = _requireString(raw, 'direction', routeFaresFileName);
      if (direction != 'upper' && direction != 'down') {
        throw FormatException('route_fares.json 的 direction 只能是 upper / down：$direction');
      }
      final Object? rawFare = raw['fare_yuan'];
      double? fareYuan;
      if (rawFare != null) {
        if (rawFare is! num) {
          throw FormatException('route_fares.json 的 fare_yuan 必须是数字或 null：$rawFare');
        }
        final double value = rawFare.toDouble();
        if (value <= 0) {
          throw FormatException('route_fares.json 的 fare_yuan 必须 > 0：$value');
        }
        fareYuan = value;
      }
      final Object? rawText = raw['fare_raw'];
      if (rawText is! String) {
        throw FormatException('route_fares.json 的 fare_raw 必须是字符串：$rawText');
      }
      final String? routeId = idByName[line];
      if (routeId == null) {
        throw FormatException('route_fares.json 的 line「$line」不在 routes.json 里');
      }
      rows.add(
        db.RouteFaresCompanion.insert(
          routeId: routeId,
          direction: direction,
          fareYuan: Value<double?>(fareYuan),
          fareRaw: Value<String>(rawText),
        ),
      );
    }
    return rows;
  }

  /// 读 `punctuality.json` 的 `min_samples`（`docs/ARCHITECTURE.md` §6.1）。
  ///
  /// 包里没写、或值不是正整数时返回 `null` —— 由读取侧退回契约默认值
  /// `defaultStatsMinSamples`，不在这里编一个 30 冒充「包说的」。
  /// 读 `route_first_last.json`（每方向的运营首末班）。
  ///
  /// 键是 `(线路 id, direction)`，值是首班/末班与段数。**读不到就是没有**：
  /// 旧包没有这个文件 → 返回空表，界面显示「首末班未知」，不编时间（R2）。
  ///
  /// 单行坏了就**跳过这一行，其余照常导入**：整包失败会让用户丢掉整个目录
  /// （地图与站序全没了），代价远大于「一条线没有首末班」。
  Future<Map<(String, String), _FirstLast>> _readFirstLast(
    PackSource source,
    Map<String, String> idByName,
  ) async {
    final Map<String, dynamic>? doc = await _readJson(source, routeFirstLastFileName);
    if (doc == null) {
      return <(String, String), _FirstLast>{};
    }
    final Object? rawItems = doc['route_first_last'];
    if (rawItems is! List) {
      throw const FormatException('route_first_last.json 的 route_first_last 不是数组');
    }
    final Map<(String, String), _FirstLast> rows = <(String, String), _FirstLast>{};
    for (final Object? raw in rawItems) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('route_first_last.json 的元素不是对象');
      }
      final String line = _requireString(raw, 'line', routeFirstLastFileName);
      final String direction = _requireString(raw, 'direction', routeFirstLastFileName);
      final String first = _requireString(raw, 'first', routeFirstLastFileName);
      final String last = _requireString(raw, 'last', routeFirstLastFileName);
      final Object? rawSegments = raw['segments'];
      // 时间或分段不可信就跳过这一行：显示错班次比显示「未知」更糟（R2）。
      if (rawSegments is! List || rawSegments.isEmpty) {
        continue;
      }
      if (!_isHhmm(first) || !_isHhmm(last) || first.compareTo(last) >= 0) {
        continue;
      }
      final String? routeId = idByName[line];
      if (routeId == null) {
        // 包里有目录里没有的线路：不是「这条线不存在」，是包不自洽。
        continue;
      }
      rows[(routeId, direction)] = _FirstLast(
        first: first,
        last: last,
        segmentCount: rawSegments.length,
      );
    }
    return rows;
  }

  /// `HH:MM` 的严格判定，与打包侧 `pipeline/validate.py` 的 `_is_hhmm` 同规则。
  static bool _isHhmm(String value) {
    if (value.length != 5 || value[2] != ':') {
      return false;
    }
    final int? hours = int.tryParse(value.substring(0, 2));
    final int? minutes = int.tryParse(value.substring(3));
    if (hours == null || minutes == null) {
      return false;
    }
    return hours >= 0 && hours <= 23 && minutes >= 0 && minutes <= 59;
  }

  /// 读 `polylines.json`。
  ///
  /// **没有做 polyline 解码**：本层只搬字节。解码在
  /// `features/shared/map/` 那一层——导入时不画线，先解码一次再丢掉纯属浪费，
  /// 而 38 万个点全解一遍会让冷启动多几百毫秒。
  ///
  /// 校验点：`encoded` 必须非空且 `point_count` 是正数。空串在包里已经被
  /// 打包侧滤掉，出现在这里是**包坏了**，不能默默跳过——跳过后地图上这条线
  /// 就静默消失，用户看到的是「没有走向数据」，而不是「包有问题」（R2）。
  Future<List<db.RoutePolylinesCompanion>> _readPolylines(
    PackSource source,
    Map<String, String> idByName,
  ) async {
    final Map<String, dynamic>? doc = await _readJson(source, polylinesFileName);
    if (doc == null) {
      // 旧包没有这个文件：不是错误，是「这一版包没有折线」。地图会如实说
      // 「这条线路暂无走向数据」，**不会**退回去连直线（R2）。
      return const <db.RoutePolylinesCompanion>[];
    }
    final Object? rawLines = doc['polylines'];
    if (rawLines is! List) {
      throw const FormatException('polylines.json 的 polylines 不是数组');
    }
    final List<db.RoutePolylinesCompanion> rows = <db.RoutePolylinesCompanion>[];
    for (final Object? raw in rawLines) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('polylines.json 的元素不是对象');
      }
      final String line = _requireString(raw, 'line', polylinesFileName);
      final String direction = _requireString(raw, 'direction', polylinesFileName);
      if (direction != 'upper' && direction != 'down') {
        throw FormatException('polylines.json 的 direction 只能是 upper / down：$direction');
      }
      final String encoded = _requireString(raw, 'encoded', polylinesFileName);
      if (encoded.isEmpty) {
        throw const FormatException('polylines.json 的 encoded 不能是空串');
      }
      final Object? rawCount = raw['point_count'];
      if (rawCount is! int || rawCount < 2) {
        // 两个点才构成一条线。1 个点的「线」画不出来，是最常见的打包错误。
        throw FormatException('polylines.json 的 point_count 必须是 >= 2 的整数：$rawCount');
      }
      final String? routeId = idByName[line];
      if (routeId == null) {
        throw FormatException('polylines.json 的 line「$line」不在 routes.json 里');
      }
      rows.add(
        db.RoutePolylinesCompanion.insert(
          routeId: routeId,
          direction: direction,
          encoded: encoded,
          pointCount: rawCount,
        ),
      );
    }
    return rows;
  }

  Future<int?> _readMinSamples(PackSource source) async {
    final Map<String, dynamic>? doc = await _readJson(source, punctualityFileName);
    if (doc == null) {
      return null;
    }
    final Object? raw = doc['min_samples'];
    if (raw is int && raw > 0) {
      return raw;
    }
    return null;
  }

  Future<List<db.PunctualityBucketsCompanion>> _readPunctuality(PackSource source) async {
    final Map<String, dynamic>? doc = await _readJson(source, punctualityFileName);
    if (doc == null) {
      return const <db.PunctualityBucketsCompanion>[];
    }
    final Object? rawRoutes = doc['routes'];
    if (rawRoutes is! List) {
      throw const FormatException('punctuality.json 的 routes 不是数组');
    }
    final List<db.PunctualityBucketsCompanion> rows = <db.PunctualityBucketsCompanion>[];
    for (final Object? rawRoute in rawRoutes) {
      if (rawRoute is! Map<String, dynamic>) {
        throw const FormatException('punctuality.json 的 routes[] 元素不是对象');
      }
      final String line = _requireString(rawRoute, 'line', punctualityFileName);
      final String direction = _requireString(rawRoute, 'direction', punctualityFileName);
      final Object? buckets = rawRoute['buckets'];
      if (buckets is! List) {
        throw const FormatException('punctuality.json 的 buckets 不是数组');
      }
      for (final Object? rawBucket in buckets) {
        if (rawBucket is! Map<String, dynamic>) {
          throw const FormatException('punctuality.json 的 buckets[] 元素不是对象');
        }
        final String period = _requireString(rawBucket, 'period', punctualityFileName);
        final Object? samples = rawBucket['samples'];
        if (samples is! int || samples < 0) {
          throw FormatException('punctuality.json 的 samples 不是非负整数：$samples');
        }
        rows.add(
          db.PunctualityBucketsCompanion.insert(
            line: line,
            direction: direction,
            period: period,
            samples: samples,
            undecidedSamples: Value<int>(_optionalInt(rawBucket['undecided_samples']) ?? 0),
            unmatchedSamples: Value<int>(_optionalInt(rawBucket['unmatched_samples']) ?? 0),
            ambiguousSamples: Value<int>(_optionalInt(rawBucket['ambiguous_samples']) ?? 0),
            // 三个统计列**照抄 null**，不在这里做「不足就填 0」的补救（R2）。
            onTimeRatio: Value<double?>(_optionalDouble(rawBucket['on_time_ratio'])),
            medianDeviationSeconds: Value<int?>(
              _optionalInt(rawBucket['median_deviation_seconds']),
            ),
            p90DeviationSeconds: Value<int?>(_optionalInt(rawBucket['p90_deviation_seconds'])),
          ),
        );
      }
    }
    return rows;
  }

  Future<_AttendanceRows> _readAttendance(PackSource source) async {
    final Map<String, dynamic>? doc = await _readJson(source, attendanceFileName);
    if (doc == null) {
      return const _AttendanceRows(
        days: <db.AttendanceDaysCompanion>[],
        summaries: <db.AttendanceSummariesCompanion>[],
      );
    }
    final Object? rawRoutes = doc['routes'];
    if (rawRoutes is! List) {
      throw const FormatException('attendance.json 的 routes 不是数组');
    }
    final List<db.AttendanceDaysCompanion> days = <db.AttendanceDaysCompanion>[];
    final List<db.AttendanceSummariesCompanion> summaries = <db.AttendanceSummariesCompanion>[];
    for (final Object? rawRoute in rawRoutes) {
      if (rawRoute is! Map<String, dynamic>) {
        throw const FormatException('attendance.json 的 routes[] 元素不是对象');
      }
      final String line = _requireString(rawRoute, 'line', attendanceFileName);
      final String direction = _requireString(rawRoute, 'direction', attendanceFileName);
      final Object? rawDays = rawRoute['days'];
      if (rawDays is! List) {
        throw const FormatException('attendance.json 的 days 不是数组');
      }
      for (final Object? rawDay in rawDays) {
        if (rawDay is! Map<String, dynamic>) {
          throw const FormatException('attendance.json 的 days[] 元素不是对象');
        }
        final String date = _requireString(rawDay, 'date', attendanceFileName);
        final Object? vehicles = rawDay['vehicles'];
        final Object? observations = rawDay['observations'];
        if (vehicles is! int || vehicles < 0) {
          throw FormatException('attendance.json 的 vehicles 不是非负整数：$vehicles');
        }
        if (observations is! int || observations < 0) {
          throw FormatException('attendance.json 的 observations 不是非负整数：$observations');
        }
        days.add(
          db.AttendanceDaysCompanion.insert(
            line: line,
            direction: direction,
            date: date,
            vehicles: vehicles,
            observations: observations,
          ),
        );
      }
      summaries.add(
        db.AttendanceSummariesCompanion.insert(
          line: line,
          direction: direction,
          // `days` 为空时包契约要求这里是 null（§6.3），照抄而不是填 0。
          medianVehiclesPerDay: Value<int?>(_optionalInt(rawRoute['median_vehicles_per_day'])),
        ),
      );
    }
    return _AttendanceRows(days: days, summaries: summaries);
  }

  Future<Map<String, dynamic>?> _readJson(PackSource source, String path) async {
    final Uint8List? bytes = await source.read(path);
    if (bytes == null) {
      return null;
    }
    final Object? decoded = jsonDecode(utf8.decode(bytes, allowMalformed: false));
    if (decoded is! Map<String, dynamic>) {
      throw FormatException('$path 顶层不是对象');
    }
    return decoded;
  }
}

String _requireString(Map<String, dynamic> raw, String field, String file) {
  final Object? value = raw[field];
  if (value is! String || value.isEmpty) {
    throw FormatException('$file 的 $field 缺失或不是非空字符串');
  }
  return value;
}

int? _optionalInt(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is! int) {
    throw FormatException('期望整数，实际是 ${value.runtimeType}');
  }
  return value;
}

double? _optionalDouble(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is! num) {
    throw FormatException('期望数字，实际是 ${value.runtimeType}');
  }
  return value.toDouble();
}

/// `generated_at`（`2026-11-01T03:00:00Z`）→ [DateTime]。
///
/// 要求带时区：不带时区的时间戳在不同设备上解释成不同时刻，而 `pack_meta`
/// 存的是毫秒，解释错了就永远错下去。
DateTime _parseTimestamp(String text) {
  final DateTime? parsed = DateTime.tryParse(text);
  if (parsed == null) {
    throw FormatException('generated_at 不是合法时间戳：$text');
  }
  if (!parsed.isUtc && !text.contains(RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$'))) {
    throw FormatException('generated_at 缺少时区：$text');
  }
  return parsed.toUtc();
}

/// `coverage.from`（`2026-10-01`）→ 当天 00:00 UTC 的毫秒。
///
/// 为什么用 UTC 午夜而不是北京时间午夜：`coverage` 是**日历日区间**，不是时刻。
/// 存毫秒是为了沿用 `pack_meta` 的 `*_ms` 约定（drift 的 `dateTime()` 会丢毫秒，
/// 见 `tables.dart` 头注）。选 UTC 是为了让「同一份包在任何设备上得到同一个数」
/// —— 用本地时区解释会让同一份包在不同时区的设备上算出不同的毫秒值。
int? _parseDateMsOrNull(String? text) {
  if (text == null) {
    return null;
  }
  final DateTime? parsed = DateTime.tryParse('${text}T00:00:00Z');
  if (parsed == null) {
    throw FormatException('coverage 的日期不合法：$text');
  }
  return parsed.millisecondsSinceEpoch;
}

/// `route_stops.json` 的一行中间表示（只在解析阶段用）。
final class _RouteStopRow {
  const _RouteStopRow({required this.direction, required this.stopId, required this.sequence});

  final String direction;
  final String stopId;
  final int sequence;
}

/// 一个线路方向的首末班读入结果。
///
/// **不放进 `Route`**：首末班是方向属性（实测 308 条双方向线路里 175 条
/// 两方向不同），`Route` 代表线路。放进 `RouteDirections` 表才对得上：
/// 同一条线的上下行各自有自己的首末班。
final class _FirstLast {
  const _FirstLast({required this.first, required this.last, required this.segmentCount});

  /// 首班 `HH:MM`。
  final String first;

  /// 末班 `HH:MM`。
  final String last;

  /// 运营段数（`1` 全天一段、`2` 早晚两段）。
  final int segmentCount;
}

final class _AttendanceRows {
  const _AttendanceRows({required this.days, required this.summaries});

  final List<db.AttendanceDaysCompanion> days;
  final List<db.AttendanceSummariesCompanion> summaries;
}

/// 解析好的、准备入库的全部行。
final class _PackContent {
  const _PackContent({
    required this.routes,
    required this.stops,
    required this.routeDirections,
    required this.routeStops,
    required this.polylines,
    required this.metroLinks,
    required this.fares,
    required this.punctuality,
    required this.attendance,
    required this.attendanceSummaries,
    required this.minSamples,
  });

  final List<db.RoutesCompanion> routes;
  final List<db.StopsCompanion> stops;
  final List<db.RouteDirectionsCompanion> routeDirections;
  final List<db.RouteStopsCompanion> routeStops;
  final List<db.RoutePolylinesCompanion> polylines;
  final List<db.MetroLinksCompanion> metroLinks;
  final List<db.RouteFaresCompanion> fares;
  final List<db.PunctualityBucketsCompanion> punctuality;
  final List<db.AttendanceDaysCompanion> attendance;
  final List<db.AttendanceSummariesCompanion> attendanceSummaries;

  /// 包给出的 `min_samples`；`null` = 包里没写（读取侧退回默认 30）。
  final int? minSamples;
}
