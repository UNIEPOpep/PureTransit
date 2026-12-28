// 首末班文案的纯函数测试（`docs/UI-DESIGN.md` §4.3「线路概况」）。
//
// 规则只有一条但边界多：`firstLast` 是上游**自由文本**（`DATA-CONTRACT.md`
// §2.5 只说「首末班时间」，没规定分隔符），`06:20-23:00` 能拆，`全天`
// 拆不了。拆不了时必须原样显示，不能显示成「首 ? 末 ?」那种伪结构化。

import 'package:puretransit/features/shared/route/first_last_label.dart';
import 'package:test/test.dart';

void main() {
  group('parseFirstLast', () {
    test('半角连字符能拆成首末两段', () {
      expect(parseFirstLast('06:20-23:00'), (first: '06:20', last: '23:00'));
    });

    test('长破折号、en dash、波浪号都能拆（上游文本不统一）', () {
      expect(parseFirstLast('06:20—23:00'), (first: '06:20', last: '23:00'));
      expect(parseFirstLast('06:20–23:00'), (first: '06:20', last: '23:00'));
      expect(parseFirstLast('06:20~23:00'), (first: '06:20', last: '23:00'));
    });

    test('连字符两侧有空格也照拆，并去掉首尾空白', () {
      expect(parseFirstLast(' 06:20 - 23:00 '), (first: '06:20', last: '23:00'));
    });

    test('只有一段时不猜另一半，返回 null', () {
      expect(parseFirstLast('06:20'), isNull);
      expect(parseFirstLast('全天'), isNull);
    });

    test('多于两段时返回 null，不取首尾两段', () {
      // 三段意味着我们不知道哪个是首班、哪个是末班，挑首尾是猜（R2）。
      expect(parseFirstLast('06:20-12:00-23:00'), isNull);
    });

    test('空串与 null 都返回 null', () {
      expect(parseFirstLast(null), isNull);
      expect(parseFirstLast(''), isNull);
      expect(parseFirstLast('   '), isNull);
    });

    test('拆出空段时返回 null（`-23:00` 没有首班）', () {
      expect(parseFirstLast('-23:00'), isNull);
      expect(parseFirstLast('06:20-'), isNull);
    });
  });

  group('firstLastLabel', () {
    test('能拆时写成「首 X · 末 Y」', () {
      expect(firstLastLabel('06:20-23:00'), '首 06:20 · 末 23:00');
    });

    test('拆不了时原样显示上游字符串', () {
      expect(firstLastLabel('全天运营'), '全天运营');
    });

    test('没有首末班时返回 null，交给调用方说「未知」', () {
      expect(firstLastLabel(null), isNull);
      expect(firstLastLabel('  '), isNull);
    });
  });
}
