import 'dart:async';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/repositories/app_update_port.dart';
import 'package:puretransit/domain/repositories/preferences_repository.dart';

class UpdatePrefs implements PreferencesRepository {
  final values = <String, String>{};
  bool broken = false;
  @override
  Future<String?> read(String key) async {
    if (broken) throw Failure.of(ErrorCodes.dbQueryFailed);
    return values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    if (broken) throw Failure.of(ErrorCodes.dbQueryFailed);
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<Map<String, String>> readAll() async => Map.of(values);
}

class UpdatePort implements AppUpdatePort {
  int checks = 0;
  int installs = 0;
  int downloads = 0;
  int opens = 0;
  bool failed = false;
  String current = '0.1.1';
  String next = '0.1.2';
  InstallOutcome outcome = InstallOutcome.requested;
  Completer<void>? waiting;
  Completer<void>? checking;
  void Function(DownloadProgress)? report;
  @override
  Future<String> installedVersion() async => current;
  @override
  Future<AppRelease> latest() async {
    checks++;
    await checking?.future;
    if (failed) throw Failure.of(ErrorCodes.netTimeout);
    return AppRelease(version: next, size: 2048, sha256: 'a' * 64, notes: '查车更方便');
  }

  @override
  Future<void> download(AppRelease release, void Function(DownloadProgress) onProgress) async {
    downloads++;
    report = onProgress;
    onProgress((source: AppUpdateSource.primary, received: 1024));
    await waiting?.future;
    if (failed) throw Failure.of(ErrorCodes.netTimeout);
  }

  @override
  void cancel() {}
  @override
  Future<InstallOutcome> install(AppRelease release) async {
    installs++;
    return outcome;
  }

  @override
  Future<void> openInstallSettings() async {
    opens++;
  }
}
