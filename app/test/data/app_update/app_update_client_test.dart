import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/app_update/app_update_client.dart';
import 'package:puretransit/data/app_update/app_update_source.dart';
import 'package:puretransit/domain/repositories/app_update_port.dart';
import 'package:test/test.dart';

const digest = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
const release = AppRelease(version: '0.1.2', size: 3, sha256: digest);
const manifest = {'version': '0.1.2', 'size': 3, 'sha256': digest, 'notes': '改进查车体验'};

Map<String, Object> github([String version = '0.1.2']) => {
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': false,
  'assets': [
    {'name': 'pack.zip', 'state': 'uploaded'},
    {
      'name': 'puretransit-release-v$version.apk',
      'state': 'uploaded',
      'size': 3,
      'digest': 'sha256:$digest',
    },
  ],
};

UpdateResponse jsonReply(Object value) =>
    UpdateResponse(200, Stream.value(utf8.encode(jsonEncode(value))));
UpdateResponse bytes(List<List<int>> chunks) => UpdateResponse(200, Stream.fromIterable(chunks));

class _Platform implements UpdatePlatform {
  @override
  Future<Directory> updateDirectory() async => Directory('build').createTemp('update-test-');
  @override
  Future<String> installedVersion() async => '0.1.1';
  @override
  Future<InstallOutcome> install(AppRelease release) => throw UnimplementedError();
  @override
  Future<void> openInstallSettings() => throw UnimplementedError();
}

void main() {
  late List<Uri> calls;
  late List<DownloadProgress> progress;
  late Directory dir;
  late AppUpdateClient client;
  late Future<UpdateResponse> Function(Uri uri) respond;
  setUp(() async {
    calls = [];
    progress = [];
    final scratch = await _Platform().updateDirectory();
    dir = scratch;
    // 每个用例只清理由自己创建的目录，不能让模拟 APK 和半包随回归次数累积。
    addTearDown(() async {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    });
    client = AppUpdateClient(
      platform: _TestPlatform(dir),
      open: (uri) async {
        calls.add(uri);
        return respond(uri);
      },
    );
    addTearDown(client.cancel);
  });

  test('只取主域清单，不使用外部传入的安装地址', () async {
    respond = (_) async => jsonReply({...manifest, 'url': 'not-a-download'});
    final target = await client.latest();
    expect(target.version, '0.1.2');
    expect(target.notes, '改进查车体验');
    expect(calls.single.path, '/app/latest.json');
    expect(calls.single.scheme, 'https');
    expect(calls.single.hasQuery, isFalse);
  });

  test('主源超时自动读正式发行，只选匹配的 APK，兼容首版标签', () async {
    respond = (_) async {
      if (calls.length == 1) throw TimeoutException('offline');
      return jsonReply(github('0.1.0+1'));
    };
    final target = await client.latest();
    expect(target.version, '0.1.0');
    expect(target.sha256, digest);
    expect(calls.last.path, '/repos/UNIEPOpep/PureTransit/releases/latest');
    expect(calls, hasLength(2));
  });

  test('损坏清单、超限响应、无效长度和预发布都不能伪装成成功', () async {
    final cases = <UpdateResponse>[
      const UpdateResponse(404, Stream.empty()),
      bytes([utf8.encode('<html>404</html>')]),
      bytes([List.filled(1024 * 1024 + 1, 32)]),
      for (final value in [0, -1, '3', 268435457]) jsonReply({...manifest, 'size': value}),
      jsonReply({...manifest, 'sha256': 'wrong'}),
      jsonReply({...manifest, 'version': '../1'}),
    ];
    for (final broken in cases) {
      calls.clear();
      final probe = AppUpdateClient(
        platform: _TestPlatform(dir),
        open: (uri) async {
          calls.add(uri);
          return calls.length == 1 ? broken : jsonReply({...github(), 'prerelease': true});
        },
      );
      await expectLater(probe.latest(), throwsA(isA<Failure>()));
      expect(calls, hasLength(2));
    }
  });

  test('备用源缺摘要、草稿、错误附件名均拒绝', () async {
    for (final invalid in [
      {...github(), 'draft': true},
      {...github(), 'tag_name': 'v0.1.3'},
      {
        ...github(),
        'assets': [
          {'name': 'puretransit-release-v0.1.2.apk', 'size': 3, 'state': 'uploaded'},
        ],
      },
    ]) {
      calls.clear();
      respond = (_) async => calls.length == 1 ? jsonReply({}) : jsonReply(invalid);
      await expectLater(client.latest(), throwsA(isA<Failure>()));
    }
  });

  test('主源下载逐块报告已收字节，只写已验证的文件', () async {
    respond = (_) async => bytes([
      [97],
      [98, 99],
    ]);
    await client.download(release, progress.add);
    expect(calls.single.path, '/app/puretransit-release-v0.1.2.apk');
    expect(progress.map((p) => p.received), [0, 1, 3]);
    expect(File('${dir.path}/$digest.apk').readAsStringSync(), 'abc');
  });

  test('主源截断或同大小但摘要错误，备用从零重下锁定版本', () async {
    for (final invalid in [
      [97],
      [97, 98, 100],
    ]) {
      calls.clear();
      progress.clear();
      respond = (_) async => calls.length == 1
          ? bytes([invalid])
          : bytes([
              [97, 98, 99],
            ]);
      await client.download(release, progress.add);
      expect(calls, hasLength(2));
      expect(
        calls.last.path,
        '/UNIEPOpep/PureTransit/releases/download/v0.1.2/puretransit-release-v0.1.2.apk',
      );
      expect(progress.where((p) => p.source == AppUpdateSource.github).map((p) => p.received), [
        0,
        3,
      ]);
      expect(File('${dir.path}/$digest.apk').readAsStringSync(), 'abc');
    }
  });

  test('不跟随外站、非 HTTPS、带用户信息的重定向', () async {
    respond = (uri) async => UpdateResponse(
      302,
      const Stream.empty(),
      location: Uri.https('other.invalid', '/x').toString(),
    );
    await expectLater(client.download(release, progress.add), throwsA(isA<Failure>()));
    expect(calls, hasLength(2));
    expect(calls.where((u) => u.host == 'other.invalid'), isEmpty);
    expect(File('${dir.path}/$digest.apk').existsSync(), isFalse);
  });

  test('双源超长或内容异常会报错，不留下可安装文件', () async {
    respond = (_) async => bytes([
      [97, 98, 99, 100],
    ]);
    await expectLater(client.download(release, progress.add), throwsA(isA<Failure>()));
    expect(calls, hasLength(2));
    expect(File('${dir.path}/$digest.apk').existsSync(), isFalse);
  });

  test('手动取消不尝试备用源，迟到的数据不会完成安装包', () async {
    respond = (_) async => bytes([
      [97],
      [98, 99],
    ]);
    await expectLater(
      client.download(release, (p) {
        if (p.received == 1) client.cancel();
      }),
      throwsA(isA<Failure>()),
    );
    expect(calls, hasLength(1));
    expect(File('${dir.path}/$digest.apk').existsSync(), isFalse);
  });

  test('获取缓存目录时取消，之后不得开始请求', () async {
    respond = (_) async => bytes([
      [97, 98, 99],
    ]);
    final task = client.download(release, progress.add);
    client.cancel();
    await expectLater(task, throwsA(isA<Failure>()));
    expect(calls, isEmpty);
  });

  test('重定向只接受受信的 HTTPS 发行附件域名，拒绝改协议、改端口和用户信息', () {
    final host = ['release-assets', 'githubusercontent', 'com'].join('.');
    final asset = Uri.https(host, '/file', {'sig': 'example'});
    expect(validAssetRedirect(asset), isTrue);
    expect(validAssetRedirect(asset.replace(userInfo: 'user')), isFalse);
    expect(validAssetRedirect(asset.replace(scheme: 'http')), isFalse);
    expect(validAssetRedirect(asset.replace(port: 9443)), isFalse);
    expect(validAssetRedirect(asset.replace(host: '$host.invalid')), isFalse);
  });

  test('私有缓存不可写不浪费流量重下', () async {
    final broken = AppUpdateClient(
      platform: _TestPlatform(Directory('${dir.path}/missing/child')),
      open: (uri) async {
        calls.add(uri);
        return bytes([
          [97, 98, 99],
        ]);
      },
    );
    await expectLater(broken.download(release, progress.add), throwsA(isA<Failure>()));
    expect(calls.length, lessThan(2));
  });
}

class _TestPlatform extends _Platform {
  _TestPlatform(this.dir);
  final Directory dir;
  @override
  Future<Directory> updateDirectory() async => dir;
}
