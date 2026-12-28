// 搜索历史落到 `app_prefs`。
//
// 一行 JSON 数组，键 `search.history`。**读坏了不抛错**：历史记录是纯便利
// 数据，存着一个用户不认识的字节就让整页搜索打不开是不划算的；这里记一条
// debug 日志后当成空历史。这与 R10 不冲突 —— 失败被显式忽略，理由写在
// 紧挨着的那行注释里。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;

import '../../domain/repositories/search_history_repository.dart';
import 'preferences_dao.dart';

final class SearchHistoryDao implements SearchHistoryRepository {
  SearchHistoryDao(this._preferences);

  final PreferencesDao _preferences;

  static const String prefKey = 'search.history';

  @override
  Future<List<String>> recent() async {
    final String? raw = await _preferences.read(prefKey);
    return _decode(raw);
  }

  @override
  Future<List<String>> record(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      return recent();
    }
    final List<String> current = await recent();
    final List<String> next = <String>[
      trimmed,
      for (final String item in current)
        if (item != trimmed) item,
    ];
    final List<String> capped = next.take(SearchHistoryRepository.maxEntries).toList();
    await _preferences.write(prefKey, jsonEncode(capped));
    return capped;
  }

  @override
  Future<List<String>> remove(String query) async {
    final List<String> next = <String>[
      for (final String item in await recent())
        if (item != query) item,
    ];
    await _preferences.write(prefKey, jsonEncode(next));
    return next;
  }

  @override
  Future<void> clear() => _preferences.write(prefKey, null);

  static List<String> _decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const <String>[];
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <String>[];
      }
      return <String>[
        for (final Object? item in decoded)
          if (item is String && item.isNotEmpty) item,
      ];
    } on FormatException catch (error) {
      // 显式忽略：历史记录坏了只损失便利性，不该让搜索页打不开。
      // 不当成空串写入（那会把用户的历史擦掉），本次就按空历史显示。
      debugPrint('搜索历史解析失败：${error.message}');
      return const <String>[];
    }
  }
}
