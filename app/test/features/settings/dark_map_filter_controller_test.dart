/// 深色地图方式控制器的行为：解析、读、写、失败回滚、没接存储仍生效。
///
/// 与 `theme_mode_controller` 同一套约定，额外锁两件事：
/// - 存的是 `id` 不是 `label`（改文案不该丢老用户的偏好）；
/// - 读到不认识的值回落定型默认 `nightBlend`，并从 `failure` 如实带出读失败。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/design_system/tokens/map_tile_filter.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';
import 'package:puretransit/features/settings/dark_map_filter_controller.dart';

final class _MemoryPreferences implements PreferencesRepository {
  _MemoryPreferences([Map<String, String>? initial]) {
    if (initial != null) values.addAll(initial);
  }

  final Map<String, String> values = <String, String>{};

  /// 让下一次读/写失败。
  Failure? failWith;

  @override
  Future<String?> read(String key) async {
    if (failWith case final Failure failure) throw failure;
    return values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    if (failWith case final Failure failure) throw failure;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map<String, String>.of(values);
}

void main() {
  group('文本 ↔ 滤镜', () {
    test('null 回落到 nightBlend', () {
      expect(darkMapFilterFromPref(null).id, MapTileFilter.nightBlend.id);
    });

    test('认得预设里的每个 id', () {
      for (final MapTileFilter filter in MapTileFilter.presets) {
        expect(darkMapFilterFromPref(filter.id).id, filter.id);
      }
    });

    test('不认识的值回落到 nightBlend，不抛', () {
      expect(darkMapFilterFromPref('something-old').id, MapTileFilter.nightBlend.id);
    });

    test('写出去的是 id 而不是 label', () {
      final String raw = darkMapFilterToPref(MapTileFilter.dim15);
      expect(raw, 'dim15');
      expect(raw, isNot(MapTileFilter.dim15.label));
    });
  });

  group('DarkMapFilterController', () {
    test('默认是 nightBlend，且未接存储时不能持久化', () {
      final DarkMapFilterController controller = DarkMapFilterController();
      expect(controller.filter.id, MapTileFilter.nightBlend.id);
      expect(controller.canPersist, isFalse);
      expect(controller.isLoaded, isFalse);
      addTearDown(controller.dispose);
    });

    test('load 读到已存的 id', () async {
      final DarkMapFilterController controller = DarkMapFilterController(
        preferences: _MemoryPreferences(<String, String>{'map.darkFilter': 'invertDim'}),
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.filter.id, 'invertDim');
      expect(controller.isLoaded, isTrue);
      expect(controller.failure, isNull);
    });

    test('load 遇到存储空 → 保持默认', () async {
      final DarkMapFilterController controller = DarkMapFilterController(
        preferences: _MemoryPreferences(),
      );
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.filter.id, MapTileFilter.nightBlend.id);
      expect(controller.isLoaded, isTrue);
    });

    test('load 读失败时带出 failure 且保留默认值', () async {
      final _MemoryPreferences prefs = _MemoryPreferences()
        ..failWith = Failure.of(ErrorCodes.dbQueryFailed);
      final DarkMapFilterController controller = DarkMapFilterController(preferences: prefs);
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.failure, isNotNull);
      expect(controller.filter.id, MapTileFilter.nightBlend.id);
      expect(controller.isLoaded, isTrue);
    });

    test('select 写盘并生效', () async {
      final _MemoryPreferences prefs = _MemoryPreferences();
      final DarkMapFilterController controller = DarkMapFilterController(preferences: prefs);
      addTearDown(controller.dispose);

      await controller.select(MapTileFilter.dim15);

      expect(controller.filter.id, 'dim15');
      expect(prefs.values['map.darkFilter'], 'dim15');
    });

    test('select 写失败回滚到旧值并带出 failure', () async {
      final _MemoryPreferences prefs = _MemoryPreferences();
      final DarkMapFilterController controller = DarkMapFilterController(preferences: prefs);
      addTearDown(controller.dispose);

      prefs.failWith = Failure.of(ErrorCodes.dbDiskFull);
      await controller.select(MapTileFilter.invertDim);

      expect(controller.filter.id, MapTileFilter.nightBlend.id, reason: '写失败要回滚');
      expect(controller.failure, isNotNull);
    });

    test('select 同一个滤镜不重复写盘', () async {
      final _MemoryPreferences prefs = _MemoryPreferences();
      final DarkMapFilterController controller = DarkMapFilterController(preferences: prefs);
      addTearDown(controller.dispose);

      int writes = 0;
      final _CountingPreferences counting = _CountingPreferences(prefs, () => writes++);
      controller.bindPreferences(counting);

      await controller.select(MapTileFilter.nightBlend); // 已是默认
      expect(writes, 0);
    });

    test('没接存储时 select 仍然让本次会话生效', () async {
      final DarkMapFilterController controller = DarkMapFilterController();
      addTearDown(controller.dispose);

      await controller.select(MapTileFilter.dim15);

      expect(controller.filter.id, 'dim15');
      expect(controller.canPersist, isFalse);
    });
  });
}

final class _CountingPreferences implements PreferencesRepository {
  _CountingPreferences(this._inner, this._onWrite);

  final PreferencesRepository _inner;
  final void Function() _onWrite;

  @override
  Future<String?> read(String key) => _inner.read(key);

  @override
  Future<void> write(String key, String? value) {
    _onWrite();
    return _inner.write(key, value);
  }

  @override
  Future<Map<String, String>> readAll() => _inner.readAll();
}
