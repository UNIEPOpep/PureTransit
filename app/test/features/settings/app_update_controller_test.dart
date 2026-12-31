import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/time/clock.dart';
import 'package:puretransit/domain/repositories/app_update_port.dart';
import 'package:puretransit/features/shared/app_update_controller.dart';

import 'update_fakes.dart';

void main() {
  late UpdatePrefs prefs;
  late UpdatePort port;
  late FakeClock clock;
  late List<String> hints;
  AppUpdateController make() {
    final c = AppUpdateController(
      port: port,
      preferences: prefs,
      clock: clock,
      onAvailable: hints.add,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    prefs = UpdatePrefs();
    port = UpdatePort();
    clock = FakeClock();
    hints = [];
  });
  test('前台初次轻提示，重启仍以完整的 24 小时为界，不自动下载', () async {
    final c = make();
    await c.resume();
    expect(c.automatic, isTrue);
    expect(hints, ['0.1.2']);
    expect(port.downloads, 0);
    clock.advance(const Duration(hours: 23, minutes: 59));
    final next = make();
    await next.resume();
    expect(port.checks, 1);
    clock.advance(const Duration(minutes: 1));
    await next.resume();
    expect(port.checks, 2);
    await next.check(automatic: false);
    expect(port.checks, 3);
    expect(hints, hasLength(2));
  });
  test('重启后即便自动检查已关，也从系统回读当前版本且不查询远端', () async {
    prefs.values['appUpdate.auto'] = 'false';
    port.current = '0.1.3';
    final c = make();
    await c.resume();
    expect(c.installed, '0.1.3');
    expect(port.checks, 0);
    expect(c.phase, UpdatePhase.idle);
  });

  test('关闭自动检查后跨会话生效，主动检查仍能发现更新', () async {
    final c = make();
    await c.resume();
    await c.setAutomatic(false);
    clock.advance(const Duration(days: 3));
    final next = make();
    await next.resume();
    expect(next.automatic, isFalse);
    expect(port.checks, 1);
    await next.check(automatic: false);
    expect(next.release?.version, '0.1.2');
  });
  test('偏好读取失败不擅自联网，手动检查仍可用', () async {
    prefs.broken = true;
    final c = make();
    await c.resume();
    expect(c.preferenceError, isNotNull);
    expect(port.checks, 0);
    await c.check(automatic: false);
    expect(port.checks, 1);
  });
  test('时钟回拨时允许重新建立时间基准；网络失败不误报最新、不反复弹窗', () async {
    port.failed = true;
    final c = make();
    await c.resume();
    await c.resume();
    expect(c.phase, UpdatePhase.failed);
    expect(port.checks, 1);
    expect(hints, isEmpty);
    clock.set(DateTime.utc(2025));
    port.failed = false;
    port.next = '0.1.0';
    await c.resume();
    expect(c.phase, UpdatePhase.current);
    expect(c.release, isNull);
    expect(port.checks, 2);
  });
  test('多个恢复事件和连点手动合并，切到后台不提示', () async {
    port.checking = Completer<void>();
    final c = make();
    final pending = c.resume();
    await pumpEventQueue();
    await c.resume();
    await c.check(automatic: false);
    c.pause();
    port.checking?.complete();
    await pending;
    expect(port.checks, 1);
    expect(hints, isEmpty);
    expect(c.release?.version, '0.1.2');
  });
  test('取消后迟到的进度与完成都不能触发安装', () async {
    final c = make();
    await c.resume();
    port.waiting = Completer<void>();
    final pending = c.download();
    await c.download();
    expect(port.downloads, 1);
    c.cancel();
    port.report?.call((source: AppUpdateSource.github, received: 2048));
    port.waiting?.complete();
    await pending;
    expect(port.installs, 0);
    expect(c.phase, UpdatePhase.available);
    expect(c.progress, isNull);
  });
  test('下载失败保留同版重试入口而不安装', () async {
    final c = make();
    await c.resume();
    port.failed = true;
    await c.download();
    expect(port.installs, 0);
    expect(c.phase, UpdatePhase.failed);
    expect(c.release?.version, '0.1.2');
    port.failed = false;
    await c.download();
    expect(port.installs, 1);
  });
  test('后台下载完成延迟拉起，恢复前台只交接一次，不谎称已安装', () async {
    final c = make();
    await c.resume();
    port.waiting = Completer<void>();
    final pending = c.download();
    c.pause();
    port.waiting?.complete();
    await pending;
    expect(port.installs, 0);
    await c.resume();
    await c.resume();
    expect(port.installs, 1);
    expect(c.phase, UpdatePhase.requested);
  });
  test('系统取消安装不自动重试，手动再装复用下载文件并回读真实安装版本', () async {
    final c = make();
    port.outcome = InstallOutcome.cancelled;
    await c.resume();
    await c.download();
    expect(c.phase, UpdatePhase.cancelled);
    await c.resume();
    expect(port.installs, 1);
    expect(c.phase, UpdatePhase.cancelled);
    port.outcome = InstallOutcome.requested;
    port.current = '0.1.2';
    await c.install();
    expect(port.installs, 2);
    expect(port.downloads, 1);
    expect(c.installed, '0.1.2');
    expect(c.release, isNull);
    expect(c.phase, UpdatePhase.current);
  });

  test('只有主动打开授权页才在返回时重验，拒绝不循环跳设置', () async {
    port.outcome = InstallOutcome.permissionRequired;
    final c = make();
    await c.resume();
    await c.download();
    expect(c.phase, UpdatePhase.permission);
    expect(port.opens, 0);
    await c.resume();
    expect(port.installs, 1);
    await c.authorize();
    c.pause();
    await c.resume();
    await c.resume();
    expect(port.opens, 1);
    expect(port.installs, 2);
    port.outcome = InstallOutcome.requested;
    await c.authorize();
    c.pause();
    await c.resume();
    expect(port.installs, 3);
    expect(port.downloads, 1);
    expect(c.phase, UpdatePhase.requested);
  });
}
