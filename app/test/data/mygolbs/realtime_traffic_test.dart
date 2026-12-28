// 客户端 `speedlist` 的解析接入（`docs/DATA-CONTRACT.md` §2.4.6）。
//
// 这份测试钉住「路况跟着车辆一起回来」这一件事：上游 104 一条响应同时带
// `list[]`（车在哪）与 `speedlist[]`（每段堵不堵）。以前只取前者，后者被
// 整段丢掉 —— 于是轨线只能用品牌色硬画，用户看到的「绿色」跟路况无关。
//
// 四条必须守住的规则：
//
// 1. `RealtimeSuccess` 必须同时带 `traffic`，缺失时是 `null` 而不是空对象。
// 2. `RealtimeUnavailable` / `RealtimeError` 不带路况（不能拿上一轮的旧颜色
//    继续画，§7.2）。
// 3. 路况解析失败**不得**把整条线路打成错误 —— 车的位置仍然有用。
// 4. 未知 `co` 保留为 unknown 段，不默认成畅通（R2）。

import 'package:puretransit/data/mygolbs/client.dart';
import 'package:puretransit/data/mygolbs/form_poster.dart';
import 'package:puretransit/domain/entities/realtime_result.dart';
import 'package:puretransit/domain/entities/road_traffic.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:test/test.dart';

/// 回固定响应体的假出口，并把发出去的字段记下来。
final class _FakePoster implements FormPoster {
  _FakePoster(this.body);

  final String body;
  final List<Map<String, String>> calls = <Map<String, String>>[];

  @override
  Future<FormResponse> postForm({required String url, required Map<String, String> fields}) async {
    calls.add(Map<String, String>.of(fields));
    return FormResponse(statusCode: 200, body: body);
  }
}

String _vehicleJson({String busNumber = '004508'}) =>
    '{"busNumber":"$busNumber","statusType":"2","index":0,'
    '"bus_lat":26.6,"bus_lng":106.6,"station_lat":26.6,"station_lng":106.6,'
    '"_recTime":${DateTime.now().millisecondsSinceEpoch},'
    '"busToStationNiheDistance":320}';

/// 两站一条线的 104 响应。
String _body({String? speedlist, String? list, String? override}) {
  if (override != null) return override;
  final String speedPart = speedlist ?? '[{"co":"green","speed":600.0}]';
  final String listPart = list == null ? '"list":[],' : '"list":[$list],';
  return '{"status":"1","msg":"获取实时数据成功!","hasReal":1,'
      '"dislist":[{"d":320.0},{"d":0.0}],'
      '"speedlist":$speedPart,'
      '$listPart'
      '"routeOnStationRTimeInfoList":[]}';
}

Future<RealtimeResult> _fetch(MygolbsClient client) =>
    client.fetchRealtimeVehicles(lineName: '248路', direction: '1');

void main() {
  group('RealtimeSuccess 携带路况', () {
    test('有 speedlist 时解析进 traffic，且段序与上游一致', () async {
      final _FakePoster poster = _FakePoster(
        _body(
          speedlist: '[{"co":"red","speed":180.0},{"co":"green","speed":700.0}]',
          list: _vehicleJson(),
        ),
      );
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      expect(result, isA<RealtimeSuccess>());
      final RealtimeSuccess success = result as RealtimeSuccess;
      expect(success.vehicles, hasLength(1));
      expect(success.traffic, isNotNull);
      expect(success.traffic!.segmentCount, 2);
      expect(success.traffic!.at(0), RoadTraffic.congested);
      expect(success.traffic!.at(1), RoadTraffic.smooth);
    });

    test('没有 speedlist 时 traffic 是 null，不是空对象', () async {
      // 上游在部分时段确实不给这个字段。null = 路况未知，UI 画灰；
      // 空对象会让 UI 以为「有路况，只是 0 段」。
      final _FakePoster poster = _FakePoster(
        '{"status":"1","hasReal":1,"list":[],"dislist":[{"d":0.0}],'
        '"routeOnStationRTimeInfoList":[]}',
      );
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      expect(result, isA<RealtimeSuccess>());
      expect((result as RealtimeSuccess).traffic, isNull);
    });

    test('speedlist 形状不对时 traffic 为 null，不影响车辆解析', () async {
      // 路况坏掉不该把整条线路打成错误 —— 车的位置还有用。
      final _FakePoster poster = _FakePoster(_body(speedlist: '"broken"', list: _vehicleJson()));
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      expect(result, isA<RealtimeSuccess>());
      final RealtimeSuccess success = result as RealtimeSuccess;
      expect(success.vehicles, hasLength(1));
      expect(success.traffic, isNull);
    });

    test('未知 co 保留为 unknown 段，不默认成畅通', () async {
      final _FakePoster poster = _FakePoster(
        _body(speedlist: '[{"co":"purple","speed":600.0}]', list: _vehicleJson()),
      );
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      final RealtimeSuccess success = result as RealtimeSuccess;
      expect(success.traffic, isNotNull);
      expect(success.traffic!.at(0), RoadTraffic.unknown);
      expect(success.traffic!.hasKnown, isFalse);
    });

    test('speedlist 与站数对不上时 traffic 仍然保留（对齐留给装配层）', () async {
      // 网络层不知道站数，不能在这里截断。5 段照实保留，装配层再判。
      final _FakePoster poster = _FakePoster(
        _body(
          speedlist:
              '[{"co":"red","speed":180.0},{"co":"orange","speed":380.0},'
              '{"co":"green","speed":600.0},{"co":"green","speed":700.0},'
              '{"co":"green","speed":800.0}]',
          list: _vehicleJson(),
        ),
      );
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      final RealtimeSuccess success = result as RealtimeSuccess;
      expect(success.traffic, isNotNull);
      expect(success.traffic!.segmentCount, 5);
    });
  });

  group('不成功的分支不带路况', () {
    test('RealtimeUnavailable 是 unavailable 而不是 success', () async {
      final _FakePoster poster = _FakePoster('{"status":"1","hasReal":"0","msg":"暂无数据"}');
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      expect(result, isA<RealtimeUnavailable>());
    });

    test('RealtimeError 带失败码', () async {
      final _FakePoster poster = _FakePoster('{"status":"-1","desc":"暂无车辆信息!"}');
      final RealtimeResult result = await _fetch(MygolbsClient(poster: poster));

      expect(result, isA<RealtimeError>());
      expect((result as RealtimeError).failure.code, isNotEmpty);
    });
  });

  group('RealtimeSuccess 构造函数兼容旧调用点', () {
    test('不传 traffic 时是 null', () {
      expect(RealtimeSuccess(<Vehicle>[]).traffic, isNull);
    });

    test('传了 traffic 能读回同一对象', () {
      final RoadTrafficSegments? traffic = RoadTrafficSegments.fromRaw(<Object?>[
        <String, Object?>{'co': 'red', 'speed': 180.0},
      ]);
      expect(traffic, isNotNull);
      expect(RealtimeSuccess(<Vehicle>[], traffic: traffic).traffic, same(traffic));
    });
  });
}
