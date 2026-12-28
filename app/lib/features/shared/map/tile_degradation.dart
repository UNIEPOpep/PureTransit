// 底图降级状态机（`docs/UI-DESIGN.md` §4.1 边界状态）。
//
// **为什么要有这个类**：降级提示原本是 `TiandituMap` 里的两个 bool，写在
// State 里。真机验收暴露两个问题，都是「能不能恢复」的问题：
//
// 1. 看门狗判了失败之后，网络一恢复瓦片就画出来了，横幅却还挂着。用户看到
//    的是「地图明明能看，旁边写着看不了」—— 比不提示更糟。
// 2. 判失败是终态，中途断网恢复了也翻不回来。
//
// 状态机从 Widget 里抽出来，是因为这套判定是纯逻辑、有分支、要能单测；
// 留在 State 里只能靠 `pumpWidget` 间接观察，而那个路径根本喂不出「先超时
// 再成功」这种时序。
//
// **不持有 Widget 状态也不持有 Timer**：它只回答「现在该不该说底图不可用」，
// 何时调用由 Widget 决定。这样测试不用等真实时间。

/// 底图降级的判定。
///
/// 三种输入，一个输出：
/// - [onWatchdog]：探测时限到了，这时**一块瓦片都还没落地**；
/// - [onTileSettled]：某块瓦片有结果了（成功或失败）；
/// - [failed]：界面上该不该显示「地图底图不可用」。
///
/// 判失败**不是终态**：恢复成功后 [failed] 会回到 `false`。
final class TileDegradation {
  bool _sawAnyTile = false;
  bool _failed = false;

  /// 是否已经有过任何一块瓦片落地（成功或失败）。
  ///
  /// 看门狗只在它为 `false` 时才有判失败的资格 —— 那正是「挂了」与「慢」的
  /// 分界：一块都没回来才叫挂住，回来过就只是慢。
  bool get sawAnyTile => _sawAnyTile;

  /// 该不该显示降级提示。
  bool get failed => _failed;

  /// 探测时限到了：一块瓦片都没落地就判失败。
  ///
  /// 已经有过瓦片（不管成功还是失败）时不判定：失败会走
  /// [onTileSettled] 自己的路径，成功则没有理由提示。
  void onWatchdog() {
    if (_sawAnyTile) {
      return;
    }
    _failed = true;
  }

  /// 一块瓦片有结果了。
  ///
  /// **成功会撤回失败态**：能看见地图就不该再说看不了。这条是本次真机缺陷的
  /// 修复点 —— 原实现只在失败时置位，成功后从不复位。
  ///
  /// 失败会重新置位：中途断网仍然要如实提示，不因为「曾经成功过」就永久乐观。
  void onTileSettled({required bool loadError}) {
    _sawAnyTile = true;
    _failed = loadError;
  }
}
