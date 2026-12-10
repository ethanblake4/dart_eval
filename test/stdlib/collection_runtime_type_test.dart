import 'package:dart_eval/dart_eval.dart';
import 'package:test/test.dart';

void main() {
  for (final (name, source, expected) in [
    (
      'String.split retains List<String> runtime type in Iterable.map and directly',
      r'''
String main() {
  dynamic parts = 'a,b'.split(',');
  if (parts is! List<String> || parts is List<int>) return 'bad-type';
  try {
    parts.add(1);
    return 'unchecked-write';
  } on TypeError {}
  final mapped = ['a', 'bc'].map((s) => s.split('')).toList();
  if (mapped is! List<List<String>>) return 'bad-mapped-type';
  return mapped.toString();
}
''',
      '[[a], [b, c]]',
    ),
    (
      'String.split with guest Pattern retains List<String> runtime type',
      r'''
class CommaPattern implements Pattern {
  @override
  Iterable<Match> allMatches(String string, [int start = 0]) =>
      ','.allMatches(string, start);
  @override
  Match? matchAsPrefix(String string, [int start = 0]) =>
      ','.matchAsPrefix(string, start);
}
String main() {
  final pattern = CommaPattern();
  dynamic parts = 'x,y'.split(pattern);
  if (parts is! List<String> || parts is List<int>) return 'bad-type';
  final mapped = ['x,y'].map((s) => s.split(pattern)).toList();
  return mapped.toString();
}
''',
      '[[x, y]]',
    ),
    (
      'List +, getRange, asMap, cast, and castFrom retain runtime types',
      r'''
String main() {
  final list = <String>['a', 'b'];

  dynamic combined = list + ['c'];
  if (combined is! List<String> || combined is List<int>) return 'combined-type';
  final mappedCombined = [list].map((l) => l + ['c']).toList();
  if (mappedCombined.single.length != 3) return 'combined-map';

  dynamic range = list.getRange(0, 1);
  if (range is! Iterable<String> || range is Iterable<int>) return 'range-type';
  final mappedRange = [list].map((l) => l.getRange(0, 1)).toList();
  if (mappedRange.single.single != 'a') return 'range-map';

  dynamic asMap = list.asMap();
  if (asMap is! Map<int, String> || asMap is Map<int, int>) return 'asMap-type';
  final mappedAsMap = [list].map((l) => l.asMap()).toList();
  if (mappedAsMap.single[1] != 'b') return 'asMap-map';

  final dynList = <dynamic>['x'];
  dynamic castList = dynList.cast<String>();
  if (castList is! List<String> || castList is List<int>) return 'cast-type';
  final mappedCast = [dynList].map((l) => l.cast<String>()).toList();
  if (mappedCast.single.single != 'x') return 'cast-map';

  dynamic castFrom = List.castFrom<dynamic, String>(dynList);
  if (castFrom is! List<String> || castFrom is List<int>) return 'castFrom-type:${castFrom.runtimeType}';
  final mappedCastFrom =
      [dynList].map((l) => List.castFrom<dynamic, String>(l)).toList();
  if (mappedCastFrom.single.single != 'x') return 'castFrom-map';

  return 'ok';
}
''',
      'ok',
    ),
    (
      'Iterable toSet, expand, cast, castFrom, generate, and empty retain runtime types',
      r'''
String main() {
  final list = <String>['a', 'a', 'b'];

  dynamic setVal = list.toSet();
  if (setVal is! Set<String> || setVal is Set<int> || setVal is List) {
    return 'toSet-type:${setVal.runtimeType}';
  }
  if (setVal.length != 2) return 'toSet-len';
  try {
    setVal.add(1);
    return 'toSet-unchecked';
  } on TypeError {}
  final mappedSet = [list].map((l) => l.toSet()).toList();
  if (mappedSet.single.length != 2) return 'toSet-map';

  dynamic expanded = ['ab'].expand((s) => s.split(''));
  if (expanded is! Iterable<String> || expanded is Iterable<int>) return 'expand-type:${expanded.runtimeType}';
  if (expanded.toList().join() != 'ab') return 'expand-val';

  final dynIter = <dynamic>['z'].where((_) => true);
  dynamic castIter = dynIter.cast<String>();
  if (castIter is! Iterable<String> || castIter is Iterable<int>) return 'cast-type:${castIter.runtimeType}';

  dynamic castFrom = Iterable.castFrom<dynamic, String>(dynIter);
  if (castFrom is! Iterable<String> || castFrom is Iterable<int>) return 'castFrom-type:${castFrom.runtimeType}';

  dynamic generated = Iterable<int>.generate(3, (i) => i);
  if (generated is! Iterable<int> || generated is Iterable<String>) {
    return 'gen-type:${generated.runtimeType}';
  }
  if (generated.toList().length != 3) return 'gen-len';

  dynamic empty = Iterable<String>.empty();
  if (empty is! Iterable<String> || empty is Iterable<int>) return 'empty-type:${empty.runtimeType}';

  return 'ok';
}
''',
      'ok',
    ),
    (
      'Set.from retains runtime type and checks elements',
      r'''
bool main() {
  dynamic s = Set<String>.from(<dynamic>['a', 'b']);
  if (s is! Set<String> || s is Set<int>) return false;
  try {
    s.add(1);
    return false;
  } on TypeError {}
  try {
    Set<String>.from(<dynamic>['a', 1]);
    return false;
  } on TypeError {}
  final mapped = [['a']].map((l) => Set<String>.from(l)).toList();
  return mapped.single.single == 'a';
}
''',
      true,
    ),
    (
      'Map.entries and MapEntry constructor retain runtime types',
      r'''
bool main() {
  final map = <String, int>{'a': 1};
  dynamic entries = map.entries;
  if (entries is! Iterable<MapEntry<String, int>> ||
      entries is Iterable<MapEntry<int, String>>) {
    return false;
  }
  dynamic entry = entries.single;
  if (entry is! MapEntry<String, int> || entry is MapEntry<int, String>) {
    return false;
  }
  final mapped = [map].map((m) => m.entries).toList();
  if (mapped.single.single.value != 1) return false;

  dynamic constructed = MapEntry<String, int>('k', 2);
  if (constructed is! MapEntry<String, int> ||
      constructed is MapEntry<int, String>) {
    return false;
  }
  return true;
}
''',
      true,
    ),
  ]) {
    test(name, () {
      final program = Compiler().compile({
        'collection_types': {'main.dart': source},
      });
      for (final runtime in [
        Runtime.ofProgram(program),
        Runtime(program.write().buffer),
      ]) {
        expect(
          runtime.executeLib('package:collection_types/main.dart', 'main'),
          expected,
        );
      }
    });
  }
}
