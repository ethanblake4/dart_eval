/// Hand-written shims for packages imported by the SDK language tests.
///
/// `package:expect` files that are self-contained (static_type_helper.dart,
/// variations.dart, minitest.dart) are vendored verbatim from the checked-out
/// `pkg/expect/lib` instead — see [SdkSuite._vendoredExpectLibs]. The files
/// below replace what can't run verbatim under dart_eval.
library;

/// Compact `package:expect/expect.dart`. Semantics match the SDK version
/// closely enough for the language suite: deep equality in [equals], typed
/// [throws]/[throwsWhen], and subtype assertions. Diff reporting is trimmed.
const expectShim = '''
class ExpectException implements Exception {
  ExpectException(this.message);
  final String message;
  static String? Function()? _testNameCallback;
  static void setTestNameCallback(String? Function() callback) {
    _testNameCallback = callback;
  }
  @override
  String toString() {
    final name = _testNameCallback?.call();
    return name == null
        ? 'ExpectException(\$message)'
        : 'ExpectException(\$name: \$message)';
  }
}

class Expect {
  static void _fail(String message) => throw ExpectException(message);

  static String _getMessage(String reason) =>
      reason.isEmpty ? "" : ", '\$reason'";

  static bool _deepEquals(dynamic expected, dynamic actual) {
    if (_identical(expected, actual)) return true;
    if (expected is List && actual is List) {
      if (expected.length != actual.length) return false;
      for (var i = 0; i < expected.length; i++) {
        if (!_deepEquals(expected[i], actual[i])) return false;
      }
      return true;
    }
    if (expected is Set && actual is Set) {
      if (expected.length != actual.length) return false;
      return expected.every(actual.contains);
    }
    if (expected is Map && actual is Map) {
      if (expected.length != actual.length) return false;
      for (final key in expected.keys) {
        if (!actual.containsKey(key)) return false;
        if (!_deepEquals(expected[key], actual[key])) return false;
      }
      return true;
    }
    return expected == actual;
  }

  static void equals(dynamic expected, dynamic actual, [String reason = ""]) {
    if (!_deepEquals(expected, actual)) {
      _fail('Expect.equals\$expected == \$actual fails\${_getMessage(reason)}');
    }
  }

  static void notEquals(dynamic unexpected, dynamic actual,
      [String reason = ""]) {
    if (unexpected != actual) return;
    _fail('Expect.notEquals\$unexpected != \$actual fails'
        '\${_getMessage(reason)}');
  }

  static void identical(dynamic expected, dynamic actual,
      [String reason = ""]) {
    if (!_identical(expected, actual)) {
      _fail('Expect.identical\$expected !== \$actual fails'
          '\${_getMessage(reason)}');
    }
  }

  static void notIdentical(dynamic unexpected, dynamic actual,
      [String reason = ""]) {
    if (_identical(unexpected, actual)) {
      _fail('Expect.notIdentical fails\${_getMessage(reason)}');
    }
  }

  static void allIdentical(List<dynamic> objects, [String reason = ""]) {
    for (var i = 1; i < objects.length; i++) {
      identical(objects[0], objects[i], reason);
    }
  }

  static void allDistinct(List<dynamic> objects, [String reason = ""]) {
    for (var i = 0; i < objects.length; i++) {
      for (var j = i + 1; j < objects.length; j++) {
        if (_identical(objects[i], objects[j])) {
          _fail('Expect.allDistinct fails\${_getMessage(reason)}');
        }
      }
    }
  }

  static void isTrue(dynamic actual, [String reason = ""]) {
    if (_identical(actual, true)) return;
    _fail('Expect.isTrue(\$actual) fails\${_getMessage(reason)}');
  }

  static void isFalse(dynamic actual, [String reason = ""]) {
    if (_identical(actual, false)) return;
    _fail('Expect.isFalse(\$actual) fails\${_getMessage(reason)}');
  }

  static void isNull(dynamic actual, [String reason = ""]) {
    if (actual != null) {
      _fail('Expect.isNull(\$actual) fails\${_getMessage(reason)}');
    }
  }

  static void isNotNull(dynamic actual, [String reason = ""]) {
    if (actual == null) {
      _fail('Expect.isNotNull(null) fails\${_getMessage(reason)}');
    }
  }

  static void isEmpty(dynamic actual, [String reason = ""]) {
    if (!(actual as dynamic).isEmpty) {
      _fail('Expect.isEmpty fails\${_getMessage(reason)}');
    }
  }

  static void isNotEmpty(dynamic actual, [String reason = ""]) {
    if (!(actual as dynamic).isNotEmpty) {
      _fail('Expect.isNotEmpty fails\${_getMessage(reason)}');
    }
  }

  static void fail(String msg) => _fail("Expect.fail('\$msg')");

  static void approxEquals(num expected, num actual,
      [dynamic tolerance = null, String reason = ""]) {
    var t = tolerance == null
        ? (expected.abs() / 1e4)
        : (tolerance as num).abs();
    if ((expected - actual).abs() <= t) return;
    _fail('Expect.approxEquals\$expected ~ \$actual fails'
        '\${_getMessage(reason)}');
  }

  static void listEquals(List expected, List actual, [String reason = ""]) {
    if (expected.length != actual.length) {
      _fail('Expect.listEquals length fails\${_getMessage(reason)}');
    }
    for (var i = 0; i < expected.length; i++) {
      if (!_deepEquals(expected[i], actual[i])) {
        _fail('Expect.listEquals[\$i] fails\${_getMessage(reason)}');
      }
    }
  }

  static void mapEquals(Map expected, Map actual, [String reason = ""]) {
    if (expected.length != actual.length) {
      _fail('Expect.mapEquals length fails\${_getMessage(reason)}');
    }
    for (final key in expected.keys) {
      if (!actual.containsKey(key) ||
          !_deepEquals(expected[key], actual[key])) {
        _fail('Expect.mapEquals[\$key] fails\${_getMessage(reason)}');
      }
    }
  }

  static void setEquals(Set expected, Set actual, [String reason = ""]) {
    if (expected.length != actual.length || !expected.every(actual.contains)) {
      _fail('Expect.setEquals fails\${_getMessage(reason)}');
    }
  }

  static void stringEquals(String expected, String actual,
      [String reason = ""]) {
    if (expected != actual) {
      _fail('Expect.stringEquals fails\${_getMessage(reason)}');
    }
  }

  static void contains(dynamic needle, dynamic haystack,
      [String reason = ""]) {
    if (haystack is String) {
      if (needle is! String) throw TypeError();
      if (haystack.contains(needle)) return;
    } else if (haystack is Iterable) {
      if (haystack.contains(needle)) return;
    } else {
      throw TypeError();
    }
    _fail('Expect.contains fails\${_getMessage(reason)}');
  }

  static void containsAny(Iterable needles, Iterable haystack,
      [String reason = ""]) {
    if (needles.any(haystack.contains)) return;
    _fail('Expect.containsAny fails\${_getMessage(reason)}');
  }

  static void containsInOrder(Iterable needles, Iterable haystack,
      [String reason = ""]) {
    final it = haystack.iterator;
    for (final needle in needles) {
      var found = false;
      while (it.moveNext()) {
        if (it.current == needle) {
          found = true;
          break;
        }
      }
      if (!found) {
        _fail('Expect.containsInOrder fails\${_getMessage(reason)}');
      }
    }
  }

  static void deepEquals(dynamic expected, dynamic actual) {
    if (!_deepEquals(expected, actual)) _fail('Expect.deepEquals fails');
  }

  static bool _defaultCheck(dynamic _) => true;

  // `check` takes dynamic rather than T: function-type annotations can't
  // resolve a method's type parameter under dart_eval.
  static T throws<T extends Object>(void Function() computation,
      [bool Function(dynamic error)? check, String reason = ""]) {
    try {
      computation();
    } catch (e) {
      if (e is ExpectException) rethrow;
      if (e is T && (check == null || check(e))) return e;
      _fail('Expect.throws: unexpected \$e\${_getMessage(reason)}');
    }
    _fail('Expect.throws fails: did not throw\${_getMessage(reason)}');
  }

  static E? throwsWhen<E extends Object>(bool condition,
      void Function() computation,
      [String reason = ""]) {
    if (condition) return throws<E>(computation, null, reason);
    computation();
    return null;
  }

  static ArgumentError throwsArgumentError(void Function() f,
          [String reason = ""]) =>
      throws<ArgumentError>(f, null, reason);

  static AssertionError throwsAssertionError(void Function() f,
          [String reason = ""]) =>
      throws<AssertionError>(f, null, reason);

  static FormatException throwsFormatException(void Function() f,
          [String reason = ""]) =>
      throws<FormatException>(f, null, reason);

  static NoSuchMethodError throwsNoSuchMethodError(void Function() f,
          [String reason = ""]) =>
      throws<NoSuchMethodError>(f, null, reason);

  static RangeError throwsRangeError(void Function() f,
          [String reason = ""]) =>
      throws<RangeError>(f, null, reason);

  static StateError throwsStateError(void Function() f,
          [String reason = ""]) =>
      throws<StateError>(f, null, reason);

  static TypeError throwsTypeError(void Function() f, [String reason = ""]) =>
      throws<TypeError>(f, null, reason);

  static TypeError? throwsTypeErrorWhen(bool condition, void Function() f,
          [String reason = ""]) =>
      throwsWhen<TypeError>(condition, f, reason);

  static UnsupportedError throwsUnsupportedError(void Function() f,
          [String reason = ""]) =>
      throws<UnsupportedError>(f, null, reason);

  static void testError(String message) => _fail('Test error: \$message');

  static void type<T>(dynamic object, [String reason = ""]) {
    if (object is T) return;
    _fail('Expect.type fails\${_getMessage(reason)}');
  }

  static void notType<T>(dynamic object, [String reason = ""]) {
    if (object is! T) return;
    _fail('Expect.type fails\${_getMessage(reason)}');
  }

  // Bound `Sub extends Super` is intentionally relaxed: dart_eval can't
  // resolve a bound that references a later parameter in the same list.
  static void subtype<Sub, Super>() {
    if ((<Sub>[] as dynamic) is List<Super>) return;
    _fail('Expect.subtype fails');
  }

  static void runtimeSubtype<Sub, Super>() {
    if (<Sub>[] is List<Super>) return;
    _fail('Expect.runtimeSubtype fails');
  }

  static void notSubtype<Sub, Super>() {
    if (<Sub>[] is List<Super>) {
      _fail('Expect.notSubtype fails');
    }
  }
}

bool _identical(dynamic a, dynamic b) => identical(a, b);

/// Mirrors the real `package:expect` null-safety detection: under sound
/// null safety `List<Null>` is not a `List<Object>`.
bool get hasUnsoundNullSafety => const <Null>[] is List<Object>;
bool get hasSoundNullSafety => !hasUnsoundNullSafety;
''';

/// `package:expect/async_helper.dart` — keep pending guest work visible to the
/// SDK runner, including tests whose `main` returns before `asyncTest` does.
const asyncHelperShim = '''
import 'dart:async';

final List<Object?> _pendingTests = [];
final List<Object> _asyncErrors = [];
int _asyncLevel = 0;
Completer<void>? _manualDone;

void asyncStart([int count = 1]) {
  if (count <= 0) return;
  if (_asyncLevel == 0) _manualDone = Completer<void>();
  _asyncLevel += count;
}

void asyncEnd() {
  if (_asyncLevel <= 0) throw StateError('asyncEnd before asyncStart');
  if (--_asyncLevel == 0) _manualDone!.complete();
}

void asyncSuccess(Object? _) => asyncEnd();

Future<void> asyncTest(FutureOr<void> Function() computation) {
  final test = Future<void>.sync(computation);
  _pendingTests.add(test.then<void>((_) {}, onError: (Object error) {
    _asyncErrors.add(error);
  }));
  return test;
}

Future<void> drainAsyncTests() async {
  while (_pendingTests.isNotEmpty || _asyncLevel > 0) {
    while (_pendingTests.isNotEmpty) {
      await _pendingTests.removeAt(0);
    }
    if (_asyncErrors.isNotEmpty) throw _asyncErrors.first;
    if (_asyncLevel > 0) await _manualDone!.future;
  }
  if (_asyncErrors.isNotEmpty) throw _asyncErrors.first;
}

void asyncMultiTests(List<void Function()> computations) {
  for (final c in computations) {
    c();
  }
}

Future<void> _checkThrows<T extends Object>(Object? computation) async {
  var threw = false;
  try {
    await (computation is Function ? computation() : computation as FutureOr);
  } catch (e) {
    if (e is T) threw = true;
  }
  if (!threw) throw 'asyncExpectThrows: did not throw';
}

Future<void> asyncExpectThrows<T extends Object>(Object? computation) =>
    asyncTest(() => _checkThrows<T>(computation));

Future<void> asyncExpectThrowsWhen<T extends Object>(
    bool condition, Object? computation) => asyncTest(() async {
  if (condition) {
    await _checkThrows<T>(computation);
  } else {
    await (computation is Function ? computation() : computation as FutureOr);
  }
});

Future<void> asyncExpectThrowsTypeErrorOrNSM(Object? computation) =>
    asyncTest(() async {
  var threw = false;
  try {
    await (computation is Function ? computation() : computation as FutureOr);
  } catch (e) {
    if (e is TypeError || e is NoSuchMethodError) threw = true;
  }
  if (!threw) throw 'asyncExpectThrowsTypeErrorOrNSM: did not throw';
});
''';

/// `package:expect/config.dart` — queried by `variations.dart`. dart_eval
/// uses the VM host's library availability for environment constructors.
const expectConfigShim = '''
final String configAsString = 'dart_eval';
const bool isVmConfiguration = true;
const bool isDart2jsConfiguration = false;
const bool isDdcConfiguration = false;
const bool isDart2WasmConfiguration = false;
const bool isVmJitConfiguration = bool.fromEnvironment('dart.library.mirrors');
const bool isVmAotConfiguration = !isVmJitConfiguration;
const bool isWebConfiguration = false;
const bool isDart2jsOss = false;
const bool isDart2jsOssConfiguration = false;
const bool isVm = true;
const bool isWasm = false;
''';

/// `package:meta/meta.dart` — only the annotation constants used by the
/// language tests; a handful of extras kept for future imports.
const metaShim = '''
class _Redeclare {
  const _Redeclare();
}

const redeclare = _Redeclare();
const experimental = Object();
const internal = Object();
const nonVirtual = Object();
const protected = Object();
const reopen = Object();
const sealed = Object();
const virtual = Object();
const visibleForTesting = Object();
const visibleForOverriding = Object();
const mustBeOverridden = Object();
const doNotStore = Object();
const doNotSubmit = Object();
const factory = Object();
const literal = Object();
const optionalTypeArgs = Object();
const useResult = Object();
''';

/// Compact `package:collection/equality.dart` covering the const equality
/// classes referenced by `tests/language/regress/regress14348_test.dart`.
const collectionEqualityShim = '''
abstract class Equality<E> {
  const factory Equality() = DefaultEquality<E>;
  bool equals(E e1, E e2);
  int hash(E e);
  bool isValidKey(Object? o);
}

class DefaultEquality<E> implements Equality<E> {
  const DefaultEquality();
  @override
  bool equals(Object? e1, Object? e2) => e1 == e2;
  @override
  int hash(Object? e) => e.hashCode;
  @override
  bool isValidKey(Object? o) => true;
}

class UnorderedIterableEquality<E> implements Equality<Iterable<E>> {
  final Equality<E> _elementEquality;
  const UnorderedIterableEquality([
    Equality<E> elementEquality = const DefaultEquality<Never>(),
  ]) : _elementEquality = elementEquality;

  @override
  bool equals(Iterable<E>? elements1, Iterable<E>? elements2) {
    if (identical(elements1, elements2)) return true;
    if (elements1 == null || elements2 == null) return false;
    final list1 = elements1.toList();
    final list2 = elements2.toList();
    if (list1.length != list2.length) return false;
    for (final e1 in list1) {
      var found = false;
      for (var i = 0; i < list2.length; i++) {
        if (_elementEquality.equals(e1, list2[i])) {
          list2.removeAt(i);
          found = true;
          break;
        }
      }
      if (!found) return false;
    }
    return true;
  }

  @override
  int hash(Iterable<E>? elements) => elements.hashCode;

  @override
  bool isValidKey(Object? o) => o is Iterable<E>;
}

class MapEquality<K, V> implements Equality<Map<K, V>> {
  final Equality<K> _keyEquality;
  final Equality<V> _valueEquality;
  const MapEquality({
    Equality<K> keys = const DefaultEquality<Never>(),
    Equality<V> values = const DefaultEquality<Never>(),
  }) : _keyEquality = keys,
       _valueEquality = values;

  @override
  bool equals(Map<K, V>? map1, Map<K, V>? map2) {
    if (identical(map1, map2)) return true;
    if (map1 == null || map2 == null) return false;
    if (map1.length != map2.length) return false;
    for (final key in map1.keys) {
      if (!map2.containsKey(key)) return false;
      if (!_valueEquality.equals(map1[key] as V, map2[key] as V)) return false;
    }
    return true;
  }

  @override
  int hash(Map<K, V>? map) => map.hashCode;

  @override
  bool isValidKey(Object? o) => o is Map<K, V>;
}
''';
