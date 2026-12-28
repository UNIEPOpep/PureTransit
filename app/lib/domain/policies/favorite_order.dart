// 收藏列表的顺序规则。纯 Dart，可测（AGENTS.md R3）。
//
// 为什么单独一个文件：排序是「用户看到什么顺序」这件事的唯一说法，
// 控制器、页面与测试三处都调它。写在 `features/favorites/` 里就没法在
// 纯 Dart 测试里覆盖（`features/` 会 import `flutter/*`）。
//
// **顺序的权威来源是数据库的 `sort_order` 列**（v4 起，`docs/UI-DESIGN.md`
// D2）：用户拖动过就按它，与收藏时间无关。这里只做两件事：
//
// 1. 把带 `sortOrder` 的记录按它升序排（数据库已经排好了，这里是二次确认，
//    防止调用方传进来一个乱序集合）。
// 2. 给**没有** `sortOrder` 的记录（尚未落库的新收藏、或理论上存在的旧行）
//    一个确定的位置：按 `createdAt` 降序、同毫秒按 `id` 升序，排在有序记录
//    之后。没有这一层，两条缺序记录在两次排序之间会换位，列表凭空跳动。
//
// 同毫秒为什么是 `id` **升序**：`docs/UI-DESIGN.md` §8 第 2 步明确规定
// 「createdAt 相同按稳定数据库 id 升序」，迁移回填 `sort_order` 用的也是这个
// 规则。这里与迁移保持一致，否则「刚升级完的列表」和「内存兜底排序」会给出
// 两种顺序，同毫秒的两条会在第一次刷新时交换位置。历史实现用的是 id 降序，
// 那是没有持久顺序时的临时约定，已按设计纠正 —— `favorite_order_test.dart`
// 用一条专门的用例把这个差异钉死。
library;

import '../entities/favorite.dart';

/// 按持久化的 `sortOrder` 升序排列；没有 `sortOrder` 的排在最后，
/// 按收藏时间倒序、同毫秒按 id 升序。
///
/// 返回不可变副本，不修改调用方传进来的列表。
List<Favorite> orderedFavorites(Iterable<Favorite> favorites) {
  final List<Favorite> sorted = List<Favorite>.of(favorites);
  sorted.sort(_compare);

  // 稳定排序的兜底：`List.sort` 在 Dart 里**不保证**稳定（它用的是
  // 内省排序）。`_compare` 已经是全序（任何两条都能分出先后），所以
  // 这里不依赖稳定性 —— 但保留这段说明，免得后来的人误以为可以省掉
  // `_compare` 里的 id 分支。
  return List<Favorite>.unmodifiable(sorted);
}

/// 全序比较器：任意两条都能分出确定先后，不依赖排序算法的稳定性。
int _compare(Favorite a, Favorite b) {
  final int? orderA = a.sortOrder;
  final int? orderB = b.sortOrder;

  if (orderA != null && orderB != null) {
    final int byOrder = orderA.compareTo(orderB);
    if (byOrder != 0) {
      return byOrder;
    }
    // 两个位置相同是数据异常（重写顺序时应当连续且唯一）。仍然给出
    // 确定结果，免得列表在两次刷新之间换位。
    return _compareByTimeThenId(a, b);
  }
  // 有序的整体排在无序的前面：有序的是「用户排过的」，无序的是「还没落库的
  // 新收藏」。把新收藏插到用户排好的中间会让人以为排序失效了。
  if (orderA != null) {
    return -1;
  }
  if (orderB != null) {
    return 1;
  }
  return _compareByTimeThenId(a, b);
}

/// 无 `sortOrder` 时的兜底顺序：收藏时间倒序，同毫秒按 id 升序。
int _compareByTimeThenId(Favorite a, Favorite b) {
  final int byTime = b.createdAt.compareTo(a.createdAt);
  if (byTime != 0) {
    return byTime;
  }
  return a.id.compareTo(b.id);
}
