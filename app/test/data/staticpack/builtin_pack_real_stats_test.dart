/// 内置包（`app/assets/staticpack/v1/`）的**真实资产**端到端测试。
///
/// 与 `builtin_pack_test.dart` 的分工：那份用 `test/fixtures/staticpack/`
/// 造出来的包（可任意篡改，测版本规则与失败路径）；这份读**仓库里真正要打进
/// APK 的字节**，钉三件事：
///
/// 1. 内置包能被 `PackInstaller` 验签并导入 —— 重建包时签名与 manifest
///    摘要任何一处对不上，这里先红，而不是等到真机启动才发现没线路。
/// 2. `StatsDao.overview()` 能读出 `punctuality`/`attendance` 的投影 ——
///    T5.3 统计页的数据源，导入链路断了整页会显示「本包不含统计数据」。
/// 3. 出勤有真数（逐日 `vehicles`）—— 证明包里的统计不是空壳。
///
/// 断言不写死具体版本号与条数：包会随采集重建，写死会变成每次都要改的
/// 假失败。版本对齐 manifest，条数只要求非空。
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/catalog_dao.dart';
import 'package:puretransit/data/local/preferences_dao.dart';
import 'package:puretransit/data/local/stats_dao.dart';
import 'package:puretransit/data/staticpack/ed25519_verifier.dart';
import 'package:puretransit/data/staticpack/pack_installer.dart';
import 'package:puretransit/data/staticpack/pack_verifier.dart';
import 'package:puretransit/domain/entities/metro_link.dart';
import 'package:puretransit/domain/entities/stats_overview.dart';

/// 真实内置包目录（相对 `app/`，测试的工作目录就是 `app/`）。
const String _builtinDir = 'assets/staticpack/v1';

String _manifestVersion() {
  final Map<String, dynamic> manifest =
      jsonDecode(File('$_builtinDir/manifest.json').readAsStringSync()) as Map<String, dynamic>;
  return manifest['version'] as String;
}

void main() {
  late db.AppDatabase database;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('内置包验签通过并导入，版本与 manifest 一致', () async {
    final Directory root = Directory(_builtinDir);
    expect(
      root.existsSync(),
      isTrue,
      reason: '缺 $_builtinDir，先跑 pipeline/tools/build_builtin_pack.py',
    );

    final PackInstaller installer = PackInstaller(database: database, verifier: Ed25519Verifier());
    final PackInstallOutcome outcome = await installer.install(DirectoryPackSource(root));

    expect(outcome.installed, isTrue, reason: outcome.failure?.code ?? '');
    expect(outcome.version, _manifestVersion());
  });

  test('统计投影读得出来：有覆盖区间，线路方向非空，出勤带逐日车数', () async {
    final PackInstaller installer = PackInstaller(database: database, verifier: Ed25519Verifier());
    final PackInstallOutcome outcome = await installer.install(
      DirectoryPackSource(Directory(_builtinDir)),
    );
    expect(outcome.installed, isTrue, reason: outcome.failure?.code ?? '');

    final StatsDao dao = StatsDao(database, preferences: PreferencesDao(database));
    final StatsOverview overview = await dao.overview();

    expect(overview.packVersion, _manifestVersion());
    expect(overview.minSamples, defaultStatsMinSamples);
    expect(overview.hasCoverage, isTrue, reason: '内置包应带 coverage 区间');
    expect(overview.entries, isNotEmpty, reason: '统计页至少要有一行线路方向');

    final bool anyAttendance = overview.entries.any(
      (RouteStatsEntry entry) => (entry.attendance?.days ?? const <Object>[]).isNotEmpty,
    );
    expect(anyAttendance, isTrue, reason: '出勤应有逐日观测，不是空壳');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('地铁接驳导入：248 路上行能读出 3 号线换乘标志', () async {
    final PackInstaller installer = PackInstaller(database: database, verifier: Ed25519Verifier());
    final PackInstallOutcome outcome = await installer.install(
      DirectoryPackSource(Directory(_builtinDir)),
    );
    expect(outcome.installed, isTrue, reason: outcome.failure?.code ?? '');

    final CatalogDao dao = CatalogDao(database);
    final Map<(String, String), Map<int, List<MetroLink>>> all = await dao.loadAllMetroLinks();

    // 真包从 CMD=103 的 `StationRelatedRouteName` 抽了三千多条接驳，必须非空。
    expect(all, isNotEmpty, reason: '内置包应带 metro_links.json 并被导入');

    // 248 路（包内名带 `·` 后缀）上行实测接 3 号线（红 f11b04）。
    final String? route248Id = await _routeIdByName(database, '248');
    expect(route248Id, isNotNull, reason: '内置包应含 248· 线路');
    final Map<int, List<MetroLink>> upper = all[(route248Id!, 'upper')] ?? <int, List<MetroLink>>{};
    expect(upper, isNotEmpty, reason: '248 路上行应有地铁接驳');
    final MetroLink link = upper.values.expand((List<MetroLink> l) => l).first;
    expect(link.metroColor, isNotEmpty);
    expect(link.stationSequence, greaterThanOrEqualTo(1), reason: '站序是 1 基');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('票价导入：248 路读出「票价2元」，分段计价的线路是 null 不是 0', () async {
    final PackInstaller installer = PackInstaller(database: database, verifier: Ed25519Verifier());
    final PackInstallOutcome outcome = await installer.install(
      DirectoryPackSource(Directory(_builtinDir)),
    );
    expect(outcome.installed, isTrue, reason: outcome.failure?.code ?? '');

    final String? maybeId = await _routeIdByName(database, '248');
    final String route248Id = maybeId ?? (throw StateError('内置包应含 248 线路'));
    final List<db.RouteFare> rows = await (database.select(
      database.routeFares,
    )..where((t) => t.routeId.equals(route248Id))).get();
    expect(rows, isNotEmpty, reason: '内置包应带 route_fares.json 并被导入');

    final db.RouteFare upper = rows.firstWhere((db.RouteFare r) => r.direction == 'upper');
    expect(upper.fareYuan, 2.0, reason: '248 路上行实测 2 元一票制');
    expect(upper.fareRaw, contains('换乘'), reason: '原话要原样保留，界面显示未知时不编数字');

    // 认不出金额的行必须是 NULL。写 0 会被读成「查到了且免费」（R2）。
    final List<db.RouteFare> unknown = await (database.select(
      database.routeFares,
    )..where((t) => t.fareYuan.isNull())).get();
    expect(unknown, isNotEmpty, reason: '实测有「以上车司机告知为准」「分段收费2-5元」这类认不出金额的线路');
    // 认不出金额的行分两种：有原话（「以上车司机告知为准」「分段收费2-5元」），
    // 和上游只给了空串。前者要留原话，界面显示「票价未知」；后者这行整段不画。
    // 断言「存在带原话的那一类」——两类都不存在说明解析把什么都认成了金额。
    expect(
      unknown.where((db.RouteFare row) => row.fareRaw.isNotEmpty),
      isNotEmpty,
      reason: '认不出金额时必须留下原话，否则界面只能显示未知',
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Future<String?> _routeIdByName(db.AppDatabase database, String needle) async {
  final List<db.Route> rows = await database.select(database.routes).get();
  for (final db.Route r in rows) {
    if (r.id.contains(needle)) {
      return r.id;
    }
  }
  return null;
}
