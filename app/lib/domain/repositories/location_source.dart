// 定位能力的领域接口。`docs/UI-DESIGN.md` §4.1「附近」标签。
//
// 为什么在 `domain/` 定一个接口而不是让 `features/` 直接 import `geolocator`：
//
// 1. **R3**：`features/` 只能依赖 `domain/`，不能依赖具体实现。定位是一类
//    IO，和网络、数据库同级，实现属 `data/`。
// 2. **可测**：真机上「没权限 / 永久拒绝 / GPS 关着 / 超时」这四种最难复现，
//    `geolocator` 的 `LocationPermission` 枚举又绑了插件类型。把它翻译成
//    本文件的四种结果后，控制器可以在纯 Dart 里覆盖全部分支。
//
// 这不是「多一层抽象」的洁癖：本项目只有一个平台，但这个接口让 `app/` 不必
// 在 widget 测试里 mock 一个带平台通道的插件。
//
// 纯 Dart：不 import `flutter/*`、`geolocator`、`drift`（AGENTS.md R3）。

import '../../core/coord/gcj02.dart';
import '../../core/error/failure.dart';

/// 一次取坐标的结果。
sealed class LocationOutcome {
  const LocationOutcome();
}

/// 成功拿到坐标。**已是 GCJ-02**（R9）。
///
/// 插件给的是 WGS-84，转换发生在 `data/` 的实现里 —— 与地图瓦片同一个
/// 坐标系，不能让 `features/` 再去转一次。
final class LocationPosition extends LocationOutcome {
  const LocationPosition(this.point);

  final GeoPoint point;
}

/// 用户没给定位权限。
///
/// [permanentlyDenied] 区分「还能再弹一次授权框」与「系统不再弹了」：
/// 后者只能引导去应用设置页，页面上写「重试」是骗人。
final class LocationPermissionDenied extends LocationOutcome {
  const LocationPermissionDenied({required this.permanentlyDenied});

  final bool permanentlyDenied;
}

/// 定位服务本身关着（系统 GPS / 位置信息总开关）。
///
/// 与「没权限」是两件事：有权限但 GPS 关着时，去开 GPS 就好；两者混在一起
/// 用户会在权限设置页里找不到问题（R2）。
final class LocationServiceDisabled extends LocationOutcome {
  const LocationServiceDisabled();
}

/// 取坐标失败（超时、平台异常）。[failure] 已脱敏，可直接展示。
final class LocationFailure extends LocationOutcome {
  const LocationFailure(this.failure);

  final Failure failure;
}

/// 定位能力。
abstract interface class LocationSource {
  /// 取当前坐标。**不抛异常** —— 四种结果都通过 [LocationOutcome] 表达，
  /// 这样调用方必须显式处理每一种，而不是一个 `catch` 全兜住（R10）。
  Future<LocationOutcome> currentPosition();

  /// 打开系统的应用设置页。
  ///
  /// 「永久拒绝」权限后系统不再弹授权框，唯一出路就是让用户自己去应用详情
  /// 里改。返回 `false` 表示平台没能打开（少数 ROM 会拦），此时调用方
  /// 应退回文案说明，而不是假装跳转过。
  Future<bool> openAppSettings();
}
