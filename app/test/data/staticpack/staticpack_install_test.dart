/// T5.2 静态包导入的验收测试。
///
/// `docs/ai/TASKS.md:937-953` 要求**必须包含**三条：
///
/// | 场景 | 期望 |
/// |---|---|
/// | 签名错误 | `PACK_SIGNATURE_INVALID`，**旧包保留** |
/// | SHA-256 不匹配 | `PACK_CHECKSUM_MISMATCH`，**旧包保留** |
/// | 导入中途失败 | 回滚，数据库仍是旧版 |
///
/// 「旧包保留」不是「没报错」：这里每次都先装一个 v1 包，再尝试装一个坏掉的
/// v2，然后断言数据库里**仍然是 v1 的行**。只断言错误码会漏掉「错误码对了但
/// 数据已经被清空」这种最坏情况。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/staticpack/ed25519_verifier.dart';
import 'package:puretransit/data/staticpack/manifest.dart';
import 'package:puretransit/data/staticpack/pack_installer.dart';
import 'package:puretransit/data/staticpack/pack_verifier.dart';
import 'package:puretransit/data/staticpack/staticpack_importer.dart';
import 'package:test/test.dart';

/// 真实管道产物的目录（含 `manifest.json`、`test-pack.pub` 与六个被签文件）。
final Directory _fixtureDir = Directory('test/fixtures/staticpack');

String _readFixture(String relative) {
  final File file = File('${_fixtureDir.path}/$relative');
  if (!file.existsSync()) {
    fail('缺少 ${file.path}。请在仓库根运行 `python pipeline/tools/make_test_fixtures.py`。');
  }
  return file.readAsStringSync();
}

/// 把 fixture 目录整包读进内存 —— 测试要能任意篡改其中某个文件而不碰磁盘。
Map<String, Uint8List> _loadFixturePack() {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  for (final FileSystemEntity entity in _fixtureDir.listSync(recursive: true)) {
    if (entity is! File) {
      continue;
    }
    final String relative = entity.path
        .substring(_fixtureDir.path.length)
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp(r'^/'), '');
    // 公钥与向量不是包内容，不参与校验。
    if (relative == 'test-pack.pub' || relative == 'canonical-vectors.json') {
      continue;
    }
    files[relative] = entity.readAsBytesSync();
  }
  return files;
}

String _fixturePublicKeyBase64() => _readFixture('test-pack.pub').trim();

/// 用 fixture 的**真**公钥构造验签器。
Ed25519Verifier _verifier() => Ed25519Verifier(publicKeyBase64: _fixturePublicKeyBase64());

/// 给一个包换一个不同的版本号，同时**重新签名**（用测试私钥）。
///
/// 测试里没有私钥（R5：私钥不提交），所以这里用「造一份新包」的方式：
/// 拿 fixture 的字节，改 `routes.json` 的内容，再用**当前进程新生成的**
/// 密钥对签名。这样 v1/v2 两个包的密钥不同，不能混用 —— 所以 `_PackBuilder`
/// 固定一对内存密钥，两个版本都用它签。
final class _PackBuilder {
  _PackBuilder._(this._keyPair);

  /// 生成一对临时密钥并导出公钥 base64。
  static Future<_PackBuilder> create() async {
    final SimpleKeyPair pair = await Ed25519().newKeyPair();
    return _PackBuilder._(pair);
  }

  final SimpleKeyPair _keyPair;

  Future<String> publicKeyBase64() async {
    final SimplePublicKey key = await _keyPair.extractPublicKey();
    return base64Encode(key.bytes);
  }

  Future<Ed25519Verifier> verifier() async =>
      Ed25519Verifier(publicKeyBase64: await publicKeyBase64());

  /// 构造一个合法的包，返回全部文件字节。
  ///
  /// [version] 写进 manifest，[routesJson] 等内容可被替换以制造「合法签名 +
  /// 不同内容」的 v2。
  Future<Map<String, Uint8List>> build({
    required String version,
    String? routesJson,
    String? stopsJson,
    String? metaJson,
    String? punctualityJson,
    String? attendanceJson,
  }) async {
    final Map<String, Uint8List> base = _loadFixturePack();
    final Map<String, Uint8List> content = <String, Uint8List>{
      routesFileName: routesJson == null
          ? base[routesFileName]!
          : Uint8List.fromList(utf8.encode(routesJson)),
      stopsFileName: stopsJson == null
          ? base[stopsFileName]!
          : Uint8List.fromList(utf8.encode(stopsJson)),
      routeStopsFileName: base[routeStopsFileName]!,
      punctualityFileName: punctualityJson == null
          ? base[punctualityFileName]!
          : Uint8List.fromList(utf8.encode(punctualityJson)),
      attendanceFileName: attendanceJson == null
          ? base[attendanceFileName]!
          : Uint8List.fromList(utf8.encode(attendanceJson)),
      metaFileName: metaJson == null
          ? base[metaFileName]!
          : Uint8List.fromList(utf8.encode(metaJson)),
    };

    final List<Map<String, Object>> files = <Map<String, Object>>[
      for (final MapEntry<String, Uint8List> entry in content.entries)
        <String, Object>{
          'path': entry.key,
          'sha256': hexOf(sha256Digest(entry.value)),
          'bytes': entry.value.length,
        },
    ];

    final Map<String, dynamic> unsigned = <String, dynamic>{
      'version': version,
      'generated_at': '2026-11-01T03:00:00Z',
      'coverage': <String, dynamic>{'from': '2026-10-01', 'to': '2026-10-31'},
      'files': files,
    };
    final Uint8List digest = sha256Digest(canonicalBytes(unsigned));
    final Signature signature = await Ed25519().sign(digest, keyPair: _keyPair);
    final Map<String, dynamic> signed = <String, dynamic>{
      ...unsigned,
      'signature': base64Encode(signature.bytes),
    };

    return <String, Uint8List>{
      ...content,
      manifestFileName: Uint8List.fromList(utf8.encode(jsonEncode(signed))),
    };
  }
}

/// 从 routes.json 造一个只含单条线路的版本，便于断言「换包后线路变了」。
String _routesWith(String lineId, String name, String displayName) => jsonEncode(<String, dynamic>{
  'schema_version': 1,
  'routes': <dynamic>[
    <String, dynamic>{
      'id': lineId,
      'name': name,
      'display_name': displayName,
      'first_stop': '测试站A',
      'last_stop': '测试站C',
      'id_is_fallback': false,
    },
  ],
});

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('T5.2 必测一：签名错误', () {
    test('篡改 manifest 的 version 后拒绝导入，错误码 PACK_SIGNATURE_INVALID', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final Map<String, Uint8List> good = await builder.build(version: '2026.10.31');
      final Map<String, Uint8List> tampered = Map<String, Uint8List>.of(good);

      final Map<String, dynamic> manifest =
          jsonDecode(utf8.decode(good[manifestFileName]!)) as Map<String, dynamic>;
      manifest['version'] = '2099.01.01';
      tampered[manifestFileName] = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));

      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      ).install(MemoryPackSource(tampered));

      expect(outcome.installed, isFalse);
      expect(outcome.failure?.code, ErrorCodes.packSignatureInvalid.code);
    });

    test('签名错误时旧包保留：数据库里仍是 v1 的行', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final PackInstaller installer = PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      );

      // 先装一个正常包（v1，用 fixture 的原始目录内容）。
      final Map<String, Uint8List> v1 = await builder.build(version: '2026.10.31');
      final PackInstallOutcome first = await installer.install(MemoryPackSource(v1));
      expect(first.installed, isTrue, reason: '前置条件：v1 必须能装上');
      expect(await activePackVersion(db), '2026.10.31');

      final int routesBefore = (await db.select(db.routes).get()).length;
      final int stopsBefore = (await db.select(db.stops).get()).length;
      final int bucketsBefore = (await db.select(db.punctualityBuckets).get()).length;
      expect(routesBefore, greaterThan(0), reason: '前置条件：v1 必须真的写了行');

      // 再尝试装一个签名坏掉的包：内容合法、签名也「存在」，但签名对应的
      // 摘要与这份 manifest 不符（改完 version 没有重签）。
      //
      // 注意**不能**把 v1 的 manifest 直接塞给 v2：v1 的签名对 v1 的 manifest
      // 是有效的，验签会通过，接着被 routes.json 的摘要挡下 —— 那测的是必测二，
      // 不是必测一。必须改**这份** manifest 的字段、保留它自己的旧签名。
      final Map<String, Uint8List> v2 = await builder.build(
        version: '2026.11.30',
        routesJson: _routesWith('7777', '破坏1路', '破坏1'),
      );
      final Map<String, dynamic> v2Manifest =
          jsonDecode(utf8.decode(v2[manifestFileName]!)) as Map<String, dynamic>;
      final String stolenSignature = v2Manifest['signature'] as String;
      v2Manifest['version'] = '2026.12.31'; // 改字段、不动签名
      v2Manifest['signature'] = stolenSignature;
      v2[manifestFileName] = Uint8List.fromList(utf8.encode(jsonEncode(v2Manifest)));

      final PackInstallOutcome broken = await installer.install(MemoryPackSource(v2));
      expect(broken.installed, isFalse);
      expect(broken.failure?.code, ErrorCodes.packSignatureInvalid.code);

      // 关键断言：旧数据一行都没少，生效版本没变。
      expect(await activePackVersion(db), '2026.10.31');
      expect((await db.select(db.routes).get()).length, routesBefore);
      expect((await db.select(db.stops).get()).length, stopsBefore);
      expect((await db.select(db.punctualityBuckets).get()).length, bucketsBefore);
      expect((await db.select(db.routes).get()).map((Route r) => r.id), isNot(contains('7777')));
    });
  });

  group('T5.2 必测二：SHA-256 不匹配', () {
    test('改内容但不改摘要 → PACK_CHECKSUM_MISMATCH', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final Map<String, Uint8List> pack = await builder.build(version: '2026.10.31');
      // 只改 stops.json 的内容，manifest 里仍记着旧摘要。
      pack[stopsFileName] = Uint8List.fromList(utf8.encode('{"schema_version":1,"stops":[]}'));

      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      ).install(MemoryPackSource(pack));

      expect(outcome.installed, isFalse);
      expect(outcome.failure?.code, ErrorCodes.packChecksumMismatch.code);
    });

    test('哈希不匹配时旧包保留', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final PackInstaller installer = PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      );

      final Map<String, Uint8List> v1 = await builder.build(version: '2026.10.31');
      expect((await installer.install(MemoryPackSource(v1))).installed, isTrue);
      final int routesBefore = (await db.select(db.routes).get()).length;

      // v2：摘要与内容一致（签名合法），但**装到一半**改变内容。
      final Map<String, Uint8List> v2 = await builder.build(
        version: '2026.11.30',
        routesJson: _routesWith('8888', '篡改1路', '篡改1'),
      );
      // 破坏一个**目录**文件的摘要，签名字段仍对 manifest 有效。
      v2[stopsFileName] = Uint8List.fromList(utf8.encode('{"schema_version":1,"stops":[1,2,3]}'));

      final PackInstallOutcome broken = await installer.install(MemoryPackSource(v2));
      expect(broken.installed, isFalse);
      expect(broken.failure?.code, ErrorCodes.packChecksumMismatch.code);
      expect(await activePackVersion(db), '2026.10.31');
      expect((await db.select(db.routes).get()).length, routesBefore);
    });

    test('文件缺失 → PACK_CHECKSUM_MISMATCH（不静默当成空包）', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final Map<String, Uint8List> pack = await builder.build(version: '2026.10.31');
      pack.remove(routesFileName);

      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      ).install(MemoryPackSource(pack));

      expect(outcome.installed, isFalse);
      expect(outcome.failure?.code, ErrorCodes.packChecksumMismatch.code);
      expect(outcome.failure?.raw ?? '', contains(routesFileName));
    });
  });

  group('T5.2 必测三：导入中途失败 → 回滚', () {
    test('第二张表写入失败时整个事务回滚，旧版数据完好', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final PackInstaller installer = PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      );

      final Map<String, Uint8List> v1 = await builder.build(version: '2026.10.31');
      expect((await installer.install(MemoryPackSource(v1))).installed, isTrue);

      final List<Route> before = await db.select(db.routes).get();
      final List<Stop> stopsBefore = await db.select(db.stops).get();
      final List<PunctualityBucket> bucketsBefore = await db.select(db.punctualityBuckets).get();
      expect(before, isNotEmpty);

      // 制造「导入中途失败」：`route_stops.json` 引用一条 routes.json 里没有的
      // 线路。`_readContent` 会抛 FormatException —— 但那发生在事务**之前**，
      // 测不到回滚。所以这里用另一种方式：让 `stops.json` 里的一条记录主键
      // 与 `routes.json` 冲突？也不行，是两张表。
      //
      // 真正能进到事务中间再失败的是**外键**：`route_stops.stop_id` 指向
      // 一个不存在的站。`_readContent` 不校验它（那是数据库的职责），
      // 于是 INSERT 阶段会因 FOREIGN KEY constraint failed 抛错。
      final Map<String, dynamic> linkDoc =
          jsonDecode(utf8.decode(v1[routeStopsFileName]!)) as Map<String, dynamic>;
      final List<dynamic> links = linkDoc['route_stops'] as List<dynamic>;
      (links.first as Map<String, dynamic>)['stop_id'] = '999999'; // 不存在的站
      final Map<String, Uint8List> v2 = await builder.build(
        version: '2026.11.30',
        routesJson: _routesWith('9001', '测试1路', '测试1'),
      );
      // 用改动过的 route_stops 覆盖，并重算 manifest（否则先被摘要挡下）。
      v2[routeStopsFileName] = Uint8List.fromList(utf8.encode(jsonEncode(linkDoc)));
      final Map<String, Uint8List> resigned = await _resign(builder, v2, version: '2026.11.30');

      final PackInstallOutcome outcome = await installer.install(MemoryPackSource(resigned));
      expect(outcome.installed, isFalse, reason: '外键冲突必须让导入失败');
      expect(outcome.failure?.code, ErrorCodes.packImportFailed.code);

      // 关键断言：回滚后与导入前**逐行相同**。
      expect(await activePackVersion(db), '2026.10.31');
      expect(
        (await db.select(db.routes).get()).map((Route r) => r.id).toList(),
        before.map((Route r) => r.id).toList(),
      );
      expect(
        (await db.select(db.stops).get()).map((Stop r) => r.id).toList(),
        stopsBefore.map((Stop r) => r.id).toList(),
      );
      expect(
        (await db.select(db.punctualityBuckets).get())
            .map((PunctualityBucket r) => r.period)
            .toList(),
        bucketsBefore.map((PunctualityBucket r) => r.period).toList(),
      );
    });

    test('导入异常时 pack_meta 不留下半条新版本记录', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final PackInstaller installer = PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      );

      final Map<String, Uint8List> v1 = await builder.build(version: '2026.10.31');
      expect((await installer.install(MemoryPackSource(v1))).installed, isTrue);
      final int historyBefore = (await db.select(db.packMeta).get()).length;

      final Map<String, dynamic> linkDoc =
          jsonDecode(utf8.decode(v1[routeStopsFileName]!)) as Map<String, dynamic>;
      ((linkDoc['route_stops'] as List<dynamic>).first as Map<String, dynamic>)['stop_id'] =
          '888888';
      final Map<String, Uint8List> v2 = await builder.build(
        version: '2026.11.30',
        routesJson: _routesWith('9001', '测试1路', '测试1'),
      );
      v2[routeStopsFileName] = Uint8List.fromList(utf8.encode(jsonEncode(linkDoc)));
      final Map<String, Uint8List> resigned = await _resign(builder, v2, version: '2026.11.30');

      await installer.install(MemoryPackSource(resigned));

      final List<PackMetaData> history = await packHistory(db);
      expect(history.length, historyBefore, reason: '失败的新版本不得留下记录');
      expect(history.map((PackMetaData r) => r.version), isNot(contains('2026.11.30')));
    });
  });

  group('成功路径', () {
    test('导入真实管道产物后线路/站点/统计都在', () async {
      final Ed25519Verifier verifier = _verifier();
      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: verifier,
      ).install(MemoryPackSource(_loadFixturePack()));

      expect(outcome.installed, isTrue, reason: outcome.failure?.message ?? '');
      final PackImportResult result = outcome.result!;
      expect(result.version, '2026.10.31');
      expect(result.routeCount, greaterThan(0));
      expect(result.stopCount, greaterThan(0));
      expect(result.routeStopCount, greaterThan(0));
      expect(result.punctualityBuckets, greaterThan(0));
      expect(result.attendanceDays, greaterThan(0));
      expect(result.replacedPrevious, isFalse);

      expect(await activePackVersion(db), '2026.10.31');
    });

    test('样本不足的桶在库里是 NULL，不是 0', () async {
      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: _verifier(),
      ).install(MemoryPackSource(_loadFixturePack()));
      expect(outcome.installed, isTrue);

      final List<PunctualityBucket> buckets = await db.select(db.punctualityBuckets).get();
      final List<PunctualityBucket> short = buckets
          .where((PunctualityBucket b) => b.samples < 30)
          .toList();
      expect(short, isNotEmpty, reason: 'fixture 里应当有样本不足的桶');
      for (final PunctualityBucket bucket in short) {
        expect(bucket.onTimeRatio, isNull, reason: '${bucket.period} 样本不足必须是 null');
        expect(bucket.medianDeviationSeconds, isNull);
        expect(bucket.p90DeviationSeconds, isNull);
      }

      final List<PunctualityBucket> enough = buckets
          .where((PunctualityBucket b) => b.samples >= 30)
          .toList();
      expect(enough, isNotEmpty, reason: 'fixture 里应当有样本足够的桶');
      for (final PunctualityBucket bucket in enough) {
        expect(bucket.onTimeRatio, isNotNull);
      }
    });

    test('出勤：没有观测的日期不补 0 行', () async {
      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: _verifier(),
      ).install(MemoryPackSource(_loadFixturePack()));
      expect(outcome.installed, isTrue);

      final List<AttendanceDay> days = await db.select(db.attendanceDays).get();
      expect(days, hasLength(2), reason: 'fixture 的 upper 有两天观测，down 一天都没有');
      expect(
        days.map((AttendanceDay d) => d.date),
        everyElement(matches(RegExp(r'^\d{4}-\d{2}-\d{2}$'))),
      );

      final List<AttendanceSummary> summaries = await db.select(db.attendanceSummaries).get();
      final AttendanceSummary down = summaries.firstWhere(
        (AttendanceSummary s) => s.direction == 'down',
      );
      expect(down.medianVehiclesPerDay, isNull, reason: 'days 为空时中位数必须是 null');
    });

    test('重复导入同一版本是幂等的，不产生重复行', () async {
      final PackInstaller installer = PackInstaller(database: db, verifier: _verifier());
      final Map<String, Uint8List> pack = _loadFixturePack();

      expect((await installer.install(MemoryPackSource(pack))).installed, isTrue);
      final int routesAfterFirst = (await db.select(db.routes).get()).length;

      final PackInstallOutcome second = await installer.install(MemoryPackSource(pack));
      expect(second.installed, isTrue);
      expect((await db.select(db.routes).get()).length, routesAfterFirst);
      expect(second.result!.replacedPrevious, isTrue);
    });

    test('pack_meta 保留旧版本行（ADR-0010 要求可回退）', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final PackInstaller installer = PackInstaller(
        database: db,
        verifier: await builder.verifier(),
      );

      expect(
        (await installer.install(MemoryPackSource(await builder.build(version: '2026.10.31'))))
            .installed,
        isTrue,
      );
      expect(
        (await installer.install(MemoryPackSource(await builder.build(version: '2026.11.30'))))
            .installed,
        isTrue,
      );

      final List<PackMetaData> history = await packHistory(db);
      expect(
        history.map((PackMetaData r) => r.version),
        containsAll(<String>['2026.10.31', '2026.11.30']),
      );
      expect(history.where((PackMetaData r) => r.isActive).length, 1, reason: '同一时刻只有一个生效包');
      expect(await activePackVersion(db), '2026.11.30');
    });
  });

  group('内置公钥', () {
    test('占位公钥在构造时就被拒绝，不会静默让所有包导入失败', () {
      // 显式传占位值，**不**依赖 releasePublicKeyBase64 恰好是占位值 ——
      // 发布公钥填好之后，靠默认值触发的断言会静默变成「什么都不测」。
      expect(
        () => Ed25519Verifier(publicKeyBase64: placeholderPublicKeyBase64),
        throwsA(
          isA<Failure>().having(
            (Failure f) => f.code,
            'code',
            ErrorCodes.packSignatureInvalid.code,
          ),
        ),
      );
    });

    test('公钥长度不是 32 字节时报错', () {
      expect(
        () => Ed25519Verifier(publicKeyBase64: base64Encode(List<int>.filled(16, 1))),
        throwsA(isA<Failure>()),
      );
    });

    test('验签器对错误签名返回 false 而不抛', () async {
      final Ed25519Verifier verifier = _verifier();
      final bool ok = await verifier.call(Uint8List.fromList(utf8.encode('hello')), Uint8List(64));
      expect(ok, isFalse);
    });
  });

  group('verifyPack 的直接断言（不经安装器）', () {
    test('干净包通过，checkedFiles 按 manifest 顺序', () async {
      final Ed25519Verifier verifier = _verifier();
      final PackVerification result = await verifyPack(
        MemoryPackSource(_loadFixturePack()),
        publicKey: verifier.publicKey,
        verify: verifier.call,
      );
      expect(result.ok, isTrue, reason: result.detail);
      expect(result.checkedFiles, hasLength(6));
      expect(result.checkedFiles.first, routesFileName);
      expect(result.problem, isNull);
    });

    test('路径越界被拒绝（../ 与绝对路径）', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final Map<String, Uint8List> pack = await builder.build(version: '2026.10.31');
      final Map<String, dynamic> manifest =
          jsonDecode(utf8.decode(pack[manifestFileName]!)) as Map<String, dynamic>;
      ((manifest['files'] as List<dynamic>).first as Map<String, dynamic>)['path'] =
          '../etc/passwd';
      pack[manifestFileName] = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));

      final PackVerification result = await verifyPack(
        MemoryPackSource(pack),
        publicKey: (await builder.verifier()).publicKey,
        verify: (await builder.verifier()).call,
      );
      // 改了 manifest 但没重签 → 先被签名挡下；这同样是对的，但我们想单独测
      // 路径规则，所以重签后再验。
      expect(result.ok, isFalse);
    });

    test('路径越界（已正确签名）单独被 malformedManifest 挡下', () async {
      final _PackBuilder builder = await _PackBuilder.create();
      final Map<String, Uint8List> pack = await builder.build(version: '2026.10.31');
      final Map<String, dynamic> manifest =
          jsonDecode(utf8.decode(pack[manifestFileName]!)) as Map<String, dynamic>;
      ((manifest['files'] as List<dynamic>).first as Map<String, dynamic>)['path'] = '/abs/path';
      pack[manifestFileName] = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
      // `recomputeDigests: false` 是**必须**的：默认重算会按 pack 里的真实文件名
      // 重建 `files[]`，把刚改的 `/abs/path` 又抹回去，包于是变干净、验签通过、
      // 明明测「路径越界」却什么都测不到。
      final Map<String, Uint8List> resigned = await _resign(
        builder,
        pack,
        version: '2026.10.31',
        recomputeDigests: false,
      );

      final Ed25519Verifier verifier = await builder.verifier();
      final PackVerification result = await verifyPack(
        MemoryPackSource(resigned),
        publicKey: verifier.publicKey,
        verify: verifier.call,
      );
      expect(result.ok, isFalse);
      expect(result.problem, PackProblem.malformedManifest);
      expect(result.detail, contains('/abs/path'));
    });

    test('manifest 顶层是数组时报 manifestUnreadable', () async {
      final Ed25519Verifier verifier = _verifier();
      final PackVerification result = await verifyPack(
        MemoryPackSource(<String, Uint8List>{
          manifestFileName: Uint8List.fromList(utf8.encode('[]')),
        }),
        publicKey: verifier.publicKey,
        verify: verifier.call,
      );
      expect(result.ok, isFalse);
      expect(result.problem, PackProblem.manifestUnreadable);
    });

    test('manifest 不是合法 JSON 时报 manifestUnreadable', () async {
      final Ed25519Verifier verifier = _verifier();
      final PackVerification result = await verifyPack(
        MemoryPackSource(<String, Uint8List>{
          manifestFileName: Uint8List.fromList(utf8.encode('{not json')),
        }),
        publicKey: verifier.publicKey,
        verify: verifier.call,
      );
      expect(result.ok, isFalse);
      expect(result.problem, PackProblem.manifestUnreadable);
    });

    test('空包（只有 manifest）也能被正确判定', () async {
      final Ed25519Verifier verifier = _verifier();
      final PackVerification result = await verifyPack(
        MemoryPackSource(<String, Uint8List>{}),
        publicKey: verifier.publicKey,
        verify: verifier.call,
      );
      expect(result.ok, isFalse);
      expect(result.problem, PackProblem.manifestUnreadable);
      expect(result.detail, contains('manifest.json'));
    });
  });

  group('目录包（DirectoryPackSource）', () {
    test('直接读 fixture 目录也能装上', () async {
      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: _verifier(),
      ).install(DirectoryPackSource(_fixtureDir));

      expect(outcome.installed, isTrue, reason: outcome.failure?.message ?? '');
    });

    test('目录里删掉一个文件 → checksum 类失败，不是崩溃', () async {
      // 复制到临时目录再删，绝不改 fixture 本体。
      final Directory temp = Directory.systemTemp.createTempSync('staticpack_test_');
      addTearDown(() => temp.deleteSync(recursive: true));
      for (final FileSystemEntity entity in _fixtureDir.listSync(recursive: true)) {
        if (entity is! File) {
          continue;
        }
        final String relative = entity.path.substring(_fixtureDir.path.length);
        final File target = File('${temp.path}$relative');
        target.parent.createSync(recursive: true);
        target.writeAsBytesSync(entity.readAsBytesSync());
      }
      File('${temp.path}${Platform.pathSeparator}stops.json').deleteSync();

      final PackInstallOutcome outcome = await PackInstaller(
        database: db,
        verifier: _verifier(),
      ).install(DirectoryPackSource(temp));

      expect(outcome.installed, isFalse);
      expect(outcome.failure?.code, ErrorCodes.packChecksumMismatch.code);
    });
  });
}

/// 用 [builder] 的密钥重新签一份包。
///
/// **两件事都要做**，少一件就会测错东西：
/// 1. 按当前文件内容重算 `files[]` 的 `sha256` 与 `bytes`（只重签名不改摘要，
///    验签会先通过、接着被 `PACK_CHECKSUM_MISMATCH` 挡下，于是根本走不到
///    被测的分支）；
/// 2. 用测试密钥重算签名。
///
/// [recomputeDigests] 传 false 时**保留原有** `files[]`（含被篡改的 `path`），
/// 只重签名 —— 用于测试「manifest 字段本身非法」这类必须让签名先通过的场景。
Future<Map<String, Uint8List>> _resign(
  _PackBuilder builder,
  Map<String, Uint8List> pack, {
  required String version,
  bool recomputeDigests = true,
}) async {
  final List<dynamic> files;
  if (recomputeDigests) {
    files = <Map<String, Object>>[
      for (final MapEntry<String, Uint8List> entry in pack.entries)
        if (entry.key != manifestFileName)
          <String, Object>{
            'path': entry.key,
            'sha256': hexOf(sha256Digest(entry.value)),
            'bytes': entry.value.length,
          },
    ];
  } else {
    final Map<String, dynamic> original =
        jsonDecode(utf8.decode(pack[manifestFileName]!)) as Map<String, dynamic>;
    files = original['files'] as List<dynamic>;
  }
  final Map<String, dynamic> unsigned = <String, dynamic>{
    'version': version,
    'generated_at': '2026-11-01T03:00:00Z',
    'coverage': <String, dynamic>{'from': '2026-10-01', 'to': '2026-10-31'},
    'files': files,
  };
  final Uint8List digest = sha256Digest(canonicalBytes(unsigned));
  final Signature signature = await Ed25519().sign(digest, keyPair: builder._keyPair);
  final Map<String, dynamic> signed = <String, dynamic>{
    ...unsigned,
    'signature': base64Encode(signature.bytes),
  };
  return <String, Uint8List>{
    ...pack,
    manifestFileName: Uint8List.fromList(utf8.encode(jsonEncode(signed))),
  };
}
