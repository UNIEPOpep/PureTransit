// `StatsDao`：三张统计表 + `pack_meta` + 偏好 → 整包读模型（T5.3）。
//
// 重点同样不在「能读出来」，而在三处「未知不等于零」：
// 1. `pack_meta` 没有生效行 / coverage 两端缺一 → `coverage == null`（整页空态）；
// 2. 只出勤没准点率的方向也是一行（不能因为准点率空就丢）；
// 3. 不认识的方向串跳过，不猜成 `upper`。
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/local/preferences_dao.dart';
import 'package:puretransit/data/local/stats_dao.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_insights.dart' as e;
import 'package:puretransit/domain/entities/stats_overview.dart';

void main() {
  late AppDatabase database;
  late PreferencesDao preferences;
  late StatsDao dao;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    preferences = PreferencesDao(database);
    dao = StatsDao(database, preferences: preferences);
  });

  tearDown(() => database.close());

  Future<void> insertBucket({
    String line = '248路',
    String direction = 'upper',
    String period = '06:00-10:00',
    int samples = 40,
    double? ratio = 0.8,
    int? median = 90,
    int? p90 = 300,
  }) {
    return database
        .into(database.punctualityBuckets)
        .insert(
          PunctualityBucketsCompanion.insert(
            line: line,
            direction: direction,
            period: period,
            samples: samples,
            onTimeRatio: Value<double?>(ratio),
            medianDeviationSeconds: Value<int?>(median),
            p90DeviationSeconds: Value<int?>(p90),
          ),
        );
  }

  Future<void> insertAttendanceDay({
    String line = '248路',
    String direction = 'upper',
    String date = '2026-10-01',
    int vehicles = 12,
    int observations = 340,
  }) {
    return database
        .into(database.attendanceDays)
        .insert(
          AttendanceDaysCompanion.insert(
            line: line,
            direction: direction,
            date: date,
            vehicles: vehicles,
            observations: observations,
          ),
        );
  }

  Future<void> insertAttendanceSummary({
    String line = '248路',
    String direction = 'upper',
    int? median = 12,
  }) {
    return database
        .into(database.attendanceSummaries)
        .insert(
          AttendanceSummariesCompanion.insert(
            line: line,
            direction: direction,
            medianVehiclesPerDay: Value<int?>(median),
          ),
        );
  }

  Future<void> insertPack({
    String version = '2026.12.09',
    int? coverageFromMs,
    int? coverageToMs,
    bool active = true,
  }) {
    return database
        .into(database.packMeta)
        .insert(
          PackMetaCompanion.insert(
            version: version,
            generatedAtMs: 0,
            coverageFromMs: Value<int?>(coverageFromMs),
            coverageToMs: Value<int?>(coverageToMs),
            signature: 'x',
            fileCount: 1,
            importedAtMs: 0,
            isActive: Value<bool>(active),
          ),
        );
  }

  test('没有生效包 → coverage 为 null（整页「本包不含统计数据」的口径）', () async {
    await insertBucket();
    final StatsOverview overview = await dao.overview();

    expect(overview.hasCoverage, isFalse);
    // 行还在：数据与覆盖区间是两件事。
    expect(overview.entries, hasLength(1));
    expect(overview.packVersion, isNull);
  });

  test('生效包 coverage 只写一端 → 当作没有覆盖区间，不拿一端算天数', () async {
    final int onlyFrom = DateTime.utc(2026, 10, 1).millisecondsSinceEpoch;
    await insertPack(coverageFromMs: onlyFrom);
    await insertBucket();

    final StatsOverview overview = await dao.overview();

    expect(overview.coverage, isNull);
    expect(overview.hasCoverage, isFalse);
  });

  test('生效包两端都有 → coverage 正确、版本读出生效行', () async {
    final int from = DateTime.utc(2026, 10, 1).millisecondsSinceEpoch;
    final int to = DateTime.utc(2026, 10, 31).millisecondsSinceEpoch;
    await insertPack(coverageFromMs: from, coverageToMs: to);
    await insertBucket();

    final StatsOverview overview = await dao.overview();

    expect(overview.hasCoverage, isTrue);
    expect(overview.coverage!.label, '2026-10-01 ~ 2026-10-31');
    expect(overview.coverage!.days, 31);
    expect(overview.packVersion, '2026.12.09');
  });

  test('只出勤没准点率的方向也是一行；只准点率没出勤的也是一行', () async {
    await insertAttendanceSummary(line: '248路', direction: 'upper', median: 12);
    await insertAttendanceDay(line: '248路', direction: 'upper');
    await insertBucket(line: '249路', direction: 'down');

    final StatsOverview overview = await dao.overview();

    final Map<String, RouteStatsEntry> byLine = <String, RouteStatsEntry>{
      for (final RouteStatsEntry entry in overview.entries) entry.routeName: entry,
    };
    expect(byLine.keys.toSet(), <String>{'248路', '249路'});

    final RouteStatsEntry attendanceOnly = byLine['248路']!;
    expect(attendanceOnly.buckets, isEmpty);
    expect(attendanceOnly.attendance, isNotNull);
    expect(attendanceOnly.attendance!.medianVehiclesPerDay, 12);

    final RouteStatsEntry punctualityOnly = byLine['249路']!;
    expect(punctualityOnly.buckets, hasLength(1));
    expect(punctualityOnly.attendance, isNull);
  });

  test('准点率按 period 字典序排列，不做插值、不补缺时段', () async {
    await insertBucket(period: '16:00-20:00');
    await insertBucket(period: '06:00-10:00');
    // 故意只给两段：缺的段不能被补成一行。

    final StatsOverview overview = await dao.overview();

    final List<String> periods = overview.entries.single.buckets
        .map((e.PunctualityBucket b) => b.period)
        .toList();
    expect(periods, <String>['06:00-10:00', '16:00-20:00']);
  });

  test('不认识的方向串跳过，不猜成 upper', () async {
    await insertBucket(direction: 'upper');
    await insertBucket(direction: 'sideways', period: '10:00-16:00', ratio: 0.1);

    final StatsOverview overview = await dao.overview();

    expect(overview.entries, hasLength(1));
    expect(overview.entries.single.direction, Direction.upper);
  });

  test('min_samples 从偏好读；没有偏好行时退回契约默认 30', () async {
    await insertBucket();

    expect((await dao.overview()).minSamples, defaultStatsMinSamples);

    await preferences.write(prefKeyStatsMinSamples, '50');
    expect((await dao.overview()).minSamples, 50);

    // 非法值（0 / 负数 / 非数字）当作没设置，不当作「任何桶都给比率」。
    await preferences.write(prefKeyStatsMinSamples, '0');
    expect((await dao.overview()).minSamples, defaultStatsMinSamples);
    await preferences.write(prefKeyStatsMinSamples, 'abc');
    expect((await dao.overview()).minSamples, defaultStatsMinSamples);
  });

  test('表全空 → 有 coverage 但没有任何行：isEmpty 为 true，entries 空', () async {
    final int from = DateTime.utc(2026, 10, 1).millisecondsSinceEpoch;
    final int to = DateTime.utc(2026, 10, 2).millisecondsSinceEpoch;
    await insertPack(coverageFromMs: from, coverageToMs: to);

    final StatsOverview overview = await dao.overview();

    expect(overview.hasCoverage, isTrue);
    expect(overview.isEmpty, isTrue);
    expect(overview.entries, isEmpty);
  });

  test('排序：线路名 → 方向（upper 在前）', () async {
    await insertBucket(line: '249路', direction: 'upper');
    await insertBucket(line: '248路', direction: 'down');
    await insertBucket(line: '248路', direction: 'upper');

    final StatsOverview overview = await dao.overview();

    expect(
      overview.entries.map((RouteStatsEntry e) => '${e.routeName}/${e.direction.name}').toList(),
      <String>['248路/upper', '248路/down', '249路/upper'],
    );
  });

  test('onTimeRatio 为 null 原样保留，不读成 0', () async {
    await insertBucket(samples: 12, ratio: null, median: null, p90: null);

    final StatsOverview overview = await dao.overview();
    final e.PunctualityBucket bucket = overview.entries.single.buckets.single;

    expect(bucket.samples, 12);
    expect(bucket.onTimeRatio, isNull);
  });
}
