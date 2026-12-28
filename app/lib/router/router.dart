/// 路由层唯一入口。`docs/ARCHITECTURE.md` §2.5。
///
/// 只有这些东西对外：路由表 [TransitRouter]、启动状态 [BootstrapStatus]、
/// 每页的参数对象（[HomeArgs] 等），以及第 6 步的占位页。
///
/// **为什么占位页也导出**：`features/app/` 要在第 7 步之前就能拼出一份
/// 可运行的路由表，否则第 6 步的「路由骨架」没有可验收的形态。
library;

export 'app_router.dart';
export 'bootstrap_status.dart';
export 'placeholder_pages.dart';
export 'route_args.dart';
export 'startup_loading_page.dart' show StartupLoadingPage;
