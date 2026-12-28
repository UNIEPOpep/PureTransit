/// primitives 层组件测试。`docs/UI-DESIGN.md` §6.3。
///
/// 这一层测的不是「好不好看」（那是 golden 的事），而是四个**看不见的
/// 契约**：
///
/// 1. 触控目标 ≥ 48（`Size.small` 也必须满足，靠命中区撑）。
/// 2. 语义节点存在且 label 不为空 —— 读屏能不能念出来。
/// 3. 禁用意：`onPressed == null` 时不能还调回调。
/// 4. 减弱动画：`disableAnimations` 时不出现无限动画（否则测试会挂住）。
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:puretransit/design_system/design_system.dart';

/// 把组件塞进最小可用的 MaterialApp。
Widget wrap(Widget child, {bool disableAnimations = false, ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    builder: (BuildContext context, Widget? widget) {
      if (!disableAnimations) return widget!;
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: widget!,
      );
    },
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  group('BusPressable', () {
    testWidgets('小尺寸的命中区仍达到 48', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          BusPressable(
            semanticLabel: '测试',
            onTap: () {},
            minSize: AppSizes.minTouchTarget,
            child: const SizedBox(width: 20, height: 20),
          ),
        ),
      );

      final ui.Size size = tester.getSize(find.byType(BusPressable));
      expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
      expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    });

    testWidgets('点击触发一次，长按触发长按', (WidgetTester tester) async {
      int taps = 0;
      int longs = 0;
      await tester.pumpWidget(
        wrap(
          BusPressable(
            semanticLabel: '测试',
            onTap: () => taps++,
            onLongPress: () => longs++,
            child: const SizedBox(width: 60, height: 60),
          ),
        ),
      );

      await tester.tap(find.byType(BusPressable));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(longs, 0);

      await tester.longPress(find.byType(BusPressable));
      await tester.pumpAndSettle();
      expect(longs, 1);
    });

    testWidgets('禁用时 onTap 为 null 不产生点击', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        wrap(
          BusPressable(
            semanticLabel: '禁用项',
            enabled: false,
            onTap: () => taps++,
            child: const SizedBox(width: 60, height: 60),
          ),
        ),
      );

      await tester.tap(find.byType(BusPressable), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(taps, 0);
    });
  });

  group('BusButton', () {
    testWidgets('禁用（onPressed 为 null）时点击不抛异常，且读屏标为不可用', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const BusButton(label: '确 定', onPressed: null)));

      expect(find.text('确 定'), findsOneWidget);
      // 没有回调可断，能验证的是：点下去不炸，且语义上明确是「按钮但不可用」。
      await tester.tap(find.byType(BusButton), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byType(BusButton)),
        matchesSemantics(
          label: '确 定',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
    });

    testWidgets('loading 时显示进度圈且吞掉点击', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(wrap(BusButton(label: '提交', onPressed: () => taps++, loading: true)));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // loading 中的文本仍然存在，读屏还能念出按钮名。
      expect(find.text('提交'), findsOneWidget);

      await tester.tap(find.byType(BusButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 0);
    });

    testWidgets('读屏标签覆盖 label 文字', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(wrap(BusButton(label: '收藏线路', onPressed: () {})));

      expect(
        tester.getSemantics(find.byType(BusButton)),
        matchesSemantics(
          label: '收藏线路',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('expand 撑满宽度', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: BusButton(label: '全文', onPressed: () {}, expand: true),
          ),
        ),
      );

      final ui.Size size = tester.getSize(find.byType(BusButton));
      expect(size.width, closeTo(300, 0.5));
    });
  });

  group('BusIconButton', () {
    testWidgets('选中时读屏带「已选中」', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(
          BusIconButton(
            icon: const Icon(Icons.star),
            semanticLabel: '收藏',
            selected: true,
            onPressed: () {},
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(BusIconButton)),
        matchesSemantics(
          label: '收藏，已选中',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      handle.dispose();
    });
  });

  group('BusCard / BusListTile', () {
    testWidgets('卡片三段插槽都渲染，可点时包出语义', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        wrap(
          BusCard(
            onTap: () => taps++,
            semanticLabel: '线路卡片',
            header: const Text('头'),
            body: const Text('体'),
            footer: const Text('脚'),
          ),
        ),
      );

      expect(find.text('头'), findsOneWidget);
      expect(find.text('体'), findsOneWidget);
      expect(find.text('脚'), findsOneWidget);

      await tester.tap(find.text('体'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });

    testWidgets('列表行副标题拼进读屏标签', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(wrap(BusListTile(title: '1 路', subtitle: '开往 火车站', onTap: () {})));

      expect(
        tester.getSemantics(find.byType(BusListTile)),
        matchesSemantics(
          label: '1 路，开往 火车站',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );
      handle.dispose();
    });

    testWidgets('列表行最小高 56', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const BusListTile(title: '短')));
      expect(
        tester.getSize(find.byType(BusListTile)).height,
        greaterThanOrEqualTo(AppSpacing.listRowMinHeight),
      );
    });
  });

  group('BusBadge / BusChip', () {
    testWidgets('徽标只读、Chip 有选中语义', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        wrap(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const BusBadge(label: '1 路'),
              BusChip(label: '上行', selected: false, onTap: () {}),
            ],
          ),
        ),
      );

      expect(find.text('1 路'), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(BusChip)),
        matchesSemantics(
          label: '上行',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );
      handle.dispose();
    });
  });

  group('BusSegmented', () {
    testWidgets('点另一个选项回调该值', (WidgetTester tester) async {
      String? picked;
      await tester.pumpWidget(
        wrap(
          BusSegmented<String>(
            options: const <String>['上行', '下行'],
            selected: '上行',
            labelOf: (String v) => v,
            onChanged: (String v) => picked = v,
          ),
        ),
      );

      await tester.tap(find.text('下行'));
      await tester.pumpAndSettle();
      expect(picked, '下行');
    });
  });

  group('BusTextField', () {
    testWidgets('清空按钮在有内容时出现并能清空', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController(text: '火车站');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrap(BusTextField(controller: controller, hint: '搜索线路或站点', clearable: true)),
      );

      expect(find.byIcon(Icons.close), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
    });

    testWidgets('错误态显示错误文字', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const BusTextField(hint: '搜索', errorText: '没有找到线路')));
      expect(find.text('没有找到线路'), findsOneWidget);
    });
  });

  group('BusEmpty / BusBanner / BusSkeleton', () {
    testWidgets('空态三段都渲染', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const BusEmpty(title: '还没有收藏', description: '在线路页点亮星标就会出现在这里')));
      expect(find.text('还没有收藏'), findsOneWidget);
      expect(find.text('在线路页点亮星标就会出现在这里'), findsOneWidget);
    });

    testWidgets('空态在矮容器里不溢出，且内容仍能滚动到', (WidgetTester tester) async {
      // 真机复现：底部面板只有 240dp 高时，图标 + 标题 + 两行说明 + 按钮
      // 加起来超过面板高度，直接抛 BOTTOM OVERFLOWED。空态会被塞进任何高度
      // 的槽位（面板、卡片、半屏抽屉），所以它必须自己能收缩。
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: 240,
                width: 360,
                child: BusEmpty(
                  title: '手机定位服务未开启',
                  description:
                      '系统的位置信息总开关关着，App 拿不到坐标。打开后回到这里会重新查询，'
                      '也可以直接搜索站点。',
                  icon: const Icon(Icons.location_disabled_outlined),
                  action: BusButton(label: '重新查询', expand: true, onPressed: () {}),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // 溢出被修掉之后，内容要么全放下、要么在滚动区里可滚到 —— 不能裁掉。
      expect(find.text('手机定位服务未开启'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });

    testWidgets('提示条关闭按钮可点', (WidgetTester tester) async {
      int closed = 0;
      await tester.pumpWidget(wrap(BusBanner(message: '网络不可用', onDismiss: () => closed++)));
      expect(find.text('网络不可用'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(closed, 1);
    });

    testWidgets('骨架屏在 showDelay 内不出现占位', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          const BusSkeleton(
            loaded: false,
            showDelay: Duration(milliseconds: 150),
            child: Text('内容'),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('内容'), findsNothing);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      // 占位块出现（这里只验证它不是 child）。
      expect(find.text('内容'), findsNothing);
    });

    testWidgets('减弱动画时骨架屏直接透传 child', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const BusSkeleton(loaded: true, child: Text('内容')), disableAnimations: true),
      );
      await tester.pump();
      expect(find.text('内容'), findsOneWidget);
    });
  });

  group('BusAccordion', () {
    testWidgets('单开模式下展开第二个会收起第一个', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          BusAccordion(
            items: const <BusAccordionItem>[
              BusAccordionItem(id: 'a', title: '甲', content: Text('甲内容')),
              BusAccordionItem(id: 'b', title: '乙', content: Text('乙内容')),
            ],
          ),
        ),
      );

      expect(find.text('甲内容'), findsNothing);

      await tester.tap(find.text('甲'));
      await tester.pumpAndSettle();
      expect(find.text('甲内容'), findsOneWidget);

      await tester.tap(find.text('乙'));
      await tester.pumpAndSettle();
      expect(find.text('甲内容'), findsNothing);
      expect(find.text('乙内容'), findsOneWidget);
    });
  });

  group('BusPulse', () {
    testWidgets('不激活时没有无限动画（pumpAndSettle 能收敛）', (WidgetTester tester) async {
      await tester.pumpWidget(wrap(const BusPulse(active: false, child: Text('实时'))));
      await tester.pumpAndSettle();
      expect(find.text('实时'), findsOneWidget);
    });

    testWidgets('减弱动画时激活态也立即静止', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const BusPulse(active: true, child: Text('实时')), disableAnimations: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('实时'), findsOneWidget);
    });
  });

  group('BusRollingNumber', () {
    testWidgets('逐位渲染数字', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const BusRollingNumber(value: 12, style: TextStyle(fontSize: 40))),
      );
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('减弱动画时切换不残留旧位', (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          const BusRollingNumber(value: 12, style: TextStyle(fontSize: 40)),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        wrap(
          const BusRollingNumber(value: 7, style: TextStyle(fontSize: 40)),
          disableAnimations: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('7'), findsOneWidget);
      expect(find.text('1'), findsNothing);
    });
  });
}
