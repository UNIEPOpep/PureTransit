import 'package:flutter/widgets.dart';

import 'refresh_scheduler.dart';

/// 页面位置和应用前后台是两个独立条件。只让当前路由恢复，保留下层页面状态。
mixin RefreshVisibility<T extends StatefulWidget> on State<T> {
  final refreshVisibility = MutablePageVisibility(initiallyVisible: false);
  late final AppLifecycleListener _lifecycle;
  bool _current = false;
  bool _foreground = false;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground =
        state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    refreshVisibility.setVisible(_current && _foreground);
  }

  void _onLifecycle(AppLifecycleState state) {
    // 拉下通知栏等短暂失焦没有真正离开；从后台回来也要等 resumed 才恢复。
    if (state == AppLifecycleState.inactive) return;
    final bool wasBackground = !_foreground;
    _foreground = state == AppLifecycleState.resumed;
    refreshVisibility.setVisible(_current && _foreground, resumed: wasBackground && _foreground);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    refreshVisibility.dispose();
    super.dispose();
  }
}
