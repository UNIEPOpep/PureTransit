import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/time/clock.dart';

import 'update_fakes.dart';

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
  test('默认前台自动下载并导入，重启后 24 小时内不重复，应用开关不影响数据包', () async {
    final prefs = UpdatePrefs()..values['appUpdate.auto'] = 'false';
    final clock = FakeClock();
    var reloads = 0;
    final port = _FakePort(
      isConfigured: true,
      onCall: () async =>
          const PackUpdateInstalled(version: '2026.12.31', routeCount: 11, stopCount: 17),
    );
    PackUpdateController make() => PackUpdateController(
      port: port,
      preferences: prefs,
      clock: clock,
      onInstalled: () async {
        reloads++;
      },
    );
    final first = make();
    await first.resume();
    expect(first.automatic, isTrue);
    expect(port.calls, 1);
    expect(reloads, 1);
    expect(first.statusLabel, contains('2026.12.31'));
    first.dispose();
    final next = make();
    clock.advance(const Duration(hours: 23, minutes: 59));
    await next.resume();
    expect(port.calls, 1);
    clock.advance(const Duration(minutes: 1));
    await next.resume();
    expect(port.calls, 2);
    expect(reloads, 2);
    expect(prefs.values['appUpdate.auto'], 'false');
    await next.setAutomatic(false);
    next.dispose();
    final disabled = make();
    clock.advance(const Duration(days: 3));
    await disabled.resume();
    expect(disabled.automatic, isFalse);
    expect(port.calls, 2);
    await disabled.checkNow();
    expect(port.calls, 3);
    disabled.dispose();
  });

  test('手动检查和首屏偏好读取重叠时，同一轮不重复请求', () async {
    final prefs = UpdatePrefs();
    final port = _FakePort(
      isConfigured: true,
      onCall: () async => const PackUpdateUpToDate(currentVersion: '2026.12.26'),
    );
    final c = PackUpdateController(port: port, preferences: prefs);
    final resuming = c.resume();
    await c.checkNow();
    await resuming;
    expect(port.calls, 1);
    c.dispose();
  });

  test('自动失败也限频，手动可立即重试，不重复导入或干扰原数据', () async {
    final prefs = UpdatePrefs();
    final clock = FakeClock();
    final done = Completer<PackUpdateResult>();
    final port = _FakePort(isConfigured: true, onCall: () => done.future);
    final c = PackUpdateController(port: port, preferences: prefs, clock: clock);
    final pending = c.resume();
    await pumpEventQueue();
    expect(c.busy, isTrue);
    await c.checkNow();
    await c.resume();
    expect(port.calls, 1);
    done.complete(PackUpdateFailed(Failure.of(ErrorCodes.packDownloadFailed)));
    await pending;
    expect(c.statusLabel, contains('旧包仍可用'));
    await c.resume();
    expect(port.calls, 1);
    await c.checkNow();
    expect(port.calls, 2);
    clock.set(DateTime.utc(2025));
    await c.resume();
    expect(port.calls, 3);
    c.dispose();
  });

  test('偏好读取失败、无配置或就绪前退到后台，都不发自动请求', () async {
    final prefs = UpdatePrefs()..broken = true;
    final port = _FakePort(
      isConfigured: true,
      onCall: () async => const PackUpdateUpToDate(currentVersion: '1.0'),
    );
    final c = PackUpdateController(port: port, preferences: prefs);
    await c.resume();
    expect(port.calls, 0);
    expect(c.preferenceError, isNotNull);
    prefs.broken = false;
    final pending = c.resume();
    c.pause();
    await pending;
    expect(port.calls, 0);
    await c.resume();
    expect(port.calls, 1);
    c.dispose();
    final missing = _FakePort(
      isConfigured: false,
      onCall: () async => throw StateError('unexpected'),
    );
    final unconfigured = PackUpdateController(port: missing, preferences: UpdatePrefs());
    await unconfigured.resume();
    expect(missing.calls, 0);
    expect(unconfigured.canToggle, isFalse);
    unconfigured.dispose();
  });

  test('控制器销毁后忽略迟到的安装回调，已安装但重读失败不误报旧包', () async {
    final port = _FakePort(
      isConfigured: true,
      onCall: () async =>
          const PackUpdateInstalled(version: '2026.12.31', routeCount: 1, stopCount: 2),
    );
    var reloads = 0;
    final c = PackUpdateController(
      port: port,
      onInstalled: () async {
        reloads++;
      },
    );
    final pending = c.checkNow();
    c.dispose();
    await pending;
    expect(reloads, 0);
    final active = PackUpdateController(
      port: port,
      onInstalled: () async => throw Failure.of(ErrorCodes.dbQueryFailed),
    );
    await active.checkNow();
    expect(active.statusLabel, contains('重启'));
    expect(active.statusLabel, isNot(contains('旧包')));
    active.dispose();
  });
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
