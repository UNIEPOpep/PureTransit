// 从本地库读历史统计（`stats/punctuality.json` / `stats/attendance.json`
// 已由 `StaticPackImporter` 落成三张表：`punctuality_buckets`、
// `attendance_days`、`attendance_summaries`）。
//
// 为什么读库而不是读 JSON：导入时已经把「哪条线路、哪个方向、哪个时段」
// 拆成了主键，再解析一遍 JSON 等于把同一套解析规则写两遍，两处一旦不一致
// 就会出现「图上有、表里没有」。
//
// 生成的行类与实体同名（`PunctualityBucket` 既是表行也是实体），所以数据库
// 侧统一加 `db.` 前缀、实体侧加 `e.` 前缀：drift 的行类是表结构的镜像，
// 实体的字段是我们对外承诺的形状，两者不该混用。
library;

import 'package:drift/drift.dart';

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/entities/route_direction_key.dart';
import '../../domain/entities/route_insights.dart' as e;
import '../../domain/repositories/insights_repository.dart';
import 'app_database.dart' as db;

/// 统计表的读取实现。
///
/// `line` 存的**不带方向**的线路名（与 `routes.name` 同源），方向单独一列；
/// 所以查询条件是「名字 + 方向名」两列等值，不是拼一个复合键。
final class InsightsDao implements InsightsRepository {
  InsightsDao(this._db);

  final db.AppDatabase _db;

  @override
  Future<e.RouteInsights> insightsFor(RouteDirectionKey directionKey) async {
    try {
      final List<e.PunctualityBucket> punctuality = await _punctuality(directionKey);
      final e.AttendanceStats? attendance = await _attendance(directionKey);
      return e.RouteInsights(
        punctuality: List<e.PunctualityBucket>.unmodifiable(punctuality),
        attendance: attendance,
        packVersion: await _packVersion(),
      );
    } on Failure {
      rethrow;
    } catch (error, stackTrace) {
      throw Failure.fromException(ErrorCodes.dbQueryFailed, error, stackTrace);
    }
  }

  Future<List<e.PunctualityBucket>> _punctuality(RouteDirectionKey key) async {
    final List<db.PunctualityBucket> rows =
        await (_db.select(_db.punctualityBuckets)..where((db.$PunctualityBucketsTable t) {
                return t.line.equals(key.routeName) & t.direction.equals(key.direction.name);
              }))
              .get()
          ..sort((db.PunctualityBucket a, db.PunctualityBucket b) => a.period.compareTo(b.period));
    return <e.PunctualityBucket>[for (final db.PunctualityBucket row in rows) _toBucket(row)];
  }

  static e.PunctualityBucket _toBucket(db.PunctualityBucket row) {
    return e.PunctualityBucket(
      period: row.period,
      samples: row.samples,
      onTimeRatio: row.onTimeRatio,
      medianDeviationSeconds: row.medianDeviationSeconds,
      p90DeviationSeconds: row.p90DeviationSeconds,
      undecidedSamples: row.undecidedSamples,
      unmatchedSamples: row.unmatchedSamples,
      ambiguousSamples: row.ambiguousSamples,
    );
  }

  Future<e.AttendanceStats?> _attendance(RouteDirectionKey key) async {
    final List<db.AttendanceDay> days =
        await (_db.select(_db.attendanceDays)..where((db.$AttendanceDaysTable t) {
              return t.line.equals(key.routeName) & t.direction.equals(key.direction.name);
            }))
            .get();
    final db.AttendanceSummary? summary =
        await (_db.select(_db.attendanceSummaries)..where((db.$AttendanceSummariesTable t) {
              return t.line.equals(key.routeName) & t.direction.equals(key.direction.name);
            }))
            .getSingleOrNull();

    if (days.isEmpty && summary == null) {
      // 两处都没有 = 包里没有这项数据。**不返回空对象**：空对象会让页面
      // 以为「有统计但都是 0」，那是把未知包装成已知（R2）。
      return null;
    }
    final List<e.AttendanceDayPoint> points = <e.AttendanceDayPoint>[
      for (final db.AttendanceDay day in days)
        e.AttendanceDayPoint(
          date: day.date,
          vehicles: day.vehicles,
          observations: day.observations,
        ),
    ]..sort((e.AttendanceDayPoint a, e.AttendanceDayPoint b) => a.date.compareTo(b.date));
    return e.AttendanceStats(
      medianVehiclesPerDay: summary?.medianVehiclesPerDay,
      days: List<e.AttendanceDayPoint>.unmodifiable(points),
    );
  }

  /// 生效的静态包版本，取自 `pack_meta.is_active = true` 那一行。
  ///
  /// 不从 `app_prefs` 另抄一份：真机上就是这么错的 —— 那个 key 只有读的人、
  /// 没有写的人，分析页底部永远显示「版本未知」，而 `pack_meta` 里明明有版本。
  /// 一张表只留一处权威来源，就没有「两处不一致」这种可能。
  ///
  /// 没有生效行（还没装包、或只有被取代的旧行）时返回 `null`，由展示层说
  /// 「版本未知」，不编一个版本号（R2）。
  Future<String?> _packVersion() async {
    final db.PackMetaData? row = await (_db.select(
      _db.packMeta,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    return row?.version;
  }
}
