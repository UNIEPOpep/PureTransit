import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/app_update/android_app_update.dart';
import 'package:puretransit/domain/repositories/app_update_port.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('puretransit/app');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const platform = AndroidAppUpdate();
  const hash = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
  const target = AppRelease(version: '0.1.2', size: 3, sha256: hash);
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('系统版本缺失时不能冒用内置版本判断升级', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => <String, String>{});
    await expectLater(platform.installedVersion(), throwsA(isA<Failure>()));
  });

  test('只交接固定版本的校验参数，不把安装请求当作升级成功', () async {
    for (final entry in {
      'permission': InstallOutcome.permissionRequired,
      'cancelled': InstallOutcome.cancelled,
      'requested': InstallOutcome.requested,
      'background': InstallOutcome.notForeground,
    }.entries) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'installAppUpdate');
        expect(call.arguments, {'version': '0.1.2', 'size': 3, 'sha256': hash});
        return entry.key;
      });
      expect(await platform.install(target), entry.value);
    }
  });

  test('系统拦截、冲突、无效包和空间不足分别提示，不把请求当安装成功', () async {
    for (final entry in {
      'blocked': '阻止',
      'storage': '空间',
      'incompatible': '兼容',
      'conflict': '冲突',
      'invalid': '无效',
    }.entries) {
      messenger.setMockMethodCallHandler(channel, (_) async => entry.key);
      await expectLater(
        platform.install(target),
        throwsA(isA<Failure>().having((f) => f.message, '安装失败提示', contains(entry.value))),
      );
    }
  });

  test('原生拒绝或无法启动时只显示明确中文错误，不泄露平台原文', () async {
    for (final status in ['signature', 'version', 'integrity', 'package', 'unexpected', null]) {
      messenger.setMockMethodCallHandler(channel, (_) async => status);
      await expectLater(platform.install(target), throwsA(isA<Failure>()));
    }
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'err', message: '敏感路径'),
    );
    await expectLater(
      platform.openInstallSettings(),
      throwsA(isA<Failure>().having((f) => f.message, 'message', isNot(contains('敏感路径')))),
    );
  });
}
