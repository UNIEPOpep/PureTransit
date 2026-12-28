// 应用入口。
//
// 只做一件事：把启动流程（`features/app/app_root.dart`）装上屏幕。主题、路由、
// 数据库初始化、控制器装配都在下游文件里。
//
// **入口不再自带 `MaterialApp`**：`AppRoot` 现在持有 `MaterialApp.router`
// （它必须持有 —— 路由表要在第一帧之前就拿到启动状态，见
// `docs/UI-DESIGN.md` §2.2）。外面再套一层 `MaterialApp` 会产生两个
// `Navigator`，`context.go()` 打到内层、返回键退到外层，错误页回首页那条
// 路径也会失效。主题只在 `AppRoot` 里定义一处，避免两个 `ThemeData` 谁赢
// 说不清。
//
// **这里刻意不做的四件事**：
// 1. 不在这里调 `openAppDatabase()`。数据库初始化属启动流程，由它把
//    「正在打开 / 打不开 / 就绪」三态表达清楚。在这里 await 会让首帧延后，
//    而 `main()` 变 async 之后首帧之前那段白屏没有任何东西可画。
// 2. 不在这里读 `TIANDITU_KEY`。key 的读取与缺失提示都封在
//    `tianditu_tile_layer.dart` 里，入口不应该散落第二处判断。
// 3. 不在这里做全局错误兜底 UI。`Failure` 的展示时机由具体页面决定
//    （`docs/ERRORS.md` §5），入口层兜底会把「无车」和「服务坏了」
//    混成同一个对话框。
// 4. 不在这里装主题。主题是 `design_system/theme/app_theme.dart` 的事。

import 'package:flutter/widgets.dart';

import 'features/app/app_root.dart';

void main() {
  runApp(const AppRoot());
}
