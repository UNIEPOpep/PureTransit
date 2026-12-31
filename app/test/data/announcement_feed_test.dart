import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/net/rate_limiter.dart';
import 'package:puretransit/data/announcements/announcement_repository.dart';
import 'package:puretransit/data/staticpack/ed25519_verifier.dart';
import 'package:puretransit/core/time/clock.dart';

import '../features/settings/update_fakes.dart';
import '../notice_fixture.dart';

void main() {
  late SimpleKeyPair key;
  late String public;
  late UpdatePrefs prefs;
  late List<Uri> hits;
  late Map<String, Uint8List> responses;
  final mirror = Uri.https('backup.invalid', '/data/latest.json', {'ignore': 'unused'});
  Future<Uint8List> signed(Map<String, Object?> data) async {
    final bytes = utf8.encode(jsonEncode(data));
    final signature = await Ed25519().sign(bytes, keyPair: key);
    return utf8.encode(
      jsonEncode({'payload': base64Encode(bytes), 'signature': base64Encode(signature.bytes)}),
    );
  }

  AnnouncementRepository repo({String? overrideKey, String? backup}) => AnnouncementRepository(
    publicKey: overrideKey ?? public,
    packIndex: backup ?? mirror.toString(),
    preferences: prefs,
    clock: FakeClock(DateTime.utc(2027)),
    fetch: (uri) async {
      hits.add(uri);
      return responses[uri.host] ?? (throw const SocketException('not available'));
    },
  );
  setUp(() async {
    key = await Ed25519().newKeyPair();
    public = base64Encode((await key.extractPublicKey()).bytes);
    prefs = UpdatePrefs();
    hits = [];
    responses = {};
  });
  test('同一签名快照兼容有链接和无链接公告，重新打开缓存仍可查看', () async {
    responses[mirror.host] = await signed(
      feedJson()..['notices'] = [noticeJson(), noticeJson(id: 'paper')..['sourceUrl'] = null],
    );
    final feed = await repo().refresh();
    expect(feed.notices.first.sourceUrl, isNotNull);
    expect(feed.notices.last.sourceUrl, isNull);
    expect((await repo().cached())?.notices.last.source, '示例公交');
  });

  test('缺少公钥或非法公钥时不联网、不信任本地内容', () async {
    for (final k in ['', 'bad', releasePublicKeyBase64, base64Encode(List.filled(32, 0))]) {
      final r = repo(overrideKey: k);
      expect(r.configured, isFalse);
      expect(await r.cached(), isNull);
      await expectLater(r.refresh(), throwsA(isA<Failure>()));
    }
    expect(hits, isEmpty);
  });
  test('Node 编辑器签名的字节可验，篡改正文但保留原签名不能通过', () async {
    final Object? sample = jsonDecode(await File('test/fixtures/notice_node.json').readAsString());
    if (sample case {
      'publicKey': final String pub,
      'envelope': final Map<String, Object?> envelope,
    }) {
      responses[mirror.host] = utf8.encode(jsonEncode(envelope));
      final r = repo(overrideKey: pub);
      final n = (await r.refresh()).notices.single;
      expect(n.title, '示例线临时绕行');
      expect(n.routes.single.direction, 'upper');
      expect(n.stops.single.id, 'A');
      expect(n.endsAt, isNull);
      final raw = utf8.decode(base64Decode(envelope['payload'] as String));
      envelope['payload'] = base64Encode(utf8.encode(raw.replaceFirst('临时绕行', '正常运行')));
      responses[mirror.host] = utf8.encode(jsonEncode(envelope));
      await expectLater(r.refresh(), throwsA(isA<Failure>()));
      expect((await r.cached())?.notices.single.title, n.title);
    } else {
      fail('缺少 Node 签名互通样本');
    }
  });

  test('缓存损坏不能放行旧序号，同签名可修复；主源校验异常可回退非默认端口', () async {
    final good = await signed(feedJson(sequence: 4));
    responses[mirror.host] = good;
    final r = repo(backup: mirror.replace(port: 8443).toString());
    await r.refresh();
    expect(hits.last.port, 8443);
    final cache = prefs.values.keys.singleWhere((key) => !key.endsWith('.head'));
    prefs.values[cache] = 'broken';
    expect(await repo().cached(), isNull);
    responses[hits.first.host] = await signed(feedJson(sequence: 3));
    responses.remove(mirror.host);
    await expectLater(repo().refresh(), throwsA(isA<Failure>()));
    responses[mirror.host] = good;
    expect((await repo().refresh()).sequence, 4);
    expect((await repo().cached())?.sequence, 4);
  });
  test('主站不可用时回退固定根路径，不继承离线地址中的参数；缓存跨启动验签', () async {
    responses[mirror.host] = await signed(feedJson(sequence: 2));
    final feed = await repo().refresh();
    expect(feed.sequence, 2);
    expect(hits, hasLength(2));
    expect(hits.last, Uri.https(mirror.host, '/announcements/latest.json'));
    expect(hits.first.path, '/announcements/latest.json');
    expect((await repo().cached())?.sequence, 2);
    final other = await Ed25519().newKeyPair();
    expect(
      await repo(overrideKey: base64Encode((await other.extractPublicKey()).bytes)).cached(),
      isNull,
    );
  });
  test('篡改、降版和同序号分歧都不得替换缓存，合法空清单允许撤下所有公告', () async {
    final r = repo();
    final old = await signed(feedJson(sequence: 2));
    responses[mirror.host] = old;
    await r.refresh();
    final primary = hits.first.host;
    responses.clear();
    for (final bad in [
      await signed(feedJson()),
      await signed(feedJson(sequence: 2)..['notices'] = []),
      Uint8List.fromList(old)..[20] ^= 1,
      Uint8List(1024 * 1024 + 1),
    ]) {
      responses[primary] = bad;
      await expectLater(repo().refresh(), throwsA(isA<Failure>()));
      expect((await repo().cached())?.notices.single.title, '示例线临时绕行');
    }
    hits.clear();
    responses[primary] = await signed(feedJson(sequence: 3)..['notices'] = []);
    expect((await repo().refresh()).notices, isEmpty);
    expect(hits, hasLength(1));
  });
  test('无效备用配置或同源不重复请求，偏好写失败不报成功', () async {
    await expectLater(repo(backup: '').refresh(), throwsA(isA<Failure>()));
    final primary = hits.single;
    hits.clear();
    await expectLater(repo(backup: primary.toString()).refresh(), throwsA(isA<Failure>()));
    expect(hits, hasLength(1));
    responses[primary.host] = await signed(feedJson());
    prefs.broken = true;
    await expectLater(repo().refresh(), throwsA(isA<Failure>()));
  });

  test('切后台后主站才失败，不再发起备站请求', () async {
    final scope = RequestScope();
    final r = AnnouncementRepository(
      publicKey: public,
      packIndex: mirror.toString(),
      preferences: prefs,
      fetch: (uri) async {
        hits.add(uri);
        scope.cancel();
        throw const SocketException('offline');
      },
    );
    await scope.run(() async {
      await expectLater(r.refresh(), throwsA(isA<Failure>()));
    });
    expect(hits, hasLength(1));
  });
}
