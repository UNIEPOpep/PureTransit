import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/severity.dart';
import 'package:test/test.dart';

/// 错误码字符串的对外契约形态：`SCREAMING_SNAKE_CASE`，带域前缀。
final RegExp _codeShape = RegExp(r'^[A-Z][A-Z0-9_]*$');

void main() {
  group('ErrorCodes.all 完整性', () {
    test('all: 覆盖 docs/ERRORS.md §3 各表的全部码（36 条）', () {
      // 5 网络 + 6 上游 + 4 解析 + 4 存储 + 6 静态包 + 7 地图 + 1 客户端自身 + 3 输入 = 36。
      //
      // 地图层 4 → 7（2026-12-08）：`LOCATION_SERVICE_DISABLED` /
      // `LOCATION_TIMEOUT` / `LOCATION_UNAVAILABLE` 是「附近」标签接 CMD=106
      // 时补的。原先把「手机没开定位」与「App 没权限」都塞进
      // `MAP_LOCATION_DENIED`，可这两件的修复动作不同（前者在下拉通知栏，
      // 后者在应用设置页），混在一起会让用户去找一个不存在的开关（R2）。
      // 静态包 6 条里 `PACK_ABSENT` 是 2026-12-03 `§8` 第 8 步补的：一个包都没有时
      // 要全屏阻断（`docs/UI-DESIGN.md` §4.7），那时界面上必须有一条能说清原因
      // 的错误 —— 用 `PACK_IMPORT_FAILED`（「已回滚到上一版本」）会撒谎。
      // 这个数字是契约：增删码必须同步改 docs/ERRORS.md（AGENTS.md R8）。
      //
      // §3.7「客户端自身」是 2026-11-16 真机验收后新增的：端点保管未生成时
      // `reveal()` 抛 `StateError`，它不是 `Failure`，异常冒到 `unawaited` 里
      // 让搜索框永久停在「正在搜索…」，界面上看不出任何失败（R10 禁止）。
      expect(ErrorCodes.all.length, 36);
    });

    test('all: 码字符串无重复', () {
      final codes = ErrorCodes.all.map((spec) => spec.code).toList();
      expect(codes.toSet().length, codes.length, reason: '重复的码会让 byCode 返回不确定结果');
    });

    test('all: 每个码符合 SCREAMING_SNAKE_CASE', () {
      for (final spec in ErrorCodes.all) {
        expect(_codeShape.hasMatch(spec.code), isTrue, reason: '不合法：${spec.code}');
      }
    });

    test('all: 每个码的 message 非空且不是占位符', () {
      for (final spec in ErrorCodes.all) {
        expect(spec.message.trim(), isNotEmpty, reason: '${spec.code} 缺文案');
        expect(spec.message, isNot('TODO'), reason: '${spec.code} 是占位文案');
      }
    });

    test('all: 每个码都带域前缀，且前缀在九组之内', () {
      const prefixes = <String>{
        'NET_',
        'UPSTREAM_',
        'PARSE_',
        'DB_',
        'PACK_',
        'MAP_',
        'LOCATION_',
        'CLIENT_',
        'INPUT_',
      };
      for (final spec in ErrorCodes.all) {
        expect(prefixes.any(spec.code.startsWith), isTrue, reason: '${spec.code} 的前缀不在九组内');
      }
    });

    test('all: fatal 级只有文档列出的那几个', () {
      // docs/ERRORS.md：DB_OPEN_FAILED、DB_MIGRATION_FAILED、MAP_KEY_MISSING、
      // CLIENT_BUILD_INCOMPLETE 为 fatal。倒数第二个是 2026-11-16 新增：重试同一份
      // 缺构建产物的包不会有任何不同结果，所以 fatal + 不可重试。
      // `PACK_ABSENT`（2026-12-03）同样是 fatal：目录为空时首页没有任何线路可显示，
      // 但它**可重试** —— 重试会重新导一次内置包，内置包装上了就恢复了。
      final fatal = ErrorCodes.all
          .where((spec) => spec.severity == Severity.fatal)
          .map((spec) => spec.code)
          .toSet();
      expect(fatal, <String>{
        'DB_OPEN_FAILED',
        'DB_MIGRATION_FAILED',
        'MAP_KEY_MISSING',
        'CLIENT_BUILD_INCOMPLETE',
        'PACK_ABSENT',
      });
    });

    test('all: info 级可以可重试（UPSTREAM_NO_DATA 是文档明写的例外）', () {
      // docs/ERRORS.md:81 把 `UPSTREAM_NO_DATA` 定为 info 且 retryable=true：
      // 「可能尚未发车」是暂时状态，下拉刷新有意义。所以不能一刀切断言
      // info 一律不可重试 —— 这里显式钉住这条例外，防止后人「顺手统一」改坏。
      expect(ErrorCodes.upstreamNoData.severity, Severity.info);
      expect(ErrorCodes.upstreamNoData.retryable, isTrue);

      // 反之，纯输入类 info 不该给重试按钮（重试同样的输入没意义）。
      for (final spec in <ErrorSpec>[
        ErrorCodes.inputEmptyQuery,
        ErrorCodes.inputNoResult,
        ErrorCodes.inputTooManyRoutes,
        ErrorCodes.mapLocationDenied,
      ]) {
        expect(spec.severity, Severity.info);
        expect(spec.retryable, isFalse, reason: '${spec.code} 是输入类 info，不该可重试');
      }
    });

    test('all: 网络层 TLS 错误不可重试（重试不会换证书）', () {
      expect(ErrorCodes.netTls.retryable, isFalse);
    });

    test('all: 上游拒绝类错误不可重试（同样的请求再发一次还是被拒）', () {
      expect(ErrorCodes.upstreamDenied.retryable, isFalse);
      expect(ErrorCodes.upstreamSchemaChanged.retryable, isFalse);
    });
  });

  group('ErrorCodes.byCode', () {
    test('byCode: 已登记的码返回对应 ErrorSpec', () {
      final spec = ErrorCodes.byCode('NET_OFFLINE');
      expect(spec, isNotNull);
      expect(spec, ErrorCodes.netOffline);
      expect(spec?.message, '网络未连接');
    });

    test('byCode: 每个码都能查回自己', () {
      for (final spec in ErrorCodes.all) {
        expect(ErrorCodes.byCode(spec.code), spec, reason: '${spec.code} 查不回来');
      }
    });

    test('byCode: 未登记的码返回 null，不编造默认值（R2）', () {
      expect(ErrorCodes.byCode('NOT_A_REAL_CODE'), isNull);
      expect(ErrorCodes.byCode(''), isNull);
    });

    test('byCode: 大小写敏感（错误码是精确契约）', () {
      expect(ErrorCodes.byCode('net_offline'), isNull);
    });
  });

  group('ErrorSpec 值语义', () {
    test('==: 只按 code 判等（同码即同项）', () {
      const a = ErrorSpec(
        code: 'NET_OFFLINE',
        message: '另一个文案',
        severity: Severity.fatal,
        retryable: false,
      );
      expect(a, ErrorCodes.netOffline);
      expect(a.hashCode, ErrorCodes.netOffline.hashCode);
    });

    test('==: 不同码不等', () {
      expect(ErrorCodes.netOffline, isNot(ErrorCodes.netTimeout));
    });

    test('toString: 含码、严重性、可否重试', () {
      final text = ErrorCodes.netOffline.toString();
      expect(text, contains('NET_OFFLINE'));
      expect(text, contains('warning'));
      expect(text, contains('retryable: true'));
    });
  });
}
