// 对比集合的上限。`docs/UI-DESIGN.md` §4.1「最多同时对比 5 条线路」。
//
// 为什么这个数住在 domain 而不是 `features/compare/compare_controller.dart`：
// 它有两个消费方，而且不在同一个 feature 里 ——
// 对比控制器（`features/compare`）用它判「满了」，站点详情的对比选择
// （`features/stop_detail`）用它判「还能不能再勾一条」。后者的依赖方向是
// `features/stop_detail → features/shared → domain`，不能反过来去 import
// 另一个 feature 的控制器（AGENTS.md R3 的跨 feature 规则，`architecture_test`
// 会拦）。上限是**数据规则**，放进 domain/policies 之后两边共用一个真相，
// 不会出现「首页说 5、站点页说 6」的裂缝。
//
// `features/compare/compare_controller.dart` 仍然 `export` 这个名字，
// 原有的 import 点无需改动。

/// 对比集合的上限（条）。
const int maxCompareRoutes = 5;
