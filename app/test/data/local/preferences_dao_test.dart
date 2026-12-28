/// `PreferencesDao` 的行为测试：key-value 的读、写、删与「没设置过」的语义。
///
/// 这张表是 D2/D7 同一次迁移里新增的 `app_prefs`。迁移测试只证明**表建出来了**，
/// 不证明读回的值还对；这里补上「写进去能读回来」这一段，否则主题模式与
/// 线路上次方向这些偏好会在真机上静默失效（AGENTS.md R10 的反面）。
///
/// 「没设置过」与「设置成空字符串」是两件事（`tables.dart` 的 `AppPrefs` 注释、
/// AGENTS.md R2）：缺失必须是 `null`，不能是 `''`。
library;

import 'package:drift/native.dart';
import 'package:puretransit/data/local/app_database.dart' as db;
import 'package:puretransit/data/local/preferences_dao.dart';
import 'package:test/test.dart';

void main() {
  late db.AppDatabase database;
  late PreferencesDao dao;

  setUp(() {
    database = db.AppDatabase(NativeDatabase.memory());
    dao = PreferencesDao(database);
  });

  tearDown(() async {
    await database.close();
  });

  test('写进去的值能读回来', () async {
    await dao.write('theme.mode', 'dark');

    expect(await dao.read('theme.mode'), 'dark');
  });

  test('没写过的键读出来是 null，不是空字符串', () async {
    expect(await dao.read('theme.mode'), isNull);
  });

  test('把值写成 null 就是删掉这一行', () async {
    await dao.write('theme.mode', 'dark');
    await dao.write('theme.mode', null);

    expect(await dao.read('theme.mode'), isNull);
    // 不能留下一个空串的墓碑：那会让「没设置过」变成「设置成空」。
    expect(await dao.readAll(), isEmpty);
  });

  test('对同一个键重复写是覆盖，不新增行', () async {
    await dao.write('theme.mode', 'light');
    await dao.write('theme.mode', 'dark');

    expect(await dao.read('theme.mode'), 'dark');
    expect((await dao.readAll()).length, 1);
  });

  test('readAll 只返回真正写过的键', () async {
    await dao.write('theme.mode', 'light');
    await dao.write('route.lastDirection.248', 'down');

    expect(await dao.readAll(), <String, String>{
      'theme.mode': 'light',
      'route.lastDirection.248': 'down',
    });
  });

  test('值里的中文与换行原样保存', () async {
    // 偏好值会是枚举名与线路 id，但不要假设它永远是 ASCII：这里钉住
    // 「不做 trim、不转义」，否则以后存线路展示名时会神不知鬼不觉地被改写。
    const String value = '上行\n贵阳北站';

    await dao.write('last.stopName', value);

    expect(await dao.read('last.stopName'), value);
  });
}
