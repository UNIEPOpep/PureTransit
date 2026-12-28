// geolocator → [LocationSource] 的实现（`docs/UI-DESIGN.md` §4.1）。
//
// 为什么这一层必须存在而不是让控制器直接用 `Geolocator`：
//
// 1. **坐标转换只在这里**（R9）：插件给 WGS-84，本项目内部统一 GCJ-02。
//    WGS-84 → GCJ-02 的转换在 `core/coord/`，本文件是唯一调用点。
// 2. **把插件枚举翻译成领域结果**：`LocationPermission.deniedForever` 这类
//    插件类型不出现在 `domain/` 与 `features/` 里。
// 3. **不抛异常**：定位超时/平台异常一律翻译成 [LocationFailure]，让上层
//    必须显式处理（R10）。
//
// 只申请前景定位：本项目不做后台采集（`AndroidManifest.xml` 里也写明了）。

import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../core/coord/gcj02.dart';
import '../../core/error/error_codes.dart';
import '../../core/error/failure.dart';
import '../../domain/repositories/location_source.dart';

/// 基于 `geolocator` 的定位实现。
final class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  /// 取坐标超时。设 12 秒：室内首次定位可能接近 10 秒，再长用户在
  /// 「附近」标签上会以为卡死了。
  static const Duration timeout = Duration(seconds: 12);

  @override
  Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      // 平台拒绝打开设置页时如实返回 false，让界面说清「去设置里手动打开」
      // 而不是静默什么都没发生（R10）。
      return false;
    }
  }

  /// 权限协商的时限。比取坐标短：授权框是本地交互，正常一两秒内就有结果。
  static const Duration permissionTimeout = Duration(seconds: 8);

  /// 先查现状，只在还能弹框时才弹。
  Future<LocationPermission> _resolvePermission() async {
    final LocationPermission current = await Geolocator.checkPermission();
    if (current == LocationPermission.denied) {
      return Geolocator.requestPermission();
    }
    return current;
  }

  /// 查一次权限，查不动时返回 `null`（由调用方用兜底文案）。
  Future<LocationPermission?> _safeCheckPermission() async {
    try {
      return await Geolocator.checkPermission().timeout(permissionTimeout);
    } on TimeoutException {
      return null;
    }
  }

  /// 把「还没拿到权限」翻译成结果；已授权时返回 `null`。
  ///
  /// 查不出来（`permission == null`）时按「还能再申请」处理：让用户点一次
  /// 「重新申请」比直接说「系统不会再弹了」更不容易误导。
  static LocationOutcome? _permissionFrom(LocationPermission? permission) {
    return switch (permission) {
      LocationPermission.deniedForever => const LocationPermissionDenied(permanentlyDenied: true),
      LocationPermission.denied => const LocationPermissionDenied(permanentlyDenied: false),
      LocationPermission.unableToDetermine => const LocationPermissionDenied(
        permanentlyDenied: false,
      ),
      _ => null,
    };
  }

  @override
  Future<LocationOutcome> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationServiceDisabled();
      }

      // 权限协商单独设一道时限。
      //
      // 真机事实（2026-12-10，HONOR BRQ-AN00 / Android 12）：权限被
      // 「拒绝且不再询问」之后，`requestPermission()` 等不到 activity result，
      // 这个 await 永不返回。挂起既不是授权也不是拒绝，必须变成结论（R10）。
      final LocationPermission permission;
      try {
        permission = await _resolvePermission().timeout(permissionTimeout);
      } on TimeoutException {
        // 协商挂起了，再直接问一次当前状态：据此说清「没权限」而不是含糊地
        // 报「超时」——用户要做的下一步是去设置里开权限，不是点重试。
        // 连状态都查不出来时才退回含糊的「超时」（那时确实不知道原因）。
        final LocationOutcome? fallback = _permissionFrom(await _safeCheckPermission());
        return fallback ?? LocationFailure(Failure.of(ErrorCodes.locationTimeout));
      }
      final LocationOutcome? denied = _permissionFrom(permission);
      if (denied != null) {
        return denied;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: timeout,
        ),
      );

      // WGS-84 → GCJ-02 只在这一行发生。上层拿到的永远是内部坐标系（R9）。
      final GeoPoint gcj02 = wgs84ToGcj02(GeoPoint(position.latitude, position.longitude));
      return LocationPosition(gcj02);
    } on Failure catch (failure) {
      return LocationFailure(failure);
    } on TimeoutException {
      return LocationFailure(Failure.of(ErrorCodes.locationTimeout));
    } catch (error, stackTrace) {
      return LocationFailure(
        Failure.fromException(ErrorCodes.locationUnavailable, error, stackTrace),
      );
    }
  }
}
