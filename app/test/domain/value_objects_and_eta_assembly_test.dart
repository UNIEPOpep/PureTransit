import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/arrival_estimate.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/favorite.dart';
import 'package:puretransit/domain/entities/metro_link.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/shared_segment.dart';
import 'package:puretransit/domain/entities/shared_stop.dart';
import 'package:puretransit/domain/entities/station_arrival.dart';
import 'package:puretransit/domain/entities/stop.dart';
import 'package:puretransit/domain/entities/stop_eta.dart';
import 'package:puretransit/domain/entities/vehicle.dart';
import 'package:puretransit/domain/policies/default_boarding_stop.dart';
import 'package:puretransit/domain/policies/nearby_eta_targets.dart';
import 'package:puretransit/domain/policies/station_eta_assembly.dart';
import 'package:test/test.dart';

final DateTime _at = DateTime.utc(2026, 12, 26, 8);

StationArrival _arrival({
  int stationIndex = 1,
  String? busNumber = '00712',
  int count = 2,
  double minutes = 4,
  int? meters = 600,
  String? tips,
}) {
  return StationArrival(
    stationIndex: stationIndex,
    busNumber: busNumber,
    busToStationCount: count,
    busToStationMinutes: minutes,
    busToStationMeters: meters,
    busToStationTips: tips,
  );
}

void main() {
  group('assembleStopEta 三态与数值边界（docs/ETA.md §5.3，R2）', () {
    test('站序为负抛 Failure(parseTypeMismatch)，不猜不纠正', () {
      expect(
        () =>
            assembleStopEta(stationIndex: -1, arrivals: const <StationArrival>[], computedAt: _at),
        throwsA(
          isA<Failure>().having((Failure f) => f.code, 'code', ErrorCodes.parseTypeMismatch.code),
        ),
      );
    });

    test('返回的站序与请求不一致时整体放弃返回 null，不挑最像的一条', () {
      final StopEta? result = assembleStopEta(
        stationIndex: 2,
        arrivals: <StationArrival>[_arrival(stationIndex: 2), _arrival(stationIndex: 3)],
        computedAt: _at,
      );
      expect(result, isNull);
    });

    test('空数组记为无预测而不是未发车或 0 分钟', () {
      final StopEta? result = assembleStopEta(
        stationIndex: 0,
        arrivals: const <StationArrival>[],
        computedAt: _at,
      );
      expect(result, isNotNull);
      expect(result!.availability, EtaAvailability.noPrediction);
      expect(result.estimates, isEmpty);
    });

    test('全部等待发车且无 tips 或为等待发文案时返回 notDeparted', () {
      for (final String? tips in <String?>[null, '等待发车']) {
        final StopEta? result = assembleStopEta(
          stationIndex: 3,
          arrivals: <StationArrival>[
            _arrival(stationIndex: 3, count: -1, minutes: -1, meters: 0, tips: tips),
            _arrival(stationIndex: 3, busNumber: '', count: -1, minutes: -1, meters: 0, tips: tips),
          ],
          computedAt: _at,
        );
        expect(result?.availability, EtaAvailability.notDeparted);
        expect(result?.emptyLabel, '首班未发车');
      }
    });

    test('count=-1 但 tips 为已过末班时刻时返回无预测，不冒充首班未发车', () {
      final StopEta? result = assembleStopEta(
        stationIndex: 3,
        arrivals: <StationArrival>[
          _arrival(stationIndex: 3, count: -1, minutes: -1, meters: 0, tips: '已过末班时刻'),
        ],
        computedAt: _at,
      );
      expect(result?.availability, EtaAvailability.noPrediction);
      expect(result?.emptyLabel, '暂无预测');
    });

    test('混合等待与在途时只保留在途车，分钟四舍五入到秒、负分钟钳 0、站数与距离原样透传', () {
      final StopEta? result = assembleStopEta(
        stationIndex: 1,
        arrivals: <StationArrival>[
          _arrival(stationIndex: 1, busNumber: '', count: -1, minutes: -1, meters: 0, tips: '等待发车'),
          _arrival(stationIndex: 1, busNumber: '00712', count: 2, minutes: 4.5, meters: 800),
          _arrival(stationIndex: 1, busNumber: '00009', count: 0, minutes: 0, meters: 0),
          _arrival(stationIndex: 1, busNumber: '00010', count: 1, minutes: -0.4, meters: null),
        ],
        computedAt: _at,
      );
      expect(result?.availability, EtaAvailability.available);
      expect(result?.emptyLabel, '');
      final List<ArrivalEstimate> estimates = result!.estimates;
      expect(estimates.map((ArrivalEstimate e) => e.p50), <Duration>[
        Duration.zero,
        Duration.zero,
        const Duration(seconds: 270),
      ]);
      final ArrivalEstimate arrived = estimates.firstWhere((ArrivalEstimate e) => e.hasArrived);
      expect(arrived.stopsAway, 0);
      expect(arrived.metersAway, isNull, reason: '构造器将 0 米归一为 null（docs/ETA.md §2.4）');
      expect(arrived.busNumber, '00009');
      expect(arrived.confidence, Confidence.low);
      final ArrivalEstimate negativeMinutes = estimates[1];
      expect(negativeMinutes.stopsAway, 1);
      expect(negativeMinutes.metersAway, isNull);
    });
  });

  group('StationArrival 与 StopEta 不变量', () {
    test('StationArrival 区分等待发车、已到站与文本输出', () {
      final StationArrival waiting = _arrival(count: -1);
      expect(waiting.isWaitingToDepart, isTrue);
      expect(waiting.hasArrived, isFalse);
      final StationArrival arrived = _arrival(count: 0);
      expect(arrived.isWaitingToDepart, isFalse);
      expect(arrived.hasArrived, isTrue);
      expect(arrived.toString(), contains('count=0'));
      expect(arrived.toString(), contains('bus=00712'));
    });

    test('StopEta 拒绝负站序、不可用估计与 available 空列表', () {
      expect(
        () => StopEta(
          stationIndex: -1,
          estimates: const <ArrivalEstimate>[],
          availability: EtaAvailability.noPrediction,
        ),
        throwsArgumentError,
      );
      expect(
        () => StopEta(
          stationIndex: 0,
          estimates: <ArrivalEstimate>[ArrivalEstimate.unavailable(computedAt: _at)],
          availability: EtaAvailability.noPrediction,
        ),
        throwsArgumentError,
      );
      expect(
        () => StopEta(
          stationIndex: 0,
          estimates: const <ArrivalEstimate>[],
          availability: EtaAvailability.available,
        ),
        throwsArgumentError,
      );
    });

    test('StopEta 判等、hashCode、toString 与输入列表不可变排序', () {
      final ArrivalEstimate slow = ArrivalEstimate(
        p10: const Duration(minutes: 5),
        p50: const Duration(minutes: 6),
        p90: const Duration(minutes: 7),
        confidence: Confidence.low,
        basis: EtaBasis.upstreamPoint,
        computedAt: _at,
      );
      final ArrivalEstimate fast = ArrivalEstimate(
        p10: const Duration(minutes: 1),
        p50: const Duration(minutes: 2),
        p90: const Duration(minutes: 3),
        confidence: Confidence.low,
        basis: EtaBasis.upstreamPoint,
        computedAt: _at,
      );
      final List<ArrivalEstimate> source = <ArrivalEstimate>[slow, fast];
      final StopEta a = StopEta(
        stationIndex: 2,
        estimates: source,
        availability: EtaAvailability.available,
      );
      final StopEta b = StopEta(
        stationIndex: 2,
        estimates: <ArrivalEstimate>[fast, slow],
        availability: EtaAvailability.available,
      );
      expect(source.first, slow, reason: '构造器不得修改调用方列表');
      expect(a.estimates, <ArrivalEstimate>[fast, slow]);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        StopEta(
          stationIndex: 2,
          estimates: <ArrivalEstimate>[fast],
          availability: EtaAvailability.available,
        ),
        isNot(a),
      );
      expect(
        StopEta(stationIndex: 3, estimates: a.estimates, availability: EtaAvailability.available),
        isNot(a),
      );
      expect(a.toString(), contains('stationIndex: 2'));
    });
  });

  group('领域值对象相等性、hashCode 与诊断文本（Map diff 与集合去重依赖）', () {
    test('Vehicle 相等性区分各字段且 toString 不输出精确坐标', () {
      const GeoPoint pos = GeoPoint(26.647012, 106.630212);
      final Vehicle base = Vehicle(
        busNumber: '00712',
        status: VehicleStatus.moving,
        statusTypeRaw: '2',
        position: pos,
        observedAt: _at,
        focusStationName: '明珠大道',
        focusStationPosition: const GeoPoint(26.65, 106.63),
        distanceToNextStopMeters: 300,
        headingDegrees: 45,
        stationIndex: 2,
        busType: '无障碍',
      );
      Vehicle copyWith({
        String busNumber = '00712',
        VehicleStatus status = VehicleStatus.moving,
        String statusTypeRaw = '2',
        GeoPoint position = pos,
        DateTime? observedAt,
        String? focusStationName = '明珠大道',
        GeoPoint? focusStationPosition = const GeoPoint(26.65, 106.63),
        double? distanceToNextStopMeters = 300,
        double? headingDegrees = 45,
        int? stationIndex = 2,
        String? busType = '无障碍',
      }) {
        return Vehicle(
          busNumber: busNumber,
          status: status,
          statusTypeRaw: statusTypeRaw,
          position: position,
          observedAt: observedAt ?? _at,
          focusStationName: focusStationName,
          focusStationPosition: focusStationPosition,
          distanceToNextStopMeters: distanceToNextStopMeters,
          headingDegrees: headingDegrees,
          stationIndex: stationIndex,
          busType: busType,
        );
      }

      expect(base, copyWith());
      expect(base.hashCode, copyWith().hashCode);
      for (final Vehicle other in <Vehicle>[
        copyWith(busNumber: '00713'),
        copyWith(status: VehicleStatus.unknown),
        copyWith(statusTypeRaw: '3'),
        copyWith(position: const GeoPoint(26.64, 106.63)),
        copyWith(observedAt: _at.add(const Duration(seconds: 1))),
        copyWith(focusStationName: null),
        copyWith(focusStationPosition: null),
        copyWith(distanceToNextStopMeters: 301),
        copyWith(headingDegrees: 46),
        copyWith(stationIndex: 3),
        copyWith(busType: null),
      ]) {
        expect(base, isNot(other));
      }
      expect(base.toString(), isNot(contains('26.647012')));
      expect(base.toString(), contains('00712'));
    });

    test('MetroLink 判等、分组与 toString', () {
      const MetroLink a = MetroLink(stationSequence: 4, metroLine: '3号线', metroColor: 'f11b04');
      const MetroLink a2 = MetroLink(stationSequence: 4, metroLine: '3号线', metroColor: 'f11b04');
      const MetroLink other = MetroLink(stationSequence: 4, metroLine: '1号线', metroColor: '00aa00');
      expect(a, a2);
      expect(a.hashCode, a2.hashCode);
      expect(a, isNot(other));
      expect(a, isNot(const MetroLink(stationSequence: 5, metroLine: '3号线', metroColor: 'f11b04')));
      expect(a.toString(), contains('3号线'));
      final Map<int, List<MetroLink>> grouped = groupMetroLinksBySequence(<MetroLink>[a, other]);
      expect(grouped[4], <MetroLink>[a, other]);
    });

    test('StopOccurrence 与 SharedStop 判等、首站坐标锚点与线路去重', () {
      const Stop s1 = Stop(id: 'a', name: '头桥②', position: GeoPoint(26.6, 106.6));
      const Stop s2 = Stop(id: 'b', name: '头桥', position: GeoPoint(26.6001, 106.6001));
      const StopOccurrence o1 = StopOccurrence(routeKey: '1路/upper', stop: s1);
      const StopOccurrence o2 = StopOccurrence(routeKey: '1路/upper', stop: s2);
      const StopOccurrence o3 = StopOccurrence(routeKey: '2路/upper', stop: s2);
      expect(o1, const StopOccurrence(routeKey: '1路/upper', stop: s1));
      expect(o1.hashCode, const StopOccurrence(routeKey: '1路/upper', stop: s1).hashCode);
      expect(o1, isNot(o2));
      expect(o1.toString(), contains('头桥②'));

      final SharedStop shared = SharedStop(
        normalizedName: '头桥',
        occurrences: <StopOccurrence>[o1, o2, o3],
      );
      final SharedStop same = SharedStop(
        normalizedName: '头桥',
        occurrences: <StopOccurrence>[
          const StopOccurrence(routeKey: '1路/upper', stop: s1),
          const StopOccurrence(routeKey: '1路/upper', stop: s2),
          const StopOccurrence(routeKey: '2路/upper', stop: s2),
        ],
      );
      expect(shared, same);
      expect(shared.hashCode, same.hashCode);
      expect(shared.routeKeys, <String>['1路/upper', '2路/upper']);
      expect(shared.routeCount, 2);
      expect(shared.anchor, s1);
      expect(shared.toString(), contains('3 routes'));
      expect(
        shared,
        isNot(SharedStop(normalizedName: '其它', occurrences: <StopOccurrence>[o1, o2, o3])),
      );
      expect(shared, isNot(SharedStop(normalizedName: '头桥', occurrences: <StopOccurrence>[o1])));
      expect(
        shared,
        isNot(SharedStop(normalizedName: '头桥', occurrences: <StopOccurrence>[o3, o2, o1])),
      );
    });

    test('SharedSegment 判等、长度与 toString', () {
      SharedSegment seg(List<StopOccurrence> occ, List<String> keys) => SharedSegment(
        stops: <SharedStop>[
          for (final StopOccurrence o in occ)
            SharedStop(normalizedName: o.stop.name, occurrences: <StopOccurrence>[o]),
        ],
        routeKeys: keys,
      );
      final List<StopOccurrence> occ = <StopOccurrence>[
        const StopOccurrence(
          routeKey: '1路/upper',
          stop: Stop(id: '1', name: '甲', position: GeoPoint(26.6, 106.6)),
        ),
        const StopOccurrence(
          routeKey: '2路/upper',
          stop: Stop(id: '2', name: '乙', position: GeoPoint(26.6, 106.6)),
        ),
      ];
      final SharedSegment s = seg(occ, <String>['1路/upper', '2路/upper']);
      expect(s.length, 2);
      expect(s, seg(List<StopOccurrence>.of(occ), <String>['1路/upper', '2路/upper']));
      expect(
        s.hashCode,
        seg(List<StopOccurrence>.of(occ), <String>['1路/upper', '2路/upper']).hashCode,
      );
      expect(s, isNot(seg(occ.reversed.toList(), <String>['1路/upper', '2路/upper'])));
      expect(s, isNot(seg(occ, <String>['1路/upper', '3路/upper'])));
      expect(
        () => SharedSegment(stops: s.stops.sublist(0, 1), routeKeys: s.routeKeys),
        throwsA(isA<AssertionError>()),
        reason: '共线段契约要求至少 2 个共站',
      );
      expect(s.toString(), contains('2 stops'));
    });

    test('NearbyStop 判等与距离文本', () {
      const Stop stop = Stop(id: 'n1', name: '花桐北路', position: GeoPoint(26.4, 106.6));
      const NearbyStop a = NearbyStop(stop: stop, distanceMeters: 310);
      expect(a, const NearbyStop(stop: stop, distanceMeters: 310));
      expect(a.hashCode, const NearbyStop(stop: stop, distanceMeters: 310).hashCode);
      expect(a, isNot(const NearbyStop(stop: stop, distanceMeters: 311)));
      expect(a.toString(), contains('310m'));
    });

    test('DefaultBoarding 三种结果的判等与诊断文本', () {
      const DefaultBoardingChosen c1 = DefaultBoardingChosen(1, 300.5);
      expect(c1, const DefaultBoardingChosen(1, 300.5));
      expect(c1.hashCode, const DefaultBoardingChosen(1, 300.5).hashCode);
      expect(c1, isNot(const DefaultBoardingChosen(2, 300.5)));
      expect(c1, isNot(const DefaultBoardingChosen(1, 301)));
      expect(c1.toString(), contains('300.5m'));
      expect(const DefaultBoardingNoCandidate(), isA<DefaultBoardingNoCandidate>());
      expect(const DefaultBoardingNoCandidate().toString(), 'DefaultBoardingNoCandidate()');
      const DefaultBoardingAmbiguous amb = DefaultBoardingAmbiguous(320);
      expect(amb.toString(), contains('320.0m'));
    });

    test('NearbyEtaTarget 判等、键与文本', () {
      const RouteDirectionKey key = RouteDirectionKey(routeName: '248路', direction: Direction.down);
      const NearbyEtaTarget t = NearbyEtaTarget(
        directionKey: key,
        direction: Direction.down,
        stationIndex: 4,
        stopId: 's1',
        stopName: '明珠大道',
      );
      const NearbyEtaTarget t2 = NearbyEtaTarget(
        directionKey: key,
        direction: Direction.down,
        stationIndex: 4,
        stopId: 's1',
        stopName: '另一个读法名',
      );
      expect(t, t2, reason: 'stopName 不参与判等');
      expect(t.hashCode, t2.hashCode);
      expect(t.key, endsWith('#4'));
      expect(
        t,
        isNot(
          const NearbyEtaTarget(
            directionKey: key,
            direction: Direction.down,
            stationIndex: 5,
            stopId: 's1',
            stopName: '明珠大道',
          ),
        ),
      );
      expect(t.toString(), contains('明珠大道'));
    });

    test('Route、RouteDirection 与 Favorite 判等、标志位与诊断文本', () {
      const Route r = Route(id: 'r1', name: '248路', displayName: '248', firstLast: '06:00-21:00');
      expect(r, const Route(id: 'r1', name: '248路', displayName: '248', firstLast: '06:00-21:00'));
      expect(
        r.hashCode,
        const Route(id: 'r1', name: '248路', displayName: '248', firstLast: '06:00-21:00').hashCode,
      );
      expect(r, isNot(const Route(id: 'r2', name: '248路', displayName: '248')));
      expect(r, isNot(const Route(id: 'r1', name: '248路', displayName: '248', idIsFallback: true)));
      expect(r.toString(), contains('fallback: false'));

      RouteDirection dir({
        List<Stop> stops = const <Stop>[Stop(id: 's', name: 'A', position: GeoPoint(26.6, 106.6))],
        String? first = '06:00',
        String? last = '21:00',
        double? fare = 2,
        String fareRaw = '票价2元',
      }) => RouteDirection(
        route: r,
        direction: Direction.down,
        stops: stops,
        firstTime: first,
        lastTime: last,
        segmentCount: 1,
        fareYuan: fare,
        fareRaw: fareRaw,
      );
      final RouteDirection d = dir();
      expect(d.key, '248路/down');
      expect(d.hasFare, isTrue);
      expect(d.hasFirstLast, isTrue);
      expect(d, dir());
      expect(d.hashCode, dir().hashCode);
      expect(d, isNot(dir(fare: null, fareRaw: '')));
      expect(d, isNot(dir(stops: const <Stop>[])));
      expect(d.toString(), contains('1 stops'));

      final Favorite fav = Favorite(
        id: 3,
        key: const FavoriteKey(
          kind: FavoriteKind.direction,
          targetId: '248路',
          direction: Direction.down,
        ),
        displayName: '248路',
        createdAt: _at,
        sortOrder: 1,
      );
      expect(fav.isPersisted, isTrue);
      expect(
        fav,
        Favorite(
          id: 3,
          key: const FavoriteKey(
            kind: FavoriteKind.direction,
            targetId: '248路',
            direction: Direction.down,
          ),
          displayName: '248路',
          createdAt: _at,
          sortOrder: 1,
        ),
      );
      final Favorite favCopy = Favorite(
        id: 3,
        key: const FavoriteKey(
          kind: FavoriteKind.direction,
          targetId: '248路',
          direction: Direction.down,
        ),
        displayName: '248路',
        createdAt: _at,
        sortOrder: 1,
      );
      expect(fav.hashCode, favCopy.hashCode);
      expect(fav.toString(), contains('#1'));
      expect(
        Favorite(id: 0, key: fav.key, displayName: fav.displayName, createdAt: _at),
        isNot(fav),
      );
      expect(
        fav,
        isNot(Favorite(id: 4, key: fav.key, displayName: fav.displayName, createdAt: _at)),
      );
      expect(fav, isNot(Favorite(id: 3, key: fav.key, displayName: '其它', createdAt: _at)));
      expect(
        fav,
        isNot(
          Favorite(
            id: 3,
            key: fav.key,
            displayName: '248路',
            createdAt: _at.add(const Duration(days: 1)),
          ),
        ),
      );
      expect(Favorite(id: 0, key: fav.key, displayName: 'x', createdAt: _at).isPersisted, isFalse);
    });
  });
}
