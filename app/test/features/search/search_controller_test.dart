/// 搜索控制器测试（T3.1 搜索 UI 的可测部分）。
///
/// 被测三件事：
/// 1. **防抖**：连续输入只发一次请求（拼音输入法一个词会触发 5 次 `onChanged`）。
/// 2. **代数**：「搜 3」的慢响应不得覆盖「搜 35」的快响应。这是纯 UI 层最
///    容易写错、也最难在真机上复现的一类 bug，必须有测试钉住。
/// 3. **空结果不是失败**：`LineSearchSuccess` 空列表 → `SearchSuccess` 空列表。
///
/// 用假仓储，不碰网络（AGENTS.md R4）。
library;

import 'dart:async';

import 'package:puretransit/core/error/error_codes.dart';
import 'package:puretransit/core/error/failure.dart';
import 'package:puretransit/domain/entities/direction.dart';
import 'package:puretransit/domain/entities/line_entry.dart';
import 'package:puretransit/domain/entities/line_search_result.dart';
import 'package:puretransit/domain/entities/nearby_stop.dart';
import 'package:puretransit/domain/entities/nearby_stops_result.dart';
import 'package:puretransit/domain/entities/route.dart';
import 'package:puretransit/domain/entities/route_direction.dart';
import 'package:puretransit/domain/entities/route_direction_key.dart';
import 'package:puretransit/domain/entities/route_stations_result.dart';
import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/domain/repositories/route_search_repository.dart';
import 'package:puretransit/features/search/search_controller.dart';
import 'package:test/test.dart';

Route _route(String name) => Route(id: name, name: name, displayName: name.replaceAll('路', ''));

LineEntry _entry(String name, {List<Direction> directions = const <Direction>[]}) =>
    LineEntry(route: _route(name), directions: directions);

/// 假仓储：每次 `searchLines` 挂起，由测试决定什么时候、以什么回答。
final class _FakeRepository implements RouteSearchRepository {
  final List<String> queries = <String>[];
  final List<Completer<LineSearchResult>> pending = <Completer<LineSearchResult>>[];

  /// 模拟「端点保管未生成」这类**非 Failure** 的异常。
  ///
  /// 真实的 `EndpointVault.reveal()` 在 `vaultGenerated == false` 时抛
  /// `StateError`，它不是 `Failure`，曾让搜索框永久停在「正在搜索…」。
  bool throwOnSearch = false;
  bool throwOnStations = false;

  /// 用来验证「代数」的额外延迟控制。
  @override
  Future<LineSearchResult> searchLines({required String query}) {
    queries.add(query);
    if (throwOnSearch) {
      throw StateError('端点尚未生成');
    }
    final completer = Completer<LineSearchResult>();
    pending.add(completer);
    return completer.future;
  }

  @override
  Future<RouteStationsResult> stationsOf({required RouteDirectionKey key}) async {
    if (throwOnStations) {
      throw StateError('端点尚未生成');
    }
    return RouteStationsError(Failure.of(ErrorCodes.upstreamNoData));
  }

  @override
  Future<LineSearchResult> routesOfStation({required String stationName}) async =>
      LineSearchSuccess(query: stationName, rawCount: 0, entries: const <LineEntry>[]);

  @override
  Future<NearbyStopsResult> nearbyStops({required GeoPoint center}) async =>
      const NearbyStopsSuccess(<NearbyStop>[]);
}

void main() {
  test('searchDebounce: 线路输入停顿 120ms 后再发请求', () {
    expect(searchDebounce, const Duration(milliseconds: 120));
  });

  group('RouteSearchController 防抖', () {
    test('连续输入只发最后一次请求', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(milliseconds: 10),
      );
      addTearDown(controller.dispose);

      controller.updateQuery('1');
      controller.updateQuery('13');
      controller.updateQuery('13路');

      // 防抖窗口内一次都不该发。
      expect(repo.queries, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(repo.queries, <String>['13路']);
    });

    test('清空输入取消在途请求并回到 idle', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(milliseconds: 10),
      );
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      expect(controller.state, isA<SearchInFlight>());

      controller.clear();
      expect(controller.state, isA<SearchIdle>());
      expect(controller.query, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(repo.queries, isEmpty);
    });

    test('输入为空串直接 idle，不发请求', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(milliseconds: 10),
      );
      addTearDown(controller.dispose);

      controller.updateQuery('   ');
      expect(controller.state, isA<SearchIdle>());
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(repo.queries, isEmpty);
    });

    test('相同文本不重复触发（防抖后回写输入框时不会再发一次）', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(milliseconds: 10),
      );
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      controller.updateQuery('3');
      controller.updateQuery(' 3 ');
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(repo.queries, <String>['3']);
    });
  });

  group('RouteSearchController 状态', () {
    test('空结果是成功态而不是失败态', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('999');
      await Future<void>.delayed(Duration.zero);
      repo.pending.single.complete(
        LineSearchSuccess(query: '999', rawCount: 0, entries: const <LineEntry>[]),
      );
      await Future<void>.delayed(Duration.zero);

      final state = controller.state;
      expect(state, isA<SearchSuccess>());
      expect((state as SearchSuccess).entries, isEmpty);
      expect(state.rawCount, 0);
    });

    test('rawCount 保留上游条数，供 UI 说明「过滤掉了多少」', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      repo.pending.single.complete(
        LineSearchSuccess(query: '3', rawCount: 473, entries: <LineEntry>[_entry('3路')]),
      );
      await Future<void>.delayed(Duration.zero);

      final state = controller.state as SearchSuccess;
      expect(state.rawCount, 473);
      expect(state.entries.length, 1);
    });

    test('失败折成 SearchFailure，不抛出', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      repo.pending.single.complete(LineSearchError(Failure.of(ErrorCodes.netTimeout)));
      await Future<void>.delayed(Duration.zero);

      final state = controller.state;
      expect(state, isA<SearchFailure>());
      expect((state as SearchFailure).failure.code, 'NET_TIMEOUT');
    });

    test('仓储抛 Failure 也被折成 SearchFailure', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      repo.pending.single.completeError(Failure.of(ErrorCodes.netOffline));
      await Future<void>.delayed(Duration.zero);

      expect(controller.state, isA<SearchFailure>());
    });

    test('旧请求返回时被丢弃（搜 3 的慢响应不能覆盖搜 35 的快响应）', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      final Completer<LineSearchResult> slow = repo.pending[0];

      controller.updateQuery('35');
      await Future<void>.delayed(Duration.zero);
      final Completer<LineSearchResult> fast = repo.pending[1];

      // 后发的先回 —— 只有它该被采纳。
      fast.complete(
        LineSearchSuccess(query: '35', rawCount: 1, entries: <LineEntry>[_entry('35路')]),
      );
      await Future<void>.delayed(Duration.zero);
      expect((controller.state as SearchSuccess).query, '35');

      // 先发的后回 —— 必须被丢掉。
      slow.complete(LineSearchSuccess(query: '3', rawCount: 1, entries: <LineEntry>[_entry('3路')]));
      await Future<void>.delayed(Duration.zero);
      expect((controller.state as SearchSuccess).query, '35');
      expect((controller.state as SearchSuccess).entries.single.name, '35路');
    });

    test('已改搜站名，防抖期间返回的旧线路不能盖住新输入', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(seconds: 3),
      );
      addTearDown(controller.dispose);
      controller.updateQuery('3');
      final Future<void> first = controller.submit();
      controller.updateQuery('明珠');
      repo.pending.single.complete(
        LineSearchSuccess(query: '3', rawCount: 1, entries: <LineEntry>[_entry('3路')]),
      );
      await first;
      expect(controller.state, isA<SearchInFlight>());
      expect(controller.query, '明珠');
    });

    test('清空后迟到的结果不会把 idle 顶掉', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      controller.clear();
      repo.pending.single.complete(
        LineSearchSuccess(query: '3', rawCount: 1, entries: <LineEntry>[_entry('3路')]),
      );
      await Future<void>.delayed(Duration.zero);

      expect(controller.state, isA<SearchIdle>());
    });

    test('submit 跳过防抖立即发请求', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      expect(repo.queries, isEmpty);
      final Future<void> submitted = controller.submit();
      expect(repo.queries, <String>['3']);
      repo.pending.single.complete(
        LineSearchSuccess(query: '3', rawCount: 1, entries: <LineEntry>[_entry('3路')]),
      );
      await submitted;
      expect(controller.state, isA<SearchSuccess>());
    });

    test('submit 在空输入时什么都不做', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(
        repository: repo,
        debounce: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);

      await controller.submit();
      expect(repo.queries, isEmpty);
    });

    test('dispose 后迟到的结果不 notify（避免 dispose 后 setState）', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      controller.dispose();
      // dispose 之后 complete：不应抛 `A ChangeNotifier was used after dispose`。
      repo.pending.single.complete(
        LineSearchSuccess(query: '3', rawCount: 1, entries: <LineEntry>[_entry('3路')]),
      );
      await Future<void>.delayed(Duration.zero);
    });
  });

  group('RouteSearchController.resolveDirection', () {
    test('stationIndex 越界返回 null 且不请求上游', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      final entry = _entry('3路', directions: <Direction>[Direction.upper]);
      expect(await controller.resolveDirection(entry: entry, directionIndex: 1), isNull);
      expect(await controller.resolveDirection(entry: entry, directionIndex: -1), isNull);
    });

    test('站表为空时不产出空 RouteDirection，并记下失败原因', () async {
      final repo = _FakeRepository();
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      final entry = _entry('3路', directions: <Direction>[Direction.upper]);
      final RouteDirection? resolved = await controller.resolveDirection(
        entry: entry,
        directionIndex: 0,
      );
      expect(resolved, isNull);
      // 空站表是「上游这次没给」，不是「这条线没有站」。
      expect(controller.lastFailure?.code, 'UPSTREAM_NO_DATA');
    });
  });

  // 真机回归（2026-11-16）：端点保管未生成时 `reveal()` 抛 `StateError`，
  // 它不是 `Failure`，于是异常一路冒到 `unawaited` 里，搜索框永久停在
  // 「正在搜索…」。用户看到的是一个不动的转圈，而不是任何错误。
  //
  // 这两条测的是「非 Failure 的异常也必须落到一个可见终态」—— 它们
  // 在修复前会红：`_state` 一直停在 `SearchInFlight`。
  group('非 Failure 异常必须落到终态（R10）', () {
    test('searchLines 抛 StateError 时折成 CLIENT_BUILD_INCOMPLETE', () async {
      final repo = _FakeRepository()..throwOnSearch = true;
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      controller.updateQuery('3');
      await Future<void>.delayed(Duration.zero);
      // 防抖到期后才会真正 _run。
      await Future<void>.delayed(const Duration(milliseconds: 5));

      final state = controller.state;
      expect(state, isA<SearchFailure>(), reason: '不能停在 SearchInFlight');
      expect(
        (state as SearchFailure).failure.code,
        'CLIENT_BUILD_INCOMPLETE',
        reason: '请求没发出去，不能报成网络或上游错误',
      );
    });

    test('stationsOf 抛 StateError 时记下 CLIENT_BUILD_INCOMPLETE 而不是静默 null', () async {
      final repo = _FakeRepository()..throwOnStations = true;
      final controller = RouteSearchController(repository: repo, debounce: Duration.zero);
      addTearDown(controller.dispose);

      final entry = _entry('3路', directions: <Direction>[Direction.upper]);
      final RouteDirection? resolved = await controller.resolveDirection(
        entry: entry,
        directionIndex: 0,
      );
      expect(resolved, isNull);
      expect(
        controller.lastFailure?.code,
        'CLIENT_BUILD_INCOMPLETE',
        reason: '静默返回 null 会让人以为这条线没有站表',
      );
    });
  });
}
