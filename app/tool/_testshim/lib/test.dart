// 最小 `package:test` 兼容层，供本沙箱内无法运行 `dart test` 时使用。
//
// 为什么需要它：本机沙箱禁止子进程与信号处理器，`dart test` / `flutter test`
// 分别在 ①native assets 钩子 spawn `cmd.exe` ②测试包安装 SIGINT handler
// 两处被拒（见 docs/ai/notes/）。但测试文件本身是纯 Dart，只要把
// `package:test` 换成这个 shim，就能用 `dart --disable-dart-dev` 直接跑。
//
// 覆盖范围**仅限本仓库 app/test/ 实际用到的 API**：
//   group / test / setUp / tearDown / expect / expectLater
//   isTrue isFalse isNull isNotNull isEmpty isNotEmpty hasLength isA
//   contains isNot equals anything closeTo throwsA
//   lessThan lessThanOrEqualTo greaterThan
//   isBefore isAfter（以扩展形式挂在 Matcher 上）
//   Matcher.having
// 不支持的 API 会直接抛 UnimplementedError，而不是静默通过。
library;

import 'dart:async';

// ---------------------------------------------------------------------------
// 结果收集
// ---------------------------------------------------------------------------

class _Failure implements Exception {
  _Failure(this.message);
  final String message;
  @override
  String toString() => message;
}

class _Test {
  _Test(this.fullName, this.body, this.setUps, this.tearDowns);
  final String fullName;
  final dynamic Function() body;
  final List<FutureOr<void> Function()> setUps;
  final List<FutureOr<void> Function()> tearDowns;
}

class _Scope {
  _Scope(this.name, this.parent);
  final String name;
  final _Scope? parent;
  final List<FutureOr<void> Function()> setUps = <FutureOr<void> Function()>[];
  final List<FutureOr<void> Function()> tearDowns = <FutureOr<void> Function()>[];

  List<FutureOr<void> Function()> get setUpChain {
    final chain = <FutureOr<void> Function()>[];
    final seen = <_Scope>[];
    for (_Scope? s = this; s != null; s = s.parent) {
      seen.add(s);
    }
    for (final s in seen.reversed) {
      chain.addAll(s.setUps);
    }
    return chain;
  }

  List<FutureOr<void> Function()> get tearDownChain {
    final chain = <FutureOr<void> Function()>[];
    for (_Scope? s = this; s != null; s = s.parent) {
      chain.addAll(s.tearDowns);
    }
    return chain;
  }
}

final _Scope _root = _Scope('', null);
_Scope _current = _root;
final List<_Test> _tests = <_Test>[];

int _passed = 0;
final List<String> _failures = <String>[];

// ---------------------------------------------------------------------------
// 注册 API
// ---------------------------------------------------------------------------

void group(String description, void Function() body) {
  final scope = _Scope(description, _current);
  final saved = _current;
  _current = scope;
  try {
    body();
  } finally {
    _current = saved;
  }
}

void test(String description, dynamic Function() body, {String? reason, Object? skip}) {
  if (skip != null) return;
  final names = <String>[];
  for (_Scope? s = _current; s != null; s = s.parent) {
    if (s.name.isNotEmpty) names.add(s.name);
  }
  final fullName = <String>[...names.reversed, description].join(' > ');
  _tests.add(_Test(fullName, body, _current.setUpChain, _current.tearDownChain));
}

void setUp(FutureOr<void> Function() body) => _current.setUps.add(body);

void tearDown(FutureOr<void> Function() body) => _current.tearDowns.add(body);

void setUpAll(FutureOr<void> Function() body) => _current.setUps.add(body);

void tearDownAll(FutureOr<void> Function() body) => _current.tearDowns.add(body);

/// 注册「当前用例结束后一定跑」的清理回调，语义同 `package:test`：
/// 在用例 body 之后按**注册的逆序**执行，body 抛异常时同样会跑。
///
/// 与 `tearDown` 的区别是注册时机：`tearDown` 在 `group()`/`test()` 的
/// 注册阶段收集（所以拿到的是作用域链上的静态列表），`addTearDown` 在
/// **用例运行期间**调用 —— 典型用法是在 `setUp` 里建资源后立刻挂上
/// `addTearDown(() => close(db))`，资源创建与清理写在同一处。
final List<FutureOr<void> Function()> _adHocTearDowns =
    <FutureOr<void> Function()>[];

void addTearDown(FutureOr<void> Function() body) => _adHocTearDowns.add(body);

// ---------------------------------------------------------------------------
// 断言
// ---------------------------------------------------------------------------

/// 与 `package:test` 一致：matcher 位置可以是任意值，非 Matcher 会被包成
/// `equals(...)`。这样 `expect(x, DateTime.utc(2026))` 这种写法才合法。
Matcher _wrap(Object? matcher) => matcher is Matcher ? matcher : equals(matcher);

void expect(dynamic actual, Object? matcherOrValue, {String? reason}) {
  final matcher = _wrap(matcherOrValue);
  final note = reason == null ? '' : ' ($reason)';
  if (matcher is _Throws) {
    if (actual is! Function) {
      _fail('expect() 收到 throwsA 但 actual 不是闭包$note');
    }
    Object? thrown;
    var didThrow = false;
    try {
      final r = (actual as Function)();
      if (r is Future) {
        _fail('expect() 同步断言收到异步闭包，请改用 expectLater()$note');
      }
    } catch (e) {
      didThrow = true;
      thrown = e;
    }
    if (!didThrow) {
      _fail('期望抛出异常，但没有抛出$note');
    }
    final mismatch = matcher.inner.mismatch(thrown);
    if (mismatch != null) {
      _fail('抛出的异常不匹配：$mismatch$note');
    }
    return;
  }
  if (actual is Function && !(actual is Matcher)) {
    _fail('expect() 的 actual 是闭包但 matcher 不是 throwsA$note');
  }
  final mismatch = matcher.mismatch(actual);
  if (mismatch != null) {
    _fail(mismatch + note);
  }
}

Future<void> expectLater(dynamic actual, Matcher matcher, {String? reason}) async {
  final note = reason == null ? '' : ' ($reason)';
  Object? value;
  Object? thrown;
  var didThrow = false;
  try {
    value = actual is Future ? await actual : actual;
  } catch (e) {
    didThrow = true;
    thrown = e;
  }
  if (matcher is _Throws) {
    if (!didThrow) {
      _fail('期望异步抛出异常，但没有抛出$note');
    }
    final mismatch = matcher.inner.mismatch(thrown);
    if (mismatch != null) {
      _fail('抛出的异常不匹配：$mismatch$note');
    }
    return;
  }
  if (didThrow) {
    _fail('期望正常完成，但抛出了：$thrown$note');
  }
  final mismatch = matcher.mismatch(value);
  if (mismatch != null) {
    _fail(mismatch + note);
  }
}

Never _fail(String message) => throw _Failure(message);

void fail(String message) => _fail(message);

// ---------------------------------------------------------------------------
// Matcher
// ---------------------------------------------------------------------------

abstract class Matcher {
  const Matcher();

  /// 返回 null 表示匹配；否则返回人类可读的不匹配原因。
  String? mismatch(Object? item);

  /// 与 `package:test` 一致：feature 的参数是 `dynamic`，这样
  /// `isA<Failure>().having((f) => f.code, ...)` 里的 `f.code` 才解析得动
  /// （若写成 `Object?` 会报 "The getter 'code' isn't defined for the type
  /// 'Object?'"）。matcher 位置同样接受未包装的裸值。
  Matcher having(dynamic Function(dynamic) feature, String name, Object? matcher) =>
      _Having(this, feature, name, _wrap(matcher));
}

class _Fn extends Matcher {
  const _Fn(this._m, this._describe);
  final String? Function(Object?) _m;
  final String _describe;
  @override
  String? mismatch(Object? item) {
    final r = _m(item);
    return r == null ? null : '期望 $_describe，实际是 ${_show(item)}：$r';
  }
}

String _show(Object? v) {
  final s = v.toString();
  return s.length <= 200 ? s : '${s.substring(0, 200)}…';
}

class _IsA<T> extends Matcher {
  const _IsA();
  @override
  String? mismatch(Object? item) =>
      item is T ? null : '期望类型 $T，实际是 ${item.runtimeType}（${_show(item)}）';
}

class _IsNot extends Matcher {
  const _IsNot(this.inner);
  final Matcher inner;
  @override
  String? mismatch(Object? item) =>
      inner.mismatch(item) == null ? '期望不匹配 ${inner.runtimeType}，但它匹配了：${_show(item)}' : null;
}

class _Having extends Matcher {
  const _Having(this.base, this.feature, this.name, this.matcher);
  final Matcher base;
  final dynamic Function(dynamic) feature;
  final String name;
  final Matcher matcher;
  @override
  String? mismatch(Object? item) {
    final baseMismatch = base.mismatch(item);
    if (baseMismatch != null) return baseMismatch;
    Object? got;
    try {
      got = feature(item);
    } catch (e) {
      return '取属性 $name 时抛出 $e';
    }
    final m = matcher.mismatch(got);
    return m == null ? null : '属性 $name 不匹配（实际值 ${_show(got)}）：$m';
  }
}

class _Throws extends Matcher {
  const _Throws(this.inner);
  final Matcher inner;
  @override
  String? mismatch(Object? item) => 'throwsA 只能用于 expect/expectLater';
}

class _Contains extends Matcher {
  const _Contains(this.expected);
  final Object? expected;
  @override
  String? mismatch(Object? item) {
    if (item is String) {
      return item.contains(expected as String) ? null : '期望包含 "$expected"，实际是 ${_show(item)}';
    }
    if (item is Iterable) {
      for (final e in item) {
        if (_eq(e, expected)) return null;
      }
      return '期望包含 ${_show(expected)}，实际是 ${_show(item)}';
    }
    if (item is Map) {
      return item.containsKey(expected) ? null : '期望含键 ${_show(expected)}';
    }
    return 'contains 不支持类型 ${item.runtimeType}（值 ${_show(item)}）';
  }
}

/// 集合包含：每个元素都必须在被测集合里出现（不看顺序、不看重复次数）。
/// 元素本身可以是 Matcher（与 `package:test` 一致）。
class _ContainsAll extends Matcher {
  const _ContainsAll(this.expected);
  final Iterable<Object?> expected;
  @override
  String? mismatch(Object? item) {
    if (item is! Iterable) {
      return 'containsAll 需要可迭代对象，实际是 ${item.runtimeType}（${_show(item)}）';
    }
    final list = item.toList();
    final missing = <Object?>[];
    for (final want in expected) {
      final hit = want is Matcher
          ? list.any((e) => want.mismatch(e) == null)
          : list.any((e) => _eq(e, want));
      if (!hit) missing.add(want);
    }
    return missing.isEmpty ? null : '缺少 ${_show(missing)}；实际是 ${_show(list)}';
  }
}

class _CloseTo extends Matcher {
  const _CloseTo(this.expected, this.delta);
  final num expected;
  final num delta;
  @override
  String? mismatch(Object? item) {
    if (item is! num) return '期望 num，实际是 ${item.runtimeType}';
    return (item - expected).abs() <= delta
        ? null
        : '期望 $expected ± $delta，实际是 $item（差 ${(item - expected).abs()}）';
  }
}

// ---------------------------------------------------------------------------
// 内置 matcher 实例
// ---------------------------------------------------------------------------

const Matcher isTrue = _Fn(_isTrue, 'true');
const Matcher isFalse = _Fn(_isFalse, 'false');
const Matcher isNull = _Fn(_isNull, 'null');
const Matcher isNotNull = _Fn(_isNotNull, '非 null');
const Matcher isEmpty = _Fn(_isEmpty, '空');
const Matcher isNotEmpty = _Fn(_isNotEmpty, '非空');
const Matcher anything = _Fn(_anything, '任意值');

String? _isTrue(Object? v) => v == true ? null : '值不是 true';
String? _isFalse(Object? v) => v == false ? null : '值不是 false';
String? _isNull(Object? v) => v == null ? null : '值不是 null';
String? _isNotNull(Object? v) => v != null ? null : '值是 null';
String? _anything(Object? v) => null;

String? _isEmpty(Object? v) {
  if (v is String) return v.isEmpty ? null : '字符串非空';
  if (v is Iterable) return v.isEmpty ? null : '集合非空（长度 ${v.length}）';
  if (v is Map) return v.isEmpty ? null : '映射非空';
  return 'isEmpty 不支持类型 ${v.runtimeType}';
}

String? _isNotEmpty(Object? v) {
  final r = _isEmpty(v);
  return r == null ? '值实际为空' : null;
}

Matcher isA<T>() => _IsA<T>();

Matcher contains(Object? expected) => _Contains(expected);

Matcher containsAll(Iterable<Object?> expected) => _ContainsAll(expected);

Matcher startsWith(String prefix) => _Fn(
      (v) => v is String && v.startsWith(prefix) ? null : '期望以 "$prefix" 开头，实际是 ${_show(v)}',
      '以 "$prefix" 开头',
    );

Matcher endsWith(String suffix) => _Fn(
      (v) => v is String && v.endsWith(suffix) ? null : '期望以 "$suffix" 结尾，实际是 ${_show(v)}',
      '以 "$suffix" 结尾',
    );

Matcher matches(Object? pattern) {
  final re = pattern is RegExp ? pattern : RegExp(pattern as String);
  return _Fn(
    (v) => v is String && re.hasMatch(v) ? null : '期望匹配 $re，实际是 ${_show(v)}',
    '匹配 $re',
  );
}

/// 与 `package:test` 一致：接受 Matcher，也接受裸值（内部包成 equals）。
Matcher isNot(Object? matcherOrValue) => _IsNot(_wrap(matcherOrValue));

/// 结构等价：与 `package:test` 的 `equals` 一致，`List`/`Map`/`Set` 按内容比，
/// 不是按引用比 —— 否则 `expect([65], [65])` 会判不等，报出「期望 [65]，实际是 [65]」
/// 这种看不懂的失败。
bool _eq(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_eq(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Set && b is Set) {
    if (a.length != b.length) return false;
    for (final e in a) {
      if (!b.any((o) => _eq(e, o))) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k)) return false;
      if (!_eq(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is Iterable && b is Iterable) return _eq(a.toList(), b.toList());
  return a == b;
}

Matcher equals(Object? expected) =>
    _Fn((v) => _eq(v, expected) ? null : '期望 ${_show(expected)}，实际是 ${_show(v)}', '${_show(expected)}');

Matcher closeTo(num expected, num delta) => _CloseTo(expected, delta);

Matcher hasLength(int n) => _Fn(
      (v) {
        if (v is String) return v.length == n ? null : '长度 ${v.length} ≠ $n';
        if (v is Iterable) return v.length == n ? null : '长度 ${v.length} ≠ $n';
        if (v is Map) return v.length == n ? null : '长度 ${v.length} ≠ $n';
        return 'hasLength 不支持类型 ${v.runtimeType}';
      },
      '长度 $n',
    );

Matcher throwsA(Matcher inner) => _Throws(inner);

Matcher lessThan(num v) =>
    _Fn((x) => x is num && x < v ? null : '期望 < $v，实际 $x', '< $v');

Matcher lessThanOrEqualTo(num v) =>
    _Fn((x) => x is num && x <= v ? null : '期望 <= $v，实际 $x', '<= $v');

Matcher greaterThan(num v) =>
    _Fn((x) => x is num && x > v ? null : '期望 > $v，实际 $x', '> $v');

Matcher greaterThanOrEqualTo(num v) =>
    _Fn((x) => x is num && x >= v ? null : '期望 >= $v，实际 $x', '>= $v');

extension MatcherDateTime on Matcher {
  // ignore: unused_element
  Matcher isBeforeMatcher(DateTime other) =>
      _Fn((x) => x is DateTime && x.isBefore(other) ? null : '期望早于 $other，实际 $x', '早于 $other');
}

Matcher isBefore(DateTime other) =>
    _Fn((x) => x is DateTime && x.isBefore(other) ? null : '期望早于 $other，实际 $x', '早于 $other');

Matcher isAfter(DateTime other) =>
    _Fn((x) => x is DateTime && x.isAfter(other) ? null : '期望晚于 $other，实际 $x', '晚于 $other');

// ---------------------------------------------------------------------------
// 执行
// ---------------------------------------------------------------------------

/// 在测试文件的 `main()` 返回之后调用，执行所有已注册用例。
/// 返回失败数；调用方据此决定退出码。
Future<int> runAll({String? label}) async {
  if (label != null) {
    print('===== $label =====');
  }
  for (final t in _tests) {
    var stage = 'setUp';
    _adHocTearDowns.clear();
    try {
      for (final s in t.setUps) {
        await s();
      }
      stage = 'body';
      final r = t.body();
      if (r is Future) await r;
      stage = 'tearDown';
      // 顺序必须与 `package:test` 一致：**先**跑用例里 `addTearDown` 注册的
      // 回调（它们属于用例自身的作用域，是最内层），**再**跑 group 级
      // `tearDown`。反过来的话，`tearDown` 里删临时目录会撞上还开着的
      // sqlite 文件（Windows 上直接 PathAccessException: errno = 32），
      // 而 `addTearDown(database.close)` 本该先执行。
      for (final d in _adHocTearDowns.reversed) {
        await d();
      }
      for (final d in t.tearDowns) {
        await d();
      }
      _passed++;
      print('  ok   ${t.fullName}');
    } catch (e) {
      if (e is _Failure) {
        _failures.add('${t.fullName}\n         ${e.message}');
      } else {
        _failures.add('${t.fullName}\n         [$stage] 未预期的异常: $e\n'
            '         ${e is Error ? '（Error，通常是断言或空指针，不是测试断言失败）' : ''}');
      }
      print('  FAIL ${t.fullName}');
      // 用例失败后仍然要跑 ad-hoc 清理，否则一个失败会连带泄漏掉
      // 后面用例的资源（典型表现是 sqlite 文件被占用、后续用例全挂）。
      for (final d in _adHocTearDowns.reversed) {
        try {
          await d();
        } catch (_) {
          // 清理阶段的异常不覆盖真正的失败原因：上面已经记过一条了，
          // 再记会让报告出现两条指向同一用例的失败，掩盖原始错误。
        }
      }
    } finally {
      _adHocTearDowns.clear();
    }
  }
  print('');
  print('  passed: $_passed   failed: ${_failures.length}');
  if (_failures.isNotEmpty) {
    print('');
    for (final f in _failures) {
      print('  ✗ $f');
    }
  }
  return _failures.length;
}

int get registeredCount => _tests.length;
