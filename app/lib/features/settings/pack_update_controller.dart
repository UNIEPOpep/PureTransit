// 设置页「离线数据包 · 检查更新」的状态机（ADR-0013 阶段二 / UI-DESIGN §4.7）。
//
// 只接收 `domain/repositories/pack_update_port.dart` 端口，不 import `data/`（R3）。
// 状态必须一一对应 UI-DESIGN §4.7 的四态：
//   1. 未配置版本清单来源 → 按钮禁用、状态「未检查」；
//   2. 正在检查/下载       → 按钮防连点、状态「正在检查…」；
//   3. 成功或已是最新     → 状态「最新（当前版本）」或「已更新到 X 版」；
//   4. 失败               → 状态如实写失败原因 +「旧包仍可用」，绝不写「最新」。

import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../../domain/repositories/pack_update_port.dart';

class PackUpdateController extends ChangeNotifier {
  PackUpdateController({required this.port, this.onInstalled});

  final PackUpdatePort port;

  /// 新包成功导入后的回调（组合根用来重读目录索引并通知其它页面刷新）。
  final Future<void> Function()? onInstalled;

  bool _busy = false;
  String? _statusText;

  bool get busy => _busy;
  bool get isConfigured => port.isConfigured;

  /// 按钮右侧的「状态：…」文案（不含「状态：」前缀）。
  String get statusLabel => _statusText ?? (isConfigured ? '未检查' : '未配置更新源');

  /// 卡片底部的补充说明；`null` 表示无需额外解释（如更新成功或已最新）。
  String? get note {
    if (!isConfigured) {
      return '当前构建没有配置离线数据包更新地址，暂时无法检查更新。离线包随 App 版本内置更新。';
    }
    return null;
  }

  /// 触发一次检查与安装。未配置或正在执行时为幂等空操作。
  Future<void> checkNow() async {
    if (!isConfigured || _busy) return;
    _busy = true;
    _statusText = '正在检查…';
    notifyListeners();
    try {
      final PackUpdateResult result = await port.checkAndInstall();
      switch (result) {
        case PackUpdateInstalled(:final version):
          final Future<void> Function()? hook = onInstalled;
          if (hook != null) await hook();
          _statusText = '已更新到 $version 版';
        case PackUpdateUpToDate(:final currentVersion):
          _statusText = '最新（当前 $currentVersion 版）';
        case PackUpdateFailed(:final failure):
          _statusText = failure.code == packUpdateNotConfiguredCode
              ? '未配置更新源'
              : '${failure.message} · 旧包仍可用';
      }
    } on Object {
      // 端口契约要求不抛异常；这里兜底防第三方实现破坏契约导致按钮卡死（R10）。
      _statusText = '检查异常中断 · 旧包仍可用';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
