import 'package:puretransit/domain/repositories/app_update_port.dart';
import 'package:test/test.dart';

void main() {
  test('正式版逐段比较，不能把 10 当成比 9 小', () {
    expect(compareAppVersions('0.1.10', '0.1.9'), greaterThan(0));
    expect(compareAppVersions('0.1.10', '0.2.0'), lessThan(0));
    expect(compareAppVersions('1.0.0', '0.99.99'), greaterThan(0));
    expect(compareAppVersions('0.1.1', '0.1.1'), 0);
  });

  test('版本不明或不是稳定版时不能报告已是最新', () {
    for (final v in ['', '01.1.1', '0.1', 'v0.1.1', '0.1.2-rc', '0.1.2+3', '1.1.1\n']) {
      expect(() => compareAppVersions(v, '0.1.1'), throwsFormatException, reason: v);
      expect(() => compareAppVersions('0.1.1', v), throwsFormatException, reason: v);
    }
  });
}
