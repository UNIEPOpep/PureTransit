/// 读命令的**请求字段**契约：每条命令都必须带 `CITYNAME` + `CITYCODE`。
///
/// 背景（2026-11-16 真机实测）：漏掉这两个字段时上游回 **HTTP 500**
/// （Tomcat 错误页，不是 JSON），且不带任何提示。只带其中一个也不够。
///
/// 为什么这条必须在客户端层测：既有的
/// `test/data/mygolbs/read_commands_contract_test.dart` 只断言**响应**
/// 形态，全用 fixture，永远不会发现「我们发出去的请求少字段」——
/// 那正是五处字段构造同时漏掉城市参数却 566 项测试全绿的原因。
///
/// 这里注入一个记录型 [FormPoster]，把真正发出去的 `fields` 抓下来断言。
/// 不碰网络（`AGENTS.md` R4），也不需要 `EndpointVault` 之外的任何配置。
library;

import 'package:puretransit/data/mygolbs/client.dart';
import 'package:puretransit/data/mygolbs/form_poster.dart';
import 'package:test/test.dart';

/// 记录每次 `postForm` 的字段，并回一个能被解析成「空结果」的响应。
///
/// 返回体按命令给最小合法形态：只要 `status` 是 `"1"`，各命令的解析器都会
/// 走「空数组 / 无车」分支，不会因为字段缺失而提前 return ——
/// 我们关心的是**请求发出去之前**构造的字段，响应内容不重要。
final class _RecordingPoster implements FormPoster {
  final List<Map<String, String>> calls = <Map<String, String>>[];

  @override
  Future<FormResponse> postForm({required String url, required Map<String, String> fields}) async {
    calls.add(Map<String, String>.of(fields));
    return const FormResponse(
      statusCode: 200,
      body: '{"status":1,"list":[],"data":[],"buslines":[],"busstations":[]}',
    );
  }
}

void main() {
  late _RecordingPoster poster;
  late MygolbsClient client;

  setUp(() {
    poster = _RecordingPoster();
    client = MygolbsClient(poster: poster);
  });

  /// 断言最近一次请求带齐了城市字段。
  void expectCityFields(String label) {
    expect(poster.calls, isNotEmpty, reason: '$label 没有发出任何请求');
    final fields = poster.calls.last;
    expect(fields['CITYNAME'], '贵阳市', reason: '$label 漏了 CITYNAME，上游会回 HTTP 500（不是 JSON，没有提示）');
    expect(fields['CITYCODE'], '520100', reason: '$label 漏了 CITYCODE，同样 HTTP 500');
  }

  group('每条读命令都带 CITYNAME + CITYCODE（真机 500 的回归）', () {
    test('CMD=104 实时车辆', () async {
      await client.fetchRealtimeVehicles(lineName: '1路', direction: '1');
      expect(poster.calls.single['CMD'], '104');
      expectCityFields('CMD=104');
    });

    test('CMD=104 实时车辆（带 STATIONORDER）', () async {
      await client.fetchRealtimeVehicles(lineName: '1路', direction: '1', stationOrder: 3);
      expect(poster.calls.single['STATIONORDER'], '3');
      expectCityFields('CMD=104 + STATIONORDER');
    });

    test('CMD=103 站表', () async {
      await client.fetchRouteStations(lineName: '1路', direction: '1');
      expect(poster.calls.single['CMD'], '103');
      expectCityFields('CMD=103');
    });

    test('CMD=106 周边站点', () async {
      await client.fetchNearbyStops(latitude: 26.6470, longitude: 106.6302);
      expect(poster.calls.single['CMD'], '106');
      expectCityFields('CMD=106');
    });

    test('CMD=102 线路搜索', () async {
      await client.searchLines(query: '3');
      expect(poster.calls.first['CMD'], '102');
      expectCityFields('CMD=102');
    });

    test('CMD=115 站点经停线路', () async {
      await client.fetchStationRoutes(stationName: '火车站');
      expect(poster.calls.single['CMD'], '115');
      expectCityFields('CMD=115');
    });
  });

  group('城市字段不挤掉各命令自己的参数', () {
    test('CMD=104 的 LINENAME 与 DIRECTION 都还在', () async {
      await client.fetchRealtimeVehicles(lineName: '3路', direction: '2');
      final fields = poster.calls.single;
      expect(fields['LINENAME'], '3路');
      expect(fields['DIRECTION'], '2');
    });

    test('CMD=103 的 LINENAME 与 DIRECTION 都还在', () async {
      await client.fetchRouteStations(lineName: '3路', direction: '2');
      final fields = poster.calls.single;
      expect(fields['LINENAME'], '3路');
      expect(fields['DIRECTION'], '2');
    });

    test('CMD=106 的 LAT 与 LNG 都还在，且是 8 位小数', () async {
      await client.fetchNearbyStops(latitude: 26.647, longitude: 106.6302);
      final fields = poster.calls.single;
      expect(fields['LAT'], '26.64700000');
      expect(fields['LNG'], '106.63020000');
    });

    test('CMD=115 的 STATIONNAME 还在', () async {
      await client.fetchStationRoutes(stationName: '火车站');
      expect(poster.calls.single['STATIONNAME'], '火车站');
    });
  });
}
