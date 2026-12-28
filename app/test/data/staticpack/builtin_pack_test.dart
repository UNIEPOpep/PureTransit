/// 内置静态包导入（ADR-0013 阶段一）的测试。
///
/// 三类断言：
/// 1. 版本比较 —— 这是「要不要覆盖本机数据」的唯一开关，错了会让用户统计倒退；
/// 2. 三条版本规则 —— 无包导、本机旧导、本机同/新/无法比较不动；
/// 3. 失败与缺包 —— 装不上要返 `failed` 而不是抛异常，没 assets 要返 `absent`。
///
/// 用的包是 `pipeline/tools/make_test_fixtures.py` 用管道真实签出的产物
/// （`test/fixtures/staticpack/`），公钥是配套的 `test-pack.pub`。所以这里
/// 走的是**真的验签 + 真的摘要校验**，不是打桩。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/catalog_dao.dart';
import 'package:puretransit/data/staticpack/asset_pack_source.dart';
import 'package:puretransit/data/staticpack/builtin_pack.dart';
import 'package:puretransit/data/staticpack/ed25519_verifier.dart';
import 'package:puretransit/data/staticpack/pack_verifier.dart';

/// fixture 包根目录（相对 `app/`，测试的工作目录就是 `app/`）。
const String _fixtureDir = 'test/fixtures/staticpack';

/// 读真实 fixture 包的全部文件，装进内存 [PackSource]。
///
/// 递归读，因为包里有 `stats/` 子目录 —— 手工列文件名会在加文件时漏掉，
/// 而漏掉的表现是 `PACK_FILE_MISSING`，看起来像验签坏了。
MemoryPackSource _fixturePack({String? overrideVersion}) {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final Directory root = Directory(_fixtureDir);
  for (final FileSystemEntity entity in root.listSync(recursive: true)) {
    if (entity is! File) continue;
    final String relative = entity.path.replaceAll(r'\', '/').replaceFirst('$_fixtureDir/', '');
    // 公钥与向量文件不是包的一部分（manifest 没列它们）。
    if (relative == 'test-pack.pub' || relative == 'canonical-vectors.json') {
      continue;
    }
    files[relative] = Uint8List.fromList(entity.readAsBytesSync());
  }
  if (overrideVersion != null) {
    // 只改 manifest 的 version，**不动签名** —— 这正是「manifest 被改过」
    // 的场景，导入必须因此失败（否则说明验签没生效）。
    final Map<String, dynamic> manifest =
        jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>;
    manifest['version'] = overrideVersion;
    files['manifest.json'] = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(manifest)),
    );
  }
  return MemoryPackSource(files);
}

/// fixture 配套的公钥。
Uint8List _publicKeyBytes() {
  final String base64Text = File('$_fixtureDir/test-pack.pub').readAsStringSync().trim();
  return base64Decode(base64Text);
}

Ed25519Verifier _verifier() =>
    Ed25519Verifier(publicKeyBase64: File('$_fixtureDir/test-pack.pub').readAsStringSync().trim());

void main() {
  late db.AppDatabase database;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  group('comparePackVersions', () {
    test('相同版本返回 0', () {
      expect(comparePackVersions('2026.10.31', '2026.10.31'), 0);
    });

    test('按段做数值比较，而不是字典序', () {
      // 字典序会把 '2026.1.5' 判成比 '2026.10.1' 新（'1' > '1' 后比 '5' vs '0'），
      // 数值比较才是对的。这条用例就是钉这一点。
      expect(comparePackVersions('2026.1.5', '2026.10.1'), lessThan(0));
      expect(comparePackVersions('2026.10.1', '2026.1.5'), greaterThan(0));
    });

    test('日期正常递增', () {
      expect(comparePackVersions('2026.10.31', '2026.11.01'), lessThan(0));
      expect(comparePackVersions('2026.11.01', '2026.10.31'), greaterThan(0));
      expect(comparePackVersions('2026.11.01', '2027.01.01'), lessThan(0));
    });

    test('段数不同无法比较，返回 null 而不是猜', () {
      expect(comparePackVersions('2026.10', '2026.10.31'), isNull);
      expect(comparePackVersions('2026.10.31.1', '2026.10.31'), isNull);
    });

    test('非整数段无法比较', () {
      expect(comparePackVersions('2026.10.31-beta', '2026.10.31'), isNull);
      expect(comparePackVersions('v2026.10.31', '2026.10.31'), isNull);
      expect(comparePackVersions('2026..31', '2026.10.31'), isNull);
    });

    test('空串无法比较', () {
      expect(comparePackVersions('', '2026.10.31'), isNull);
    });
  });

  group('installBuiltinPack', () {
    test('本机没有包时导入内置包', () async {
      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.installed);
      expect(report.didInstall, isTrue);
      expect(report.builtinVersion, '2026.10.31');
      expect(report.previousVersion, isNull);
      expect(report.installedVersion, '2026.10.31');
      expect(report.failure, isNull);

      // 数据真的进了库：目录能读出测试线路。
      final CatalogDao dao = CatalogDao(database);
      expect(await dao.activePackVersion(), '2026.10.31');
    });

    test('内置包版本比本机新时覆盖', () async {
      // 先装一个更旧的手工包：用同一个 fixture 但把 version 改旧，
      // 这样它的签名对改过的 manifest 无效 —— 换个思路：
      // 直接往包表里塞一条旧记录，模拟「之前装过更旧的包」。
      await database
          .into(database.packMeta)
          .insert(
            db.PackMetaCompanion.insert(
              version: '2026.9.1',
              generatedAtMs: 0,
              signature: 'x',
              fileCount: 1,
              importedAtMs: 0,
              isActive: const Value(true),
            ),
          );

      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.installed);
      expect(report.previousVersion, '2026.9.1');
      expect(report.installedVersion, '2026.10.31');
      expect(await CatalogDao(database).activePackVersion(), '2026.10.31');
    });

    test('内置包与本机同版本时不动', () async {
      await database
          .into(database.packMeta)
          .insert(
            db.PackMetaCompanion.insert(
              version: '2026.10.31',
              generatedAtMs: 0,
              signature: 'x',
              fileCount: 1,
              importedAtMs: 0,
              isActive: const Value(true),
            ),
          );

      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.keptExisting);
      expect(report.didInstall, isFalse);
      expect(report.builtinVersion, '2026.10.31');
      expect(report.previousVersion, '2026.10.31');
    });

    test('本机包比内置包新时不动（不能把数据打回旧版）', () async {
      await database
          .into(database.packMeta)
          .insert(
            db.PackMetaCompanion.insert(
              version: '2026.12.1',
              generatedAtMs: 0,
              signature: 'x',
              fileCount: 1,
              importedAtMs: 0,
              isActive: const Value(true),
            ),
          );

      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.keptExisting);
      expect(report.previousVersion, '2026.12.1');
      expect(await CatalogDao(database).activePackVersion(), '2026.12.1');
    });

    test('版本无法比较时保守不动', () async {
      await database
          .into(database.packMeta)
          .insert(
            db.PackMetaCompanion.insert(
              // 段数不同 → comparePackVersions 返 null。
              version: '2026.10',
              generatedAtMs: 0,
              signature: 'x',
              fileCount: 1,
              importedAtMs: 0,
              isActive: const Value(true),
            ),
          );

      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.keptExisting);
      expect(report.previousVersion, '2026.10');
    });

    test('assets 里没有内置包时返回 absent，不抛异常', () async {
      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: MemoryPackSource(<String, Uint8List>{}),
        verifier: _verifier(),
      );

      expect(report.outcome, BuiltinPackOutcome.absent);
      expect(report.builtinVersion, isNull);
      expect(report.failure, isNull);
    });

    test('内置包 manifest 被改过（签名失效）时返回 failed，本机数据不变', () async {
      // 先装好正确的包。
      final BuiltinPackReport first = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: _verifier(),
      );
      expect(first.outcome, BuiltinPackOutcome.installed);

      // 塞一个版本更新但签名失效的包：版本规则会判「要导」，验签必须拦住。
      final BuiltinPackReport second = await installBuiltinPack(
        database: database,
        source: _fixturePack(overrideVersion: '2026.11.15'),
        verifier: _verifier(),
      );

      expect(second.outcome, BuiltinPackOutcome.failed);
      expect(second.failure, isNotNull);
      expect(second.failure!.code, 'PACK_SIGNATURE_INVALID');
      // 关键：旧包仍在，生效版本没被改成被篡改的那个。
      expect(await CatalogDao(database).activePackVersion(), '2026.10.31');
    });

    test('公钥不对时返回 failed', () async {
      // 换一个**形状合法**的 32 字节密钥（base64 44 字符），不是占位全零值。
      // 占位值会在 `Ed25519Verifier()` 构造时就抛 Failure —— 那时
      // `installBuiltinPack` 还没被调用，测的就不是这条路径了。
      const String otherKeyBase64 = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=';
      expect(base64Decode(otherKeyBase64).length, 32);

      final BuiltinPackReport report = await installBuiltinPack(
        database: database,
        source: _fixturePack(),
        verifier: Ed25519Verifier(publicKeyBase64: otherKeyBase64),
      );

      expect(report.outcome, BuiltinPackOutcome.failed);
      expect(report.failure!.code, 'PACK_SIGNATURE_INVALID');
      // 什么都没写进去。
      expect(report.installedVersion, isNull);
      expect(await CatalogDao(database).activePackVersion(), isNull);
    });

    test('占位公钥在构造时就报错（不静默）', () {
      // 全零占位值必须**显式**抛 PACK_SIGNATURE_INVALID，而不是让验签
      // 静默失败 —— 否则发布包会「看起来能装、其实一个包都验不过」。
      // 显式传占位值，不依赖 releasePublicKeyBase64 的当前内容。
      expect(
        () => Ed25519Verifier(publicKeyBase64: placeholderPublicKeyBase64),
        throwsA(
          isA<Failure>().having(
            (Failure failure) => failure.code,
            'code',
            'PACK_SIGNATURE_INVALID',
          ),
        ),
      );
    });
  });

  group('AssetPackSource', () {
    test('从 bundle 读到文件', () async {
      final MemoryAssetBundle bundle = MemoryAssetBundle(<String, List<int>>{
        '${builtinPackRoot}manifest.json': utf8.encode('{"version":"1.0.0"}'),
      });
      final AssetPackSource source = AssetPackSource(bundle: bundle);

      final Uint8List? bytes = await source.read('manifest.json');
      expect(bytes, isNotNull);
      expect(utf8.decode(bytes!), '{"version":"1.0.0"}');
    });

    test('key 不存在时返回 null，不返回空字节', () async {
      final AssetPackSource source = AssetPackSource(
        bundle: MemoryAssetBundle(<String, List<int>>{}),
      );

      // 空字节会被下游当成「大小为 0 的合法文件」，最终报 checksum 不符；
      // null 才是「这个文件不存在」，报 PACK_FILE_MISSING。两者不能混。
      expect(await source.read('routes.json'), isNull);
    });

    test('自定义 root 前缀生效', () async {
      final MemoryAssetBundle bundle = MemoryAssetBundle(<String, List<int>>{
        'custom/root/routes.json': utf8.encode('[]'),
      });
      final AssetPackSource source = AssetPackSource(bundle: bundle, root: 'custom/root/');

      expect(await source.read('routes.json'), isNotNull);
      expect(await source.read('stops.json'), isNull);
    });

    test('hasManifest 按实际内容判断', () async {
      final MemoryAssetBundle present = MemoryAssetBundle(<String, List<int>>{
        '$builtinManifestAsset': utf8.encode('{}'),
      });
      expect(await AssetPackSource(bundle: present).hasManifest(), isTrue);

      final MemoryAssetBundle empty = MemoryAssetBundle(<String, List<int>>{});
      expect(await AssetPackSource(bundle: empty).hasManifest(), isFalse);
    });
  });

  group('真实 fixture 包自检', () {
    test('fixture 包的每个列出文件都能读到且摘要正确', () async {
      final MemoryPackSource source = _fixturePack();
      final PackVerification verification = await verifyPack(
        source,
        publicKey: _publicKeyBytes(),
        verify: _verifier().call,
      );

      expect(verification.ok, isTrue, reason: verification.detail);
      expect(verification.checkedFiles, isNotEmpty);
    });

    test('fixture 包的版本是 2026.10.31', () async {
      final MemoryPackSource source = _fixturePack();
      final PackVerification verification = await verifyPack(
        source,
        publicKey: _publicKeyBytes(),
        verify: _verifier().call,
      );
      expect(verification.manifest!.version, '2026.10.31');
    });
  });
}
