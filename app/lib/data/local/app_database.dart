/// 本地数据库。15 张表见 `tables.dart`，与 `docs/ARCHITECTURE.md` §5.1 对应。
///
/// 这个文件**只依赖 `drift`**，不依赖 Flutter、不依赖 `drift_flutter`：
/// - 应用启动时的打开方式放在 `database_opener.dart`（那里才 import `drift_flutter`）；
/// - 测试可以直接 `AppDatabase(NativeDatabase.memory())` 跑纯 Dart 单测，
///   不需要 Flutter 运行时（`docs/ai/TASKS.md` T1.7 的验证命令是 `flutter test`，
///   但测试本身仍是纯 Dart，见 `app/test/data/local/app_database_test.dart`）。
///
/// 生成的 `app_database.g.dart` **必须提交**（ADR-0003 负面后果第 2 条：
/// 不提交则新克隆无法编译）。改表后要重跑：
/// `dart run build_runner build --delete-conflicting-outputs`
library;

import 'package:drift/drift.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Routes,
    RouteDirections,
    Stops,
    RouteStops,
    RoutePolylines,
    MetroLinks,
    RouteFares,
    Favorites,
    VehicleCache,
    EtaHistory,
    PackMeta,
    PunctualityBuckets,
    AttendanceDays,
    AttendanceSummaries,
    CompareEntries,
    AppPrefs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      // `favorites` 的唯一键是 (kind, target_id, route_direction)，但 SQLite 的
      // UNIQUE 把两个 NULL 当作**不同**值（`lang_createtable.html` 的
      // `UNIQUE constraints` 一节：NULL 在唯一索引里互不相等）。而
      // `route_direction` 只有「方向收藏」才有值，站点/线路收藏一律为 NULL
      // —— 于是最需要防重复的那两类，恰恰一格都挡不住：
      // 同一个人把同一个站点收藏两次会得到两行。
      //
      // 不能改用空串占位（AGENTS.md R2：缺失不得用占位值顶替，`''` 会被读成
      // 「有个叫空字符串的方向」）。正确做法是加一条**表达式唯一索引**，
      // 只把 NULL 归一化成同一个比较值，列里存的仍然是 NULL。
      //
      // 表级 `UNIQUE (...)` 由 drift 依 `tables.dart` 的 `uniqueKeys` 生成，保留不动：
      // 它对「方向收藏」是有用的（`route_direction` 非空时正常生效）。
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS favorites_identity '
        "ON favorites (kind, target_id, COALESCE(route_direction, '')"
        ", COALESCE(station_sequence, 0))",
      );
    },
    onUpgrade: (Migrator m, int from, int to) async {
      // v1 → v2：T5.2 静态包导入需要承载 `stats/punctuality.json` 与
      // `stats/attendance.json`（`ARCHITECTURE.md` §6.2 / §6.3）。
      //
      // 三张表都是**新增**，不碰既有数据，所以不需要数据迁移；这不是
      // 「破坏性变更」，也就不用 `docs/ARCHITECTURE.md` §5.2 的搬迁步骤。
      // 但 `favorites_identity` 那个表达式唯一索引**必须**重放：它是
      // `onCreate` 里的 `customStatement`，drift 的 `createAll` 不会生成它。
      // 老库从 v1 升上来时若跳过这一步，`favorites` 就少了防重复的那一半
      // （表级 UNIQUE 对 NULL 无效），而单测里用的都是新建库，永远发现不了。
      if (from < 2) {
        await m.createTable(punctualityBuckets);
        await m.createTable(attendanceDays);
        await m.createTable(attendanceSummaries);
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS favorites_identity '
          "ON favorites (kind, target_id, COALESCE(route_direction, ''))",
        );
      }
      // v2 → v3：方向收藏要带上「收藏时地图上的焦点站站序」，
      // 否则 ETA 无从知道该查哪一站（见 `tables.dart` 的 `stationSequence`）。
      //
      // 加的是**可空列**，已有收藏的自然得到 NULL —— 那正是诚实的值：
      // 这些记录收藏时项目还没有焦点站概念，我们确实不知道用户要等哪站。
      // 不填 1（首站）冒充已知：用户多半在中段上车，拿首站顶替就是把
      // 他没问的数字给他（R2）。
      if (from < 3) {
        await m.addColumn(favorites, favorites.stationSequence);
        // 唯一索引里加了 `COALESCE(station_sequence, 0)`，旧索引必须先丢掉
        // 再按新定义重建：`CREATE UNIQUE INDEX IF NOT EXISTS` 碰到同名旧索引
        // 会直接跳过，结果是老库升级后仍然按「不含站序」去重 ——
        // 而这正是本次要修的问题。
        //
        // 表级 `UNIQUE` 也变了（`tables.dart` 的 `uniqueKeys` 加进了
        // `station_sequence`），但 `ALTER TABLE ADD COLUMN` 改不了表级约束。
        // 那一步放在整条升级链的最末尾做（见 `_rebuildFavoritesIfNeeded`），
        // 因为重建表要按当时的 `tables.dart` 逐列搬运数据 —— 在 v3 这一刻
        // `sort_order` 还不存在，提前重建会 `no such column: sort_order`。
        await customStatement('DROP INDEX IF EXISTS favorites_identity');
        await customStatement(
          'CREATE UNIQUE INDEX IF NOT EXISTS favorites_identity '
          "ON favorites (kind, target_id, COALESCE(route_direction, ''), "
          'COALESCE(station_sequence, 0))',
        );
      }
      // v3 → v4：收藏可拖动排序 + 对比集合与通用偏好落地。
      // 三件事合在一次升级里（`docs/UI-DESIGN.md` D2 与 D7 明确要求合并），
      // 因为它们同属「首页要记住用户摆成什么样」这一件事，分开升级会让
      // 用户在两个版本之间看到半成品状态。
      if (from < 4) {
        await _migrateToV4(m);
      }
      // v4 → v5：线路形状折线（`polylines.json`）落库，地图要「贴着道路」
      // 画线，靠的就是它 —— 拿站点坐标连直线会横穿街区（`docs/UI-DESIGN.md`
      // §3.2 要求线路沿真实道路渲染）。
      //
      // 纯新增表，不碰用户数据，所以不需要搬迁。但它的内容要等下一次导入
      // 静态包才有：老库升上来时这张表是空的，地图会**如实说「这条线路暂无
      // 走向数据」**，而不是退回去连直线冒充（AGENTS.md R2）。
      if (from < 5) {
        await m.createTable(routePolylines);
      }
      // v5 → v6：线路方向的首末班落到 `route_directions` 上，线路页要显示
      // 「首 06:30 · 末 22:30」（`docs/UI-DESIGN.md` §4.2 第三行）。
      //
      // 为什么加在这里而不是 `routes` 表：首末班是**方向**的属性，实测 308
      // 条双方向线路里 175 条两方向不同。挂在线路级就只能存一个值。
      //
      // 三列都可空/带默认，已有行拿到 NULL 与 0 —— 那正是诚实的值：老库
      // 里没有首末班信息，界面应显示「首末班未知」，不得填 `00:00` 冒充（R2）。
      // 这些值要等下一次导入静态包才有。
      if (from < 6) {
        await m.addColumn(routeDirections, routeDirections.firstTime);
        await m.addColumn(routeDirections, routeDirections.lastTime);
        await m.addColumn(routeDirections, routeDirections.segmentCount);
      }
      // v6 → v7：公交站 ↔ 地铁站接驳（`metro_links.json`）落库，轨线上要给
      // 换乘站挂「3号线」这样的地铁标志（用户 2026-12-11：「那他妈是地铁3号线
      // 换乘标志」）。
      //
      // 纯新增表，不碰用户数据，所以不需要搬迁。内容要等下一次导入静态包才有：
      // 老库升上来时这张表是空的，轨线不会画任何换乘标志 —— 那正是诚实的
      // 「这一版包没有接驳数据」，而不是「全城没有地铁换乘」（AGENTS.md R2）。
      //
      // 为什么不能靠站名/坐标推：实测「贵州大学」公交站与地铁 3 号线
      // 「贵州大学（地铁站）」相距 720 m，按名字猜会挂到错站。
      if (from < 7) {
        await m.createTable(metroLinks);
      }
      // v7 → v8：线路方向票价（`route_fares.json`）落库，线路详情页要按
      // 掌上公交的口径显示「票价2元」（用户 2026-12-13 的对标要求）。
      //
      // 纯新增表，不碰用户数据，不需要搬迁。内容要等下一次导入静态包才有：
      // 老库升上来时这张表是空的，线路页显示「票价未知」—— 那正是诚实的
      // 「这一版包没有票价数据」，不得回填 0 元或 2 元冒充（AGENTS.md R2）。
      if (from < 8) {
        await m.createTable(routeFares);
      }
      // v3 当初还想把 `station_sequence` 加进 `favorites` 的**表级**
      // `UNIQUE`（同一方向的不同站是两条不同行程），但 `ALTER TABLE
      // ADD COLUMN` 只加列、改不了既有表级约束。所以老库升上来时表上仍然
      // 挂着 v2 的 `UNIQUE(kind, target_id, route_direction)`，第 2 站照样
      // 插不进去 —— v3 想要的能力等于没生效。
      //
      // 放在这里的理由：`TableMigration` 要按**当前** `tables.dart` 逐列
      // 搬运数据，必须等所有列（`station_sequence`、`sort_order`）都加完。
      // 在 v3 那一刻提前重建会 `no such column: sort_order`。
      if (from < 3) {
        await _rebuildFavoritesIfNeeded(m);
      }
    },
    // 加表/改列时**必须**在上面补 onUpgrade，并遵守 `docs/ARCHITECTURE.md` §5.2：
    //   - 每次 schema 变更都要写 migration；
    //   - 破坏性变更要迁移数据，**不得直接 drop**；
    //   - 用旧版 fixture 数据库跑迁移并断言数据完整。
    // ADR-0003 明确禁止用 `deleteDatabase()` 了事——收藏是用户数据，
    // 丢了不可再生（`DB_MIGRATION_FAILED` 被定为 fatal 也是这个原因）。
    beforeOpen: (OpeningDetails details) async {
      // SQLite 默认**不开**外键约束，每个连接都要显式打开。
      // 不开的话 `onDelete: KeyAction.cascade` 只是写在建表语句里的一句注释：
      // 删 `routes` 行不会连带删 `route_stops`，会留下挂在不存在线路上的孤儿站序。
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// v3 → v4 的迁移体。
  ///
  /// 单独抽出来是因为它比另外两段多一步「回填」：`sort_order` 加列时默认值
  /// 全是 0，而 0 是**合法顺序**（排第一），不能让它留在库里冒充用户排过序。
  /// 必须立刻按旧首页的展示顺序回填成 0..n-1，否则升级后所有收藏会挤在
  /// 第一位，用户看到的顺序是随机的（由 rowid 决定）。
  ///
  /// 为什么手写 `BEGIN`/`COMMIT` 而不调 `transaction()`：drift 执行
  /// `onUpgrade` 时**没有**替我们开事务（`db_base.dart` 的 `beforeOpen` 直接
  /// 调 `_resolvedMigration.onUpgrade`），而这里要保证「加列 + 回填」要么都
  /// 生效要么都不生效 —— 半途失败留下「列有了、顺序全是 0」的库，下次启动
  /// `from < 4` 仍成立却不会再回填，用户顺序就永久错乱了。
  /// `transaction()` 在这个阶段用不了：`Migrator` 的 DDL 走 `database` 的
  /// 执行器，而 `transaction()` 的回调拿到的是另一个执行器，两者不在同一个
  /// 事务里，等于没包。所以直接发语句，与 drift 自己实现事务的方式一致。
  Future<void> _migrateToV4(Migrator m) async {
    await customStatement('BEGIN TRANSACTION');
    try {
      // 两张新表都是纯新增，不碰既有数据（`docs/ARCHITECTURE.md` §5.2：
      // 破坏性变更才需要数据搬迁，这里不是）。放进同一个事务是为了让
      // 「新表 + 新列 + 回填」成为一次原子升级。
      await m.createTable(compareEntries);
      await m.createTable(appPrefs);
      await m.addColumn(favorites, favorites.sortOrder);
      // 回填：`created_at_ms DESC, id ASC` 的稠密排名。
      //
      // 为什么是 id **升序**：设计（`docs/UI-DESIGN.md` §8 第 2 步）明确要求
      // 同毫秒时按数据库 id 升序定序。注意这与 `domain/policies/favorite_order.dart`
      // 历史上的 id DESC 不同 —— 那个策略是「内存里没有持久顺序时」的兜底，
      // 升级后列表以本列的值为准，两者不会互相打架（见该文件的新注释）。
      //
      // 用一条相关子查询算排名，而不是读进内存再逐条 UPDATE：收藏数量虽小，
      // 但「读出来再写回去」在迁移里多一次失败窗口，且需要 Dart 侧持有全部行。
      // 这条 UPDATE 本身是原子的（单语句），外面的事务保证它与加列同生共死。
      //
      // `>` 与 `=` 的比较都用得上：`created_at_ms` 是 NOT NULL，不存在
      // NULL 参与比较把行漏掉的情况（若它可空，`earlier.created_at_ms > x`
      // 对 NULL 求值为 NULL，整行会被静默跳过，排名就错了）。
      await customStatement(
        'UPDATE favorites SET sort_order = ('
        '  SELECT COUNT(*) FROM favorites AS earlier'
        '  WHERE earlier.created_at_ms > favorites.created_at_ms'
        '     OR (earlier.created_at_ms = favorites.created_at_ms'
        '         AND earlier.id < favorites.id)'
        ')',
      );
      await customStatement('COMMIT');
    } catch (_) {
      // 迁移失败必须把库退回加列之前，否则下次启动会带着「列已存在」的
      // 库重跑，`addColumn` 直接报 duplicate column，用户永久卡在旧版本。
      await customStatement('ROLLBACK');
      // 显式重抛：这里不能吞掉异常（AGENTS.md R10），由 drift 的
      // `_migrationError` 记下来并在后续操作时重新抛出。
      rethrow;
    }
  }

  /// 把 `favorites` 重建一遍，只为让**表级** `UNIQUE` 跟上 `tables.dart`。
  ///
  /// SQLite 没有 `ALTER TABLE ... ALTER CONSTRAINT`；要改表级约束只能重建表。
  /// `TableMigration` 会建临时表 → 逐列 `INSERT ... SELECT` → 删旧表 → 改名，
  /// 全程在 drift 内部的事务里，数据一条不丢。
  ///
  /// **不改数据**：老行的 `station_sequence` 保持 NULL（v2 的收藏确实不知道
  /// 用户要等哪站，编 0 或 1 都是编的，AGENTS.md R2）。
  ///
  /// 重建会连带丢掉挂在旧表上的索引（包括 `onCreate` 里用 `customStatement`
  /// 建的 `favorites_identity`，它不是 drift 生成的），所以要按新定义再建一次。
  Future<void> _rebuildFavoritesIfNeeded(Migrator m) async {
    await m.alterTable(TableMigration(favorites));
    await customStatement('DROP INDEX IF EXISTS favorites_identity');
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS favorites_identity '
      "ON favorites (kind, target_id, COALESCE(route_direction, ''), "
      'COALESCE(station_sequence, 0))',
    );
  }
}
