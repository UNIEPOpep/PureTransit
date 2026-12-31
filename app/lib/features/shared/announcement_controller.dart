import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../core/net/rate_limiter.dart';
import '../../core/time/clock.dart';
import '../../domain/entities/announcement.dart';
import '../../domain/entities/favorite.dart';
import '../../domain/entities/route_direction.dart';
import '../../domain/repositories/announcement_port.dart';
import '../../domain/repositories/preferences_repository.dart';

enum AnnouncementStatus { disabled, unchecked, ready, offline, invalid, storage }

/// 联网只由前台事件或手动操作触发。计时器只负责本地时间边界。
final class AnnouncementController extends ChangeNotifier {
  AnnouncementController({
    required this.port,
    required this.preferences,
    this.clock = const SystemClock(),
  });
  final AnnouncementPort port;
  final PreferencesRepository preferences;
  final Clock clock;

  // 复用当前静态包的目录引用。换包后，已打开的公告也要重算方向说明。
  List<RouteDirection> _catalog = const [];
  List<RouteDirection> get catalog => _catalog;
  void setCatalog(List<RouteDirection> catalog) {
    _catalog = catalog;
    if (!_disposed) notifyListeners();
  }

  static const _attemptKey = 'announcements.lastAttempt';
  static const _readsKey = 'announcements.read';
  final _read = <String, int>{};
  DateTime? _attempt;
  bool _foreground = false, _disposed = false, _loaded = false;
  Future<void>? _pending;
  RequestScope? _scope;
  Future<void> _writing = Future.value();
  Timer? _boundary;
  AnnouncementStatus _status = AnnouncementStatus.unchecked;
  AnnouncementStatus get status => port.configured ? _status : AnnouncementStatus.disabled;
  DateTime? get syncedAt => port.syncedAt;
  bool checking = false;
  bool readFailed = false;
  List<Announcement> _items = const [];
  List<Announcement> get items => _items;
  AnnouncementPhase phase(Announcement item) => item.phaseAt(clock.now());
  bool isUnread(Announcement item) =>
      phase(item) != AnnouncementPhase.history && (_read[item.id] ?? 0) < item.revision;
  int get unread => items.where(isUnread).length;

  Announcement? bannerFor(
    Iterable<FavoriteKey> keys, {
    Map<String, String>? routes,
    Map<String, String>? stops,
  }) {
    for (final n in items) {
      if (n.priority != NoticePriority.normal &&
          isUnread(n) &&
          n.matchesFavorites(keys, routeNames: routes, stopNames: stops))
        return n;
    }
    return null;
  }

  Future<void> markRead(Announcement item) {
    if (_disposed || !isUnread(item)) return _writing;
    _read[item.id] = item.revision;
    notifyListeners();
    // 顺序写入，快速打开两条公告也不会让早一次写覆盖后一次。
    return _writing = _writing.then((_) async {
      try {
        await preferences.write(_readsKey, jsonEncode(_read));
        readFailed = false;
      } on Object {
        readFailed = true;
      }
      if (!_disposed) notifyListeners();
    });
  }

  void pause() {
    _foreground = false;
    _scope?.cancel();
    _boundary?.cancel();
  }

  Future<void> resume() {
    if (_disposed) return Future.value();
    _foreground = true;
    _updateTime();
    return _start(automatic: true);
  }

  Future<void> refresh() => _start(automatic: false);
  Future<void> _start({required bool automatic}) {
    if (!_foreground || _disposed || !port.configured) return Future.value();
    return _pending ??= _check(automatic).whenComplete(() {
      _pending = null;
    });
  }

  Future<void> _check(bool automatic) async {
    try {
      if (!_loaded) {
        final raw = await preferences.read(_readsKey);
        if (raw != null) {
          try {
            final Object? decoded = jsonDecode(raw);
            if (decoded is Map<String, Object?>) {
              for (final entry in decoded.entries) {
                if (entry.value case final int revision) _read[entry.key] = revision;
              }
            }
          } on FormatException {
            // 仅标记已读记录损坏，不把它误报为公告内容失效。
            readFailed = true;
          }
        }
        _attempt = DateTime.tryParse(await preferences.read(_attemptKey) ?? '');
        final feed = await port.cached();
        if (feed != null) _accept(feed);
        _loaded = true;
      }
      if (_disposed || !_foreground) return;
      final now = clock.now().toUtc();
      final previous = _attempt;
      if (automatic &&
          previous != null &&
          !previous.isAfter(now) &&
          now.difference(previous) < const Duration(minutes: 15))
        return;
      checking = true;
      notifyListeners();
      _attempt = now;
      await preferences.write(_attemptKey, now.toIso8601String());
      if (_disposed || !_foreground) return;
      final scope = _scope = RequestScope();
      final feed = await scope.run(port.refresh);
      if (feed != null && !_disposed) _accept(feed);
    } on Failure catch (failure) {
      _status = failure.code == ErrorCodes.netOffline.code
          ? AnnouncementStatus.offline
          : failure.code == ErrorCodes.packSignatureInvalid.code
          ? AnnouncementStatus.invalid
          : AnnouncementStatus.storage;
    } on Object {
      _status = AnnouncementStatus.storage;
    } finally {
      _scope = null;
      checking = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _accept(AnnouncementFeed feed) {
    final sorted = [...feed.notices]
      ..sort((a, b) {
        final p = b.priority.index.compareTo(a.priority.index);
        return p != 0 ? p : b.updatedAt.compareTo(a.updatedAt);
      });
    _items = List.unmodifiable(sorted);
    final ids = items.map((item) => item.id).toSet();
    _read.removeWhere((id, _) => !ids.contains(id));
    _status = AnnouncementStatus.ready;
    _updateTime();
  }

  void _updateTime() {
    if (!_foreground || _disposed) return;
    _boundary?.cancel();
    final now = clock.now();
    DateTime? next;
    for (final n in items) {
      if (n.withdrawn) continue;
      final change = n.startsAt.isAfter(now) ? n.startsAt : n.endsAt;
      if (change != null && change.isAfter(now) && (next == null || change.isBefore(next)))
        next = change;
    }
    if (next != null) {
      final delay = next.difference(now);
      _boundary = Timer(Duration(milliseconds: (delay.inMicroseconds + 999) ~/ 1000), _updateTime);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    super.dispose();
  }
}
