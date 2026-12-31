/// 远端离线包更新测试（ADR-0013 阶段二）。全程内存/本地 fixture，禁止真实网络（R4）。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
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
import 'package:puretransit/features/settings/pack_update_controller.dart';
import 'package:puretransit/data/local/preferences_dao.dart';
import 'package:puretransit/core/time/clock.dart';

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
  Future<RemoteGetResponse> get(Uri uri, {int maxBytes = maxRemoteFileBytes}) async {
    final String url = uri.toString();
    requested.add(url);
    final int status = statuses[url] ?? (routes.containsKey(url) ? 200 : 404);
    return RemoteGetResponse(statusCode: status, body: routes[url] ?? Uint8List(0));
  }
}

final class _Responses implements HttpClientAdapter {
  _Responses(this.replies);
  final List<ResponseBody> replies;
  final requested = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? data,
    Future<void>? cancel,
  ) async {
    requested.add(options);
    return replies.removeAt(0);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('公告传输禁用跳转，不能被 302 引向第三个来源', () async {
    final uri = Uri.https('example.invalid', '/announcements/latest.json');
    final adapter = _Responses([
      ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['/other'],
        },
      ),
      ResponseBody.fromString('unexpected', 200),
    ]);
    final dio = Dio()..httpClientAdapter = adapter;
    final getter = DioRemoteBytesGetter(
      dio: dio,
      maxRedirects: 0,
      deadline: const Duration(seconds: 12),
    );
    await expectLater(getter.get(uri), throwsA(isA<Failure>()));
    expect(adapter.requested, hasLength(1));
    dio.close(force: true);
  });

  test('数据包传输只逐跳跟随 HTTPS，拒绝降级并停止读取超限响应', () async {
    final uri = Uri.https('example.invalid', '/index');
    final adapter = _Responses([
      ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': ['/next'],
        },
      ),
      ResponseBody.fromString('ok', 200),
      ResponseBody.fromString(
        '',
        302,
        headers: {
          'location': [uri.replace(scheme: 'http').toString()],
        },
      ),
    ]);
    final dio = Dio()..httpClientAdapter = adapter;
    final getter = DioRemoteBytesGetter(dio: dio);
    final reply = await getter.get(uri);
    expect(utf8.decode(reply.body), 'ok');
    expect(adapter.requested, hasLength(2));
    expect(adapter.requested.last.uri.path, '/next');
    expect(adapter.requested.every((r) => !r.followRedirects), isTrue);
    await expectLater(getter.get(uri), throwsA(isA<Failure>()));
    expect(adapter.requested, hasLength(3));
    expect(adapter.requested.every((r) => r.uri.scheme == 'https'), isTrue);
    dio.close(force: true);
  });

  test('自动请求没有长度头时也按预算中止，不消费后续字节', () async {
    var readTooFar = false;
    Stream<Uint8List> body() async* {
      yield Uint8List(3);
      yield Uint8List(1);
      readTooFar = true;
      yield Uint8List(1);
    }

    final dio = Dio()..httpClientAdapter = _Responses([ResponseBody(body(), 200)]);
    await expectLater(
      DioRemoteBytesGetter(dio: dio).get(Uri.https('example.invalid', '/file'), maxBytes: 3),
      throwsA(isA<Failure>()),
    );
    expect(readTooFar, isFalse);
    dio.close(force: true);
  });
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
    // 样本含两条线路，只有一个方向有站序；设置页显示的是方向数。
    expect(result.routeCount, 1);
    expect(await activePackVersion(database), fixtureVersion);
  });

  test('自动入口通过真实验签与事务导入，重建控制器后仍限频且保留其他偏好', () async {
    final files = _loadPackFiles();
    final store = PreferencesDao(database);
    await store.write('theme.mode', 'dark');
    await store.write('appUpdate.auto', 'false');
    final base = Uri.https('example.invalid', '/packs/');
    final index = base.resolve('latest.json').toString();
    final getter = _FakeGetter();
    getter.routes[index] = Uint8List.fromList(
      utf8.encode(jsonEncode({'version': '2026.10.31', 'manifestUrl': 'manifest.json'})),
    );
    files.forEach((name, bytes) => getter.routes[base.resolve(name).toString()] = bytes);
    final pub = File('${_fixtureDir.path}/test-pack.pub').readAsStringSync().trim();
    final updater = RemotePackUpdater(
      database: database,
      indexUrl: index,
      getter: getter,
      verifier: Ed25519Verifier(publicKeyBase64: pub),
    );
    final clock = FakeClock();
    final c = PackUpdateController(port: updater, preferences: store, clock: clock);
    await c.resume();
    expect(c.installed?.version, '2026.10.31');
    expect(await activePackVersion(database), '2026.10.31');
    expect(await store.read('theme.mode'), 'dark');
    expect(await store.read('appUpdate.auto'), 'false');
    expect(getter.requested.first, index);
    c.dispose();
    getter.requested.clear();
    final restarted = PackUpdateController(port: updater, preferences: store, clock: clock);
    await restarted.resume();
    expect(getter.requested, isEmpty);
    clock.advance(const Duration(hours: 24));
    await restarted.resume();
    expect(getter.requested, [index]);
    expect(restarted.statusLabel, contains('最新'));
    restarted.dispose();
  });

  test('索引宣称新版但签名清单仍是旧版，不能重装或降级', () async {
    final files = _loadPackFiles();
    final verifier = Ed25519Verifier(
      publicKeyBase64: File('${_fixtureDir.path}/test-pack.pub').readAsStringSync().trim(),
    );
    final installed = await PackInstaller(
      database: database,
      verifier: verifier,
    ).install(MemoryPackSource(files));
    expect(installed.installed, isTrue);
    final oldVersion = await activePackVersion(database);
    final base = Uri.https('example.invalid', '/data/');
    final index = base.resolve('latest.json').toString();
    final getter = _FakeGetter();
    files.forEach((name, bytes) => getter.routes[base.resolve(name).toString()] = bytes);
    final updater = RemotePackUpdater(
      database: database,
      indexUrl: index,
      getter: getter,
      verifier: verifier,
    );
    for (final version in ['2999.12.31', '无法比较']) {
      getter.requested.clear();
      getter.routes[index] = Uint8List.fromList(
        utf8.encode(jsonEncode({'version': version, 'manifestUrl': 'manifest.json'})),
      );
      expect(await updater.checkAndInstall(), isA<PackUpdateFailed>(), reason: version);
      expect(getter.requested.length, lessThanOrEqualTo(2));
      expect(await activePackVersion(database), oldVersion);
    }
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
