import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/repositories/pack_update_port.dart';
import 'package:puretransit/features/settings/pack_update_controller.dart';

final class _FakePort implements PackUpdatePort {
  _FakePort({required this.isConfigured, required this.onCall});

  @override
  final bool isConfigured;
  final Future<PackUpdateResult> Function() onCall;
  int calls = 0;

  @override
  Future<PackUpdateResult> checkAndInstall() {
    calls++;
    return onCall();
  }
}

void main() {
  test('未配置远端来源：按钮逻辑不可用、状态说明不含「最新」且不发请求', () async {
    final _FakePort port = _FakePort(
      isConfigured: false,
      onCall: () async => throw StateError('should not call'),
    );
    final PackUpdateController controller = PackUpdateController(port: port);
    expect(controller.isConfigured, isFalse);
    expect(controller.statusLabel, '未配置更新源');
    expect(controller.note, contains('没有配置'));
    await controller.checkNow();
    expect(port.calls, 0);
  });

  test('安装成功：显示已更新版本并触发 onInstalled 回调', () async {
    final _FakePort port = _FakePort(
      isConfigured: true,
      onCall: () async =>
          const PackUpdateInstalled(version: '2026.12.26', routeCount: 383, stopCount: 1000),
    );
    var hookCalled = 0;
    final PackUpdateController controller = PackUpdateController(
      port: port,
      onInstalled: () async => hookCalled++,
    );
    await controller.checkNow();
    expect(controller.statusLabel, '已更新到 2026.12.26 版');
    expect(controller.busy, isFalse);
    expect(hookCalled, 1);
  });

  test('远端版本不高于本机：状态显示「最新（当前 … 版）」', () async {
    final _FakePort port = _FakePort(
      isConfigured: true,
      onCall: () async => const PackUpdateUpToDate(currentVersion: '2026.12.13'),
    );
    final PackUpdateController controller = PackUpdateController(port: port);
    await controller.checkNow();
    expect(controller.statusLabel, '最新（当前 2026.12.13 版）');
  });

  test('下载/验签失败：如实提示失败且保留旧包，绝不显示「最新」', () async {
    final _FakePort port = _FakePort(
      isConfigured: true,
      onCall: () async => PackUpdateFailed(Failure.of(ErrorCodes.packSignatureInvalid)),
    );
    final PackUpdateController controller = PackUpdateController(port: port);
    await controller.checkNow();
    expect(controller.statusLabel, contains('旧包仍可用'));
    expect(controller.statusLabel, isNot(contains('最新')));
  });

  test('正在检查期间防连点，不会并发发两次请求', () async {
    var release = false;
    final _FakePort port = _FakePort(
      isConfigured: true,
      onCall: () async {
        while (!release) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        return const PackUpdateUpToDate(currentVersion: '1.0');
      },
    );
    final PackUpdateController controller = PackUpdateController(port: port);
    final Future<void> first = controller.checkNow();
    await controller.checkNow();
    expect(port.calls, 1);
    release = true;
    await first;
    expect(controller.busy, isFalse);
  });
}
