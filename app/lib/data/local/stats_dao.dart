// 统计总览的读取实现（`docs/ai/TASKS.md` T5.3）。
//
// 为什么单独一个 DAO 而不是复用 `InsightsDao`：那个是按 (line, direction) 精确
// 查一条，N 条线路就是 N 次全表扫描；统计页要的是一次读出全部行再在内存里分组。
//
// 口径（`docs/ARCHITECTURE.md` §6.2）：
// - `on_time_ratio` 照抄库里的值，`null` 原样保留，绝不在这里补 0（R2）；
// - `attendance_summaries.median_vehicles_per_day` 为 null 就是 null；
// - `coverage` 来自 `pack_meta` 的生效行，两列都非空才算有覆盖区间；
//   任缺一列当作「本包不含统计」，不当成「覆盖 0 天」。
library;

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/direction.dart';
import '../../domain/entities/route_insights.dart' as e;
import '../../domain/entities/stats_overview.dart';
import '../../domain/repositories/stats_repository.dart';
import 'app_database.dart' as db;
import 'preferences_dao.dart';

/// `min_samples` 的本机偏好键。
///
/// 包在 `punctuality.json` 里给出真实值，导入时抄进来（见
/// `data/staticpack/staticpack_importer.dart` 的 `_readMinSamples`）。客户端**不**
/// 把默认 30 写死成结论：包说 15 就是 15，只有包里没有这个字段时才退回
/// `defaultStatsMinSamples`。
const String prefKeyStatsMinSamples = 'stats.minSamples';

final class StatsDao implements StatsRepository {
  StatsDao(this._db, {PreferencesDao? preferences}) : _preferences = preferences;

  final db.AppDatabase _db;

  /// 偏好读取（`min_samples`）。可选：只读统计时不需要它，测试也可以省略 ——
  /// 省略时退回 `defaultStatsMinSamples`，与「包里没写」同一条路径。
  final PreferencesDao? _preferences;

  @override
  Future<StatsOverview> overview() async {
    try {
      final _ActivePack? pack = await _activePack();
      final int minSamples = await _minSamples();

      final Map<_LineDirection, List<e.PunctualityBucket>> buckets = await _bucketsByDirection();
      final Map<_LineDirection, e.AttendanceStats> attendance = await _attendanceByDirection();

      // 行的来源是「准点率 ∪ 出勤」的键集合：只有出勤没有准点率的方向也是
      // 一条真数据，不能因为准点率空就整行丢掉。
      final Set<_LineDirection> keys = <_LineDirection>{...buckets.keys, ...attendance.keys};
      final List<RouteStatsEntry> entries = <RouteStatsEntry>[
        for (final _LineDirection key in keys)
          RouteStatsEntry(
            routeName: key.line,
            direction: key.direction,
            buckets: List<e.PunctualityBucket>.unmodifiable(
              buckets[key] ?? const <e.PunctualityBucket>[],
            ),
            attendance: attendance[key],
          ),
      ]..sort(_compareEntries);

      return StatsOverview(
        packVersion: pack?.version,
        coverage: pack?.coverage,
        minSamples: minSamples,
        entries: List<RouteStatsEntry>.unmodifiable(entries),
      );
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  /// 生效包（`pack_meta.is_active = true`）。没有生效行时为 null。
  Future<_ActivePack?> _activePack() async {
    final db.PackMetaData? row = await (_db.select(
      _db.packMeta,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    if (row == null) {
      return null;
    }
    // 两列都在才算有覆盖区间：只给一端是残缺数据，不能拿它算天数（R2）。
    final int? from = row.coverageFromMs;
    final int? to = row.coverageToMs;
    final StatsCoverage? coverage = (from == null || to == null)
        ? null
        : StatsCoverage(from: _utcDay(from), to: _utcDay(to));
    return _ActivePack(version: row.version, coverage: coverage);
  }

  Future<int> _minSamples() async {
    final PreferencesDao? preferences = _preferences;
    if (preferences == null) {
      return defaultStatsMinSamples;
    }
    final String? raw = await preferences.read(prefKeyStatsMinSamples);
    final int? parsed = raw == null ? null : int.tryParse(raw);
    // 负数或 0 不是合法下限（那等于「任何桶都给比率」），当作没设置。
    if (parsed == null || parsed <= 0) {
      return defaultStatsMinSamples;
    }
    return parsed;
  }

  Future<Map<_LineDirection, List<e.PunctualityBucket>>> _bucketsByDirection() async {
    final List<db.PunctualityBucket> rows = await _db.select(_db.punctualityBuckets).get()
      ..sort((db.PunctualityBucket a, db.PunctualityBucket b) {
        final int byLine = a.line.compareTo(b.line);
        if (byLine != 0) return byLine;
        final int byDirection = a.direction.compareTo(b.direction);
        if (byDirection != 0) return byDirection;
        return a.period.compareTo(b.period);
      });
    final Map<_LineDirection, List<e.PunctualityBucket>> result =
        <_LineDirection, List<e.PunctualityBucket>>{};
    for (final db.PunctualityBucket row in rows) {
      final Direction? direction = _directionOf(row.direction);
      if (direction == null) {
        // 方向串不是 upper/down：包里写了我们不认识的方向。跳过而不是猜成
        // upper —— 猜出来的行会以错误的方向展示（R2）。
        continue;
      }
      result
          .putIfAbsent(
            _LineDirection(line: row.line, direction: direction),
            () => <e.PunctualityBucket>[],
          )
          .add(_toBucket(row));
    }
    return result;
  }

  Future<Map<_LineDirection, e.AttendanceStats>> _attendanceByDirection() async {
    final List<db.AttendanceDay> dayRows = await _db.select(_db.attendanceDays).get()
      ..sort((db.AttendanceDay a, db.AttendanceDay b) {
        final int byLine = a.line.compareTo(b.line);
        if (byLine != 0) return byLine;
        final int byDirection = a.direction.compareTo(b.direction);
        if (byDirection != 0) return byDirection;
        return a.date.compareTo(b.date);
      });
    final List<db.AttendanceSummary> summaryRows = await _db.select(_db.attendanceSummaries).get();

    final Map<_LineDirection, int?> medians = <_LineDirection, int?>{};
    for (final db.AttendanceSummary row in summaryRows) {
      final Direction? direction = _directionOf(row.direction);
      if (direction == null) continue;
      medians[_LineDirection(line: row.line, direction: direction)] = row.medianVehiclesPerDay;
    }

    final Map<_LineDirection, List<e.AttendanceDayPoint>> days =
        <_LineDirection, List<e.AttendanceDayPoint>>{};
    for (final db.AttendanceDay row in dayRows) {
      final Direction? direction = _directionOf(row.direction);
      if (direction == null) continue;
      days
          .putIfAbsent(
            _LineDirection(line: row.line, direction: direction),
            () => <e.AttendanceDayPoint>[],
          )
          .add(
            e.AttendanceDayPoint(
              date: row.date,
              vehicles: row.vehicles,
              observations: row.observations,
            ),
          );
    }

    final Set<_LineDirection> keys = <_LineDirection>{...days.keys, ...medians.keys};
    return <_LineDirection, e.AttendanceStats>{
      for (final _LineDirection key in keys)
        key: e.AttendanceStats(
          medianVehiclesPerDay: medians[key],
          days: List<e.AttendanceDayPoint>.unmodifiable(
            days[key] ?? const <e.AttendanceDayPoint>[],
          ),
        ),
    };
  }

  static Direction? _directionOf(String raw) => switch (raw) {
    'upper' => Direction.upper,
    'down' => Direction.down,
    _ => null,
  };

  static e.PunctualityBucket _toBucket(db.PunctualityBucket row) => e.PunctualityBucket(
    period: row.period,
    samples: row.samples,
    onTimeRatio: row.onTimeRatio,
    medianDeviationSeconds: row.medianDeviationSeconds,
    p90DeviationSeconds: row.p90DeviationSeconds,
    undecidedSamples: row.undecidedSamples,
    unmatchedSamples: row.unmatchedSamples,
    ambiguousSamples: row.ambiguousSamples,
  );

  /// 毫秒 → UTC 日历日的零点。
  ///
  /// 用 UTC 而不是本地时区，与导入侧 `_parseDateMsOrNull` 把 `coverage` 存成
  /// UTC 午夜一致：同一份包在任何设备上显示同一个日期。
  static DateTime _utcDay(int ms) {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    return DateTime.utc(date.year, date.month, date.day);
  }

  /// 排序：线路名 → 方向（`upper` 在前）→ 稳定。
  static int _compareEntries(RouteStatsEntry a, RouteStatsEntry b) {
    final int byLine = a.routeName.compareTo(b.routeName);
    if (byLine != 0) {
      return byLine;
    }
    return a.direction.index.compareTo(b.direction.index);
  }
}

/// 生效包的最小信息。
final class _ActivePack {
  const _ActivePack({required this.version, required this.coverage});

  final String version;
  final StatsCoverage? coverage;
}

/// `(线路名, 方向)` 的组合键。
final class _LineDirection {
  const _LineDirection({required this.line, required this.direction});

  final String line;
  final Direction direction;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is _LineDirection && other.line == line && other.direction == direction);

  @override
  int get hashCode => Object.hash(line, direction);
}
