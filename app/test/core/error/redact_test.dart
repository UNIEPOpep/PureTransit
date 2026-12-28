import 'package:puretransit/core/error/redact.dart';
import 'package:test/test.dart';

void main() {
  group('redact 完整 URL', () {
    test('redact: URL 只保留路径与 query key，主机名被替换', () {
      // 期望形态来自 docs/ERRORS.md §4：host 抹掉，query key 全留，
      // 只有白名单里的 `cmd` 保留 value（它是定位接口的唯一线索）。
      final result = redact('https://h5.example.invalid/ApiData.do?cmd=104');
      expect(result, '<host-redacted>/ApiData.do?cmd=104');
    });

    test('redact: 句子中的 URL 被就地替换，其余文字保留', () {
      final result = redact('请求 https://h5.example.invalid/ApiData.do?cmd=104 失败');
      expect(result, '请求 <host-redacted>/ApiData.do?cmd=104 失败');
    });

    test('redact: 无 query 的 URL 只留路径', () {
      final result = redact('https://h5.example.invalid/ApiData.do');
      expect(result, '<host-redacted>/ApiData.do');
    });

    test('redact: 根路径的 URL 归一为 /', () {
      expect(redact('https://h5.example.invalid'), '<host-redacted>/');
    });

    test('redact: 重复 query key 全部保留，cmd 的 value 按白名单保留', () {
      final result = redact('https://h5.example.invalid/ApiData.do?cmd=104&cmd=106');
      expect(result, '<host-redacted>/ApiData.do?cmd=104&cmd=106');
    });

    test('redact: 非白名单 key 的 value 被抹掉，key 保留', () {
      final result = redact('https://h5.example.invalid/ApiData.do?cmd=104&routeId=11&tk=abc');
      expect(result, '<host-redacted>/ApiData.do?cmd=104&routeId=<REDACTED>&tk=<REDACTED>');
    });

    test('redact: http 与 https 都被处理', () {
      expect(redact('http://example.invalid/a?x=1'), '<host-redacted>/a?x=<REDACTED>');
    });
  });

  group('redact 长十六进制串', () {
    test('redact: 32 位十六进制串被替换为 <REDACTED_HEX>', () {
      const hex = 'a1b2c3d4e5f60718293a4b5c6d7e8f90';
      expect(redact('hash=$hex'), 'hash=<REDACTED_HEX>');
    });

    test('redact: 15 位十六进制串不触发（阈值 16）', () {
      const hex = 'a1b2c3d4e5f6071';
      expect(hex.length, 15);
      expect(redact(hex), hex);
    });

    test('redact: 16 位恰好触发阈值', () {
      const hex = 'a1b2c3d4e5f60718';
      expect(hex.length, 16);
      expect(redact(hex), '<REDACTED_HEX>');
    });
  });

  group('redact 密钥参数', () {
    test('redact: token= 的值被替换，键名保留', () {
      expect(redact('token=abc123'), 'token=<REDACTED>');
    });

    test('redact: 六个敏感键名都覆盖（大小写不敏感）', () {
      for (final key in <String>['tk', 'key', 'token', 'appkey', 'sign', 'secret', 'password']) {
        expect(redact('$key=v'), '$key=<REDACTED>', reason: '键 $key 未被脱敏');
        expect(redact('${key.toUpperCase()}=v'), '${key.toUpperCase()}=<REDACTED>');
      }
    });

    test('redact: 非敏感键名不受影响', () {
      expect(redact('cmd=104'), 'cmd=104');
    });
  });

  group('redact 边界', () {
    test('redact: 空串原样返回', () {
      expect(redact(''), '');
    });

    test('redact: 普通文本原样返回', () {
      expect(redact('网络未连接'), '网络未连接');
    });

    test('redact: 超长输入在 maxRawLength 处截断并加标记', () {
      // 用 'z' 而不是 'a'：'a' 是十六进制字符，长串会先被
      // `_longHexPattern` 当成疑似哈希整体替换，测不到截断。
      final long = 'z' * (maxRawLength + 100);
      final result = redact(long);
      expect(result.length, maxRawLength + '…[truncated]'.length);
      expect(result.endsWith('…[truncated]'), isTrue);
      expect(result.startsWith('z' * maxRawLength), isTrue);
    });

    test('redact: 恰好 maxRawLength 不截断', () {
      final exact = 'z' * maxRawLength;
      expect(redact(exact), exact);
    });

    test('redact: 先脱敏再截断（截断不会切坏 URL 替换结果）', () {
      // 超长部分必须放在 URL 之外（用空格隔开），否则 `_urlPattern`
      // 会把填充字符一并吞进 URL、`?` 变成 path 的一部分，测的就不是
      // 「先脱敏」而是 URL 正则的贪婪边界了。填充用 'z'：不是十六进制
      // 字符，不会被 `_longHexPattern` 先整体换掉（同 :90 的理由）。
      final long = 'https://h5.example.invalid/ApiData.do?cmd=104 ${'z' * 3000}';
      final result = redact(long);
      // 脱敏后的 URL 前缀完整存活，说明截断发生在脱敏之后、且没有切在 URL 中间。
      expect(result.startsWith('<host-redacted>/ApiData.do?cmd=104 '), isTrue);
      expect(result.endsWith('…[truncated]'), isTrue);
      expect(result.length, maxRawLength + '…[truncated]'.length);
    });
  });

  group('redact 坐标舍入', () {
    test('redact: 7 位小数坐标舍到 3 位', () {
      expect(redact('26.6470123'), '26.647');
    });

    test('redact: 四舍五入而非截断（26.6479 得 26.648）', () {
      expect(redact('26.6479'), '26.648');
    });

    test('redact: 已是 3 位小数的不动', () {
      expect(redact('26.647'), '26.647');
    });

    test('redact: 句中的一对经纬度都被舍入', () {
      expect(redact('坐标 26.6470123, 106.7040271 结束'), '坐标 26.647, 106.704 结束');
    });

    test('redact: 长常量的小数部分不被当成十六进制密钥', () {
      // 没有 `(?<![\d.])` 时，小数部分 `00669342162296594323` 是一串
      // 23 位十六进制字符，会被整段换成 `<REDACTED_HEX>`。修好之后它
      // 走坐标规则得 `0.007`——这是「≥4 位小数舍到 3 位」的正常结果，
      // 不是误伤，见 docs/ERRORS.md §4.3。
      expect(redact('0.00669342162296594323'), '0.007');
    });

    test('redact: 超长小数不从中间被切开', () {
      expect(redact('26.6470123456789012345'), '26.647');
    });

    test('redact: 版本号不受影响', () {
      expect(redact('v1.2.3.4567'), 'v1.2.3.4567');
    });

    test('redact: 整数不受影响', () {
      expect(redact('cmd=104 共 135 班'), 'cmd=104 共 135 班');
    });

    test('redact: 负坐标（南纬西经）同样舍入', () {
      expect(redact('-33.8688197'), '-33.869');
    });
  });

  group('redactUrl', () {
    test('redactUrl: 与 redact 的 URL 部分一致', () {
      expect(
        redactUrl('https://h5.example.invalid/ApiData.do?cmd=104'),
        '<host-redacted>/ApiData.do?cmd=104',
      );
    });

    test('redactUrl: 不做截断（只负责主机名脱敏）', () {
      final long = 'https://h5.example.invalid/${'b' * 3000}';
      final result = redactUrl(long);
      expect(result.startsWith('<host-redacted>/'), isTrue);
      expect(result.endsWith('…[truncated]'), isFalse);
      expect(result.length, greaterThan(maxRawLength));
    });

    test('redactUrl: 不含 URL 的文本原样返回', () {
      expect(redactUrl('cmd=104'), 'cmd=104');
    });
  });
}
