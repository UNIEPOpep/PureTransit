import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';

/// 只打开用户选中的公开页面，不附加站序、设备信息或其他运行时参数。
enum GitHubPage {
  author('UNIEPOpep'),
  repository('UNIEPOpep/PureTransit');

  const GitHubPage(this.path);
  final String path;

  Uri get uri => Uri.https(['github', 'com'].join('.'), '/$path');
}

const appChannel = MethodChannel('puretransit/app');

Future<void> openGitHub(BuildContext context, GitHubPage page) async {
  final String address = page.uri.toString();
  try {
    if (await appChannel.invokeMethod<bool>('openGitHub', address) == true) return;
  } on PlatformException {
    // 不展示可能带地址的平台原文，与没有浏览器一样让用户手动复制。
  } on MissingPluginException {
    // 未接入原生浏览器的宿主仍可复制公开地址。
  }
  if (!context.mounted) return;
  BusToast.show(
    context,
    '无法打开浏览器',
    actionLabel: '复制地址',
    onAction: () => copyText(context, address, '地址已复制'),
  );
}

Future<void> copyText(BuildContext context, String text, String success) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException {
    // 剪贴板异常可能包含待复制内容，只提示用户重试。
    if (context.mounted) BusToast.show(context, '复制失败，请重试');
    return;
  } on MissingPluginException {
    // 宿主没有剪贴板能力，不暴露插件异常，也不谎报成功。
    if (context.mounted) BusToast.show(context, '剪贴板不可用');
    return;
  }
  if (context.mounted) BusToast.show(context, success);
}
