// 搜索历史存 `app_prefs` 的一行 JSON。
library;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/data/local/app_database.dart';
import 'package:puretransit/data/local/preferences_dao.dart';
import 'package:puretransit/data/local/search_history_dao.dart';
import 'package:puretransit/domain/repositories/search_history_repository.dart';

void main() {
  late AppDatabase database;
  late SearchHistoryDao history;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    history = SearchHistoryDao(PreferencesDao(database));
  });

  tearDown(() => database.close());

  test('没搜过时是空列表', () async {
    expect(await history.recent(), isEmpty);
  });

  test('新词排在最前，旧词在后', () async {
    await history.record('248');
    await history.record('3路');
    expect(await history.recent(), <String>['3路', '248']);
  });

  test('重复搜同一个词只提前，不产生两条', () async {
    await history.record('248');
    await history.record('3');
    expect(await history.record('248'), <String>['248', '3']);
  });

  test('空白查询不写入', () async {
    await history.record('   ');
    expect(await history.recent(), isEmpty);
  });

  test('超过 20 条时丢掉最旧的', () async {
    for (int i = 0; i < 25; i++) {
      await history.record('q$i');
    }
    final List<String> recent = await history.recent();
    expect(recent.length, SearchHistoryRepository.maxEntries);
    expect(recent.first, 'q24');
    expect(recent.contains('q0'), isFalse);
  });

  test('删一条不影响其他，清空后为空', () async {
    await history.record('a');
    await history.record('b');
    expect(await history.remove('a'), <String>['b']);
    await history.clear();
    expect(await history.recent(), isEmpty);
  });

  test('存进去的内容损坏时按空历史显示，而不是抛错', () async {
    await PreferencesDao(database).write(SearchHistoryDao.prefKey, '不是 JSON');
    expect(await history.recent(), isEmpty);
  });
}
