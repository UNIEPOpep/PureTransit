import 'severity.dart';

/// 一个错误码的完整描述。
///
/// 把「码 + 中文文案 + hint + 严重性 + 可否重试」绑成一个不可变值对象，
/// 而不是让调用方在五张表里分别查。见 `docs/ERRORS.md` §3。
///
/// 为什么不用枚举：错误码的字符串值是对外契约（日志聚合、UI 分支都用它），
/// 而 Dart 枚举的 `.name` 会被重构工具悄悄改名。用 `static const` 值对象，
/// 字符串是显式写死的。
final class ErrorSpec {
  const ErrorSpec({
    required this.code,
    required this.message,
    required this.severity,
    required this.retryable,
    this.hint,
  });

  /// 稳定错误码，`SCREAMING_SNAKE_CASE` 带域前缀。用于 UI 分支与日志聚合。
  final String code;

  /// 面向用户的中文文案。
  final String message;

  /// 用户可执行的下一步建议。无建议时为 `null`（文档表格里写作 `—`）。
  final String? hint;

  /// 默认严重性，决定 UI 呈现强度。
  final Severity severity;

  /// 是否可重试，决定是否显示「重试」按钮。
  final bool retryable;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is ErrorSpec && other.code == code);

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'ErrorSpec($code, ${severity.name}, retryable: $retryable)';
}

/// 全部错误码，逐条对应 `docs/ERRORS.md` §3 的七张表。
///
/// **不得增删码而不改文档**（AGENTS.md R8：先改文档再改代码）。
abstract final class ErrorCodes {
  // ---- §3.1 网络层 ----

  static const ErrorSpec netOffline = ErrorSpec(
    code: 'NET_OFFLINE',
    message: '网络未连接',
    hint: '请检查网络设置',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec netTimeout = ErrorSpec(
    code: 'NET_TIMEOUT',
    message: '请求超时',
    hint: '网络较慢，请稍后重试',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec netDns = ErrorSpec(
    code: 'NET_DNS',
    message: '无法解析服务器地址',
    hint: '请检查网络或稍后重试',
    severity: Severity.error,
    retryable: true,
  );

  /// 不可重试：TLS 失败可能是中间人劫持，自动重试只会重复暴露凭据。
  static const ErrorSpec netTls = ErrorSpec(
    code: 'NET_TLS',
    message: '安全连接失败',
    hint: '可能是网络中间人劫持，请勿在公共 Wi-Fi 下使用',
    severity: Severity.error,
    retryable: false,
  );

  static const ErrorSpec netConnReset = ErrorSpec(
    code: 'NET_CONN_RESET',
    message: '连接被中断',
    hint: '请稍后重试',
    severity: Severity.warning,
    retryable: true,
  );

  // ---- §3.2 上游业务层 ----

  static const ErrorSpec upstreamDenied = ErrorSpec(
    code: 'UPSTREAM_DENIED',
    message: '数据源拒绝访问',
    hint: '可能已被限制，请稍后再试',
    severity: Severity.error,
    retryable: false,
  );

  /// 不可重试：冷却期内重试只会延长冷却。
  static const ErrorSpec upstreamRateLimited = ErrorSpec(
    code: 'UPSTREAM_RATE_LIMITED',
    message: '请求过于频繁',
    hint: '已进入冷却，请等待后再试',
    severity: Severity.warning,
    retryable: false,
  );

  static const ErrorSpec upstreamStatusNot1 = ErrorSpec(
    code: 'UPSTREAM_STATUS_NOT_1',
    message: '数据源返回失败',
    severity: Severity.error,
    retryable: true,
  );

  /// 与 [upstreamStatusNot1] **必须分开**：前者是「正常但没车」（如深夜），
  /// 后者是真失败。合并会让用户误以为服务坏了。见 `docs/ERRORS.md` §3.2。
  static const ErrorSpec upstreamNoData = ErrorSpec(
    code: 'UPSTREAM_NO_DATA',
    message: '该线路暂无实时数据',
    hint: '可能尚未发车或已收班',
    severity: Severity.info,
    retryable: true,
  );

  static const ErrorSpec upstreamSchemaChanged = ErrorSpec(
    code: 'UPSTREAM_SCHEMA_CHANGED',
    message: '数据格式已变化',
    hint: '请更新 App',
    severity: Severity.error,
    retryable: false,
  );

  static const ErrorSpec upstreamUnknownStatusType = ErrorSpec(
    code: 'UPSTREAM_UNKNOWN_STATUS_TYPE',
    message: '车辆状态未知',
    severity: Severity.info,
    retryable: true,
  );

  // ---- §3.3 解析层 ----

  static const ErrorSpec parseNonJson = ErrorSpec(
    code: 'PARSE_NON_JSON',
    message: '返回数据无法解析',
    severity: Severity.error,
    retryable: true,
  );

  static const ErrorSpec parseMissingField = ErrorSpec(
    code: 'PARSE_MISSING_FIELD',
    message: '数据缺少必要字段',
    hint: '数据格式可能已变化',
    severity: Severity.error,
    retryable: false,
  );

  static const ErrorSpec parseTypeMismatch = ErrorSpec(
    code: 'PARSE_TYPE_MISMATCH',
    message: '数据类型不符',
    hint: '数据格式可能已变化',
    severity: Severity.error,
    retryable: false,
  );

  static const ErrorSpec parseEmptyList = ErrorSpec(
    code: 'PARSE_EMPTY_LIST',
    message: '未获取到车辆',
    hint: '可能尚未发车',
    severity: Severity.info,
    retryable: true,
  );

  // ---- §3.4 本地存储层 ----

  static const ErrorSpec dbOpenFailed = ErrorSpec(
    code: 'DB_OPEN_FAILED',
    message: '本地数据库打开失败',
    hint: '请重启 App',
    severity: Severity.fatal,
    retryable: false,
  );

  static const ErrorSpec dbQueryFailed = ErrorSpec(
    code: 'DB_QUERY_FAILED',
    message: '本地数据读取失败',
    hint: '请重启 App',
    severity: Severity.error,
    retryable: true,
  );

  static const ErrorSpec dbMigrationFailed = ErrorSpec(
    code: 'DB_MIGRATION_FAILED',
    message: '数据升级失败',
    hint: '请重装 App（收藏将丢失）',
    severity: Severity.fatal,
    retryable: false,
  );

  static const ErrorSpec dbDiskFull = ErrorSpec(
    code: 'DB_DISK_FULL',
    message: '存储空间不足',
    hint: '请清理设备空间',
    severity: Severity.error,
    retryable: false,
  );

  // ---- §3.5 静态包层 ----

  static const ErrorSpec packDownloadFailed = ErrorSpec(
    code: 'PACK_DOWNLOAD_FAILED',
    message: '统计包下载失败',
    hint: '将使用已有数据',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec packChecksumMismatch = ErrorSpec(
    code: 'PACK_CHECKSUM_MISMATCH',
    message: '统计包校验失败',
    hint: '已拒绝该包，使用已有数据',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec packSignatureInvalid = ErrorSpec(
    code: 'PACK_SIGNATURE_INVALID',
    message: '统计包签名无效',
    hint: '已拒绝该包',
    severity: Severity.error,
    retryable: false,
  );

  static const ErrorSpec packImportFailed = ErrorSpec(
    code: 'PACK_IMPORT_FAILED',
    message: '统计包导入失败',
    hint: '已回滚到上一版本',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec packVersionIncompatible = ErrorSpec(
    code: 'PACK_VERSION_INCOMPATIBLE',
    message: '统计包版本不兼容',
    hint: '请更新 App',
    severity: Severity.error,
    retryable: false,
  );

  /// 一条离线数据包都没有（首次安装、或内置包和已下载包都装不上）。
  ///
  /// 与 [packImportFailed] 的区别：那条是「更新失败、旧包还在」，可以继续用；
  /// 这条是本机目录为空，首页与线路页没有线路可显示。`docs/UI-DESIGN.md` §4.7
  /// 要求这种情况**全屏阻断**，而不是让用户点进一个空首页。
  static const ErrorSpec packAbsent = ErrorSpec(
    code: 'PACK_ABSENT',
    message: '没有可用的离线数据包',
    hint: '请重新安装 App，或在设置里恢复离线数据包',
    severity: Severity.fatal,
    retryable: true,
  );

  // ---- §3.6 地图层 ----

  static const ErrorSpec mapKeyMissing = ErrorSpec(
    code: 'MAP_KEY_MISSING',
    message: '地图密钥未配置',
    hint: '请联系开发者',
    severity: Severity.fatal,
    retryable: false,
  );

  static const ErrorSpec mapTileFailed = ErrorSpec(
    code: 'MAP_TILE_FAILED',
    message: '地图瓦片加载失败',
    hint: '已降级为纯色底图',
    severity: Severity.warning,
    retryable: true,
  );

  static const ErrorSpec mapQuotaExceeded = ErrorSpec(
    code: 'MAP_QUOTA_EXCEEDED',
    message: '地图配额已用尽',
    hint: '明日自动恢复',
    severity: Severity.warning,
    retryable: false,
  );

  static const ErrorSpec mapLocationDenied = ErrorSpec(
    code: 'MAP_LOCATION_DENIED',
    message: '未授予定位权限',
    hint: '可在设置中开启，或手动搜索站点',
    severity: Severity.info,
    retryable: false,
  );

  /// 定位服务本身关着（系统「位置信息」总开关）。
  ///
  /// 与 [mapLocationDenied] 分开：这一条是用户能在下拉通知栏里自己打开的，
  /// 和「App 没有权限」不是同一件事。合并会让用户去应用设置页里找一个
  /// 根本不存在的开关（R2）。
  static const ErrorSpec locationServiceDisabled = ErrorSpec(
    code: 'LOCATION_SERVICE_DISABLED',
    message: '手机定位服务未开启',
    hint: '请在系统设置里打开位置信息，或手动搜索站点',
    severity: Severity.info,
    retryable: false,
  );

  /// 取坐标超时（室内、地铁里常见）。
  static const ErrorSpec locationTimeout = ErrorSpec(
    code: 'LOCATION_TIMEOUT',
    message: '定位超时',
    hint: '换个位置再试，或手动搜索站点',
    severity: Severity.warning,
    retryable: true,
  );

  /// 取坐标时的其他平台异常。`Failure.raw` 会被 `redact()` 后再展示。
  static const ErrorSpec locationUnavailable = ErrorSpec(
    code: 'LOCATION_UNAVAILABLE',
    message: '暂时无法定位',
    hint: '请稍后重试，或手动搜索站点',
    severity: Severity.warning,
    retryable: true,
  );

  // ---- §3.7 客户端自身（构建与配置） ----

  /// 装机的那份二进制缺了构建产物（最常见：端点保管没生成）。
  ///
  /// 为什么单列一层：这类失败**请求根本没发出去**，与网络 / 上游 / 解析
  /// 都无关。塞进 `mapKeyMissing`（语义是地图密钥）或
  /// `upstreamSchemaChanged`（文案「数据格式已变化」会把人引向抓包）
  /// 都会误导排查方向。由 2026-11-16 真机验收的「搜索永久转圈」暴露。
  static const ErrorSpec clientBuildIncomplete = ErrorSpec(
    code: 'CLIENT_BUILD_INCOMPLETE',
    message: '安装包不完整',
    hint: '请重新安装或联系开发者',
    severity: Severity.fatal,
    retryable: false,
  );

  // ---- §3.8 输入校验层 ----

  static const ErrorSpec inputEmptyQuery = ErrorSpec(
    code: 'INPUT_EMPTY_QUERY',
    message: '请输入搜索内容',
    severity: Severity.info,
    retryable: false,
  );

  static const ErrorSpec inputNoResult = ErrorSpec(
    code: 'INPUT_NO_RESULT',
    message: '未找到匹配结果',
    hint: '试试更短的关键词',
    severity: Severity.info,
    retryable: false,
  );

  static const ErrorSpec inputTooManyRoutes = ErrorSpec(
    code: 'INPUT_TOO_MANY_ROUTES',
    message: '最多同时显示 5 条线路',
    hint: '请先取消一条',
    severity: Severity.info,
    retryable: false,
  );

  /// 全部错误码，顺序与 `docs/ERRORS.md` §3 一致。
  ///
  /// 供测试做唯一性校验，也供 UI 做「这个码属于哪一层」的分组展示。
  static const List<ErrorSpec> all = <ErrorSpec>[
    // 3.1 网络
    netOffline,
    netTimeout,
    netDns,
    netTls,
    netConnReset,
    // 3.2 上游
    upstreamDenied,
    upstreamRateLimited,
    upstreamStatusNot1,
    upstreamNoData,
    upstreamSchemaChanged,
    upstreamUnknownStatusType,
    // 3.3 解析
    parseNonJson,
    parseMissingField,
    parseTypeMismatch,
    parseEmptyList,
    // 3.4 存储
    dbOpenFailed,
    dbQueryFailed,
    dbMigrationFailed,
    dbDiskFull,
    // 3.5 静态包
    packDownloadFailed,
    packChecksumMismatch,
    packSignatureInvalid,
    packImportFailed,
    packVersionIncompatible,
    packAbsent,
    // 3.6 地图
    mapKeyMissing,
    mapTileFailed,
    mapQuotaExceeded,
    mapLocationDenied,
    locationServiceDisabled,
    locationTimeout,
    locationUnavailable,
    // 3.7 客户端自身
    clientBuildIncomplete,
    // 3.8 输入
    inputEmptyQuery,
    inputNoResult,
    inputTooManyRoutes,
  ];

  /// 按码字符串查表。未登记的码返回 `null`，**不返回一个编造的默认值**（R2）。
  static ErrorSpec? byCode(String code) {
    for (final spec in all) {
      if (spec.code == code) {
        return spec;
      }
    }
    return null;
  }
}
