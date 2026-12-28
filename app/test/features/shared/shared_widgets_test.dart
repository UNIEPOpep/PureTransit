/// features/shared 的组件测试。`docs/UI-DESIGN.md` §6.4。
///
/// 这层的组件都「只接收显示模型」，所以测试不需要构造 domain 实体，也不必
/// 起上游 fixture。测三件事：
///
/// 1. 不许伪造：没选候车站时必须出提示语，不能画成两个「暂无预测」。
/// 2. 空间账：缺失字段（`stopsAway == null`、`busNumber == null`）不得渲染
///    空占位，也不得留下 `-- 站` 这种假值（R2）。
/// 3. 语义：关键信息必须能被读屏当成一整句念出来，而不是逐字逐个符号念。
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/design_system/design_system.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/features/shared/eta/eta_formatter.dart';
import 'package:puretransit/features/shared/eta/eta_display.dart';
import 'package:puretransit/features/shared/eta/eta_pair_card.dart';
import 'package:puretransit/features/shared/failure/failure_presenter.dart';
import 'package:puretransit/features/shared/failure/failure_view.dart';
import 'package:puretransit/features/shared/freshness/freshness_policy.dart';
import 'package:puretransit/features/shared/freshness/freshness_pill.dart';
import 'package:puretransit/features/shared/route/route_badge.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/core/error/error_codes.dart';

Widget wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );
}

/// 造一条可用的估计：3 分钟（p50）、4–8 分钟区间、高置信度。
ArrivalEstimate estimate({
  Duration p10 = const Duration(minutes: 4),
  Duration p50 = const Duration(minutes: 6),
  Duration p90 = const Duration(minutes: 8),
  Confidence confidence = Confidence.high,
  int? stopsAway = 3,
  String? busNumber = '贵A1234',
}) {
  return ArrivalEstimate(
    p10: p10,
    p50: p50,
    p90: p90,
    confidence: confidence,
    basis: EtaBasis.upstreamPoint,
    sampleSize: 4,
    computedAt: DateTime(2026, 12, 3, 10),
    stopsAway: stopsAway,
    busNumber: busNumber,
  );
}

void main() {
  group('EtaDisplay 大字不截断', () {
    // 真机现场（2026-12-11 19:00，248路详情页）：双班卡左列显示成
    // 「约 1 分…」、右列「约 12 …」。`etaHero` 是 40sp，半屏宽放不下
    // 六七个字符的主文案，`maxLines:1 + ellipsis` 把分钟数砍掉一半 ——
    // 用户看到的是一句不成立的数字。这里锁死：长主文案必须完整渲染，
    // 允许等比缩小，但不许出现省略号。
    testWidgets('窄列里的长主文案不出现省略号（等比缩小而非截断）', (WidgetTester tester) async {
      const EtaUnitDisplay display = EtaUnitDisplay(
        headline: '约 12 分钟',
        note: '估算，样本不足',
        tone: EtaTone.neutral,
        stopsText: '5 站',
        distanceText: '3.8 公里',
        busNumber: null,
        semanticLabel: '再下一班，距本站 5 站，预计约 12 分钟',
      );
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            // 半屏再减掉列间距，比真机双班卡每列更窄，故意加压。
            width: 150,
            child: const EtaDisplay(display: display, size: EtaDisplaySize.hero),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // `find.text` 认的是 Text 的 data（永远是完整串），截断发生在渲染层，
      // 所以只能问 RenderParagraph 有没有被 maxLines 截掉。
      final RenderParagraph para = tester.renderObject<RenderParagraph>(find.text('约 12 分钟'));
      expect(para.didExceedMaxLines, isFalse, reason: '大字被 maxLines 截断了 —— 用户会看到「约 12 …」这种半截结论');
      expect(tester.takeException(), isNull);
    });

    testWidgets('双班卡两列各放一条长主文案都不截断', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          const EtaPairCard(
            model: EtaPairColumns(
              first: EtaUnitDisplay(
                headline: '约 1 分钟',
                note: '估算，样本不足',
                tone: EtaTone.imminent,
                stopsText: '1 站',
                distanceText: '250 米',
                busNumber: null,
                semanticLabel: '下一班，距本站 1 站，预计约 1 分钟',
              ),
              second: EtaUnitDisplay(
                headline: '约 12 分钟',
                note: '估算，样本不足',
                tone: EtaTone.neutral,
                stopsText: '5 站',
                distanceText: '3.8 公里',
                busNumber: null,
                semanticLabel: '再下一班，距本站 5 站，预计约 12 分钟',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 2026-12-13 起双班卡的分钟数不再用 `etaHero`，改成与距离拼成一行
      // 常规字（`约 1 分钟 · 250 米`），所以断言的是拼接后的那一行。
      for (final String label in <String>['约 1 分钟 · 250 米', '约 12 分钟 · 3.8 公里']) {
        expect(find.text(label), findsOneWidget, reason: '$label 应完整出现在一列里');
        final RenderParagraph para = tester.renderObject<RenderParagraph>(find.text(label));
        expect(para.didExceedMaxLines, isFalse, reason: '$label 被截断了');
      }
      // 站数是每列的第一行，比分钟更重（掌上公交的分法）。
      expect(find.text('1 站'), findsOneWidget);
      expect(find.text('5 站'), findsOneWidget);
    });
  });

  group('EtaDisplay', () {
    testWidgets('hero 档渲染分钟数', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(EtaDisplay(display: formatEtaUnit(estimate()))));
      expect(find.text('6 分钟'), findsOneWidget);
    });

    testWidgets('medium 置信度在 hero 档显示区间', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          EtaDisplay(
            display: formatEtaUnit(
              estimate(
                p10: const Duration(minutes: 4),
                p50: const Duration(minutes: 6),
                p90: const Duration(minutes: 8),
                confidence: Confidence.medium,
              ),
            ),
          ),
        ),
      );
      // 文档 §3.2 的 medium 文案是「6 分钟（4–8）」整句，不是把区间拆到另一处。
      expect(find.text('6 分钟（4–8）'), findsOneWidget);
    });

    testWidgets('只给读屏一整句话（子节点语义被排除）', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(wrap(EtaDisplay(display: formatEtaUnit(estimate()))));

      // 文案节点因为 excludeSemantics 不单独成为语义节点；
      // 只有外层那句完整的话在。
      expect(find.bySemanticsLabel('下一班，车辆贵A1234，距本站 3 站，预计 6 分钟'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('stopsAway 为 null 时 meta 行不留空占位', (WidgetTester tester) async {
      final EtaUnitDisplay display = formatEtaUnit(estimate(stopsAway: null, busNumber: null));
      await tester.pumpWidget(wrap(EtaMetaLine(display: display)));
      // SizedBox.shrink 意味着没有任何 Text 子节点。
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('已到站写「已到站」而不是 0 站', (WidgetTester tester) async {
      final EtaUnitDisplay display = formatEtaUnit(estimate(stopsAway: 0));
      await tester.pumpWidget(wrap(EtaMetaLine(display: display)));
      expect(find.text('已到站'), findsOneWidget);
      expect(find.textContaining('0 站'), findsNothing);
    });

    testWidgets('窄列里车号与「样本不足」徽标同排时车号不被截断', (WidgetTester tester) async {
      // 真机现场（2026-12-11 19:21，248路详情页）：双班卡每列只有半屏宽，
      // 车号 `004657` 被 Row+Flexible+ellipsis 压成 `0…`。车号是识别这辆
      // 车的唯一依据，截断后毫无意义（`docs/DATA-CONTRACT.md` §127）。
      final EtaUnitDisplay display = formatEtaUnit(
        estimate(confidence: Confidence.low, busNumber: '004657'),
      );
      await tester.pumpWidget(wrap(SizedBox(width: 150, child: EtaMetaLine(display: display))));
      await tester.pumpAndSettle();
      final Finder bus = find.text('004657');
      expect(bus, findsOneWidget);
      final RenderParagraph para = tester.renderObject<RenderParagraph>(bus);
      expect(para.didExceedMaxLines, isFalse, reason: '车号被截成了 0… 这类半截值');
      expect(tester.takeException(), isNull);
    });

    testWidgets('busNumber 为 null 时不渲染车号', (WidgetTester tester) async {
      final EtaUnitDisplay display = formatEtaUnit(estimate(busNumber: null));
      await tester.pumpWidget(wrap(EtaMetaLine(display: display)));
      expect(find.textContaining('贵A'), findsNothing);
    });
  });

  group('EtaPairCard', () {
    testWidgets('两列都在时不给「下一班」标题，靠左右位置区分先后', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          EtaPairCard(
            model: EtaPairColumns(
              first: formatEtaUnit(estimate()),
              second: formatEtaUnit(
                estimate(
                  p10: const Duration(minutes: 10),
                  p50: const Duration(minutes: 12),
                  p90: const Duration(minutes: 15),
                  stopsAway: 6,
                ),
              ),
            ),
          ),
        ),
      );
      // 用户 2026-12-13：「学掌上公交」——掌上公交两列都不写「下一班」，
      // 左右位置本身就说明先后，标题只是把同一句话说两遍还各占一行。
      expect(find.text('下一班'), findsNothing);
      expect(find.text('再下一班'), findsNothing);
      expect(find.textContaining('6 分钟'), findsOneWidget);
      expect(find.textContaining('12 分钟'), findsOneWidget);
    });

    testWidgets('只有一班时不画空的第二列', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(EtaPairCard(model: EtaPairColumns(first: formatEtaUnit(estimate())))),
      );
      expect(find.text('下一班'), findsNothing);
      expect(find.text('再下一班'), findsNothing);
      // 只一班时右半是空的：不画占位框，也不重复第一列。
      expect(find.textContaining('6 分钟'), findsOneWidget);
    });

    testWidgets('未配置状态只出提示语，不伪造双班 ETA', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const EtaPairCard(model: EtaPairNotConfigured(message: '点击选择方向/候车站'))),
      );
      expect(find.text('点击选择方向/候车站'), findsOneWidget);
      // 关键断言：不得出现任何分钟文案或「暂无预测」占位。
      expect(find.textContaining('分钟'), findsNothing);
      expect(find.text('暂无预测'), findsNothing);
    });

    testWidgets('加载态只出现一次', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const EtaPairCard(model: EtaPairLoading())));
      expect(find.text('正在获取'), findsOneWidget);
    });
  });

  group('FreshnessPill', () {
    testWidgets('新鲜时不占位', (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 3, 10, 0, 10);
      await tester.pumpWidget(
        wrap(
          FreshnessPill(
            computedAt: now.subtract(const Duration(seconds: 10)),
            now: now,
            policy: FreshnessPolicy.realtime,
          ),
        ),
      );
      expect(find.byType(BusBadge), findsNothing);
    });

    testWidgets('陈旧时显示数据时间', (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 3, 10, 0, 0);
      await tester.pumpWidget(
        wrap(
          FreshnessPill(
            computedAt: now.subtract(const Duration(minutes: 3)),
            now: now,
            policy: FreshnessPolicy.realtime,
          ),
        ),
      );
      expect(find.text('3 分钟前'), findsOneWidget);
    });

    testWidgets('刷新失败时文案带失败字样', (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 3, 10, 0, 0);
      await tester.pumpWidget(
        wrap(
          FreshnessPill(
            computedAt: now.subtract(const Duration(minutes: 2)),
            now: now,
            refreshFailed: true,
          ),
        ),
      );
      expect(find.textContaining('刷新失败'), findsOneWidget);
    });
  });

  group('FailureView', () {
    Failure failureOf(ErrorSpec spec) => Failure.of(spec);

    testWidgets('有旧数据时走 pill 档，仍显示旧值提示', (WidgetTester tester) async {
      final FailurePresentation presentation = presentFailure(
        failureOf(ErrorCodes.netTimeout),
        hasCachedData: true,
      );
      await tester.pumpWidget(wrap(FailureView(presentation: presentation)));
      expect(find.textContaining('刷新失败'), findsOneWidget);
    });

    testWidgets('无旧数据 + warning 走 banner', (WidgetTester tester) async {
      final FailurePresentation presentation = presentFailure(
        failureOf(ErrorCodes.netTimeout),
        hasCachedData: false,
      );
      await tester.pumpWidget(wrap(FailureView(presentation: presentation)));
      expect(find.byType(BusBanner), findsOneWidget);
    });

    testWidgets('无旧数据 + error 走整页阻断', (WidgetTester tester) async {
      final FailurePresentation presentation = presentFailure(
        failureOf(ErrorCodes.netDns),
        hasCachedData: false,
      );
      await tester.pumpWidget(wrap(FailureView(presentation: presentation)));
      expect(find.byType(BusEmpty), findsOneWidget);
    });

    testWidgets('不可重试的错误不画重试按钮', (WidgetTester tester) async {
      final FailurePresentation presentation = presentFailure(
        failureOf(ErrorCodes.netTls), // retryable: false
        hasCachedData: false,
      );
      await tester.pumpWidget(wrap(FailureView(presentation: presentation, onRetry: () {})));
      expect(find.text('重试'), findsNothing);
    });

    testWidgets('可重试且给了回调才画重试按钮', (WidgetTester tester) async {
      final FailurePresentation presentation = presentFailure(
        failureOf(ErrorCodes.netDns),
        hasCachedData: false,
      );
      int taps = 0;
      await tester.pumpWidget(wrap(FailureView(presentation: presentation, onRetry: () => taps++)));
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('RouteBadge', () {
    testWidgets('显示线路名并给读屏一句话', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(wrap(const RouteBadge(routeName: '1路')));
      expect(find.text('1路'), findsOneWidget);
      expect(find.bySemanticsLabel('线路 1路'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('紧凑档与普通档高度不同', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const RouteBadge(routeName: '1路')));
      final ui.Size normal = tester.getSize(find.byType(Container).first);
      await tester.pumpWidget(wrap(const RouteBadge(routeName: '1路', compact: true)));
      final ui.Size compact = tester.getSize(find.byType(Container).first);
      expect(compact.height, lessThan(normal.height));
    });
  });
}
