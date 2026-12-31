/// 稳定版使用三个无前导零的十进制段；解析失败不得等同于无更新。
int compareAppVersions(String a, String b) {
  List<int> parse(String version) {
    final parts = version.split('.');
    if (parts.length != 3 ||
        parts.any((part) => !RegExp(r'^(0|[1-9][0-9]{0,8})$').hasMatch(part))) {
      throw const FormatException('应用版本格式无效');
    }
    return parts.map(int.parse).toList();
  }

  final left = parse(a);
  final right = parse(b);
  for (var i = 0; i < 3; i++) {
    final order = left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return 0;
}

/// 从检查到安装始终使用同一份不可变发布信息，切源不改变目标。
final class AppRelease {
  const AppRelease({required this.version, required this.size, required this.sha256, this.notes});
  final String version;
  final int size;
  final String sha256;
  final String? notes;
}

enum AppUpdateSource { primary, github }

typedef DownloadProgress = ({AppUpdateSource source, int received});

/// 系统接手并不等于用户已确认安装。
enum InstallOutcome { requested, permissionRequired, notForeground, cancelled }

abstract interface class AppUpdatePort {
  Future<String> installedVersion();
  Future<AppRelease> latest();
  Future<void> download(AppRelease release, void Function(DownloadProgress) onProgress);
  void cancel();
  Future<InstallOutcome> install(AppRelease release);
  Future<void> openInstallSettings();
}
