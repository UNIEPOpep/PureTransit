/// 票价文案（`docs/PROTOCOL.md` §3.5）。
///
/// 纯函数，不碰 Flutter：文案规则要能被单测直接断言，而不是靠 widget 测试
/// 断言「屏幕上有这串字」—— 后者一旦排版变化就假失败。
library;

import '../../../domain/entities/route_direction.dart';

/// 票价未知时的文案（上游给了说明但认不出金额）。
const String fareUnknownLabel = '票价未知';

/// 把一个方向的票价档成一行文案。**返回 `null` = 这行不显示票价**。
///
/// 三态必须分开（AGENTS.md R2）：
/// 1. 认出金额 → `票价2元`（整数不带 `.0`，实测贵阳公交全是 1/2/3 元整数，
///    但分段计价可能出现 2.5，所以小数照样保留两位以内）；
/// 2. 有说明但认不出金额 → `票价未知`。这条**不能省**：上游确实说了一句
///    票价相关的话，只是我们解析不了；省掉会让用户以为这条线没有票价信息。
/// 3. 连说明都没有（`fareRaw` 为空，通常是旧静态包）→ `null`，这行整段不出现。
///    「这一版包没有票价数据」与「票价未知」是两件事，前者不该占屏幕。
///
/// 绝不回填 0 元或 2 元：0 会被读成「查到了且免费」，2 会被读成「全城统一
/// 两块」，两者都是编造。
String? fareLabel(RouteDirection direction) {
  final double? yuan = direction.fareYuan;
  if (yuan != null) {
    return '票价${_trimZero(yuan)}元';
  }
  if (direction.fareRaw.isNotEmpty) {
    return fareUnknownLabel;
  }
  return null;
}

/// `2.0` → `2`，`2.5` → `2.5`，`2.50` → `2.5`。
///
/// 不用 `toStringAsFixed(0)`：那会把 2.5 压成 3 元，多收五毛。
String _trimZero(double value) {
  final String text = value.toStringAsFixed(2);
  if (text.endsWith('.00')) {
    return text.substring(0, text.length - 3);
  }
  if (text.endsWith('0')) {
    return text.substring(0, text.length - 1);
  }
  return text;
}
