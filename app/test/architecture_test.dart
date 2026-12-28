/// 设计系统依赖规则测试。`docs/UI-DESIGN.md` §6.2。
///
/// CI 里已有一份 `layering` job 用 grep 检查 `domain` / `features` / `core`，
/// 但那份检查**管不到设计系统内部的四层顺序**，也管不到「tokens 以外不许
/// 出现硬编码颜色」。这两类错误正是最容易悄悄发生的：随手写个
/// `Color(0xFF123456)` 不会有任何编译错误，直到换主题时才发现有一处不跟。
///
/// 本测试直接扫源文件文本（不用 analyzer 包），因为要证明的是「这些字面量
/// 没出现在错误的位置」，字符串匹配就够，而且不引入新依赖。
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 仓库根：从测试文件出发向上两级（`app/test` → `app` → 仓库根）。
final Directory _repoRoot = Directory.current;

/// `app/lib` 根。
Directory get _libRoot => Directory('${_repoRoot.path}/lib');

/// 递归收集 `lib/` 下所有 `.dart` 文件（相对 `lib/` 的 POSIX 路径）。
List<String> _allDartFiles() {
  final List<String> result = <String>[];
  for (final FileSystemEntity entity in _libRoot.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    if (!entity.path.endsWith('.dart')) continue;
    final String relative = entity.path.substring(_libRoot.path.length + 1).replaceAll(r'\', '/');
    result.add(relative);
  }
  result.sort();
  return result;
}

/// 读一个相对 `lib/` 的文件。
String _read(String relativePath) => File('${_libRoot.path}/$relativePath').readAsStringSync();

/// 取出一个文件里所有 import 的目标（`package:...` 或相对路径原文）。
List<String> _importsOf(String relativePath) {
  final RegExp pattern = RegExp(r'''^\s*import\s+'([^']+)';''', multiLine: true);
  return pattern
      .allMatches(_read(relativePath))
      .map((RegExpMatch m) => m.group(1)!)
      .toList(growable: false);
}

/// 一个文件的 import 里，属于本包 `lib/` 内部的那些，统一改写成相对 `lib/`
/// 的路径，方便按目录前缀判断。
List<String> _internalImportsOf(String relativePath) {
  final List<String> result = <String>[];
  for (final String target in _importsOf(relativePath)) {
    if (target.startsWith('package:puretransit/')) {
      result.add(target.substring('package:puretransit/'.length));
      continue;
    }
    if (target.startsWith('package:') || target.startsWith('dart:')) {
      continue;
    }
    // 相对路径：从当前文件所在目录解析并归一化。
    final List<String> baseParts = relativePath.split('/')..removeLast();
    for (final String part in target.split('/')) {
      if (part == '.' || part.isEmpty) continue;
      if (part == '..') {
        if (baseParts.isNotEmpty) baseParts.removeLast();
        continue;
      }
      baseParts.add(part);
    }
    result.add(baseParts.join('/'));
  }
  return result;
}

/// 判定某个文件是否属于设计系统的某一层。
bool _inLayer(String path, String layer) => path.startsWith('design_system/$layer/');

void main() {
  final List<String> files = _allDartFiles();

  group('§6.2 规则 1：design_system 四层单向依赖', () {
    // 每层允许 import 的层（含自身）。
    const Map<String, Set<String>> allowed = <String, Set<String>>{
      'tokens': <String>{'tokens'},
      'theme': <String>{'tokens', 'theme'},
      'foundation': <String>{'tokens', 'theme', 'foundation'},
      'primitives': <String>{'tokens', 'theme', 'foundation', 'primitives'},
    };

    test('tokens 不依赖 theme / foundation / primitives', () {
      final List<String> violations = <String>[];
      for (final String file in files.where((String f) => _inLayer(f, 'tokens'))) {
        for (final String imported in _internalImportsOf(file)) {
          if (!imported.startsWith('design_system/')) continue;
          final String layer = imported.split('/')[1];
          if (!<String>{'tokens'}.contains(layer)) {
            violations.add('$file → $imported');
          }
        }
      }
      expect(violations, isEmpty, reason: 'tokens 层只能依赖 tokens/');
    });

    for (final MapEntry<String, Set<String>> entry in allowed.entries) {
      final String layer = entry.key;
      final Set<String> permit = entry.value;

      test('$layer 只依赖 ${permit.join(' / ')}', () {
        final List<String> violations = <String>[];
        for (final String file in files.where((String f) => _inLayer(f, layer))) {
          for (final String imported in _internalImportsOf(file)) {
            if (!imported.startsWith('design_system/')) continue;
            final List<String> parts = imported.split('/');
            // `design_system/design_system.dart` 是 barrel，任意层都可以引用。
            if (parts.length < 3) continue;
            final String targetLayer = parts[1];
            if (!permit.contains(targetLayer)) {
              violations.add('$file → $imported');
            }
          }
        }
        expect(violations, isEmpty, reason: '$layer 层越级依赖');
      });
    }
  });

  group('§6.2 规则 2：primitives 不依赖 domain / features', () {
    test('没有任何 primitives 文件 import domain 或 features', () {
      final List<String> violations = <String>[];
      for (final String file in files.where((String f) => _inLayer(f, 'primitives'))) {
        for (final String imported in _internalImportsOf(file)) {
          if (imported.startsWith('domain/') || imported.startsWith('features/')) {
            violations.add('$file → $imported');
          }
        }
      }
      expect(violations, isEmpty);
    });
  });

  group('§6.2 规则 3：feature 之间互不 import', () {
    /// 存量跨 feature 引用。
    ///
    /// 这些是设计系统落地**之前**的页面结构：`app_root` 直接拼装地图页，
    /// 地图页里内联了收藏与搜索。§8 第 5–7 步会把它拆成
    /// `features/{map,favorites,search,shared}` 各自独立、由 `app/` 的
    /// 路由表组装。在那之前，这里显式列出**确切的单条依赖**并钉住数量，
    /// 而不是放宽整条规则 —— 放宽了整个规则就再也拦不住新违规。
    const Map<String, int> legacyCrossFeature = <String, int>{
      // 1 条来自 `../map/map_page.dart`，2 条来自 `../route_detail/`
      // （`route_detail_page.dart` 与 `route_detail_target.dart`），
      // 2 条来自 `../settings/`（`settings_page.dart` 与
      // `theme_mode_controller.dart` —— 主题要同时被设置页修改、被组合根
      // 喂给 `MaterialApp.themeMode`，拆开就没有唯一持有者）。
      //
      // 组合根**必须**能 import 它要拼装的页面，否则没有任何地方能建路由表
      // —— 这是 `features/app/` 存在的理由（`docs/ARCHITECTURE.md` §2.4）。
      // 仍然钉死确切数字而不是豁免整个目录：第 7 步后续每接一个页面都要
      // 在这里 +1 并写清是哪条 import，新增的旁路依赖就藏不住。
      // 13 = map 1 + route_detail 2 + settings 3（`settings_page.dart`、
      //      `theme_mode_controller.dart`、`dark_map_filter_controller.dart`
      //      —— 深色地图方式要同时被设置页修改、被组合根喂给地图滤镜）+
      //      compare 1 + home 1 + stop_detail 3（页面 + 控制器里的
      //      `StopDetailLine` + 站点详情页构造所需的 `StopDetailTarget`）+
      //      search 1（搜索页）+ route_insights 1（分析页）+
      //      stats 1（统计页，T5.3 —— 统计页由 `/stats` 路由渲染，组合根
      //      必须能把 `StatsDao` 与终点站索引喂给它）
      // 14 → 15：多出的是 `features/route_detail/route_map_page.dart`
      // —— 地图视图成为 `/route/:id/map` 的独立页后，组合根要能把
      // `CatalogDao.loadPolyline` 与候车站序号喂给它。原先它是同一条
      // 路由里的 `?view=map` 分支，不需要额外 import。
      // 15 → 16：多出的是 `features/favorites/favorites_controller.dart`
      // —— 线路详情页右上角的收藏星标要读收藏表、写收藏表（用户 2026-12-15
      // 第 1 条：线路页没有收藏入口）。收藏控制器由组合根唯一持有，页面只拿
      // `onToggleFavorite` / `isFavorite` 回调，不自己 import 它。
      // 16 → 17：多出的是 `features/compare/compare_map_page.dart` ——
      // 第 ③ 条「我要求的地图对比呢」的对比地图页由组合根构造（线路、折线
      // 加载器、车辆 fetcher、三个跳转回调都只有组合根知道）。
      // 17 → 18：多出 `../settings/pack_update_controller.dart`（ADR-0013
      // 阶段二）：离线包更新控制器只在组合根持有（与主题、深色地图同一理由），
      // 通过回调挂到 `settings_page.dart` 上。
      'features/app/app_root.dart': 18,
      // map_page 6 → 7：多出的是 `features/home/home_search_capsule.dart`
      // —— 首页的搜索胶囊由地图页渲染（地图页就是首页，§2.1），胶囊本身
      // 属于 home 特性。不为这一条把胶囊搬进 `shared/`：它不是通用组件，
      // 只有首页用（`map_page_search_entry_test.dart` 钉着它的入口语义）。
      // 7 → 8：多出的是 `features/favorites/favorites_sort_hint.dart`
      // —— 收藏排序的一次性提示状态由地图页（首页）持有并传给收藏面板。
      'features/map/map_page.dart': 8,
      // 4 = compare 1 + favorites 3（控制器、一次性提示控制器、收藏视图）：
      // 收藏标签的长按操作表要读「提示是否已关」，所以面板要认得提示控制器。
      'features/home/home_panel.dart': 4,
      // 1 = favorites（`favorites_controller.dart`）：首屏要读收藏的
      // `FavoriteEtaState` 才能写出「下一班多久」。不是新增的旁路 ——
      // 面板（`home_panel.dart`）本来就 import 同一个控制器，只是首屏
      // 把「行」的排布拆到了新文件里。
      'features/home/favorite_feed_tile.dart': 1,
      // 1 = favorites（同上，`_FavoritesSection` 的 AnimatedBuilder 读
      // 同一个控制器）。
      // 2 = favorites 1 + compare 1（`compare_controller.dart`）：首页信息流
      // 要画「对比 N/5」段（用户 2026-12-14 第 3、6 条：站点详情勾完
      // 「在地图上对比（n）」会 go('/?tab=compare')，而 HomeFeed 原本忽略
      // HomeTab，点完只是回到一个看不出变化的首页）。对比段直接复用
      // `CompareTab`，控制器类型必须出现在 HomeFeed 的参数里。
      'features/home/home_feed.dart': 2,
    };

    /// 存量 `features/` 对 `composition/` 的引用。同样由第 5–7 步消化。
    const Map<String, int> legacyFeatureToComposition = <String, int>{
      'features/app/app_root.dart': 1,
    };

    test('跨 feature 违规数不得超过存量基线（只许减不许增）', () {
      final Map<String, int> actual = <String, int>{};
      final RegExp featurePath = RegExp(r'^features/([^/]+)/');

      for (final String file in files) {
        final RegExpMatch? own = featurePath.firstMatch(file);
        if (own == null) continue;
        final String owner = own.group(1)!;
        if (owner == 'shared') continue;
        int count = 0;
        for (final String imported in _internalImportsOf(file)) {
          final RegExpMatch? target = featurePath.firstMatch(imported);
          if (target == null) continue;
          final String targetOwner = target.group(1)!;
          if (targetOwner == owner || targetOwner == 'shared') continue;
          count++;
        }
        if (count > 0) actual[file] = count;
      }

      final List<String> regressions = <String>[];
      for (final MapEntry<String, int> entry in actual.entries) {
        final int baseline = legacyCrossFeature[entry.key] ?? 0;
        if (entry.value > baseline) {
          regressions.add('${entry.key}: 基线 $baseline → 现在 ${entry.value}');
        }
      }
      expect(regressions, isEmpty, reason: '新的跨 feature 引用一律不允许');
    });

    test('features 只依赖 domain 与 design_system（不含 data / core 之外的上层）', () {
      final List<String> violations = <String>[];
      const Set<String> permittedTopLevel = <String>{
        'domain',
        'design_system',
        'features',
        'core',
        // 存量：`features/app/` 在 `app/` 目录出现之前承担了组装职责。
        // 第 6 步引入 `lib/app/` 后这里应收回。
        'composition',
        // `router/` 是第 6 步新建的路由层（`docs/ARCHITECTURE.md` §2.5）。
        // 它只依赖 domain / design_system，不依赖任何 feature，所以 feature
        // 反向 import 它不会成环 —— 由下一个用例专门守这条。
        'router',
      };

      for (final String file in files.where((String f) => f.startsWith('features/'))) {
        for (final String imported in _internalImportsOf(file)) {
          final String top = imported.split('/').first;
          if (!permittedTopLevel.contains(top)) {
            violations.add('$file → $imported');
          }
        }
      }
      expect(violations, isEmpty);
    });

    test('router 层不依赖任何 feature（只允许 domain / design_system / core / router）', () {
      // 反向约束：feature 可以 import `router/`（`app_root` 要建路由表），
      // 但 `router/` 一旦 import 某个 feature，两者就成环，此后任何 feature
      // 的改动都会牵动路由层。路由层只该认识「参数对象」与「页面接口」。
      const Set<String> permittedTopLevel = <String>{'domain', 'design_system', 'core', 'router'};
      final List<String> violations = <String>[];
      for (final String file in files.where((String f) => f.startsWith('router/'))) {
        for (final String imported in _internalImportsOf(file)) {
          final String top = imported.split('/').first;
          if (!permittedTopLevel.contains(top)) {
            violations.add('$file → $imported');
          }
        }
      }
      expect(violations, isEmpty);
    });

    test('features 对 composition 的引用不得超过存量基线', () {
      final Map<String, int> actual = <String, int>{};
      for (final String file in files.where((String f) => f.startsWith('features/'))) {
        int count = 0;
        for (final String imported in _internalImportsOf(file)) {
          if (imported.startsWith('composition/')) count++;
        }
        if (count > 0) actual[file] = count;
      }
      final List<String> regressions = <String>[];
      for (final MapEntry<String, int> entry in actual.entries) {
        final int baseline = legacyFeatureToComposition[entry.key] ?? 0;
        if (entry.value > baseline) {
          regressions.add('${entry.key}: 基线 $baseline → 现在 ${entry.value}');
        }
      }
      expect(regressions, isEmpty);
    });
  });

  group('§6.2 规则 4：features 不 import data', () {
    test('没有任何 features 文件 import data/', () {
      final List<String> violations = <String>[];
      for (final String file in files.where((String f) => f.startsWith('features/'))) {
        for (final String imported in _internalImportsOf(file)) {
          if (imported.startsWith('data/')) {
            violations.add('$file → $imported');
          }
        }
      }
      expect(violations, isEmpty, reason: '仓库实现应由 app/ 的 provider override 注入');
    });
  });

  group('§6.2 规则 5：tokens 以外禁止硬编码视觉值', () {
    /// 存量豁免。这些文件来自设计系统落地之前的地图实现，属于已知技术债，
    /// 由 UI 重写逐步消化；**新文件不得加入此表**。
    const Set<String> legacyExemptions = <String>{
      'features/shared/map/tianditu_tile_layer.dart',
      'features/shared/map/layers/route_line_layer.dart',
      'features/map/selected_route_strip.dart',
      'features/shared/map/layers/shared_stop_layer.dart',
      'features/shared/map/layers/stop_dot_layer.dart',
      'features/shared/map/layers/vehicle_layer.dart',
      'features/map/map_page.dart',
      'features/map/route_selector.dart',
      'features/favorites/favorites_view.dart',
      'main.dart',
    };

    /// 豁免只在「存量文件整份」层面生效，且这些文件里也不允许出现新的
    /// `Color(0x` 之外的违规扩大 —— 用基线计数把现状钉住。
    const Map<String, int> legacyBaseline = <String, int>{
      'features/shared/map/layers/route_line_layer.dart': 1,
      'features/map/selected_route_strip.dart': 3,
      'features/shared/map/layers/shared_stop_layer.dart': 1,
      'features/shared/map/layers/stop_dot_layer.dart': 1,
      'features/shared/map/tianditu_tile_layer.dart': 5,
      'features/shared/map/layers/vehicle_layer.dart': 11,
      'features/map/map_page.dart': 6,
      'features/map/route_selector.dart': 1,
      'features/favorites/favorites_view.dart': 1,
      'main.dart': 1,
    };

    /// 三类禁止的字面量。
    final Map<String, RegExp> forbidden = <String, RegExp>{
      '硬编码颜色 Color(0x…)': RegExp(r'Color\(0x'),
      '字面量字号 fontSize:': RegExp(r'fontSize:\s*\d'),
      '字面量圆角 BorderRadius.circular(': RegExp(r'BorderRadius\.circular\('),
    };

    LibrarySourceCounts countIn(String file) {
      final String source = _read(file);
      final Map<String, int> hits = <String, int>{};
      for (final MapEntry<String, RegExp> rule in forbidden.entries) {
        final int count = rule.value.allMatches(source).length;
        if (count > 0) hits[rule.key] = count;
      }
      return LibrarySourceCounts(hits);
    }

    test('design_system 内部（tokens 之外）零硬编码', () {
      final List<String> violations = <String>[];
      for (final String file in files) {
        if (!file.startsWith('design_system/')) continue;
        if (file.startsWith('design_system/tokens/')) continue;
        final LibrarySourceCounts counts = countIn(file);
        if (counts.total == 0) continue;
        violations.add('$file: ${counts.describe()}');
      }
      expect(violations, isEmpty, reason: '设计系统内部必须全部走 token');
    });

    test('其余代码（tokens 与豁免清单之外）零硬编码', () {
      final List<String> violations = <String>[];
      for (final String file in files) {
        if (file.startsWith('design_system/')) continue;
        if (legacyExemptions.contains(file)) continue;
        final LibrarySourceCounts counts = countIn(file);
        if (counts.total == 0) continue;
        violations.add('$file: ${counts.describe()}');
      }
      expect(violations, isEmpty);
    });

    test('存量豁免文件不得扩大违规数（只许减不许增）', () {
      final List<String> regressions = <String>[];
      for (final MapEntry<String, int> entry in legacyBaseline.entries) {
        final LibrarySourceCounts counts = countIn(entry.key);
        if (counts.total > entry.value) {
          regressions.add('${entry.key}: 基线 ${entry.value} → 现在 ${counts.total}');
        }
      }
      expect(regressions, isEmpty, reason: '改豁免文件时应当顺手减少硬编码，而不是增加');
    });
  });

  group('§6.2 规则 5 的补充：Color(0x …) 只出现在 tokens', () {
    test('lib/design_system/tokens/ 之外没有 Color(0x', () {
      final List<String> violations = <String>[];
      for (final String file in files) {
        if (file.startsWith('design_system/tokens/')) continue;
        if (!file.startsWith('design_system/')) continue;
        if (_read(file).contains('Color(0x')) violations.add(file);
      }
      expect(violations, isEmpty);
    });
  });
}

/// 一个文件里违规条目的计数。
final class LibrarySourceCounts {
  LibrarySourceCounts(this.hits);

  final Map<String, int> hits;

  int get total => hits.values.fold(0, (int a, int b) => a + b);

  String describe() =>
      hits.entries.map((MapEntry<String, int> e) => '${e.key} × ${e.value}').join('，');
}
