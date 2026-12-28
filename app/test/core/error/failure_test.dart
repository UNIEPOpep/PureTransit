import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/error/severity.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 11, 2, 4, 0, 0);

  group('Failure 构造器强制脱敏', () {
    test('Failure: 传入的 raw 在构造时被脱敏（调用方可能绕过工厂）', () {
      final failure = Failure(
        code: 'NET_TIMEOUT',
        message: '请求超时',
        severity: Severity.error,
        retryable: true,
        raw: 'https://h5.example.invalid/ApiData.do?cmd=104&tk=abc',
        at: at,
      );
      // `cmd` 在 `_valueWhitelist` 里，value 必须保留（它是定位接口的唯一线索）；
      // 其余 query key 只留 key、抹掉 value。见 docs/ERRORS.md §4。
      expect(failure.raw, '<host-redacted>/ApiData.do?cmd=104&tk=<REDACTED>');
    });

    test('Failure: raw 为 null 时保持 null（不编造空串）', () {
      final failure = Failure(
        code: 'NET_TIMEOUT',
        message: '请求超时',
        severity: Severity.error,
        retryable: true,
        at: at,
      );
      expect(failure.raw, isNull);
    });

    test('Failure: 脱敏幂等（已脱敏的串再脱敏不变）', () {
      final once = Failure(
        code: 'NET_TIMEOUT',
        message: '请求超时',
        severity: Severity.error,
        retryable: true,
        raw: 'https://h5.example.invalid/a?cmd=1',
        at: at,
      );
      final twice = Failure(
        code: 'NET_TIMEOUT',
        message: '请求超时',
        severity: Severity.error,
        retryable: true,
        raw: once.raw,
        at: at,
      );
      expect(twice.raw, once.raw);
    });

    test('Failure: at 缺省时取当前时间', () {
      final before = DateTime.now();
      final failure = Failure(
        code: 'NET_TIMEOUT',
        message: '请求超时',
        severity: Severity.error,
        retryable: true,
      );
      final after = DateTime.now();
      expect(failure.at.isBefore(before), isFalse);
      expect(failure.at.isAfter(after), isFalse);
    });
  });

  group('Failure.of', () {
    test('Failure.of: 文案/严重性/可否重试全部取自 ErrorSpec', () {
      final failure = Failure.of(ErrorCodes.netOffline, at: at);
      expect(failure.code, 'NET_OFFLINE');
      expect(failure.message, '网络未连接');
      expect(failure.severity, Severity.warning);
      expect(failure.retryable, isTrue);
    });

    test('Failure.of: hint 缺省时继承 ErrorSpec.hint', () {
      final failure = Failure.of(ErrorCodes.netOffline, at: at);
      expect(failure.hint, '请检查网络设置');
    });

    test('Failure.of: 显式 hint 覆盖 ErrorSpec.hint', () {
      final failure = Failure.of(ErrorCodes.netOffline, hint: '换个 Wi-Fi', at: at);
      expect(failure.hint, '换个 Wi-Fi');
    });

    test('Failure.of: raw 同样被脱敏', () {
      final failure = Failure.of(
        ErrorCodes.netOffline,
        raw: 'https://h5.example.invalid/x?token=secret',
        at: at,
      );
      expect(failure.raw, '<host-redacted>/x?token=<REDACTED>');
    });
  });

  group('Failure.fromException', () {
    test('Failure.fromException: 无 stackTrace 时 raw 是异常消息', () {
      final failure = Failure.fromException(
        ErrorCodes.parseNonJson,
        const FormatException('Unexpected character'),
        null,
        at,
      );
      expect(failure.raw, contains('FormatException'));
      expect(failure.raw, contains('Unexpected character'));
    });

    test('Failure.fromException: 有 stackTrace 时 raw 同时含消息与栈', () {
      final failure = Failure.fromException(
        ErrorCodes.parseNonJson,
        const FormatException('boom'),
        StackTrace.fromString('#0 main (file.dart:1:1)'),
        at,
      );
      expect(failure.raw, contains('boom'));
      expect(failure.raw, contains('#0 main'));
      expect(failure.raw, contains('\n'), reason: '消息与栈之间应有换行');
    });

    test('Failure.fromException: 异常消息里的 URL 被脱敏', () {
      final failure = Failure.fromException(
        ErrorCodes.netOffline,
        Exception('failed https://h5.example.invalid/ApiData.do?tk=abc'),
        null,
        at,
      );
      // 断言主机名没有漏出来。这里比对的是上面刚写进去的那个域名本身，
      // 不是某个真实上游域名——否则断言会变成永远成立的废话。
      expect(failure.raw, isNot(contains('example.invalid')));
      expect(failure.raw, contains('<host-redacted>/ApiData.do?tk=<REDACTED>'));
    });

    test('Failure.fromException: 码与文案取自 ErrorSpec', () {
      final failure = Failure.fromException(
        ErrorCodes.parseNonJson,
        const FormatException('x'),
        null,
        at,
      );
      expect(failure.code, 'PARSE_NON_JSON');
      expect(failure.message, ErrorCodes.parseNonJson.message);
    });
  });

  group('Failure 派生 getter', () {
    test('isFatal: 仅 fatal 为 true', () {
      expect(
        Failure.of(ErrorCodes.dbOpenFailed, at: at).isFatal,
        isTrue,
        reason: 'DB_OPEN_FAILED 在文档里是 fatal',
      );
      expect(Failure.of(ErrorCodes.netOffline, at: at).isFatal, isFalse);
    });

    test('isUserVisible: error/warning 可见', () {
      expect(Failure.of(ErrorCodes.netOffline, at: at).isUserVisible, isTrue);
    });

    test('isUserVisible: info 且不可重试 → 不主动提示', () {
      final failure = Failure(
        code: 'INPUT_EMPTY_QUERY',
        message: '请输入线路或站点',
        severity: Severity.info,
        retryable: false,
        at: at,
      );
      expect(failure.isUserVisible, isFalse);
    });

    test('isUserVisible: info 但可重试 → 仍提示', () {
      final failure = Failure(
        code: 'X',
        message: 'x',
        severity: Severity.info,
        retryable: true,
        at: at,
      );
      expect(failure.isUserVisible, isTrue);
    });
  });

  group('Failure.copyWith', () {
    test('copyWith: 只改指定字段，其余保留', () {
      final base = Failure.of(ErrorCodes.netOffline, raw: 'r', at: at);
      final copy = base.copyWith(hint: '新建议');
      expect(copy.hint, '新建议');
      expect(copy.code, base.code);
      expect(copy.message, base.message);
      expect(copy.raw, base.raw);
      expect(copy.at, base.at);
      expect(copy.severity, base.severity);
      expect(copy.retryable, base.retryable);
    });

    test('copyWith: 无参数时等于原值', () {
      final base = Failure.of(ErrorCodes.netOffline, raw: 'r', at: at);
      expect(base.copyWith(), base);
    });

    test('copyWith: 新 raw 也会被脱敏', () {
      final base = Failure.of(ErrorCodes.netOffline, at: at);
      final copy = base.copyWith(raw: 'https://h5.example.invalid/a?sign=zzz');
      expect(copy.raw, '<host-redacted>/a?sign=<REDACTED>');
    });

    test('copyWith: 传 null 不能清空已有 hint（null 表示不改）', () {
      final base = Failure.of(ErrorCodes.netOffline, at: at);
      expect(base.copyWith().hint, base.hint);
    });
  });

  group('Failure 相等性与 toString', () {
    test('==: 七字段全等才相等', () {
      final a = Failure.of(ErrorCodes.netOffline, raw: 'r', at: at);
      final b = Failure.of(ErrorCodes.netOffline, raw: 'r', at: at);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('==: 时间不同即不等', () {
      final a = Failure.of(ErrorCodes.netOffline, at: at);
      final b = Failure.of(ErrorCodes.netOffline, at: at.add(const Duration(seconds: 1)));
      expect(a, isNot(b));
    });

    test('==: raw 不同即不等', () {
      final a = Failure.of(ErrorCodes.netOffline, raw: 'a', at: at);
      final b = Failure.of(ErrorCodes.netOffline, raw: 'b', at: at);
      expect(a, isNot(b));
    });

    test('toString: 含码与严重性，但**不含 raw**（会进日志）', () {
      final failure = Failure.of(ErrorCodes.netOffline, raw: 'secret-payload', at: at);
      final text = failure.toString();
      expect(text, contains('NET_OFFLINE'));
      expect(text, contains('warning'));
      expect(text, isNot(contains('secret-payload')));
    });
  });
}
