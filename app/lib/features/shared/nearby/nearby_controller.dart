// 附近标签的控制器（`docs/UI-DESIGN.md` §4.1）。
//
// 这一层只做三件事：拿坐标、问周边站点、把结果摊成界面的五种状态。
// 不碰 widget，因此可以在纯 Dart 里覆盖「没权限」「定位关掉」「查询失败」
// 这些真机上最难复现的分支。
//
// 红线：**不能把任何失败都说成「附近站点暂不可用」**。用户需要知道是自己
// 没给权限、还是手机没开定位、还是上游这次没问出来 —— 三种的下一步动作
// 完全不同（去设置开权限 / 去开 GPS / 重试）。
//
// 纯 Dart：不 import `flutter/*`、`geolocator`、`drift`（AGENTS.md R3）。

import 'dart:async';

import '../../../core/coord/gcj02.dart';
import '../../../core/error/error_codes.dart';
import '../../../core/error/failure.dart';
import '../../../domain/entities/nearby_stop.dart';
import '../../../domain/policies/nearby_stop_clusters.dart';
import '../../../domain/entities/nearby_stops_result.dart';
import '../../../domain/repositories/location_source.dart';
import '../../../domain/repositories/route_search_repository.dart';

/// 附近标签的状态。
sealed class NearbyState {
  const NearbyState();
}

/// 还没开始（未请求定位）。
final class NearbyIdle extends NearbyState {
  const NearbyIdle();
}

/// 正在定位或正在查周边站点。
final class NearbyLoading extends NearbyState {
  const NearbyLoading();
}

/// 拿到站点列表（已按站簇合并，用户 2026-12-13 第 10 条）。
///
/// **空列表也是成功**：500 m 内确实没有站，与「没问出来」是两件事（R2）。
final class NearbyReady extends NearbyState {
  const NearbyReady(this.groups, this.center);

  /// 站簇（同名且相距 ≤ 50 m 的站台合成一行），按代表距离升序。
  final List<NearbyStopGroup> groups;

  /// 查询中心（用户当时的位置）。
  final GeoPoint center;
}

/// 用户没给定位权限。
///
/// 单独一个状态而不是折进失败：这时的下一步是「去系统设置打开权限」，
/// 不是「重试」——重试一万次也还是没权限。
final class NearbyPermissionDenied extends NearbyState {
  const NearbyPermissionDenied({required this.permanentlyDenied});

  /// `true` = 系统不再弹授权框（用户勾了「不再询问」）。此时只能引导去
  /// 应用设置页，本页无法再申请。
  final bool permanentlyDenied;
}

/// 定位服务本身关着（GPS 未开）。
final class NearbyLocationDisabled extends NearbyState {
  const NearbyLocationDisabled();
}

/// 定位或查询周边站点失败。保留失败对象，供 UI 走 `Failure` 呈现。
final class NearbyFailed extends NearbyState {
  const NearbyFailed(this.failure);

  final Failure failure;
}

/// 附近标签的控制器。
///
/// 不持有 `Timer`：附近不是实时视图，进页面查一次、用户点重试再查。
/// 每次请求只保留最后一次的结果（[_requestId] 防串台）。
///
/// 状态变化通知用**自定义回调列表**而不是 `ChangeNotifier`：
/// `ChangeNotifier` 来自 `package:flutter/foundation.dart`，而 `features/`
/// 之外的纯 Dart 测试不该为了一个通知机制拉起 Flutter 绑定。这里只需要
/// 「监听 / 移除 / 通知」三件事，二十行足够，也不引入生命周期陷阱
/// （`ChangeNotifier` 的 `dispose` 后再 `notify` 会抛）。
final class NearbyController {
  NearbyController({
    required LocationSource location,
    required RouteSearchRepository search,
    Duration locationTimeout = defaultLocationTimeout,
  }) : _location = location,
       _search = search,
       _locationTimeout = locationTimeout;

  final LocationSource _location;
  final RouteSearchRepository _search;

  /// 取坐标的总时限，默认 [defaultLocationTimeout]。
  ///
  /// 可注入只为一个理由：测试里不该真的等 20 秒。生产路径永远用默认值。
  final Duration _locationTimeout;

  NearbyState _state = const NearbyIdle();
  NearbyState get state => _state;

  /// 状态变化监听者。
  final List<void Function()> _listeners = <void Function()>[];

  /// 注册一个状态变化回调。
  void addListener(void Function() listener) => _listeners.add(listener);

  /// 移除回调。未注册过的回调静默忽略 —— 重复移除不应该炸。
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _set(NearbyState next) {
    if (identical(next, _state)) return;
    _state = next;
    // 复制一份再遍历：回调里可能移除自己（页面 pop 时就地解绑）。
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  /// 递增的请求序号。异步回来的旧请求如果序号对不上就丢弃 ——
  /// 否则用户连点两次重试，先发的那次后回来会把新结果覆盖掉。
  int _requestId = 0;
  Future<void>? _active;

  /// 最近一次成功结果，供「刷新失败但旧数据还在」的场景继续显示。
  NearbyReady? _lastReady;
  NearbyReady? get lastReady => _lastReady;

  /// 重查及刷新失败时，界面和点方向用同一份旧站点；撤销授权后不再显示。
  NearbyReady? get visibleResult => switch (_state) {
    final NearbyReady ready => ready,
    NearbyLoading() || NearbyFailed() => _lastReady,
    _ => null,
  };

  /// 取坐标的总时限。
  ///
  /// **为什么控制器要自己设一道闸**（2026-12-10 真机发现）：`LocationSource`
  /// 的实现里只有 `getCurrentPosition` 带 `timeLimit`，权限协商那一步没有。
  /// 某些机型（实测 HONOR BRQ-AN00 / Android 12，权限被用户在系统里
  /// 「拒绝且不再询问」后）`requestPermission` 等不到 activity result，
  /// 这个 `await` 就永远不返回 —— 界面上是一个转不完的圈，用户既看不到
  /// 「没权限」，也没有重试按钮。这类挂起不是任何意义上的成功，必须
  /// 变成一个说得出口的结论（R10）。
  /// 与 `GeolocatorLocationSource.timeout`（12 秒）取同一个数：那一道管的是
  /// 「拿到权限之后取坐标」，这一道管「从开始到出结论」，两者同预算才不会
  /// 出现「内层已超时、外层还没到」。用户在附近标签上最多等这么久。
  static const Duration defaultLocationTimeout = Duration(seconds: 12);

  /// 请求一次定位并查周边站点。
  Future<void> load() {
    final int request = ++_requestId;
    return _active = _load(request).whenComplete(() {
      if (request == _requestId) _active = null;
    });
  }

  Future<void> _load(int request) async {
    _set(const NearbyLoading());

    final LocationOutcome located = await _location.currentPosition().timeout(
      _locationTimeout,
      onTimeout: () => LocationFailure(Failure.of(ErrorCodes.locationTimeout)),
    );

    switch (located) {
      case LocationPermissionDenied(:final bool permanentlyDenied):
        if (request != _requestId) return;
        _lastReady = null;
        _set(NearbyPermissionDenied(permanentlyDenied: permanentlyDenied));
        return;
      case LocationServiceDisabled():
        if (request != _requestId) return;
        _lastReady = null;
        _set(const NearbyLocationDisabled());
        return;
      case LocationFailure(:final Failure failure):
        if (request != _requestId) return;
        _set(NearbyFailed(failure));
        return;
      case LocationPosition(:final GeoPoint point):
        final NearbyStopsResult result = await _search.nearbyStops(center: point);
        if (request != _requestId) return;
        switch (result) {
          case NearbyStopsSuccess(:final List<NearbyStop> stops):
            // 同名站簇合并（用户 2026-12-13 第 10 条）：上游 106 把本向/对向
            // 站台各算一条记录，不合并的话「附近」会出现两行同名站。
            final NearbyReady ready = NearbyReady(groupNearbyStops(stops), point);
            _lastReady = ready;
            _set(ready);
          case NearbyStopsError(:final Failure failure):
            _set(NearbyFailed(failure));
        }
    }
  }

  /// 下拉与重试复用进行中的查询。显式调用 load 仍可用新定位覆盖上一轮。
  Future<void> refresh() => _active ?? load();
}
