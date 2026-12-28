/// T3.1 验收测试：线路搜索的**匹配等级排名**（`CMD=119` / `CMD=102`）。
///
/// 验收口径来自 `docs/DATA-CONTRACT.md` §2.6.2（2026-11-16 变更）：搜「3」时
/// 上游会带回 `3路`、`13路`、`23路`，三条**都要展示**，但顺序必须是
/// `3路` → `13路` → `23路`（exact → 号码数值升序）。
/// 原先「过滤后只剩 3路」的口径已作废 —— 用户想找 `13路` 时不该被迫再输一遍。
///
/// 全部用 fixture 与手工构造的 `buslines`，不碰网络（`AGENTS.md` R4）。
/// 测试命名：`'<被测函数>: <场景> <预期>'`（`CONVENTIONS.md` §6.2）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/data/mygolbs/parsers/line_entries.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/policies/line_search_filter.dart';
import 'package:test/test.dart';

/// 从 `app/test/fixtures/mygolbs/` 读取一份 fixture（cwd 为 `app/`）。
Map<String, Object?> _fixture(String name) {
  final file = File('test/fixtures/mygolbs/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

/// 上游 `buslines[]` 的一行。默认 22 键（`CMD=102` 的形态）。
Map<String, Object?> _line(
  String lineName, {
  String? upperOrDown = '1',
  String beginTime = '',
  String endTime = '',
  Object? routeId,
  String? company,
  String? to = '金阳客站',
}) {
  return <String, Object?>{
    'lineName': lineName,
    if (upperOrDown != null) 'upperOrDown': upperOrDown,
    'beginTime': beginTime,
    'endTime': endTime,
    'from': '火车站',
    if (to != null) 'to': to,
    if (routeId != null) 'routeId': routeId,
    if (company != null) 'company': company,
  };
}

/// 按 [rankLineMatches] 排名一组线路名，模拟 `searchLines` 的第 7 步。
List<String> _rank(List<String> names, String query) {
  return rankLineMatches<String>(names, query, nameOf: (String name) => name);
}

void main() {
  group('LineQuery.parse', () {
    test('parse: 空串与纯空白返回 null（调用方应报 INPUT_EMPTY_QUERY）', () {
      expect(LineQuery.parse(''), isNull);
      expect(LineQuery.parse('   '), isNull);
      expect(LineQuery.parse('\t\n'), isNull);
    });

    test('parse: 前后空白被 trim，raw 保留用户输入的可读形态', () {
      final query = LineQuery.parse('  3路  ')!;
      expect(query.raw, '3路');
    });

    test('parse: 去掉尾随「路」后 3 与 3路 是同一个查询', () {
      final withSuffix = LineQuery.parse('3路')!;
      final withoutSuffix = LineQuery.parse('3')!;
      expect(withSuffix.isNumeric, isTrue);
      expect(withoutSuffix.isNumeric, isTrue);
      expect(withSuffix.matches('3路'), withoutSuffix.matches('3路'));
    });

    test('parse: 只去掉一个尾字，不会把「路」本身变成空查询', () {
      // 「路」是长度 1 ⇒ 不切，否则会退化成空串去匹配所有线路。
      final query = LineQuery.parse('路')!;
      expect(query.isNumeric, isFalse);
    });

    test('parse: 字母前缀的数字型查询（K3）判为数字型', () {
      expect(LineQuery.parse('K3')!.isNumeric, isTrue);
      expect(LineQuery.parse('K3路')!.isNumeric, isTrue);
    });

    test('parse: 中文前缀与含空格的查询判为非数字型', () {
      expect(LineQuery.parse('花溪')!.isNumeric, isFalse);
      expect(LineQuery.parse('环线')!.isNumeric, isFalse);
      expect(LineQuery.parse('快 3')!.isNumeric, isFalse);
    });
  });

  group('LineQuery.matchOf（数字型：按号码给等级）', () {
    test('matchOf: 查询 3 命中 3路，且等级是 exact（最靠前）', () {
      expect(LineQuery.parse('3')!.matchOf('3路'), LineMatch.exact);
    });

    test('matchOf: 查询 3 也命中 13路 / 23路 / 703路，等级是 contains', () {
      // 2026-11-16 语义变更（`docs/DATA-CONTRACT.md` §2.6.2）：不再「只留精确」，
      // 但这些线路必须排在 3路 之后。原 T3.1 要求「过滤后只剩 3路」已作废。
      final query = LineQuery.parse('3')!;
      expect(query.matchOf('13路'), LineMatch.contains);
      expect(query.matchOf('23路'), LineMatch.contains);
      expect(query.matchOf('703路'), LineMatch.contains);
    });

    test('matchOf: 查询 3 命中 33路，等级是 prefix（33 以 3 开头）', () {
      // 33 与 13 都是「含 3」，但 33 是**以 3 开头**：用户打 3 时 33路 比
      // 13路 更接近他的意图，所以它属于 prefix 而不是 contains。
      expect(LineQuery.parse('3')!.matchOf('33路'), LineMatch.prefix);
    });

    test('matchOf: 查询 3 命中 31路，等级是 prefix（以 3 开头但更长）', () {
      // prefix 与 contains 必须分开：用户打 3 时八成要 3路，31路 不该和
      // 13路 抢同一档 —— 前者毕竟是以 3 开头的。
      expect(LineQuery.parse('3')!.matchOf('31路'), LineMatch.prefix);
    });

    test('matchOf: 查询 3 对 2路 / 4路 返回 null（完全不相干，不展示）', () {
      expect(LineQuery.parse('3')!.matchOf('2路'), isNull);
      expect(LineQuery.parse('3')!.matchOf('4路'), isNull);
    });

    test('matchOf: 查询 3 命中 花溪13路（号码含 3），等级是 contains', () {
      // 原先这条是「必须判否」；现在它的号码 token 13 确实含 3，
      // 排到最后是合理的，用户搜 3 时看得到它比看不到更有用。
      expect(LineQuery.parse('3')!.matchOf('花溪13路'), LineMatch.contains);
    });

    test('matchOf: 查询 3 对没有数字的 G2(甜蜜社区专线二) 返回 null', () {
      // G2 的号码是 2，不含 3。
      expect(LineQuery.parse('3')!.matchOf('G2(甜蜜社区专线二)'), isNull);
    });

    test('matchOf: 查询 253 对 253路 与 253路大站快车 都是 exact（号码 token 相同）', () {
      // 两者号码 token 都是 253，等级只能一样；它们靠「名字字典序」稳定排序
      // （`253路` < `253路大站快车`）。给 253路大站快车 编一个 prefix 等级是
      // 错的：它以 253 开头但长度不等于 253，而 prefix 的定义是「号码更长」，
      // 这里的号码并没有更长 —— 更长的是名字。
      final query = LineQuery.parse('253')!;
      expect(query.matchOf('253路'), LineMatch.exact);
      expect(query.matchOf('253路大站快车'), LineMatch.exact);
    });

    test('matchOf: 查询 253 对 2530路 是 prefix（号码更长）', () {
      expect(LineQuery.parse('253')!.matchOf('2530路'), LineMatch.prefix);
    });

    test('matchOf: 查询 K3 大小写无关地命中 k3路', () {
      expect(LineQuery.parse('k3')!.matchOf('K3路'), LineMatch.exact);
      expect(LineQuery.parse('K3')!.matchOf('k3路'), LineMatch.exact);
    });

    test('matchOf: 查询 3 命中 K3路，等级是 contains（带字母的排最后）', () {
      // K3 的号码是 `K3`：与 `3` 不相等、也不以 `3` 开头，但它**含** 3。
      // 产品要求「带字母的线路排在纯数字的下面」（m03475），这靠同等级内的
      // `isPlainNumber` 比较实现（见 rank 组的用例），不需要为它单开一档。
      expect(LineQuery.parse('3')!.matchOf('K3路'), LineMatch.contains);
    });
  });

  group('LineQuery.matchOf（非数字型：名字子串，只有 name 一档）', () {
    test('matchOf: 查询 花溪 命中 花溪13路，等级 name', () {
      expect(LineQuery.parse('花溪')!.matchOf('花溪13路'), LineMatch.name);
      expect(LineQuery.parse('花溪13')!.matchOf('花溪13路'), LineMatch.name);
    });

    test('matchOf: 查询 环线 命中 1路环线', () {
      expect(LineQuery.parse('环线')!.matchOf('1路环线'), LineMatch.name);
    });

    test('matchOf: 非数字型也不做整体等号（1路区间 能被 区间 命中）', () {
      expect(LineQuery.parse('区间')!.matchOf('1路区间'), LineMatch.name);
    });

    test('matchOf: 不相关的中文查询返回 null', () {
      expect(LineQuery.parse('观山湖')!.matchOf('3路'), isNull);
    });
  });

  group('lineMatchesQuery（顶层便捷入口）', () {
    test('lineMatchesQuery: 空查询不匹配任何线路', () {
      expect(lineMatchesQuery('3路', ''), isFalse);
      expect(lineMatchesQuery('3路', '  '), isFalse);
    });

    test('lineMatchesQuery: 等价于「任一等级命中」', () {
      expect(lineMatchesQuery('3路', '3'), isTrue);
      // 13路 现在也算命中（contains 档），与 matchOf 保持一致。
      expect(lineMatchesQuery('13路', '3'), isTrue);
      expect(lineMatchesQuery('2路', '3'), isFalse);
    });
  });

  group('rankLineMatches（T3.1 规格例：排名而非过滤）', () {
    test('rank: 搜 3，[13路, 3路, 23路] 排成 [3路, 13路, 23路]', () {
      // 这是 2026-11-16 的核心验收：3路 一定在最上面，其它按号码升序跟在后面。
      final ranked = _rank(<String>['13路', '3路', '23路'], '3');
      expect(ranked, <String>['3路', '13路', '23路']);
    });

    test('rank: 纯数字线路排在带字母线路之前', () {
      // 3路 与 K3路 都是 exact，但用户打数字时纯数字线是更可能的意图。
      final ranked = _rank(<String>['K3路', '3路'], '3');
      expect(ranked, <String>['3路', 'K3路']);
    });

    test('rank: 同等级按号码数值升序，不按字典序', () {
      // 字典序会把 103路 排在 13路 前面（'1' 相同后比 '0' 与 '3'）。
      final ranked = _rank(<String>['103路', '13路', '23路'], '3');
      expect(ranked, <String>['13路', '23路', '103路']);
    });

    test('rank: prefix 排在 contains 之前', () {
      final ranked = _rank(<String>['13路', '31路'], '3');
      expect(ranked, <String>['31路', '13路']);
    });

    test('rank: 同号码不同形态按名字字典序，顺序稳定', () {
      final ranked = _rank(<String>['3路大站快车', '3路'], '3');
      expect(ranked, <String>['3路', '3路大站快车']);
    });

    test('rank: 上游顺序完全不影响结果', () {
      final ascending = _rank(<String>['3路', '13路', '23路'], '3');
      final shuffled = _rank(<String>['23路', '3路', '13路'], '3');
      expect(shuffled, ascending);
    });

    test('rank: 空查询返回空列表（不返回全部）', () {
      expect(_rank(<String>['3路', '13路'], ''), isEmpty);
    });

    test('rank: 无相关线路返回空列表', () {
      expect(_rank(<String>['2路', '4路'], '3'), isEmpty);
    });

    test('rank: 不改动入参列表', () {
      final input = <String>['23路', '3路'];
      _rank(input, '3');
      expect(input, <String>['23路', '3路']);
    });

    test('rank: 非数字型查询也能排名（全部 name 档，按名字字典序）', () {
      final ranked = _rank(<String>['花溪13路', '花溪快线'], '花溪');
      expect(ranked, <String>['花溪13路', '花溪快线']);
    });

    test('rank: 1路 与 11路 同时出现，1路 在前（原 T3.1 的「不误中」已改为排名）', () {
      final ranked = _rank(<String>['11路', '1路', '21路', '101路', 'K1路'], '1');
      expect(ranked, <String>['1路', '11路', '101路', '21路', 'K1路']);
    });

    test('rank: 搜 1路 与搜 1 得到同一顺序', () {
      final names = <String>['11路', '1路', '101路'];
      expect(_rank(names, '1路'), _rank(names, '1'));
    });
  });

  group('parseLineEntries（字段语义）', () {
    test('parseLineEntries: 吃 CMD=102 的 22 键形态', () {
      final entries = parseLineEntries(<Object?>[_line('3路')]);
      expect(entries.length, 1);
      expect(entries.single.name, '3路');
    });

    test('parseLineEntries: 吃 CMD=119 的 23 键形态（多 company）', () {
      final entries = parseLineEntries(<Object?>[_line('3路', company: '贵阳市公交')]);
      expect(entries.length, 1);
      expect(entries.single.name, '3路');
    });

    test('parseLineEntries: 同一 lineName 的两行归并成一个 LineEntry', () {
      final entries = parseLineEntries(<Object?>[
        _line('3路', upperOrDown: '1'),
        _line('3路', upperOrDown: '2'),
      ]);
      expect(entries.length, 1);
      expect(entries.single.directions, <Direction>[Direction.upper, Direction.down]);
    });

    test('parseLineEntries: 每个方向各记自己的终点站（`buslines[].to`）', () {
      // `DATA-CONTRACT.md` §2.6.3：`to` 属于方向，不属于线路。归并时若只留
      // 一个，两个方向会显示同一个终点，用户点哪个都不知道通向哪里。
      final entries = parseLineEntries(<Object?>[
        _line('修文1路', upperOrDown: '1', to: '新世纪实验学校'),
        _line('修文1路', upperOrDown: '2', to: '阳明牌坊'),
      ]);
      final LineEntry entry = entries.single;

      expect(entry.terminusOf(Direction.upper), '新世纪实验学校');
      expect(entry.terminusOf(Direction.down), '阳明牌坊');
    });

    test('parseLineEntries: `to` 缺失的方向不写终点，不借用另一方向的', () {
      final entries = parseLineEntries(<Object?>[
        _line('修文1路', upperOrDown: '1', to: '新世纪实验学校'),
        _line('修文1路', upperOrDown: '2', to: null),
      ]);
      final LineEntry entry = entries.single;

      expect(entry.terminusOf(Direction.upper), '新世纪实验学校');
      expect(entry.terminusOf(Direction.down), isNull);
    });

    test('parseLineEntries: `to` 是空串时同样当作缺失', () {
      final entry = parseLineEntries(<Object?>[_line('3路', to: '')]).single;
      expect(entry.terminusOf(Direction.upper), isNull);
    });

    test('parseLineEntries: 方向识别失败的行不记终点（方向都不知道，终点无从归属）', () {
      final entry = parseLineEntries(<Object?>[_line('3路', upperOrDown: null, to: '金阳客站')]).single;
      expect(entry.terminusNames, isEmpty);
    });

    test('parseLineEntries: directions 上行在前（与输入顺序无关）', () {
      final entries = parseLineEntries(<Object?>[
        _line('3路', upperOrDown: '2'),
        _line('3路', upperOrDown: '1'),
      ]);
      expect(entries.single.directions.first, Direction.upper);
    });

    test('parseLineEntries: 重复方向只留一个', () {
      final entries = parseLineEntries(<Object?>[
        _line('3路', upperOrDown: '1'),
        _line('3路', upperOrDown: '1'),
      ]);
      expect(entries.single.directions, <Direction>[Direction.upper]);
    });

    test('parseLineEntries: upperOrDown 缺失或无法识别时 directions 为空', () {
      final entries = parseLineEntries(<Object?>[
        _line('3路', upperOrDown: null),
        _line('13路', upperOrDown: '9'),
      ]);
      expect(entries[0].hasDirection, isFalse);
      expect(entries[1].hasDirection, isFalse);
    });

    test('parseLineEntries: 保留上游首次出现顺序，不做排序', () {
      final entries = parseLineEntries(<Object?>[_line('23路'), _line('3路'), _line('13路')]);
      expect(entries.map((LineEntry e) => e.name).toList(), <String>['23路', '3路', '13路']);
    });

    test('parseLineEntries: displayName 去「路」而 name 保留（请求要用原名）', () {
      final entry = parseLineEntries(<Object?>[_line('3路')]).single;
      expect(entry.name, '3路');
      expect(entry.displayName, '3');
    });

    test('parseLineEntries: 首末班两个字段都空 ⇒ firstLast 为 null（不拼空串）', () {
      final entry = parseLineEntries(<Object?>[_line('3路')]).single;
      expect(entry.route.firstLast, isNull);
    });

    test('parseLineEntries: 只给 beginTime 半个区间 ⇒ firstLast 为 null', () {
      final entry = parseLineEntries(<Object?>[_line('3路', beginTime: '06:20')]).single;
      expect(entry.route.firstLast, isNull);
    });

    test('parseLineEntries: 首末班齐备 ⇒ firstLast 为 beginTime-endTime', () {
      final entry = parseLineEntries(<Object?>[_line('3路', beginTime: '06:20', endTime: '23:00')])
          .single;
      expect(entry.route.firstLast, '06:20-23:00');
    });

    test('parseLineEntries: 没有 routeId ⇒ id 退回名字且 idIsFallback 为 true', () {
      final entry = parseLineEntries(<Object?>[_line('3路')]).single;
      expect(entry.route.id, '3路');
      expect(entry.route.idIsFallback, isTrue);
    });

    test('parseLineEntries: 有 routeId 就用它且 idIsFallback 为 false', () {
      final entry = parseLineEntries(<Object?>[_line('3路', routeId: 11)]).single;
      expect(entry.route.id, '11');
      expect(entry.route.idIsFallback, isFalse);
    });

    test('parseLineEntries: routeId 是字符串时同样当 id 用', () {
      // 上游在 CMD=103 里把 routeId 给成整数（DATA-CONTRACT §2.5 实测 int 11），
      // 但 buslines[] 的该字段从未实测到值。两种都收，才不至于换一种写法就退化成
      // idIsFallback（那会让按 id 去重与配色错位）。
      final entry = parseLineEntries(<Object?>[_line('3路', routeId: '11')]).single;
      expect(entry.route.id, '11');
      expect(entry.route.idIsFallback, isFalse);
    });

    test('parseLineEntries: routeId 是布尔等非字符串非整数 ⇒ 按缺失处理', () {
      final entry = parseLineEntries(<Object?>[_line('3路', routeId: true)]).single;
      expect(entry.route.id, '3路');
      expect(entry.route.idIsFallback, isTrue);
    });

    test('parseLineEntries: routeId 是空串时按缺失处理', () {
      final entry = parseLineEntries(<Object?>[_line('3路', routeId: '')]).single;
      expect(entry.route.id, '3路');
      expect(entry.route.idIsFallback, isTrue);
    });

    test('parseLineEntries: 空数组返回空列表（不是错误）', () {
      expect(parseLineEntries(const <Object?>[]), isEmpty);
    });

    test('parseLineEntries: buslines 不是数组 ⇒ 抛 Failure', () {
      final failure = _captureFailure(() => parseLineEntries(<String, Object?>{}));
      // 结构不可解析报 PARSE_*；UPSTREAM_* 是上游业务层说「不行」（docs/ERRORS.md §3.2/§3.3）。
      expect(failure.code, 'PARSE_TYPE_MISMATCH');
    });

    test('parseLineEntries: 元素不是对象 ⇒ 抛 Failure', () {
      final failure = _captureFailure(() => parseLineEntries(<Object?>['3路']));
      expect(failure.code, 'PARSE_TYPE_MISMATCH');
    });

    test('parseLineEntries: 缺 lineName ⇒ 抛 Failure 而不是跳过该行', () {
      final failure = _captureFailure(
        () => parseLineEntries(<Object?>[
          <String, Object?>{'upperOrDown': '1'},
        ]),
      );
      expect(failure.code, 'PARSE_MISSING_FIELD');
    });
  });

  group('真实 fixture：CMD=119 线路目录', () {
    test('fixture 119: 搜 3 时 3路 排第一，且后续条目号码都含 3', () {
      final json = _fixture('all_lines_index.json');
      final entries = parseLineEntries(json['buslines']);
      final ranked = rankLineMatches<LineEntry>(entries, '3', nameOf: (LineEntry e) => e.name);
      expect(ranked, isNotEmpty);
      expect(ranked.first.name, '3路');
      // 后面每一条都必须真的与 3 相关（号码 token 含 3）——排名不能顺手把
      // 不相干的线也放进来。
      for (final LineEntry entry in ranked.skip(1)) {
        expect(entry.name.contains('3'), isTrue, reason: '${entry.name} 与 3 无关');
      }
    });

    test('fixture 119: 搜 1 时 1路 排第一', () {
      final json = _fixture('all_lines_index.json');
      final entries = parseLineEntries(json['buslines']);
      final ranked = rankLineMatches<LineEntry>(entries, '1', nameOf: (LineEntry e) => e.name);
      expect(ranked.first.name, '1路');
    });

    test('fixture 119: 搜 3 的结果严格按等级与号码升序，不受上游顺序影响', () {
      final json = _fixture('all_lines_index.json');
      final entries = parseLineEntries(json['buslines']);
      final ranked = rankLineMatches<LineEntry>(entries, '3', nameOf: (LineEntry e) => e.name);
      final reversed = rankLineMatches<LineEntry>(
        entries.reversed.toList(),
        '3',
        nameOf: (LineEntry e) => e.name,
      );
      expect(
        ranked.map((LineEntry e) => e.name).toList(),
        reversed.map((LineEntry e) => e.name).toList(),
      );
    });

    test('fixture 119: 去重后的线路数远少于原始行数（一行一方向）', () {
      final json = _fixture('all_lines_index.json');
      final raw = json['buslines']! as List<Object?>;
      final entries = parseLineEntries(json['buslines']);
      expect(entries.length < raw.length, isTrue);
    });

    test('fixture 119: 全部 828 行都没有 routeId ⇒ 每条都 idIsFallback', () {
      final json = _fixture('all_lines_index.json');
      final entries = parseLineEntries(json['buslines']);
      expect(entries.every((LineEntry e) => e.route.idIsFallback), isTrue);
    });

    test('fixture 119: 首末班全空 ⇒ 每条 firstLast 都是 null', () {
      final json = _fixture('all_lines_index.json');
      final entries = parseLineEntries(json['buslines']);
      expect(entries.every((LineEntry e) => e.route.firstLast == null), isTrue);
    });
  });

  group('真实 fixture：CMD=102 线路搜索', () {
    test('fixture 102: 搜 3 时只有号码含 3 的线路入选，且 301路 排第一', () {
      final json = _fixture('line_search.json');
      final entries = parseLineEntries(json['buslines']);
      final ranked = rankLineMatches<LineEntry>(entries, '3', nameOf: (LineEntry e) => e.name);
      // 这份 fixture 是 KEYWORD=1 的响应：上游按子串给了 74 行，其中号码含 3
      // 的有 301/311/321/231/清镇31。它们全部落在 contains 档。
      expect(ranked, isNotEmpty);
      for (final LineEntry entry in ranked) {
        expect(entry.name.contains('3'), isTrue, reason: '${entry.name} 与 3 无关');
      }
      // 上游顺序里 301路 在前，排名后它仍在最前（prefix 档，号码 301）——
      // 说明排名确实按等级工作，而不是碰巧保留了上游顺序。
      expect(ranked.first.name, '301路');
      expect(LineQuery.parse('3')!.matchOf('301路'), LineMatch.prefix);
    });

    test('fixture 102: 搜 1路 时 1路 排第一（上游子串命中了全部 74 行）', () {
      final json = _fixture('line_search.json');
      final entries = parseLineEntries(json['buslines']);
      final ranked = rankLineMatches<LineEntry>(entries, '1路', nameOf: (LineEntry e) => e.name);
      expect(ranked.first.name, '1路');
      // 等级是分层的，所以号码不是全局升序：1路(exact) → 11路/101路(prefix)
      // → 41路/51路(contains)。断言只做**等级不倒退**这一条（等级是首要键），
      // 逐层内部的具体顺序由 `rank` 组的手工用例覆盖 —— 真实 fixture 里
      // 混着 `B1路`、`花溪11路1线` 这种号码 token 形态各异的条目，
      // 在这里复算一遍排序键等于把实现抄进测试。
      final LineQuery query = LineQuery.parse('1路')!;
      var previousLevelIndex = -1;
      for (final LineEntry entry in ranked) {
        final int levelIndex = query.matchOf(entry.name)!.index;
        expect(levelIndex, greaterThanOrEqualTo(previousLevelIndex), reason: entry.name);
        previousLevelIndex = levelIndex;
      }
    });

    test('fixture 102: 上游确实是包含匹配，过滤前有很多条名字含 1 的线路', () {
      final json = _fixture('line_search.json');
      final entries = parseLineEntries(json['buslines']);
      final containing = entries
          .where((LineEntry e) => e.name.contains('1'))
          .map((LineEntry e) => e.name)
          .toList();
      expect(containing.length > 1, isTrue);
    });
  });
}

/// 取一次同步 `throw` 出来的 [Failure]。
Failure _captureFailure(void Function() body) {
  try {
    body();
  } on Failure catch (failure) {
    return failure;
  }
  throw StateError('预期抛 Failure，但没有抛');
}
