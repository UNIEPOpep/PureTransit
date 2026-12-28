/// 远端离线包更新测试（ADR-0013 阶段二）。全程内存/本地 fixture，禁止真实网络（R4）。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/staticpack/builtin_pack.dart';
import 'package:puretransit/data/staticpack/ed25519_verifier.dart';
import 'package:puretransit/data/staticpack/manifest.dart';
import 'package:puretransit/data/staticpack/pack_installer.dart';
import 'package:puretransit/data/staticpack/pack_verifier.dart';
import 'package:puretransit/data/staticpack/remote_pack_updater.dart';
import 'package:puretransit/domain/repositories/pack_update_port.dart';

final Directory _fixtureDir = Directory('test/fixtures/staticpack');

Map<String, Uint8List> _loadPackFiles() {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  for (final FileSystemEntity entity in _fixtureDir.listSync(recursive: true)) {
    if (entity is! File) continue;
    final String relative = entity.path
        .substring(_fixtureDir.path.length)
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp(r'^/'), '');
    if (relative == 'test-pack.pub' || relative == 'canonical-vectors.json') continue;
    files[relative] = entity.readAsBytesSync();
  }
  return files;
}

final class _FakeGetter implements RemoteBytesGetter {
  final Map<String, Uint8List> routes = <String, Uint8List>{};
  final Map<String, int> statuses = <String, int>{};
  final List<String> requested = <String>[];

  @override
  Future<RemoteGetResponse> get(Uri uri) async {
    final String url = uri.toString();
    requested.add(url);
    final int status = statuses[url] ?? (routes.containsKey(url) ? 200 : 404);
    return RemoteGetResponse(statusCode: status, body: routes[url] ?? Uint8List(0));
  }
}

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('未配置地址或未配置非 HTTPS 地址时 isConfigured=false，不发请求', () async {
    final _FakeGetter getter = _FakeGetter();
    final RemotePackUpdater empty = RemotePackUpdater(
      database: database,
      indexUrl: '',
      getter: getter,
    );
    final RemotePackUpdater http = RemotePackUpdater(
      database: database,
      indexUrl: 'http://example.invalid/latest.json',
      getter: getter,
    );
    expect(empty.isConfigured, isFalse);
    expect(http.isConfigured, isFalse);

    final PackUpdateResult result = await empty.checkAndInstall();
    expect(result, isA<PackUpdateFailed>());
    expect((result as PackUpdateFailed).isNotConfigured, isTrue);
    expect(getter.requested, isEmpty);
  });

  test('远端版本不高于本机时不下载 manifest 与包文件，直接返回已最新', () async {
    final Map<String, Uint8List> files = _loadPackFiles();
    final String fixtureVersion =
        (jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>)['version']
            as String;
    final String fixturePub = File('${_fixtureDir.path}/test-pack.pub').readAsStringSync().trim();
    // 先在本机装一份相同版本的包（fixture 用 test-pack.pub 签名）。
    final PackInstallOutcome installed = await PackInstaller(
      database: database,
      verifier: Ed25519Verifier(publicKeyBase64: fixturePub),
    ).install(MemoryPackSource(files));
    expect(installed.installed, isTrue);

    const String indexUrl = 'https://pack.example.com/latest.json';
    final _FakeGetter getter = _FakeGetter()
      ..routes[indexUrl] = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, String>{
            'version': fixtureVersion,
            'manifestUrl': 'https://pack.example.com/manifest.json',
          }),
        ),
      );

    final RemotePackUpdater updater = RemotePackUpdater(
      database: database,
      indexUrl: indexUrl,
      getter: getter,
      verifier: Ed25519Verifier(),
    );
    final PackUpdateResult result = await updater.checkAndInstall();
    expect(result, isA<PackUpdateUpToDate>());
    expect((result as PackUpdateUpToDate).currentVersion, fixtureVersion);
    // 只请求了索引，没碰 manifest。
    expect(getter.requested, <String>[indexUrl]);
  });

  test('本机无包或远端更新：下载 manifest 先验签再下文件，经 PackInstaller 成功导入', () async {
    final Map<String, Uint8List> files = _loadPackFiles();
    final String fixtureVersion =
        (jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>)['version']
            as String;

    const String indexUrl = 'https://pack.example.com/latest.json';
    const String manifestUrl = 'https://pack.example.com/v1/manifest.json';
    final _FakeGetter getter = _FakeGetter()
      ..routes[indexUrl] = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, String>{'version': fixtureVersion, 'manifestUrl': manifestUrl}),
        ),
      );
    files.forEach((String path, Uint8List bytes) {
      getter.routes['https://pack.example.com/v1/$path'] = bytes;
    });

    final String pub = File('${_fixtureDir.path}/test-pack.pub').readAsStringSync().trim();
    final RemotePackUpdater updater = RemotePackUpdater(
      database: database,
      indexUrl: indexUrl,
      getter: getter,
      verifier: Ed25519Verifier(publicKeyBase64: pub),
    );
    final PackUpdateResult result = await updater.checkAndInstall();
    expect(result, isA<PackUpdateInstalled>());
    expect((result as PackUpdateInstalled).version, fixtureVersion);
    expect(await activePackVersion(database), fixtureVersion);
  });

  test('签名无效的远端包在下载数据文件前就被拒绝，旧包保留', () async {
    final Map<String, Uint8List> files = _loadPackFiles();
    // 先装一份 fixture 作为旧包（旧版本名由 fixture 本身决定）。
    final String fixtureVersion =
        (jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>)['version']
            as String;
    final String fixturePub = File('${_fixtureDir.path}/test-pack.pub').readAsStringSync().trim();
    await PackInstaller(
      database: database,
      verifier: Ed25519Verifier(publicKeyBase64: fixturePub),
    ).install(MemoryPackSource(files));

    // 临时密钥签一个更高版本但用 release 公钥验不过的 manifest。
    final SimpleKeyPair pair = await Ed25519().newKeyPair();
    final Map<String, dynamic> rawManifest =
        jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>;
    rawManifest['version'] = '2999.01.01';
    rawManifest.remove('signature');
    final Uint8List digest = canonicalBytes(<String, dynamic>{...rawManifest});
    // 用 canonical 规则重算载荷字节（sign 直接对 canonical 字节摘要签）。
    final List<int> payload = sha256Digest(digest);
    final Signature sig = await Ed25519().sign(payload, keyPair: pair);
    rawManifest['signature'] = base64Encode(sig.bytes);
    final Uint8List forgedManifest = Uint8List.fromList(utf8.encode(jsonEncode(rawManifest)));

    const String indexUrl = 'https://pack.example.com/latest.json';
    const String manifestUrl = 'https://pack.example.com/v1/manifest.json';
    final _FakeGetter getter = _FakeGetter()
      ..routes[indexUrl] = Uint8List.fromList(
        utf8.encode(
          jsonEncode(<String, String>{'version': '2999.01.01', 'manifestUrl': manifestUrl}),
        ),
      )
      ..routes[manifestUrl] = forgedManifest;

    final RemotePackUpdater updater = RemotePackUpdater(
      database: database,
      indexUrl: indexUrl,
      getter: getter,
      // 使用真实生产公钥：临时私钥签的 manifest 必失败。
      verifier: Ed25519Verifier(),
    );
    final PackUpdateResult result = await updater.checkAndInstall();
    expect(result, isA<PackUpdateFailed>());
    final Failure failure = (result as PackUpdateFailed).failure;
    expect(failure.code, ErrorCodes.packSignatureInvalid.code);
    expect(getter.requested, isNot(contains('https://pack.example.com/v1/routes.json')));
    // 旧包版本未变。
    expect(await activePackVersion(database), fixtureVersion);
    expect(comparePackVersions('2999.01.01', fixtureVersion), greaterThan(0));
  });
}
