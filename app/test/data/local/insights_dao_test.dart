// `InsightsDao`：三张统计表 → 领域实体的映射。
//
// 重点不在「能读出来」，而在三处「未知不等于零」：
// 1. 包里没有这条线路 → `punctuality` 为空且 `attendance == null`；
// 2. 出勤有汇总行但没有每日行 → `attendance.isNotEmpty` 但 `days` 为空；
// 3. `onTimeRatio` 为 null（样本不足）不能被读成 0%。
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/local/insights_dao.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_insights.dart' as e;

void main() {
  late AppDatabase database;
  late InsightsDao dao;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    dao = InsightsDao(database);
  });

  tearDown(() => database.close());

  const RouteDirectionKey key = RouteDirectionKey(routeName: '248', direction: Direction.upper);

  Future<void> insertBucket({
    String line = '248',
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

  test('没有统计的线路返回空统计，而不是抛错或假数据', () async {
    final e.RouteInsights insights = await dao.insightsFor(key);

    expect(insights.punctuality, isEmpty);
    expect(insights.attendance, isNull);
    expect(insights.isEmpty, isTrue);
  });

  test('按线路名 + 方向过滤，并按时段排序', () async {
    await insertBucket(period: '16:00-20:00');
    await insertBucket(period: '06:00-10:00');
    await insertBucket(period: '10:00-16:00');
    // 干扰项：同线路的另一方向、别的线路。
    await insertBucket(period: '06:00-10:00', direction: 'down', ratio: 0.1);
    await insertBucket(period: '06:00-10:00', line: '249', ratio: 0.2);

    final e.RouteInsights insights = await dao.insightsFor(key);

    expect(insights.punctuality.map((e.PunctualityBucket b) => b.period).toList(), <String>[
      '06:00-10:00',
      '10:00-16:00',
      '16:00-20:00',
    ]);
    expect(insights.punctuality.first.onTimeRatio, 0.8);
  });

  test('样本不足时比率保持 null，读不成 0%', () async {
    await insertBucket(samples: 3, ratio: null, median: null, p90: null);

    final e.RouteInsights insights = await dao.insightsFor(key);

    expect(insights.punctuality.single.onTimeRatio, isNull);
    expect(insights.punctuality.single.hasRatio, isFalse);
  });

  test('出勤每日行按日期升序，汇总独立读出', () async {
    await database
        .into(database.attendanceDays)
        .insert(
          AttendanceDaysCompanion.insert(
            line: '248',
            direction: 'upper',
            date: '2026-11-02',
            vehicles: 9,
            observations: 120,
          ),
        );
    await database
        .into(database.attendanceDays)
        .insert(
          AttendanceDaysCompanion.insert(
            line: '248',
            direction: 'upper',
            date: '2026-11-01',
            vehicles: 8,
            observations: 100,
          ),
        );
    await database
        .into(database.attendanceSummaries)
        .insert(
          AttendanceSummariesCompanion.insert(
            line: '248',
            direction: 'upper',
            medianVehiclesPerDay: const Value<int?>(8),
          ),
        );

    final e.RouteInsights insights = await dao.insightsFor(key);

    expect(insights.attendance, isNotNull);
    expect(insights.attendance!.days.map((e.AttendanceDayPoint d) => d.date).toList(), <String>[
      '2026-11-01',
      '2026-11-02',
    ]);
    expect(insights.attendance!.medianVehiclesPerDay, 8);
  });

  test('只有汇总、没有每日行时仍是「有数据」，只是 days 为空', () async {
    await database
        .into(database.attendanceSummaries)
        .insert(
          AttendanceSummariesCompanion.insert(
            line: '248',
            direction: 'upper',
            medianVehiclesPerDay: const Value<int?>(7),
          ),
        );

    final e.RouteInsights insights = await dao.insightsFor(key);

    expect(insights.attendance, isNotNull);
    expect(insights.attendance!.days, isEmpty);
    expect(insights.attendance!.medianVehiclesPerDay, 7);
  });

  test('静态包版本取自生效的那一行 pack_meta，没有包就是 null', () async {
    // 版本以 `pack_meta.is_active = true` 那一行为准，不是 `app_prefs` 里
    // 另抄一份。抄一份的写法真机上出过问题：导入流程从来没写过那个 key，
    // 于是分析页底部永远显示「版本未知」，而 `pack_meta` 里明明有版本。
    expect((await dao.insightsFor(key)).packVersion, isNull);

    await database
        .into(database.packMeta)
        .insert(
          PackMetaCompanion.insert(
            version: 'v1-2026-11-30',
            generatedAtMs: 1,
            signature: 'sig',
            fileCount: 1,
            importedAtMs: 1,
            isActive: const Value<bool>(true),
          ),
        );

    expect((await dao.insightsFor(key)).packVersion, 'v1-2026-11-30');
  });

  test('有包但不是生效行时仍然是未知版本', () async {
    // 装过旧包又被新包取代的情形：旧行还在表里，但不是生效的那一行。
    // 拿它当版本号会让统计的出处说错。
    await database
        .into(database.packMeta)
        .insert(
          PackMetaCompanion.insert(
            version: 'v0-2026-10-01',
            generatedAtMs: 1,
            signature: 'sig',
            fileCount: 1,
            importedAtMs: 1,
          ),
        );

    expect((await dao.insightsFor(key)).packVersion, isNull);
  });
}
