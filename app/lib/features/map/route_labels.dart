// 方向文案。**已搬迁**到 `features/shared/route/direction_label.dart`。
//
// 本文件保留为一个 re-export，理由是存量调用点与测试还在 import 它
// （`features/map/route_selector.dart`、`selected_route_strip.dart`、
// `test/features/map/route_selection_test.dart`）。§6.2 规则 3 要求 feature
// 之间不互相 import，而收藏页、站点详情、搜索都要说「上行/下行」，所以实现
// 挪到了 `shared/`；这里只做转发，不再有自己的逻辑 —— 两份实现迟早会漂。
//
// 新代码请直接 import `features/shared/route/direction_label.dart`。
library;

export '../shared/route/direction_label.dart';
