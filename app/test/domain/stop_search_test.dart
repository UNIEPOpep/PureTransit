import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/policies/stop_search.dart';
import 'package:test/test.dart';

Stop _stop(String id, String name, [double lat = 26.5]) =>
    Stop(id: id, name: name, position: GeoPoint(lat, 106.7));

RouteDirection _line(String name, List<Stop> stops, {Direction direction = Direction.upper}) =>
    RouteDirection(
      route: Route(id: name, name: name, displayName: name),
      direction: direction,
      stops: stops,
    );

void main() {
  test('全名、前缀、连续子串依次命中，保留南北、圈号和括号', () {
    final index = StopSearchIndex([
      _line('1路', [
        _stop('t', '轨道明珠大道站'),
        _stop('m', '明珠大道（地铁站）'),
        _stop('n', '明珠大道'),
        _stop('s', '八匹马（南）'),
        _stop('b', '八匹马（北）'),
        _stop('a', '头桥①'),
        _stop('c', '头桥②'),
      ]),
    ]);
    List<String> names(String q) => index.search(q).map((hit) => hit.name).toList();
    expect(names(' 明珠大道 '), ['明珠大道', '明珠大道（地铁站）', '轨道明珠大道站']);
    expect(names('珠大'), containsAll(['明珠大道', '轨道明珠大道站', '明珠大道（地铁站）']));
    expect(names('明大'), isEmpty);
    expect(names('八匹马'), unorderedEquals(['八匹马（南）', '八匹马（北）']));
    expect(names('八匹马(北)'), ['八匹马（北）']);
    expect(names('头桥'), unorderedEquals(['头桥①', '头桥②']));
  });

  test('同址不同线路一次展示；同名异侧不按线路数计站台，优先最近站牌', () {
    final index = StopSearchIndex([
      _line('204路', [_stop('a', '明珠大道')]),
      _line('210路', [_stop('b', '明珠大道')]),
      _line('204路', [_stop('c', '明珠大道', 26.501)], direction: Direction.down),
    ]);
    final hit = index.search('珠大', userPosition: const GeoPoint(26.501, 106.7)).single;
    expect(hit.name, '明珠大道');
    expect(hit.platformCount, 2);
    expect(hit.routeNames, ['204路', '210路']);
    expect(hit.stopIds.first, 'c');
    expect(hit.stopIds, unorderedEquals(['a', 'b', 'c']));
    expect(hit.metersAway, 0);
    expect(index.search('珠大').single.metersAway, isNull);
    expect(index.search('珠大').single.stopIds.first, 'a');
  });

  test('临近的不同站牌不吞并；远处同名站不串线，空 id 不产生无法打开的结果', () {
    final index = StopSearchIndex([
      _line('贵安2路', [_stop('a', '招呼站'), _stop('b', '招呼站', 26.50015)]),
      _line('白云33路', [_stop('c', '招呼站', 26.75), _stop('', '招呼站', 26.75)]),
      _line('3路', [_stop('', '未知站牌')]),
    ]);
    final hits = index.search('招呼站', userPosition: const GeoPoint(26.75, 106.7));
    expect(hits, hasLength(2));
    expect(hits.first.routeNames, ['白云33路']);
    expect(hits.first.stopIds, ['c']);
    expect(hits.last.platformCount, 2);
    // 定位在北侧，b 比 a 近约 16 米；默认打开实际较近的站牌。
    expect(hits.last.stopIds, ['b', 'a']);
    expect(index.search('未知'), isEmpty);
    expect(index.search('  '), isEmpty);
    expect(StopSearchIndex([]).search('明珠'), isEmpty);
  });

  test('同名四个坐标点归一行，500 米是检索范围，不沿近邻传递', () {
    final index = StopSearchIndex([
      _line('203路', [
        _stop('a', '轨道明珠大道站'),
        _stop('b', '轨道明珠大道站', 26.501),
        _stop('c', '轨道明珠大道站', 26.502),
        _stop('d', '轨道明珠大道站', 26.5037),
        _stop('e', '轨道明珠大道站', 26.507),
      ]),
    ]);
    final hits = index.search('轨道明珠');
    expect(hits.map((hit) => hit.platformCount), [4, 1]);
  });
}
