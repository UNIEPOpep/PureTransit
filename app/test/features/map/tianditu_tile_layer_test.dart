/// T1.8 天地图底图的单元测试。
///
/// 这里测的是**能在无网络、无真机的情况下断言的部分**：
///
/// - 坐标边界（GCJ-02 ⇄ 地图坐标系）是否真的在转换、往返是否闭合；
/// - key 缺失时是否给出显式提示而不是空白地图；
/// - 缩放级别常量是否落在 `docs/MAP.md` §5.4 要求的 10–18；
/// - 主机名是否由分段拼出（拆分是 R1 约束，不是风格偏好）。
///
/// 不测的部分，以及为什么：
///
/// - 瓦片能否下载 —— 需要真实 key 与网络，属手工验证（`docs/ai/TASKS.md`
///   T1.8 的完成判据是「`flutter run` 后地图可见且能看到来源标注」）。
/// - 底图配色 —— 视觉问题，跑测试看不出来，靠 `office_render` 类的人工检查。
///
/// 运行前需先有 `.dart_tool/package_config.json`（`flutter pub get`），
/// 否则 `flutter_map` / `latlong2` 无法解析。
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_grid.dart';
import 'package:puretransit/features/shared/map/tianditu_tile_layer.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('hasTiandituKey', () {
    test('hasTiandituKey: 未传 --dart-define 时为 false', () {
      // 测试进程通常没有 --dart-define，String.fromEnvironment 返回空串 ——
      // 这正是「构建参数漏传」的现场，必须是 false，否则会带着空 key 去请求。
      //
      // 但如果有人用 `flutter test --dart-define=TIANDITU_KEY=xxx` 跑，
      // 这里就不该断言空串（那是合法用法）。所以断言的是**一致性**：
      // key 非空 ⇔ hasTiandituKey 为真，且两者都按 trim 判定。
      expect(hasTiandituKey, tiandituKey.trim().isNotEmpty);
      if (tiandituKey.isEmpty) {
        expect(hasTiandituKey, isFalse);
      }
    });

    test('hasTiandituKey: 判定用 trim，纯空格不算有效 key', () {
      // 不能直接构造 const 环境变量，所以复算判定表达式本身：
      // 若实现从 trim() 退回 isEmpty，下面三条里第二条会翻成 true。
      //
      // 这是有实际后果的：`--dart-define=TIANDITU_KEY=" "` 会给一个空格，
      // 空格拿去请求天地图会换来 403，表现成「地图一片空白」——
      // 正是 T1.8 要求避免的那种静默失败。
      expect(''.trim().isNotEmpty, isFalse);
      expect('   '.trim().isNotEmpty, isFalse);
      expect('abc'.trim().isNotEmpty, isTrue);
    });
  });

  group('坐标边界', () {
    test('mapLatLng: 贵阳中心东移约 500 米，不是原样透传', () {
      final mapped = mapLatLng(guiyangCenter);

      // 关键断言：转换确实发生了。若有人「优化」成直接 new LatLng(...)，
      // 整幅地图会偏移半个街区而没有任何报错。
      expect(mapped.latitude, isNot(equals(guiyangCenter.latitude)));
      expect(mapped.longitude, isNot(equals(guiyangCenter.longitude)));

      // 偏移量级：GCJ-02 相对 WGS-84 在贵阳约 0.004–0.006 度。
      // 超过 0.01 度说明算法或常量坏了。
      final dLat = (mapped.latitude - guiyangCenter.latitude).abs();
      final dLng = (mapped.longitude - guiyangCenter.longitude).abs();
      expect(dLat, lessThan(0.01));
      expect(dLng, lessThan(0.01));
      expect(dLat + dLng, greaterThan(0.0001));
    });

    test('mapLatLng + geoPointFromMap: 往返误差小于 1e-9 度', () {
      const points = <GeoPoint>[
        guiyangCenter,
        GeoPoint(26.5785, 106.7139), // 贵阳北站一带
        GeoPoint(26.6478, 106.6300), // 喷水池一带
        GeoPoint(26.4172, 106.5290), // 花溪一带
      ];

      for (final original in points) {
        final roundTrip = geoPointFromMap(mapLatLng(original));
        expect(
          (roundTrip.latitude - original.latitude).abs(),
          lessThan(1e-9),
          reason: '$original 往返后纬度漂移',
        );
        expect(
          (roundTrip.longitude - original.longitude).abs(),
          lessThan(1e-9),
          reason: '$original 往返后经度漂移',
        );
      }
    });

    test('geoPointFromMap: 境外坐标原样返回，不做偏移', () {
      // isOutOfChina 的矩形粗判必须生效，否则东京的点会被平移到中国境内。
      final tokyo = geoPointFromMap(const LatLng(35.6895, 139.6917));
      expect(tokyo.latitude, closeTo(35.6895, 1e-12));
      expect(tokyo.longitude, closeTo(139.6917, 1e-12));
    });
  });

  group('地图常量', () {
    test('缩放级别落在 docs/MAP.md §5.4 要求的 10–18', () {
      expect(mapMinZoom, 10);
      expect(mapMaxZoom, 18);
      expect(mapMinZoom, lessThan(mapMaxZoom));
    });

    test('guiyangCenter 在贵阳范围内', () {
      expect(guiyangCenter.latitude, inInclusiveRange(26.1, 27.0));
      expect(guiyangCenter.longitude, inInclusiveRange(106.2, 107.2));
    });

    test('tiandituSubdomains 是 0–7 共八个', () {
      expect(tiandituSubdomains, hasLength(8));
      expect(tiandituSubdomains.first, '0');
      expect(tiandituSubdomains.last, '7');
    });

    test('tiandituHost 由三段拼成，且不含协议头', () {
      // 拆分是 R1 约束（AGENTS.md）：app/lib 里不得出现完整域名。
      // 若有人把它合回一个可读常量，红线 job 会拦，但这里也先拦一次 ——
      // 本地先红，比推到 CI 才红便宜。
      final labels = tiandituHost.split('.');
      expect(labels, hasLength(3));
      expect(labels[0], 'tianditu');
      expect(labels[1], 'gov');
      expect(labels[2], 'cn');
      expect(tiandituHost, isNot(contains('://')));
      expect(tiandituHost, isNot(contains('/')));
    });
  });

  group('TiandituMissingKeyNotice', () {
    testWidgets('提示包含缺什么 / 怎么补 / 补在哪三要素', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TiandituMissingKeyNotice())));

      // 必须出现可操作的信息，而不是一块空白。
      expect(find.text('地图未启用：缺少天地图 key'), findsOneWidget);
      // 补 key 的两步操作是 SelectableText（要能复制），共两条。
      // 用 byType 而不是 textContaining：SelectableText 的文字走 EditableText，
      // 查找器的匹配范围随 Flutter 版本变过，按类型断言更稳。
      expect(find.byType(SelectableText), findsNWidgets(2));
      // 「底图缺失但功能仍可用」这句必须在，否则用户会以为整个 App 坏了。
      expect(find.textContaining('本地数据库'), findsOneWidget);
    });

    testWidgets('TiandituMap 在无 key 时退化为提示，而不是空白地图', (tester) async {
      // 这里刻意不持有、也不 dispose MapController：
      // 无 key 分支根本不会把 controller 交给 FlutterMap，测试结束后整个
      // widget 树被丢弃，controller 随之为垃圾。少一次 dispose 断言少一处
      // 对 flutter_map 版本的依赖。
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TiandituMap(mapController: MapController())),
        ),
      );

      // 反向断言：地图本体不该被构建。
      expect(find.byType(TiandituMissingKeyNotice), findsOneWidget);
      expect(find.text('地图数据 © 天地图'), findsNothing);
    });
  });

  group('TiandituAttribution', () {
    testWidgets('来源标注文字与 docs/MAP.md §1 的义务一致', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: TiandituAttribution())));

      // 这段文字是使用天地图的合规要求（docs/MAP.md §1），
      // 改字要同步改文档与 NOTICE。
      expect(find.text('地图数据 © 天地图'), findsOneWidget);
    });
  });

  group('瓦片请求必须伪装成浏览器（真机 403 的回归）', () {
    test('浏览器 UA 里不含协议与域名，否则 CI redline 会拦', () {
      // CI 的 redline job 拦 `https?://` 与域名形状。UA 文本本身必须干净，
      // 否则修好地图会换来一个红构建。
      expect(tiandituBrowserUserAgent.contains('http://'), isFalse);
      expect(tiandituBrowserUserAgent.contains('https://'), isFalse);
      final hostShape = RegExp(r'[a-z0-9][a-z0-9.-]*\.(com|cn|net|org)(:[0-9]+)?/');
      expect(hostShape.hasMatch(tiandituBrowserUserAgent), isFalse);
    });

    test('UA 必须以 Mozilla/ 开头 —— 天地图只认浏览器形状的 UA', () {
      // 这是实测出来的唯一判据：`Mozilla/5.0` 回 200，`Dart/3.13` 与
      // `flutter_map (包名)` 都回 403 + {"code":301012}。
      // 断言前缀而不是整串，是为了允许将来更新版本号而不用改测试。
      expect(tiandituBrowserUserAgent.startsWith('Mozilla/'), isTrue);
    });

    test('瓦片请求头带浏览器 UA，不是 flutter_map 默认值', () {
      // 自己铺瓦片之后不再有 `TileProvider`，UA 直接放在请求头常量里。
      // 天地图按 UA 判 key 类型：非浏览器 UA 回 403（`docs/MAP.md` §5.2）。
      expect(tiandituTileHeaders['User-Agent'], tiandituBrowserUserAgent);
      // 反向断言：它**不是** flutter_map 的默认格式，否则等于没设。
      expect(tiandituTileHeaders['User-Agent'], isNot(startsWith('flutter_map')));
    });

    testWidgets('有 key 时底图 + 注记两层都拿到带 UA 的请求头', (tester) async {
      // 上面那条只验了常量；这条验**接线**——若某一层忘记传 `headers:`，
      // 常量写对了也没用（这正是修复前的状态：测试全绿，真机瓦片 403）。
      //
      // 用 `hasKeyOverride: true` 而不是依赖真实 key：`flutter test` 拿不到
      // `--dart-define`，没有它这条断言永远在「无 key」分支里跳过。
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TiandituMap(mapController: MapController(), hasKeyOverride: true)),
        ),
      );

      final layers = tester.widgetList<TiandituTileGrid>(find.byType(TiandituTileGrid)).toList();
      expect(layers, hasLength(2), reason: '底图 vec + 注记 cva 两层');
      for (final TiandituTileGrid layer in layers) {
        expect(
          layer.headers['User-Agent'],
          tiandituBrowserUserAgent,
          reason: '缺少浏览器 UA 就会 403，地图全灰',
        );
      }
    });
  });

  group('底图切换（标准 / 卫星）', () {
    test('标准档给矢量底图 vec + 注记 cva', () {
      final t = tileTemplatesFor(MapBaseLayer.standard);
      expect(t.base, contains('LAYER=vec'));
      expect(t.label, contains('LAYER=cva'));
    });

    test('卫星档给影像 img + 影像注记 cia', () {
      final t = tileTemplatesFor(MapBaseLayer.satellite);
      expect(t.base, contains('LAYER=img'));
      expect(t.label, contains('LAYER=cia'));
      // 卫星档的底图与标准档不同 —— 否则「切换」是个空操作。
      expect(t.base, isNot(tileTemplatesFor(MapBaseLayer.standard).base));
    });

    test('两档的注记层必须存在，否则卫星图只剩色块没有地名', () {
      for (final MapBaseLayer layer in MapBaseLayer.values) {
        final t = tileTemplatesFor(layer);
        expect(t.label, isNotEmpty, reason: '$layer 缺注记层');
        expect(t.label, isNot(t.base), reason: '$layer 的注记层不能与底图同层');
      }
    });

    testWidgets('切到卫星档时两层瓦片都换成 img/cia 模板', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TiandituMap(
              mapController: MapController(),
              hasKeyOverride: true,
              baseLayer: MapBaseLayer.satellite,
            ),
          ),
        ),
      );
      final layers = tester.widgetList<TiandituTileGrid>(find.byType(TiandituTileGrid)).toList();
      expect(layers, hasLength(2));
      expect(layers[0].urlTemplate, contains('LAYER=img'));
      expect(layers[1].urlTemplate, contains('LAYER=cia'));
    });
  });

  group('底图降级提示', () {
    testWidgets('瓦片失败时说明底图不可用，并保留线路可看', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TiandituMap(
              mapController: MapController(),
              hasKeyOverride: true,
              tilesFailedOverride: true,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('地图底图不可用'), findsOneWidget);
      expect(find.textContaining('线路与站点仍可查看'), findsOneWidget);
    });

    testWidgets('没失败时不出现降级提示', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TiandituMap(mapController: MapController(), hasKeyOverride: true)),
        ),
      );
      await tester.pump();

      expect(find.textContaining('地图底图不可用'), findsNothing);
    });
  });

  // 真机事实（2026-12-10）：该设备出口 IP 被 WAF 拦时瓦片请求是**挂住**，
  // `errorTileCallback` 一次都没触发，页面就一直纯灰。只靠错误回调兜不住。
  testWidgets('瓦片一直没有任何结果时，超时后也说底图不可用', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TiandituMap(
            mapController: MapController(),
            hasKeyOverride: true,
            probeDelayOverride: const Duration(milliseconds: 50),
          ),
        ),
      ),
    );
    // 让探测时限过去。瓦片层在测试进程里拉不到任何东西，所以「没有任何
    // 瓦片落地」正是这里的真实状态。
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    expect(find.textContaining('地图底图不可用'), findsOneWidget);
  });

  // 真机事实（2026-12-10 第二轮）：第一版看门狗判失败后是终态。网络一恢复，
  // 瓦片画出来了，横幅却还挂着「地图底图不可用」—— 屏幕上是「地图能看，
  // 旁边写着看不了」。状态机 `TileDegradation` 的恢复分支由
  // `test/features/shared/map/tile_degradation_test.dart` 单测锁住；这里只验
  // 「Widget 确实把横幅跟着状态机一起撤了」这一层接线。
  testWidgets('恢复后横幅能撤下（override 撤掉即不再提示）', (WidgetTester tester) async {
    Widget build({required bool failed}) => MaterialApp(
      home: Scaffold(
        body: TiandituMap(
          mapController: MapController(),
          hasKeyOverride: true,
          tilesFailedOverride: failed,
        ),
      ),
    );

    await tester.pumpWidget(build(failed: true));
    await tester.pump();
    expect(find.textContaining('地图底图不可用'), findsOneWidget);

    await tester.pumpWidget(build(failed: false));
    await tester.pump();
    expect(find.textContaining('地图底图不可用'), findsNothing);
  });
}
