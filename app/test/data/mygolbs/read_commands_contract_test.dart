/// E2 验收测试：11 条读命令（101/102/103/104/106/110/114/115/116/119/207）
/// 的字段级契约，直接对 `app/test/fixtures/mygolbs/*.json` 断言。
///
/// 全部用 fixture，不碰网络（`CONVENTIONS.md` §6.3、`AGENTS.md` R4）。
/// fixture 是上游响应体的逐字节副本，因此这里断言的是「上游真正给出的形态」，
/// 而不是我们希望的形态——类型（int vs 字符串）、键名（下划线 vs 驼峰）、
/// 顺序（是否有序）都属于契约的一部分。
///
/// 测试命名：`'<被测对象>: <场景> <预期>'`（`CONVENTIONS.md` §6.2）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// 从 `app/test/fixtures/mygolbs/` 读取一份 fixture（cwd 为 `app/`）。
Map<String, Object?> _load(String name) {
  final file = File('test/fixtures/mygolbs/$name');
  return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
}

List<Object?> _list(Map<String, Object?> json, String key) => json[key] as List<Object?>;

List<Map<String, Object?>> _rows(Map<String, Object?> json, String key) =>
    _list(json, key).cast<Map<String, Object?>>();

Map<String, Object?> _row(Map<String, Object?> json, String key) =>
    _list(json, key).first as Map<String, Object?>;

void main() {
  // ───────────────────────────── CMD=101 城市列表 ─────────────────────────────
  group('CMD=101 城市列表', () {
    final json = _load('city_list.json');

    test('city_list: 顶层只有 data/status/msg 三个键', () {
      expect(json.keys.toList()..sort(), equals(['data', 'msg', 'status']));
    });

    test('city_list: status 是 int 1（成功判据是整数，不是字符串 "1"）', () {
      // PROTOCOL §0.2：成功时 status 是 int，出错时才是字符串 "-1"。
      expect(json['status'], isA<int>());
      expect(json['status'], equals(1));
    });

    test('city_list: data 有 579 条城市', () {
      expect(_list(json, 'data').length, equals(579));
    });

    test('city_list: 元素只有 cityname 键，没有 id', () {
      final first = _row(json, 'data');
      expect(first.keys.toList(), equals(['cityname']));
      expect(first.containsKey('id'), isFalse);
      expect(first['cityname'], equals('贵阳市'));
    });
  });

  // ───────────────────────────── CMD=102 线路搜索 ─────────────────────────────
  group('CMD=102 线路搜索', () {
    final json = _load('line_search.json');
    final buslines = _rows(json, 'buslines');

    test('line_search: 顶层四键 buslines/busstations/status/msg', () {
      expect(json.keys.toList()..sort(), equals(['buslines', 'busstations', 'msg', 'status']));
    });

    test('line_search: buslines 74 条、每元素 22 键', () {
      expect(buslines.length, equals(74));
      expect(buslines.first.length, equals(22));
    });

    test('line_search: 子串 "1路" 命中全部 74 条 → 必须二次精确过滤', () {
      // 这是「KEYWORD=1路 会同时命中 V1路/B1路/开阳1路/11路…」的实测铁证。
      final hits = buslines.where((e) => (e['lineName'] as String).contains('1路')).length;
      expect(hits, equals(74));
    });

    test('line_search: 按 lineName 精确等值只剩 1 条', () {
      final exact = buslines.where((e) => e['lineName'] == '1路').length;
      expect(exact, equals(1));
    });

    test('line_search: upperOrDown 是字符串 "1" 而非 int', () {
      expect(buslines.first['upperOrDown'], isA<String>());
      expect(buslines.first['upperOrDown'], equals('1'));
    });

    test('line_search: buslines 元素没有 routeBean', () {
      expect(buslines.every((e) => !e.containsKey('routeBean')), isTrue);
    });

    test('line_search: busstations 的 station_lon/station_lat 是 0.0 占位，'
        '真坐标在字符串 lat/lng', () {
      final b = _row(json, 'busstations');
      expect(b['station_lon'], equals(0.0));
      expect(b['station_lat'], equals(0.0));
      expect(b['lat'], isA<String>());
      expect(b['lng'], isA<String>());
      expect((b['lat'] as String).length, equals(13));
      expect((b['lng'] as String).length, equals(14));
    });
  });

  // ────────────────────────── CMD=103 线路站点（环线） ──────────────────────────
  group('CMD=103 线路站点（环线）', () {
    final json = _load('route_stations_loop.json');
    final data = _rows(json, 'data');

    test('route_stations: 顶层 19 键', () {
      expect(json.length, equals(19));
    });

    test('route_stations: routeId 是 int 11（116/207 的唯一数字来源）', () {
      // 103 用 LINENAME+DIRECTION，116/207 只认数字 ROUTEID；routeId 是唯一桥梁。
      expect(json['routeId'], isA<int>());
      expect(json['routeId'], equals(11));
    });

    test('route_stations: loopType 是字符串 "0"（PROTOCOL §3.1 标 int 有误）', () {
      // 实测 loopType == '0'（字符串）；环线判定必须按字符串比较。
      expect(json['loopType'], isA<String>());
      expect(json['loopType'], equals('0'));
    });

    test('route_stations: planTime 是空字符串而不是 null', () {
      expect(json['planTime'], isA<String>());
      expect(json['planTime'], equals(''));
    });

    test('route_stations: data 20 站、每站 10 键', () {
      expect(data.length, equals(20));
      expect(data.first.length, equals(10));
    });

    test('route_stations: stationId 全为 0，不能作主键', () {
      expect(data.every((e) => e['stationId'] == 0), isTrue);
    });

    test('route_stations: stationOrder 是 1 基（1..20）', () {
      final orders = data.map((e) => e['stationOrder'] as int).toList();
      expect(orders.first, equals(1));
      expect(orders.last, equals(20));
    });

    test('route_stations: StationNihePointIndex 是 0 基（0..276）', () {
      final idx = data.map((e) => e['StationNihePointIndex'] as int).toList();
      expect(idx.first, equals(0));
      expect(idx.last, equals(276));
    });

    test('route_stations: 首末站同名"火车站"但坐标不同 → 站名不可作主键', () {
      expect(data.first['stationName'], equals('火车站'));
      expect(data.last['stationName'], equals('火车站'));
      expect(data.first['station_lon'], isNot(equals(data.last['station_lon'])));
    });

    test('route_stations: nihelist 是 277 个字符串点（6 位小数）', () {
      final nihe = _list(json, 'nihelist');
      expect(nihe.length, equals(277));
      final p = nihe.first as Map<String, Object?>;
      expect(p.keys.toList()..sort(), equals(['lat', 'lng']));
      expect(p['lat'], isA<String>());
      expect(p['lat'], equals('26.557889'));
    });

    test('route_stations: firstLast 给出首末班 06:00/23:00', () {
      final fl = _row(json, 'firstLast');
      expect(fl['first'], equals('06:00'));
      expect(fl['last'], equals('23:00'));
    });

    test('route_stations: StationRelatedRouteName 的 stationindex 是 0 基且非单调', () {
      final idx = _rows(
        json,
        'StationRelatedRouteName',
      ).map((e) => e['stationindex'] as int).toList();
      expect(idx.first, equals(16));
      final sorted = [...idx]..sort();
      expect(idx, isNot(equals(sorted)));
    });
  });

  // ──────────────────────── CMD=104 实时车辆（同站多车） ────────────────────────
  group('CMD=104 实时车辆（同站多车）', () {
    final json = _load('realtime_vehicles_two_buses.json');
    final list = _rows(json, 'list');
    final eta = _rows(json, 'routeOnStationRTimeInfoList');

    test('realtime: 顶层 12 键', () {
      expect(json.length, equals(12));
    });

    test('realtime: hasReal 是 int 1（不是字符串，也不能用来判有无车）', () {
      expect(json['hasReal'], isA<int>());
      expect(json['hasReal'], equals(1));
    });

    test('realtime: list 每车 19 键', () {
      expect(list.length, equals(5));
      expect(list.first.length, equals(19));
    });

    test('realtime: busNumber 保留前导零（是字符串）', () {
      final nums = list.map((e) => e['busNumber']).toList();
      expect(nums, equals(['004667', '004665', '004663', '004659', '004657']));
      expect(nums.first, isA<String>());
    });

    test('realtime: dislist 长度 = 站数 20，末元素恒 {"d":0.0}', () {
      final dis = _list(json, 'dislist');
      expect(dis.length, equals(20));
      expect(dis.last, equals({'d': 0.0}));
    });

    test('realtime: speedlist 长度 = 站数-1 = 19', () {
      expect(_list(json, 'speedlist').length, equals(19));
    });

    test('realtime: ETA 两条同 stationIndex 不同 busNumber → 主键必须二元组', () {
      // 红线：禁止按 stationIndex 去重，否则同站两车会被合并成一条。
      expect(eta.length, equals(2));
      expect(eta[0]['stationIndex'], equals(eta[1]['stationIndex']));
      expect(eta[0]['busNumber'], isNot(equals(eta[1]['busNumber'])));
    });

    test('realtime: ETA 只有 3 个数值键，其余 16 键是字符串', () {
      final e = eta.first;
      expect(e.length, equals(19));
      expect(e['busToStationCount'], isA<int>());
      expect(e['busToStationTime'], isA<double>());
      expect(e['busToStationDistance'], isA<int>());
      expect(e['stationIndex'], isA<String>());
      expect(e['stationLat'], isA<String>());
    });

    test('realtime: ETA Tips 已由上游派生（分钟/公里）', () {
      expect(eta[0]['busToStationTimeTips'], equals('5分钟'));
      expect(eta[0]['busToStationDistanceTips'], equals('1.4公里'));
      expect(eta[1]['busToStationTimeTips'], equals('13分钟'));
      expect(eta[1]['busToStationDistanceTips'], equals('3.6公里'));
    });

    test('realtime: list 用下划线 bus_lat，ETA 用驼峰 stationLat，两套字段名不得共用映射表', () {
      final l0 = list.first;
      final e0 = eta.first;
      expect(l0.containsKey('bus_lat'), isTrue);
      expect(l0.containsKey('station_lat'), isTrue);
      expect(e0.containsKey('bus_lat'), isFalse);
      expect(e0.containsKey('station_lat'), isFalse);
      expect(e0.containsKey('stationLat'), isTrue);
    });
  });

  // ──────────────────── CMD=104 边界（无车 / 已过末班时刻） ────────────────────
  group('CMD=104 边界（无车 / 已过末班）', () {
    test('realtime_empty: list 空但 hasReal 仍是 1 → 不能用 hasReal 判有无车', () {
      final json = _load('realtime_vehicles_empty.json');
      expect(_list(json, 'list').length, equals(0));
      expect(json['hasReal'], equals(1));
    });

    test('realtime_moving: count == -1 时 busNumber 为空串，Tips 为"已过末班时刻"', () {
      // count == -1 是「等待发车 / 已过末班 / 非运营时间」，不是 0 也不是未知。
      final json = _load('realtime_vehicles_moving.json');
      final e = _row(json, 'routeOnStationRTimeInfoList');
      expect(e['busToStationCount'], equals(-1));
      expect(e['busNumber'], equals(''));
      expect(e['busToStationTips'], equals('已过末班时刻'));
      expect(e['busToStationTimeTips'], equals(''));
    });
  });

  // ───────────────────────────── CMD=106 附近站点 ─────────────────────────────
  group('CMD=106 附近站点', () {
    final json = _load('nearby_stations.json');
    final data = _rows(json, 'data');

    test('nearby: data 16 条、每元素 5 键', () {
      expect(data.length, equals(16));
      expect(data.first.length, equals(5));
    });

    test('nearby: lat/lon 是字符串，键名是 lat/lon 而不是 _lat/_lng', () {
      final d = data.first;
      expect(d['lat'], isA<String>());
      expect(d['lon'], isA<String>());
      expect(d.containsKey('_lat'), isFalse);
      expect(d.containsKey('_lng'), isFalse);
    });

    test('nearby: dis 是 int 米且不保证升序 → 客户端必须自行排序', () {
      // DATA-CONTRACT §2.9：曾经误写「按 dis 升序」，实测 399 在 359 之前。
      final dis = data.map((e) => e['dis'] as int).toList();
      expect(dis.first, isA<int>());
      final sorted = [...dis]..sort();
      expect(dis, isNot(equals(sorted)));
    });
  });

  // ────────────────────── CMD=110 站点搜索（占位不可用） ──────────────────────
  group('CMD=110 站点搜索（占位不可用）', () {
    final json = _load('station_search_placeholder.json');

    test('station_search: 只回 1 条全零占位，仅 stationName 回显', () {
      // DATA-CONTRACT §2.3：110 只有占位数据，改走 102 的 busstations。
      final bs = _rows(json, 'busstations');
      expect(bs.length, equals(1));
      final b = bs.first;
      expect(b['stationName'], equals('遵义路'));
      expect(b['stationId'], equals(0));
      expect(b['station_lon'], equals(0.0));
      expect(b['station_lat'], equals(0.0));
      expect(b['stationOrder'], equals(0));
    });
  });

  // ───────────────────── CMD=114 线路详情（带 routeBean） ─────────────────────
  group('CMD=114 线路详情（带 routeBean）', () {
    final json = _load('line_detail_keyword.json');
    final buslines = _rows(json, 'buslines');

    test('line_detail: 每个元素都带 routeBean（23 键 = 22 + routeBean）', () {
      expect(buslines.length, equals(4));
      expect(buslines.every((e) => e.containsKey('routeBean')), isTrue);
      expect(buslines.first.length, equals(23));
    });

    test('line_detail: routeBean 是有值版（id 251、suTime/euTime 有值）', () {
      // 优于 115 的 routeBean(id == -1) 空占位——拿完整 routeBean 用 114。
      final rb = buslines.first['routeBean'] as Map<String, Object?>;
      expect(rb['id'], equals(251));
      expect(rb['routeName'], equals('25路'));
      expect(rb['suTime'], equals('06:30'));
      expect(rb['euTime'], equals('22:00'));
    });

    test('line_detail: 精确 lineName "25路" 有 2 条（同线多方向）', () {
      final n = buslines.where((e) => e['lineName'] == '25路').length;
      expect(n, equals(2));
    });
  });

  // ─────────────────── CMD=115 按线路查站（routeBean 占位） ───────────────────
  group('CMD=115 按线路查站（routeBean 占位）', () {
    final json = _load('stations_by_route.json');

    test('stations_by_route: 顶层无 hasReal，type 是 int 0', () {
      expect(json.containsKey('hasReal'), isFalse);
      expect(json['type'], isA<int>());
      expect(json['type'], equals(0));
    });

    test('stations_by_route: routeBean.id == -1 空占位，不可当真 routeBean 用', () {
      final d = _row(json, 'data');
      final rb = d['routeBean'] as Map<String, Object?>;
      expect(rb['id'], equals(-1));
      expect(rb['routeName'], equals(''));
    });
  });

  // ─────────────────────── CMD=116 时刻表（简单版） ───────────────────────
  group('CMD=116 时刻表（简单版）', () {
    final json = _load('schedule_simple.json');

    test('schedule_simple: 顶层无 msg、无 nextTime', () {
      expect(json.keys.toList()..sort(), equals(['list', 'special', 'status']));
      expect(json.containsKey('nextTime'), isFalse);
    });

    test('schedule_simple: 组对象 3 键 group/times/isNow', () {
      final g = _row(json, 'list');
      expect(g.keys.toList()..sort(), equals(['group', 'isNow', 'times']));
    });

    test('schedule_simple: times 是裸 HH:MM 字符串', () {
      final times = _list(_row(json, 'list'), 'times');
      expect(times.first, isA<String>());
      expect(times.first, equals('06:51'));
    });
  });

  // ─────────────────────── CMD=207 时刻表（分组版） ───────────────────────
  group('CMD=207 时刻表（分组版）', () {
    final json = _load('schedule_grouped.json');

    test('schedule_grouped: 顶层有 nextTime', () {
      expect(json.containsKey('nextTime'), isTrue);
      expect(json.keys.toList()..sort(), equals(['list', 'nextTime', 'special', 'status']));
    });

    test('schedule_grouped: 组对象 4 键含 peak', () {
      final g = _row(json, 'list');
      expect(g.keys.toList()..sort(), equals(['group', 'isNow', 'peak', 'times']));
    });

    test('schedule_grouped: times 元素是 5 键对象', () {
      final t = _row(_row(json, 'list'), 'times');
      expect(t.keys.toList()..sort(), equals(['isDelete', 'noteText', 'notes', 'status', 'time']));
      expect(t['time'], equals('06:51'));
      expect(t['status'], isA<int>());
    });
  });

  // ─────────────────────────── CMD=119 全线路索引 ───────────────────────────
  group('CMD=119 全线路索引', () {
    final json = _load('all_lines_index.json');
    final buslines = _rows(json, 'buslines');

    test('all_lines: buslines 828 条、busstations 为空', () {
      expect(buslines.length, equals(828));
      expect(_list(json, 'busstations').length, equals(0));
    });

    test('all_lines: 元素 23 键（比 102 多 company），无 routeBean', () {
      expect(buslines.first.length, equals(23));
      expect(buslines.first.containsKey('company'), isTrue);
      expect(buslines.first.containsKey('routeBean'), isFalse);
    });

    test('all_lines: lineName 去重 473', () {
      final names = buslines.map((e) => e['lineName']).toSet();
      expect(names.length, equals(473));
    });
  });

  // ─────────────────── 错误响应（status 是字符串 "-1"） ───────────────────
  group('错误响应（status 是字符串 "-1"）', () {
    test('error_no_vehicle: status 是字符串 "-1"，带 desc 无 msg', () {
      // 104 传 ROUTEID 之类参数错误时的回包，44 字节。
      final json = _load('error_no_vehicle.json');
      expect(json['status'], isA<String>());
      expect(json['status'], equals('-1'));
      expect(json['desc'], equals('暂无车辆信息!'));
      expect(json.containsKey('msg'), isFalse);
    });

    test('error_bad_line: status 是字符串 "-1"，带 msg 无 desc', () {
      // 103 参数错误时的回包，51 字节。
      final json = _load('error_bad_line.json');
      expect(json['status'], isA<String>());
      expect(json['status'], equals('-1'));
      expect(json['msg'], equals('获取线路数据失败！'));
      expect(json.containsKey('desc'), isFalse);
    });
  });
}
