// 收藏。
//
// 纯 Dart 值对象，不 import `flutter/*`、`dio`、`http`、`drift`（AGENTS.md R3）。
//
// 表结构见 `app/lib/data/local/tables.dart` 的 `Favorites`，域名不重复它的列：
// 这里把 `kind` 与 `route_direction` 转成枚举，避免 UI 层被迫拼字符串。

import 'direction.dart';

/// 收藏对象的种类。
///
/// 与表里的 `kind` 列一一对应（`route` / `direction` / `stop`）。名字用
/// [name] 直接落库，故**不得重命名枚举值**（改名等于让旧数据读不出来）。
enum FavoriteKind {
  /// 收藏整条线路（不分方向）。
  route,

  /// 收藏线路的某个方向。此时 `routeDirection` 非空。
  direction,

  /// 收藏站点。
  stop,
}

/// 一条收藏的唯一标识。
///
/// 与 `Favorites` 表的 `uniqueKeys => [{kind, targetId, routeDirection}]` 对齐：
/// 同一个 `targetId` 在不同 `kind` 下是不同收藏，线路的两个方向也是两条。
final class FavoriteKey {
  const FavoriteKey({
    required this.kind,
    required this.targetId,
    this.direction,
    this.stationSequence,
  });

  /// 收藏种类。
  final FavoriteKind kind;

  /// 目标 id。`route`/`direction` 时是线路 id，`stop` 时是站点 id。
  ///
  /// 上游可能不给 `routeId`，此时调用方用的是退化 id（`Route.idIsFallback`）。
  final String targetId;

  /// 仅 [FavoriteKind.direction] 时非空。
  final Direction? direction;

  /// 收藏那一刻地图上的**焦点站站序**（1 基，与 `STATIONORDER` 同口径）。
  ///
  /// 为什么它属于「唯一标识」而不是普通字段：同一个方向的不同站是**两条
  /// 不同的行程**——用户在一中上车和在终点上车，等的是完全不同的两班车。
  /// 若只按 `(kind, targetId, direction)` 去重，第二站收藏会覆盖第一站。
  ///
  /// `null` = 收藏时地图上没有焦点站。它**不是**「首站」：我们确实不知道
  /// 用户要等哪站，不能拿 1 顶替（R2）。0 与负数非法（站序 1 基）。
  final int? stationSequence;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FavoriteKey &&
          other.kind == kind &&
          other.targetId == targetId &&
          other.direction == direction &&
          other.stationSequence == stationSequence);

  @override
  int get hashCode => Object.hash(kind, targetId, direction, stationSequence);

  @override
  String toString() =>
      'FavoriteKey(${kind.name}:$targetId/${direction?.name ?? '-'}'
      '${stationSequence == null ? '' : '/站$stationSequence'})';
}

/// 一条收藏。
///
/// [displayName] 是收藏那一刻的名字快照 —— 静态包换版后线路可能改名或消失，
/// 快照能保住用户认得的那个名字（见 `tables.dart` 同名列的注释）。
final class Favorite {
  const Favorite({
    required this.id,
    required this.key,
    required this.displayName,
    required this.createdAt,
    this.sortOrder,
  });

  /// 数据库自增主键。新建（尚未落库）时为 [Favorite.notPersistedId]。
  final int id;

  /// 唯一标识。
  final FavoriteKey key;

  /// 收藏时的展示名快照。
  final String displayName;

  /// 收藏时刻。**不是**展示顺序 —— 展示顺序看 [sortOrder]。
  ///
  /// 它只在两处起作用：`sortOrder` 缺失（尚未落库）时的兜底排序，以及
  /// 迁移回填 `sortOrder` 的原始依据。
  final DateTime createdAt;

  /// 用户在收藏列表里排出来的位置，升序即展示顺序（`docs/UI-DESIGN.md` D2）。
  ///
  /// `null` 表示**还没有持久化的顺序**：新建、尚未 `add()` 落库的收藏就是这种
  /// 状态。落库后由 `FavoritesDao` 取 `max(sort_order) + 1` 追加到末尾。
  ///
  /// 为什么不给个默认 0：0 是合法位置（排第一）。把「还没有顺序」写成 0，
  /// 新收藏会静默插到列表最前面，用户下次打开发现它跑到了置顶位置 ——
  /// 那是把未知包装成已知（AGENTS.md R2）。
  final int? sortOrder;

  /// 尚未落库时的 `id` 占位。
  ///
  /// 用 0 而不是 null：`Favorites.id` 是 autoIncrement 的非空主键，插入时由
  /// drift 忽略该值，不存在「id 为 0 的真实记录」（sqlite rowid 从 1 起）。
  static const int notPersistedId = 0;

  /// 是否已经落库。
  bool get isPersisted => id != notPersistedId;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Favorite &&
          other.id == id &&
          other.key == key &&
          other.displayName == displayName &&
          other.createdAt == createdAt &&
          other.sortOrder == sortOrder);

  @override
  int get hashCode => Object.hash(id, key, displayName, createdAt, sortOrder);

  @override
  String toString() =>
      'Favorite(${key.kind.name}:${key.targetId}, displayName: $displayName, '
      'at: ${createdAt.toIso8601String()}'
      '${sortOrder == null ? '' : ', #$sortOrder'})';
}
