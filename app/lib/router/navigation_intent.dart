/// 跳转语义：替换整个栈，还是压一层。
///
/// **为什么需要它**（2026-12-11 真机缺陷）：所有跳转原先都走 `router.go()`，
/// 而 go_router 的 `go` 会**替换**整个匹配栈 —— 从搜索页点一条线路进详情，
/// 栈里只剩详情页，按返回直接回到首页，用户找不到刚才的搜索词和结果列表。
/// 从「附近」点站、从收藏点线路、从详情点分析，全部一样。
///
/// 规则只有一条：**详情页压栈，其余替换**。
/// - 详情（`/route/:id`、`/stop/:id`、`/route/:id/insights`、`/route/:id/map`、
///   `/compare/map`）和关于页（`/about`）下钻后返回必须回到来源页；
/// - 首页、搜索、设置、统计是并列的顶层页面，互相切换不该在返回栈里越堆越深
///   —— 从设置按返回应该回首页，而不是回上一个设置页。
///
/// 纯函数、纯 Dart：不 import `flutter/*` 或 `go_router`，可在纯 Dart VM 里覆盖。
library;

/// 一次跳转应该怎么落到导航栈上。
enum NavigationIntent {
  /// 替换整个栈。顶层页面之间切换用它。
  replaceStack,

  /// 在当前栈上压一层。详情页用它，返回就回到来源页。
  pushDetail,
}

/// 详情页的路径前缀。
///
/// 用前缀而不是全等，因为详情页带参数（`/route/248路?dir=upper`、
/// `/stop/xxx?also=a,b`），完整路径每次都不一样。
const List<String> _detailPrefixes = <String>['/route/', '/stop/', '/compare/'];

/// [location] 该用哪种跳转。
///
/// 只按路径判定，不看来源页：从哪儿点进来的不影响「这是不是详情」，
/// 而详情页永远该压栈 —— 否则同一个页面在两条路径下有两种返回行为，
/// 排查起来要靠猜。
NavigationIntent navigationIntentFor(String location) {
  if (location == '/about') return NavigationIntent.pushDetail;
  for (final String prefix in _detailPrefixes) {
    if (location.startsWith(prefix)) return NavigationIntent.pushDetail;
  }
  return NavigationIntent.replaceStack;
}
