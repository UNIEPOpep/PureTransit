import 'dart:convert';
import 'dart:typed_data';

import '../../core/endpoint/endpoint_vault.dart';
import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../core/net/rate_limiter.dart';
import '../../core/time/clock.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/repositories/announcement_port.dart';
import '../../domain/repositories/preferences_repository.dart';
import '../staticpack/ed25519_verifier.dart';
import '../staticpack/remote_pack_updater.dart';

const _limit = 1024 * 1024;
typedef _Verified = ({AnnouncementFeed feed, String signature});

/// 独立于数据包更新。缓存只保存签名信封，不缓存未经签名的解析结果。
final class AnnouncementRepository implements AnnouncementPort {
  AnnouncementRepository({
    required this.preferences,
    this.clock = const SystemClock(),
    this.publicKey = const String.fromEnvironment('ANNOUNCEMENT_PUBLIC_KEY'),
    this.packIndex = packManifestUrlDefine,
    this.fetch,
  });

  final PreferencesRepository preferences;
  final Clock clock;
  final String publicKey, packIndex;
  final Future<Uint8List> Function(Uri)? fetch;
  // 两个源独立限流，主站的 429 冷却不阻断备站读取。
  final _getters = <String, DioRemoteBytesGetter>{};
  late final _verifier = _makeVerifier();
  // 轮换公钥后不复用旧公钥下的序号或缓存。
  String get _key => 'announcements.v1.$publicKey';
  @override
  DateTime? syncedAt;
  @override
  bool get configured => _verifier != null;

  Ed25519Verifier? _makeVerifier() {
    if (publicKey.isEmpty || publicKey == releasePublicKeyBase64) return null;
    try {
      final verifier = Ed25519Verifier(publicKeyBase64: publicKey);
      return base64Encode(verifier.publicKey) == publicKey ? verifier : null;
    } on Failure {
      // 未配置或公钥无效均禁用网络，不会退到未签名模式。
      return null;
    }
  }

  Future<_Verified> _verify(Uint8List bytes) async {
    final verifier = _verifier;
    if (verifier == null || bytes.length > _limit) throw const FormatException();
    final Object? envelope = jsonDecode(utf8.decode(bytes));
    if (envelope case {'payload': final String encoded, 'signature': final String signature}) {
      final payload = base64Decode(encoded);
      final sig = base64Decode(signature);
      if (signature == base64Encode(sig) &&
          encoded == base64Encode(payload) &&
          await verifier(payload, sig)) {
        final Object? data = jsonDecode(utf8.decode(payload));
        if (data is Map<String, Object?>)
          return (feed: AnnouncementFeed.fromJson(data), signature: signature);
      }
    }
    throw const FormatException();
  }

  Future<_Verified?> _readCache() async {
    if (!configured) return null;
    final raw = await preferences.read(_key);
    if (raw == null) return null;
    try {
      final Object? record = jsonDecode(raw);
      if (record case {'envelope': final String envelope, 'at': final String at}) {
        final verified = await _verify(utf8.encode(envelope));
        syncedAt = DateTime.parse(at);
        return verified;
      }
    } on Object {
      // 损坏缓存绝不展示；保留独立序号，在线同步可用同一份签名快照修复。
      return null;
    }
    return null;
  }

  @override
  Future<AnnouncementFeed?> cached() async => (await _readCache())?.feed;

  Future<Uint8List> _download(Uri source) async {
    if (fetch case final override?) return override(source);
    final getter = _getters.putIfAbsent(
      source.origin,
      () => DioRemoteBytesGetter(maxRedirects: 0, deadline: const Duration(seconds: 12)),
    );
    final response = await getter.get(source, maxBytes: _limit);
    if (response.statusCode != 200) throw Failure.of(ErrorCodes.netOffline);
    return response.body;
  }

  @override
  Future<AnnouncementFeed> refresh() async {
    if (!configured) throw Failure.of(ErrorCodes.packSignatureInvalid);
    final existing = await _readCache();
    final marker = await preferences.read('$_key.head');
    var sequence = existing?.feed.sequence ?? 0;
    var signature = existing?.signature;
    if (marker != null) {
      final parts = marker.split(':');
      final head = int.tryParse(parts.first);
      if (head == null || parts.length != 2 || head <= 0)
        throw Failure.of(ErrorCodes.dbQueryFailed);
      if (head >= sequence) {
        sequence = head;
        signature = parts.last;
      }
    }
    var invalid = false;
    for (final uri in EndpointVault.announcementSources(packIndex)) {
      if (RequestScope.cancelled) break;
      final Uint8List bytes;
      try {
        bytes = await _download(uri);
      } on Object {
        // 单源不可达时让备用源接手，全部不可达才报离线。
        continue;
      }
      final _Verified verified;
      try {
        verified = await _verify(bytes);
        final next = verified.feed.sequence;
        if (next < sequence || (next == sequence && verified.signature != signature))
          throw const FormatException();
      } on Object {
        invalid = true;
        continue;
      }
      if (RequestScope.cancelled) break;
      final now = clock.now().toUtc();
      // 先记高水位；中断时宁可延用旧缓存，也不接收低于已核验版本的响应。
      await preferences.write('$_key.head', '${verified.feed.sequence}:${verified.signature}');
      await preferences.write(
        _key,
        jsonEncode({'at': now.toIso8601String(), 'envelope': utf8.decode(bytes)}),
      );
      syncedAt = now;
      return verified.feed;
    }
    throw Failure.of(invalid ? ErrorCodes.packSignatureInvalid : ErrorCodes.netOffline);
  }
}
