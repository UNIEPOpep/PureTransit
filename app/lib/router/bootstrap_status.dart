/// 启动状态 —— 路由层做重定向判断时**唯一**需要的输入。
///
/// **为什么是这样一个窄接口**：`docs/ARCHITECTURE.md` §2.5 写明路由层
/// 「不持有业务状态，不读 `data/` 具体实现」。而启动重定向又必须在第一帧
/// 之前知道「现在能不能进首页」。所以这里只暴露一个**阶段枚举**，
/// 不暴露 `AppDependencies`、不暴露数据库、不暴露静态包 —— 路由层因此
/// 既不需要 import `composition/`，也不需要 import `data/`。
///
/// 三态与 §2.2 的启动分级一一对应：
///
/// | 阶段 | 是否可进首页 | 目标 |
/// |---|---|---|
/// | [StartupPhase.opening] | 不确定 | 停在启动页（不进路由） |
/// | [StartupPhase.ready] | 是 | `/` |
/// | [StartupPhase.unavailable] | 否 | `/startup-failure` |
///
/// **`ready` 包含「旧包可用」这一支**：§2.2 要求「已存在可用旧包时，新包
/// 下载、验签、导入或升级失败必须回滚并继续使用旧包，不得阻断首页」。那种
/// 失败**不是** `unavailable` —— 它是可用状态加上一条横幅，横幅归首页，
/// 不归重定向。
library;

import 'package:flutter/foundation.dart';

import '../core/error/failure.dart';

/// 启动处在哪一段。
enum StartupPhase {
  /// 正在打开数据库、读目录。此时还没有结论。
  opening,

  /// 可以进首页（含「旧包可用」）。
  ready,

  /// 进不了首页，必须落到 `/startup-failure`。
  unavailable,
}

/// 进不了首页的具体原因。
///
/// 分成两个值而不是只给一个 `Failure`：§2.2 要求失败页「说明失败阶段，
/// 并区分『重试』与『重置离线数据』」。两种原因的**可恢复手段不同** ——
/// 数据库打不开时重置离线数据没有意义（甚至是危险动作，见 [allowsReset]），
/// 而首次无包时重试也没用（包里没有东西可试）。
enum StartupFailureStage {
  /// 数据库打不开或查不了。
  database,

  /// 首次启动、本机没有任何可用静态包。
  missingPack,

  /// 其它启动期失败（目前没有已知来源，保留给它自己说明不了的时候）。
  unknown,
}

/// 启动状态的持有者与广播者。
///
/// 继承 [ChangeNotifier] 是为了直接喂给 `GoRouter.refreshListenable`
/// （§2.2：「顶层 `redirect` 读取 bootstrap 状态，通过 `refreshListenable` 监听」）。
/// 换成 `ValueNotifier` 也能用，但阶段与失败原因是一对必须同时更新的值，
/// 拆成两个 notifier 会出现「阶段已变、原因还是旧的」的中间帧。
final class BootstrapStatus extends ChangeNotifier {
  BootstrapStatus({
    StartupPhase phase = StartupPhase.opening,
    StartupFailureStage? failureStage,
    Failure? failure,
  }) : _phase = phase,
       _failureStage = failureStage,
       _failure = failure;

  StartupPhase _phase;
  StartupFailureStage? _failureStage;
  Failure? _failure;

  StartupPhase get phase => _phase;

  /// 失败原因；[phase] 为 [StartupPhase.unavailable] 时非空。
  ///
  /// 用 `Failure` 而不是原始异常：它已经过 `redact()`（R6），可以直接展示。
  Failure? get failure => _failure;

  StartupFailureStage? get failureStage => _failureStage;

  /// 是否允许「重置离线数据」。
  ///
  /// **数据库阶段为 `false`**：§2.2 明确重置「不得删除收藏、主题、排序和其他
  /// 用户偏好」，而数据库打不开时恰恰分不清表和用户偏好，此时提供重置按钮
  /// 等于诱导用户删掉自己的收藏，且大概率修不好问题（库坏了是文件系统的
  /// 事，不是数据的事）。
  bool get allowsReset => _failureStage == StartupFailureStage.missingPack;

  /// 是否值得给「重试」。
  ///
  /// 首次无包时重试没有意义（本机没有包，重试也不会凭空出现一个），
  /// 唯一出路是去导入；所以这一支不给重试。
  bool get allowsRetry => _failureStage != StartupFailureStage.missingPack;

  /// 进入可进首页的状态。
  void markReady() {
    _phase = StartupPhase.ready;
    _failureStage = null;
    _failure = null;
    notifyListeners();
  }

  /// 进入必须落 `/startup-failure` 的状态。
  void markUnavailable({required StartupFailureStage stage, required Failure failure}) {
    _phase = StartupPhase.unavailable;
    _failureStage = stage;
    _failure = failure;
    notifyListeners();
  }

  /// 回到「还在判断」。
  void markOpening() {
    _phase = StartupPhase.opening;
    _failureStage = null;
    _failure = null;
    notifyListeners();
  }
}
