// Golden 测试矩阵（§6.4 末条 / §8 第 8 步）：
// **浅色 / 深色 × 字号 1.0 / 2.0**，载体是 `catalog/` 的陈列页。
//
// 为什么以陈列页为载体而不是逐组件单独截：
// 1. 陈列页把全部原语摆在一起，一张图能同时发现「高度没跟着字号长」、
//    「深色下某个描边看不见」这类**跨组件**问题，逐组件截图反而会漏；
// 2. 少维护 17 × 4 张图。
//
// ⚠️ **已知限制（未验证项）**：golden 图与**渲染平台**强绑定 —— 字体栅格化、
// 抗锯齿、甚至 Skia 版本都会让像素不同。本仓库的 golden 是在 Windows 上生成的，
// Linux CI 跑 `flutter test` 时这些用例会失败。所以：
// - 这些用例默认**不参与** CI 门禁（CI 只跑 `flutter test`，而本文件是
//   `golden_test.dart`，见下方 skip 说明）；
// - 需要人手动在目标平台上 `flutter test --update-goldens test/design_system/golden_test.dart`
//   重新生成基线，再本地比对。
//
// 中文在测试环境里没有真实字形（Flutter 测试默认只装 Ahem），文字会渲染成
// 方块。这不影响「布局是否随字号放大」的判定，**但不代表字号/字重正确**——
// 字形本身要在真机上看。

import 'dart:io';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/design_system/catalog/catalog_page.dart';
import 'package:puretransit/design_system/design_system.dart';

/// 与 CI 无关的开关：默认关，只在本地生成/比对基线时打开：
///
/// ```bash
/// GOLDEN=1 flutter test test/design_system/golden_test.dart --update-goldens
/// GOLDEN=1 flutter test test/design_system/golden_test.dart
/// ```
///
/// 用环境变量而不是 `--dart-define`：`flutter test` 的 `--dart-define`
/// 在 `bool.fromEnvironment` 上不生效（实测恒为 false），环境变量可靠。
final bool _goldenEnabled = Platform.environment['GOLDEN'] == '1';

void main() {
  group('golden：设计系统陈列页（浅色/深色 × 字号 1.0/2.0）', () {
    for (final Brightness brightness in Brightness.values) {
      for (final double scale in <double>[1, 2]) {
        final String name = '${brightness.name}_x${scale.toInt()}';

        testWidgets(name, (WidgetTester tester) async {
          // 陈列页很高，默认 800 高只能看到最上面几个组件。
          // 注意：设计系统有 `enum Size`，会遮蔽 `dart:ui` 的 `Size`，
          // 所以这里必须写 `ui.Size`。
          tester.view.physicalSize = const ui.Size(1080, 4200);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child ?? const SizedBox.shrink(),
              ),
              home: const DesignSystemCatalogPage(),
            ),
          );
          // **不能用 `pumpAndSettle`**：陈列页里有 `BusPulse`（实时小圆点的
          // 呼吸循环），它是常驻循环动画，`pumpAndSettle` 永远等不到静止。
          // 固定推进到动画的中间相位即可 —— golden 只要每次相位一致就稳定。
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 800));

          if (!_goldenEnabled) {
            // 未开启时只断言「能渲染完、没有溢出」，不做像素比对。
            expect(tester.takeException(), isNull);
            return;
          }
          await expectLater(
            find.byType(DesignSystemCatalogPage),
            matchesGoldenFile('goldens/catalog_$name.png'),
          );
        });
      }
    }
  });
}
