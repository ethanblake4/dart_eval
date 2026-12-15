import 'dart:io';

import 'package:dart_style/dart_style.dart';
import 'package:pub_semver/pub_semver.dart';

/// Instruction word layout in the 32-bit `Int32List` bytecode stream.
enum Format {
  /// `op:8 | a:8 | b:8 | c:8` (1 word).
  abc,

  /// `op:8 | a:8 | bx:16` (1 word; unsigned u16 or signed s16).
  abx,

  /// `op:8 | sax:24` (1 word; signed s24).
  sax,

  /// `op:8 | a:8 | bx:16` followed by a second 32-bit word `w2` (2 words).
  abxW2,
}

class Instruction {
  const Instruction(
    this.name,
    this.body, {
    this.format = Format.abc,
    this.immediate = 'none',
    this.mayThrow = false,
    this.terminates = false,
  });

  final String name;
  final String body;
  final Format format;
  final String immediate;
  final bool mayThrow;
  final bool terminates;

  int get words => format == Format.abxW2 ? 2 : 1;
}

List<Instruction> specification() {
  final ops = <Instruction>[];
  void add(
    String name,
    String body, {
    Format format = Format.abc,
    String immediate = 'none',
    bool mayThrow = false,
    bool terminates = false,
  }) => ops.add(
    Instruction(
      name,
      body,
      format: format,
      immediate: immediate,
      mayThrow: mayThrow,
      terminates: terminates,
    ),
  );

  // --- Hot tier: pure register ALU, immediates, moves, branches ---
  add(
    'intImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = ins >> 16;',
    format: Format.abx,
    immediate: 'integer',
  );
  add(
    'intConst',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = program.integers[(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'intConstant',
  );
  add(
    'doubleConst',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = program.doubles[(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'doubleConstant',
  );
  add(
    'objConst',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = program.objects[(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'objectConstant',
  );
  add('objNull', 'oStack[oBase + ((ins >> 8) & 0xFF)] = null;');
  add(
    'intMove',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'doubleMove',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = dStack[dBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'objMove',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = oStack[oBase + ((ins >> 16) & 0xFF)];',
  );

  // Integer arithmetic
  for (final (name, op, mayThrow) in [
    ('intAdd', '+', false),
    ('intSub', '-', false),
    ('intMul', '*', false),
    ('intDiv', '~/', true),
    ('intMod', '%', true),
    ('intAnd', '&', false),
    ('intOr', '|', false),
    ('intXor', '^', false),
    ('intShl', '<<', true),
    ('intShr', '>>', true),
    ('intUshr', '>>>', true),
  ]) {
    add(
      name,
      'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] $op iStack[iBase + ((ins >> 24) & 0xFF)];',
      mayThrow: mayThrow,
    );
  }
  // Immediate integer arithmetic (8-bit signed/unsigned C operand)
  add(
    'intAddImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] + (ins >> 24);',
    immediate: 'integer',
  );
  add(
    'intMulImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] * (ins >> 24);',
    immediate: 'integer',
  );
  add(
    'intAndImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] & ((ins >> 24) & 0xFF);',
    immediate: 'integer',
  );
  add(
    'intShrImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] >> ((ins >> 24) & 0xFF);',
    immediate: 'integer',
    mayThrow: true,
  );
  add(
    'intShlImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] << ((ins >> 24) & 0xFF);',
    immediate: 'integer',
    mayThrow: true,
  );
  add(
    'intModImm',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] % ((ins >> 24) & 0xFF);',
    immediate: 'integer',
    mayThrow: true,
  );

  // Double arithmetic
  for (final (name, op) in [
    ('doubleAdd', '+'),
    ('doubleSub', '-'),
    ('doubleMul', '*'),
    ('doubleDiv', '/'),
  ]) {
    add(
      name,
      'dStack[dBase + ((ins >> 8) & 0xFF)] = dStack[dBase + ((ins >> 16) & 0xFF)] $op dStack[dBase + ((ins >> 24) & 0xFF)];',
    );
  }

  // Unary numeric / bool
  add(
    'intNeg',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = -iStack[iBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'doubleNeg',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = -dStack[dBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'boolNot',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] ^ 1;',
  );
  add(
    'intToDouble',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)].toDouble();',
  );
  add(
    'doubleToInt',
    'final v = dStack[dBase + ((ins >> 16) & 0xFF)]; final m = (ins >> 24) & 0xFF; iStack[iBase + ((ins >> 8) & 0xFF)] = m == 0 ? v.toInt() : m == 1 ? v.floor() : m == 2 ? v.ceil() : v.round();',
    mayThrow: true,
  );
  add(
    'intParse',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = int.parse(oStack[oBase + ((ins >> 16) & 0xFF)] as String);',
    mayThrow: true,
  );
  add(
    'doubleParse',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = double.parse(oStack[oBase + ((ins >> 16) & 0xFF)] as String);',
    mayThrow: true,
  );

  // Materialized comparisons
  for (final (suffix, op) in [
    ('Eq', '=='),
    ('Ne', '!='),
    ('Lt', '<'),
    ('Lte', '<='),
    ('Gt', '>'),
    ('Gte', '>='),
  ]) {
    add(
      'int$suffix',
      'iStack[iBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] $op iStack[iBase + ((ins >> 24) & 0xFF)] ? 1 : 0;',
    );
    add(
      'double$suffix',
      'iStack[iBase + ((ins >> 8) & 0xFF)] = dStack[dBase + ((ins >> 16) & 0xFF)] $op dStack[dBase + ((ins >> 24) & 0xFF)] ? 1 : 0;',
    );
  }

  // Control flow & fused compare-and-branch
  add(
    'jump',
    'pc += ins >> 8;',
    format: Format.sax,
    immediate: 'branch',
    terminates: true,
  );
  add(
    'jumpIfFalse',
    'if (iStack[iBase + ((ins >> 8) & 0xFF)] == 0) pc += ins >> 16;',
    format: Format.abx,
    immediate: 'shortBranch',
  );
  add(
    'jumpIfTrue',
    'if (iStack[iBase + ((ins >> 8) & 0xFF)] != 0) pc += ins >> 16;',
    format: Format.abx,
    immediate: 'shortBranch',
  );
  add(
    'jumpIfNull',
    'final v = oStack[oBase + ((ins >> 8) & 0xFF)]; if (v == null || v is \$null) pc += ins >> 16;',
    format: Format.abx,
    immediate: 'shortBranch',
  );
  add(
    'jumpIfNotNull',
    'final v = oStack[oBase + ((ins >> 8) & 0xFF)]; if (v != null && v is! \$null) pc += ins >> 16;',
    format: Format.abx,
    immediate: 'shortBranch',
  );
  // Negated compare-and-branch preserves unordered NaN semantics for doubles.
  for (final (suffix, op) in [
    ('Eq', '=='),
    ('Ne', '!='),
    ('Lt', '<'),
    ('Lte', '<='),
    ('Gt', '>'),
    ('Gte', '>='),
  ]) {
    add(
      'jumpIfNotInt$suffix',
      'if (!(iStack[iBase + ((ins >> 8) & 0xFF)] $op iStack[iBase + ((ins >> 16) & 0xFF)])) { pc += ins >> 24; }',
      immediate: 'tinyBranch',
    );
    add(
      'jumpIfNotDouble$suffix',
      'if (!(dStack[dBase + ((ins >> 8) & 0xFF)] $op dStack[dBase + ((ins >> 16) & 0xFF)])) { pc += ins >> 24; }',
      immediate: 'tinyBranch',
    );
  }

  // --- Fields (hot 8-bit field index, plus rare wide 16-bit fallback) ---
  add(
    'loadFieldObj',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInstance.boxField((oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF]);',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldInt',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = TypedInstance.intField((oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF]);',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldDouble',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = TypedInstance.doubleField((oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF]);',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldBool',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = TypedInstance.boolField((oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF]) ? 1 : 0;',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldStr',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInstance.stringField((oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF]);',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldObj',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF] = oStack[oBase + ((ins >> 16) & 0xFF)];',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldInt',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF] = iStack[iBase + ((ins >> 16) & 0xFF)];',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldDouble',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF] = dStack[dBase + ((ins >> 16) & 0xFF)];',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldBool',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF] = iStack[iBase + ((ins >> 16) & 0xFF)] != 0;',
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldStr',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 24) & 0xFF] = oStack[oBase + ((ins >> 16) & 0xFF)];',
    immediate: 'field',
    mayThrow: true,
  );

  // --- Boxing / Unboxing / Raw Conversions ---
  add(
    'boxInt',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = $int(iStack[iBase + ((ins >> 16) & 0xFF)]);',
  );
  add(
    'boxDouble',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = $double(dStack[dBase + ((ins >> 16) & 0xFF)]);',
  );
  add(
    'boxBool',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] != 0 ? _boxedTrue : _boxedFalse;',
  );
  add(
    'boxString',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = $String(oStack[oBase + ((ins >> 16) & 0xFF)] as String);',
    mayThrow: true,
  );
  add(
    'unboxInt',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; iStack[iBase + ((ins >> 8) & 0xFF)] = v is $int ? v.$value : v as int;',
    mayThrow: true,
  );
  add(
    'unboxDouble',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; dStack[dBase + ((ins >> 8) & 0xFF)] = v is $double ? v.$value : v as double;',
    mayThrow: true,
  );
  add(
    'unboxBool',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; iStack[iBase + ((ins >> 8) & 0xFF)] = (v is $bool ? v.$value : v as bool) ? 1 : 0;',
    mayThrow: true,
  );
  add(
    'unboxString',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; oStack[oBase + ((ins >> 8) & 0xFF)] = v is String ? v : (v as $String).$value;',
    mayThrow: true,
  );
  add(
    'unboxCollection',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; oStack[oBase + ((ins >> 8) & 0xFF)] = v is $Value ? v.$value : v;',
  );
  add(
    'intFromObjRaw',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = oStack[oBase + ((ins >> 16) & 0xFF)] as int;',
    mayThrow: true,
  );
  add(
    'doubleFromObjRaw',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = oStack[oBase + ((ins >> 16) & 0xFF)] as double;',
    mayThrow: true,
  );
  add(
    'boolFromObjRaw',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as bool) ? 1 : 0;',
    mayThrow: true,
  );
  add(
    'objFromIntRaw',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'objFromDoubleRaw',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = dStack[dBase + ((ins >> 16) & 0xFF)];',
  );
  add(
    'objFromBoolRaw',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] != 0;',
  );
  add(
    'bridgeArg',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = oStack[oBase + ((ins >> 16) & 0xFF)] ?? const $null();',
  );
  add(
    'isNull',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; iStack[iBase + ((ins >> 8) & 0xFF)] = (v == null || v is $null) ? 1 : 0;',
  );
  add(
    'dynamicEq',
    r'final a = oStack[oBase + ((ins >> 16) & 0xFF)]; final b = oStack[oBase + ((ins >> 24) & 0xFF)]; iStack[iBase + ((ins >> 8) & 0xFF)] = (a is $bool && b is $bool ? a.$value == b.$value : a is $int && b is $int ? a.$value == b.$value : a is $String && b is $String ? a.$value == b.$value : TypedInterop.equals(runtime, a, b)) ? 1 : 0;',
    mayThrow: true,
  );

  // --- Collections (hot native operations) ---
  add(
    'listLen',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as List).length;',
    mayThrow: true,
  );
  add(
    'listGet',
    r'final v = (oStack[oBase + ((ins >> 16) & 0xFF)] as List<Object?>)[iStack[iBase + ((ins >> 24) & 0xFF)]]; oStack[oBase + ((ins >> 8) & 0xFF)] = v is $null ? null : v;',
    mayThrow: true,
  );
  add(
    'listGetInt',
    r'final l = oStack[oBase + ((ins >> 16) & 0xFF)]; final i = iStack[iBase + ((ins >> 24) & 0xFF)]; iStack[iBase + ((ins >> 8) & 0xFF)] = l is TypedIntBackingList ? l.getInt(i) : ((l as List<Object?>)[i] as $int).$value;',
    mayThrow: true,
  );
  add(
    'listGetDouble',
    r'final l = oStack[oBase + ((ins >> 16) & 0xFF)]; final i = iStack[iBase + ((ins >> 24) & 0xFF)]; dStack[dBase + ((ins >> 8) & 0xFF)] = l is TypedDoubleBackingList ? l.getDouble(i) : ((l as List<Object?>)[i] as $double).$value;',
    mayThrow: true,
  );
  add(
    'listSet',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as List<Object?>)[iStack[iBase + ((ins >> 16) & 0xFF)]] = oStack[oBase + ((ins >> 24) & 0xFF)];',
    mayThrow: true,
  );
  add(
    'listSetInt',
    r'final l = oStack[oBase + ((ins >> 8) & 0xFF)]; final i = iStack[iBase + ((ins >> 16) & 0xFF)]; final v = iStack[iBase + ((ins >> 24) & 0xFF)]; if (l is TypedIntBackingList) { l.setInt(i, v); } else { (l as List<Object?>)[i] = $int(v); }',
    mayThrow: true,
  );
  add(
    'listSetDouble',
    r'final l = oStack[oBase + ((ins >> 8) & 0xFF)]; final i = iStack[iBase + ((ins >> 16) & 0xFF)]; final v = dStack[dBase + ((ins >> 24) & 0xFF)]; if (l is TypedDoubleBackingList) { l.setDouble(i, v); } else { (l as List<Object?>)[i] = $double(v); }',
    mayThrow: true,
  );
  add(
    'listAppend',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as List<Object?>).add(oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'listAppendInt',
    r'final l = oStack[oBase + ((ins >> 8) & 0xFF)]; final v = iStack[iBase + ((ins >> 16) & 0xFF)]; if (l is TypedIntBackingList) { l.addInt(v); } else { (l as List<Object?>).add($int(v)); }',
    mayThrow: true,
  );
  add(
    'listAppendDouble',
    r'final l = oStack[oBase + ((ins >> 8) & 0xFF)]; final v = dStack[dBase + ((ins >> 16) & 0xFF)]; if (l is TypedDoubleBackingList) { l.addDouble(v); } else { (l as List<Object?>).add($double(v)); }',
    mayThrow: true,
  );
  add(
    'mapGet',
    r"final m = oStack[oBase + ((ins >> 16) & 0xFF)]; final k = oStack[oBase + ((ins >> 24) & 0xFF)]; final v = m is TypedInstance ? TypedInterop.invoke(runtime, m, '[]', 1, k, null) : (m as Map<Object?, Object?>)[k]; oStack[oBase + ((ins >> 8) & 0xFF)] = v is $null ? null : v;",
    mayThrow: true,
  );
  add(
    'mapGetStr',
    r"final m = oStack[oBase + ((ins >> 16) & 0xFF)]; final k = oStack[oBase + ((ins >> 24) & 0xFF)] as String; final v = m is TypedStringBackingMap ? m.raw[k] : m is TypedInstance ? TypedInterop.invoke(runtime, m, '[]', 1, $String(k), null) : (m as Map<Object?, Object?>)[$String(k)]; oStack[oBase + ((ins >> 8) & 0xFF)] = v is $null ? null : v;",
    mayThrow: true,
  );
  add(
    'mapSet',
    "final m = oStack[oBase + ((ins >> 8) & 0xFF)]; final k = oStack[oBase + ((ins >> 16) & 0xFF)]; final v = oStack[oBase + ((ins >> 24) & 0xFF)]; if (m is TypedInstance) { TypedInterop.invoke(runtime, m, '[]=', 2, k, v); } else { (m as Map<Object?, Object?>)[k] = v; }",
    mayThrow: true,
  );
  add(
    'setAdd',
    'final added = (oStack[oBase + ((ins >> 16) & 0xFF)] as Set<Object?>).add(oStack[oBase + ((ins >> 24) & 0xFF)]); final dst = (ins >> 8) & 0xFF; if (dst != 255) iStack[iBase + dst] = added ? 1 : 0;',
    mayThrow: true,
  );
  add(
    'newList',
    'final kind = (ins >> 16) & 0xFF; oStack[oBase + ((ins >> 8) & 0xFF)] = kind == 0 ? <Object?>[] : kind == 1 ? TypedIntBackingList.empty() : TypedDoubleBackingList.empty();',
    mayThrow: true,
  );
  add(
    'newMap',
    'final kind = (ins >> 16) & 0xFF; oStack[oBase + ((ins >> 8) & 0xFF)] = kind == 0 ? TypedCollections.newMap(runtime) : kind == 1 ? TypedStringBackingMap() : TypedCollections.newConstMap(runtime);',
    mayThrow: true,
  );
  add(
    'newSet',
    'final kind = (ins >> 16) & 0xFF; oStack[oBase + ((ins >> 8) & 0xFF)] = kind == 0 ? TypedCollections.newSet(runtime) : TypedCollections.newConstSet(runtime);',
    mayThrow: true,
  );
  add(
    'nativeElements',
    'final src = oStack[oBase + ((ins >> 16) & 0xFF)]; oStack[oBase + ((ins >> 8) & 0xFF)] = ((ins >> 24) & 0xFF) == 0 ? (src as Set<Object?>).toList() : (src as Map<Object?, Object?>).keys.toList();',
    mayThrow: true,
  );
  add(
    'isNativeCollection',
    r'final v = oStack[oBase + ((ins >> 16) & 0xFF)]; final kind = (ins >> 24) & 0xFF; iStack[iBase + ((ins >> 8) & 0xFF)] = (kind == 0 ? (v is List || v is TypedNativeList) : kind == 1 ? v is Set : kind == 2 ? (v is Map || v is TypedNativeMap) : (v is TypedNativeList || v is $MappedListView)) ? 1 : 0;',
  );
  add(
    'boxList',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedNativeList.wrap(oStack[oBase + ((ins >> 16) & 0xFF)] as List);',
    mayThrow: true,
  );

  // --- Strings & StringBuffer ---
  add(
    'strLen',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).length;',
    mayThrow: true,
  );
  add(
    'strCodeUnit',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).codeUnitAt(iStack[iBase + ((ins >> 24) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'strIndex',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String)[iStack[iBase + ((ins >> 24) & 0xFF)]];',
    mayThrow: true,
  );
  add(
    'strConcat',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String) + (oStack[oBase + ((ins >> 24) & 0xFF)] as String);',
    mayThrow: true,
  );
  add(
    'strSubFrom',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).substring(iStack[iBase + ((ins >> 24) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'strIndexOf',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).indexOf(oStack[oBase + ((ins >> 24) & 0xFF)] as String);',
    mayThrow: true,
  );
  add(
    'strEq',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String) == (oStack[oBase + ((ins >> 24) & 0xFF)] as String) ? 1 : 0;',
  );
  add(
    'strNe',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String) != (oStack[oBase + ((ins >> 24) & 0xFF)] as String) ? 1 : 0;',
  );
  add(
    'strIsEmpty',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).isEmpty ? 1 : 0;',
  );
  add(
    'strIsNotEmpty',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).isNotEmpty ? 1 : 0;',
  );
  add(
    'strStartsWith',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).startsWith(oStack[oBase + ((ins >> 24) & 0xFF)] as String) ? 1 : 0;',
  );
  add(
    'strCompareTo',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as String).compareTo(oStack[oBase + ((ins >> 24) & 0xFF)] as String);',
  );
  add(
    'intToStr',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)].toString();',
  );
  add(
    'doubleToStr',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = dStack[dBase + ((ins >> 16) & 0xFF)].toString();',
  );
  add(
    'boolToStr',
    "oStack[oBase + ((ins >> 8) & 0xFF)] = iStack[iBase + ((ins >> 16) & 0xFF)] != 0 ? 'true' : 'false';",
  );
  add(
    'bufNew',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = $StringBuffer.wrap(StringBuffer());',
    mayThrow: true,
  );
  add(
    'bufWrite',
    r'(oStack[oBase + ((ins >> 8) & 0xFF)] as $StringBuffer).$value.write(TypedInterop.reify(oStack[oBase + ((ins >> 16) & 0xFF)]));',
    mayThrow: true,
  );
  add(
    'bufWriteStr',
    r'(oStack[oBase + ((ins >> 8) & 0xFF)] as $StringBuffer).$value.write(oStack[oBase + ((ins >> 16) & 0xFF)] as String);',
    mayThrow: true,
  );
  add(
    'strConcat3',
    r"final w2 = code[pc++]; final bx = (ins >> 16) & 0xFFFF; oStack[oBase + ((ins >> 8) & 0xFF)] = '${oStack[oBase + (bx & 0xFF)] as String}${oStack[oBase + (bx >> 8)] as String}${oStack[oBase + (w2 & 0xFF)] as String}';",
    format: Format.abxW2,
    mayThrow: true,
  );
  add(
    'strSub',
    'final w2 = code[pc++]; final bx = (ins >> 16) & 0xFFFF; oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + (bx & 0xFF)] as String).substring(iStack[iBase + (bx >> 8)], iStack[iBase + (w2 & 0xFF)]);',
    format: Format.abxW2,
    mayThrow: true,
  );
  add(
    'strIndexOfFrom',
    'final w2 = code[pc++]; final bx = (ins >> 16) & 0xFFFF; iStack[iBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + (bx & 0xFF)] as String).indexOf(oStack[oBase + (bx >> 8)] as String, iStack[iBase + (w2 & 0xFF)]);',
    format: Format.abxW2,
    mayThrow: true,
  );

  // --- Calls & Returns (register-windowed flat stack) ---
  String enterCallee({
    required String calleeExpr,
    required String setupChild,
  }) =>
      '''final callee = $calleeExpr;
          final caller = frame;
          final callerFn = caller.function;
          final nextSp = state.sp + 1;
          final nextIBase = iBase + callerFn.intLocals;
          final nextDBase = dBase + callerFn.doubleLocals;
          final nextOBase = oBase + callerFn.objectLocals;
          if (nextSp >= state.safeFrames ||
              nextIBase > state.safeI ||
              nextDBase > state.safeD ||
              nextOBase > state.safeO) {
            state.ensureCallSpace(
              nextSp, nextIBase, nextDBase, nextOBase, callee,
            );
            iStack = state.iStack;
            dStack = state.dStack;
            oStack = state.oStack;
          }
          final child = state.frames[nextSp];
          child.function = callee;
          child.parent = caller;
          child.returnPc = pc;
          child.returnReg = (ins >> 8) & 0xFF;
          child.iBase = nextIBase;
          child.dBase = nextDBase;
          child.oBase = nextOBase;
          if (callee.hasExtraSpills) child.ensureExtraSpills(callee);
          $setupChild
          state.sp = nextSp;
          frame = child;
          iBase = nextIBase;
          dBase = nextDBase;
          oBase = nextOBase;
          pc = callee.entry;''';

  final stageObj1to3 = '''final w2 = code[pc++];
          final argBase = oBase + frame.function.objectLocals;
          final n = (w2 >> 24) & 3;
          oStack[argBase] = oStack[oBase + (w2 & 0xFF)];
          if (n >= 2) {
            oStack[argBase + 1] = oStack[oBase + ((w2 >> 8) & 0xFF)];
            if (n == 3) {
              oStack[argBase + 2] = oStack[oBase + ((w2 >> 16) & 0xFF)];
            }
          }''';

  add(
    'callPlain',
    enterCallee(calleeExpr: 'program.functions[(ins >> 16) & 0xFFFF]', setupChild: ''),
    format: Format.abx,
    immediate: 'function',
    mayThrow: true,
  );
  add(
    'callPlainObj',
    '''$stageObj1to3
          continue plainCall;''',
    format: Format.abxW2,
    immediate: 'function',
    mayThrow: true,
  );
  add(
    'call',
    '''final typeEnvironmentReceiver = frame.pendingTypeEnvironmentReceiver;
          final typeArguments = frame.pendingTypeArguments;
          frame.pendingTypeEnvironmentReceiver = null;
          frame.pendingTypeArguments = const [];
          ${enterCallee(calleeExpr: 'program.functions[(ins >> 16) & 0xFFFF]', setupChild: '''if (typeEnvironmentReceiver != null || typeArguments.isNotEmpty) {
            child.typeEnvironmentReceiver = typeEnvironmentReceiver;
            child.typeArguments = typeArguments;
            child.flags |= TypedFrame.flagHasTypeEnv;
          }''')}''',
    format: Format.abx,
    immediate: 'function',
    mayThrow: true,
  );

  final virtualCallBody =
      '''final siteIdx = (ins >> 16) & 0xFFFF;
          final argBase = oBase + frame.function.objectLocals;
          final recv = oStack[argBase];
          if (recv is TypedInstance && identical(recv.program, program)) {
            final root = recv.dispatchRoot;
            final cid = root.classId;
            final ic = program.callSiteCaches[siteIdx];
            TypedFunction? icCallee;
            if (ic != null && identical(ic.runtime, runtime)) {
              final t = ic.tag[cid];
              if (t == 0) {
                icCallee = ic.functions[cid];
                if (!identical(root, recv)) {
                  oStack[argBase] = root;
                }
              } else if (t > 0) {
                icCallee = ic.functions[cid];
                var target = root;
                for (var k = 0; k < t; k++) {
                  target = target.superclass as TypedInstance;
                }
                if (!identical(target, recv)) {
                  oStack[argBase] = target;
                }
              } else if (t == -1) {
                icCallee = TypedDispatch.resolveAndCache(
                  program,
                  ic,
                  recv,
                  oStack,
                  argBase,
                  siteIdx,
                  runtime,
                );
              } else if (t <= -3) {
                icCallee = ic.functions[cid];
                final h = -(t + 3);
                var target = root;
                for (var k = 0; k < h; k++) {
                  target = target.superclass as TypedInstance;
                }
                if (!identical(target, recv)) {
                  oStack[argBase] = target;
                }
                TypedDispatch.checkDescriptorArgs(
                  ic.descriptors[cid]!,
                  target,
                  oStack,
                  argBase + 1,
                  runtime,
                );
              }
            } else {
              icCallee = TypedDispatch.resolveAndCacheInit(
                program,
                recv,
                oStack,
                argBase,
                siteIdx,
                runtime,
              );
            }
            if (icCallee != null) {
              ${enterCallee(calleeExpr: 'icCallee', setupChild: '''if (icCallee.usesTypeEnv) {
                child.typeEnvironmentReceiver = oStack[nextOBase];
                child.flags |= TypedFrame.flagHasTypeRecvOnly;
              }''')}
              continue dispatch;
            }
          } else {
            final hostKind = program.callSiteHostKinds[siteIdx];
            if (hostKind != 0) {
              final fastRes = TypedDispatch.invokeHostFast(
                hostKind,
                recv,
                oStack,
                argBase,
                runtime,
              );
              if (!identical(fastRes, TypedDispatch.unhandled)) {
                final retReg = (ins >> 8) & 0xFF;
                if (retReg != 255) {
                  oStack[oBase + retReg] = fastRes;
                }
                continue dispatch;
              }
            }
          }
          final member = recv is \$Bridge
              ? TypedDispatch.resolveSlice(program, oStack, argBase, siteIdx, runtime)
              : null;
          if (member != null) {
            oStack[argBase] = member.receiver;
            ${enterCallee(calleeExpr: 'member.function', setupChild: '''if (callee.usesTypeEnv) {
              child.typeEnvironmentReceiver = member.receiver;
              child.flags |= TypedFrame.flagHasTypeEnv;
            }''')}
          } else {
            final site = program.callSites[siteIdx];
            final callTypeArguments = runtime == null || site.typeArguments.isEmpty
                ? site.typeArguments
                : runtime.resolveTypedCallTypeArguments(
                    site.typeArguments,
                    actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                    callableTypeArguments: frame.effectiveTypeArguments,
                    typeEnvironment: frame.typeEnvironment,
                  );
            var res = TypedDispatch.invokeSlice(
              program, runtime, oStack, argBase, siteIdx, callTypeArguments,
            );
            res = TypedInterop.annotateBridgeFuture(
              runtime, res, site.returnTypeId, frame,
            );
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = res;
            }
          }''';

  add(
    'callVirtual',
    virtualCallBody,
    format: Format.abx,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callVirtualObj',
    '''$stageObj1to3
          continue virtualCall;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndex',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final key = oStack[oBase + ((w2 >> 8) & 0xFF)];
          if (recv is TypedNativeList || recv is \$MappedListView) {
            final idx = (key as \$Value?)?.\$value as int;
            final value = (recv as \$List).\$value[idx] as \$Value?;
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = value is \$null ? null : value;
            }
          } else if (recv is TypedNativeMap) {
            final raw = recv.rawStringMap;
            final value = (raw != null
                ? (key is \$String ? raw[key.\$value] : null)
                : recv.\$value[(key as \$Value?) ?? const \$null()]) as \$Value?;
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = value is \$null ? null : value;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = key;
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexInt',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          if (recv is TypedNativeList || recv is \$MappedListView) {
            final value = (recv as \$List).\$value[idx] as \$Value?;
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = value is \$null ? null : value;
            }
          } else if (recv is TypedNativeMap) {
            final value = recv.rawStringMap != null
                ? null
                : recv.\$value[\$int(idx)] as \$Value?;
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = value is \$null ? null : value;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(idx);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexIntInt',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          final int res;
          if (recv is TypedNativeList) {
            final rawI = recv.rawIntList;
            if (rawI != null) {
              res = rawI.getInt(idx);
            } else {
              final v = recv.\$value[idx];
              res = v is \$int ? v.\$value : v as int;
            }
          } else {
            res = TypedDispatch.invokeIndexIntToIntFallback(
              program, runtime, recv, idx, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) iStack[iBase + retReg] = res;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexIntDouble',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          final double res;
          if (recv is TypedNativeList) {
            final rawD = recv.rawDoubleList;
            if (rawD != null) {
              res = rawD.getDouble(idx);
            } else {
              final v = recv.\$value[idx];
              res = v is \$double ? v.\$value : v as double;
            }
          } else {
            res = TypedDispatch.invokeIndexIntToDoubleFallback(
              program, runtime, recv, idx, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) dStack[dBase + retReg] = res;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexSetIntInt',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          final val = iStack[iBase + ((w2 >> 16) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawI = recv.rawIntList;
            if (rawI != null) {
              rawI.setInt(idx, val);
            } else {
              \$List.\$checkedIndexSet(runtime, recv, idx, \$int(val));
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) oStack[oBase + retReg] = null;
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(idx);
            oStack[idxBase + 2] = \$int(val);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexSetIntDouble',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          final val = dStack[dBase + ((w2 >> 16) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawD = recv.rawDoubleList;
            if (rawD != null) {
              rawD.setDouble(idx, val);
            } else {
              \$List.\$checkedIndexSet(runtime, recv, idx, \$double(val));
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) oStack[oBase + retReg] = null;
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(idx);
            oStack[idxBase + 2] = \$double(val);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexSetIntObj',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final idx = iStack[iBase + ((w2 >> 8) & 0xFF)];
          final val = oStack[oBase + ((w2 >> 16) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawI = recv.rawIntList;
            if (rawI != null && val is \$int) {
              rawI.setInt(idx, val.\$value);
            } else {
              \$List.\$checkedIndexSet(runtime, recv, idx, val as \$Value?);
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) oStack[oBase + retReg] = null;
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(idx);
            oStack[idxBase + 2] = val;
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexStr',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final key = oStack[oBase + ((w2 >> 8) & 0xFF)] as String;
          if (recv is TypedNativeMap) {
            final raw = recv.rawStringMap;
            final value =
                (raw != null ? raw[key] : recv.\$value[\$String(key)])
                    as \$Value?;
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = value is \$null ? null : value;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$String(key);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIndexSetStr',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final key = oStack[oBase + ((w2 >> 8) & 0xFF)] as String;
          final val = oStack[oBase + ((w2 >> 16) & 0xFF)];
          if (recv is TypedNativeMap && runtime != null) {
            recv.checkedSetString(runtime, key, val as \$Value?);
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = null;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$String(key);
            oStack[idxBase + 2] = val;
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callBufWriteStr',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final str = oStack[oBase + ((w2 >> 8) & 0xFF)] as String;
          if (recv is \$StringBuffer) {
            recv.\$value.write(str);
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = null;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$String(str);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callBufWriteCharCode',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final codeUnit = iStack[iBase + ((w2 >> 8) & 0xFF)];
          if (recv is \$StringBuffer) {
            recv.\$value.writeCharCode(codeUnit);
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = null;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(codeUnit);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callToStringStr',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final String str;
          if (recv is \$String) {
            str = recv.\$value;
          } else if (recv is \$int) {
            str = recv.\$value.toString();
          } else if (recv is \$StringBuffer) {
            str = recv.\$value.toString();
          } else if (recv is \$double) {
            str = recv.\$value.toString();
          } else if (recv is \$bool) {
            str = recv.\$value ? 'true' : 'false';
          } else if (recv == null || recv is \$null) {
            str = 'null';
          } else {
            str = TypedDispatch.invokeToStringFallback(
              program, runtime, recv, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) oStack[oBase + retReg] = str;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIsEmpty',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final int res;
          if (recv is TypedNativeList) {
            res = recv.\$value.isEmpty ? 1 : 0;
          } else if (recv is TypedNativeMap) {
            final raw = recv.rawStringMap;
            res = (raw != null ? raw.isEmpty : recv.\$value.isEmpty) ? 1 : 0;
          } else if (recv is \$String) {
            res = recv.\$value.isEmpty ? 1 : 0;
          } else if (recv is \$StringBuffer) {
            res = recv.\$value.isEmpty ? 1 : 0;
          } else {
            res = TypedDispatch.invokeBoolGetterFallback(
              program, runtime, recv, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) iStack[iBase + retReg] = res;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callIsNotEmpty',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final int res;
          if (recv is TypedNativeList) {
            res = recv.\$value.isNotEmpty ? 1 : 0;
          } else if (recv is TypedNativeMap) {
            final raw = recv.rawStringMap;
            res = (raw != null ? raw.isNotEmpty : recv.\$value.isNotEmpty) ? 1 : 0;
          } else if (recv is \$String) {
            res = recv.\$value.isNotEmpty ? 1 : 0;
          } else if (recv is \$StringBuffer) {
            res = recv.\$value.isNotEmpty ? 1 : 0;
          } else {
            res = TypedDispatch.invokeBoolGetterFallback(
              program, runtime, recv, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) iStack[iBase + retReg] = res;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callLengthInt',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final int res;
          if (recv is TypedNativeList) {
            res = recv.\$value.length;
          } else if (recv is TypedNativeMap) {
            final raw = recv.rawStringMap;
            res = raw != null ? raw.length : recv.\$value.length;
          } else if (recv is \$String) {
            res = recv.\$value.length;
          } else if (recv is \$StringBuffer) {
            res = recv.\$value.length;
          } else {
            res = TypedDispatch.invokeIntGetterFallback(
              program, runtime, recv, (ins >> 16) & 0xFFFF,
            );
          }
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) iStack[iBase + retReg] = res;''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callAppend',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final val = oStack[oBase + ((w2 >> 8) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawI = recv.rawIntList;
            if (rawI != null && val is \$int) {
              rawI.addInt(val.\$value);
            } else {
              \$List.\$checkedAdd(runtime, recv, val as \$Value?);
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = null;
            }
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = val;
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callAppendInt',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final val = iStack[iBase + ((w2 >> 8) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawI = recv.rawIntList;
            if (rawI != null) {
              rawI.addInt(val);
            } else {
              \$List.\$checkedAdd(runtime, recv, \$int(val));
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) oStack[oBase + retReg] = null;
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$int(val);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callAppendDouble',
    '''final w2 = code[pc++];
          final recv = oStack[oBase + (w2 & 0xFF)];
          final val = dStack[dBase + ((w2 >> 8) & 0xFF)];
          if (recv is TypedNativeList && runtime != null) {
            final rawD = recv.rawDoubleList;
            if (rawD != null) {
              rawD.addDouble(val);
            } else {
              \$List.\$checkedAdd(runtime, recv, \$double(val));
            }
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) oStack[oBase + retReg] = null;
          } else {
            final idxBase = oBase + frame.function.objectLocals;
            oStack[idxBase] = recv;
            oStack[idxBase + 1] = \$double(val);
            continue virtualCall;
          }''',
    format: Format.abxW2,
    immediate: 'callSite',
    mayThrow: true,
  );
  add(
    'callClosure',
    '''final siteIdx = (ins >> 16) & 0xFFFF;
          final site = program.closureCalls[siteIdx];
          final argBase = oBase + frame.function.objectLocals;
          final rawRecv = oStack[argBase];
          final fastRecv = rawRecv is TypedMember ? rawRecv.boundClosure : rawRecv;
          if (fastRecv is TypedClosure &&
              site.fastSite &&
              identical(fastRecv.program, program) &&
              (fastRecv.runtime == null || identical(fastRecv.runtime, runtime)) &&
              fastRecv.descriptor.positionalCount == site.positionalCount) {
            if (fastRecv.fastDirect) {
              ${enterCallee(calleeExpr: 'fastRecv.function', setupChild: '''if (fastRecv.captures.isNotEmpty) {
                child.environment = fastRecv.captures;
                child.flags |= TypedFrame.flagHasEnv;
              }''')}
              continue dispatch;
            }
            if (fastRecv.fastBound) {
              final boundTarget = fastRecv.captures[0];
              oStack[argBase] = boundTarget;
              ${enterCallee(calleeExpr: 'fastRecv.function', setupChild: '''if (callee.usesTypeEnv) {
                child.typeEnvironmentReceiver = boundTarget;
                child.flags |= TypedFrame.flagHasTypeRecvOnly;
              }''')}
              continue dispatch;
            }
          }
          final callTypeArguments = site.typeArguments.isEmpty || runtime == null
              ? site.typeArguments
              : runtime.resolveTypedCallTypeArguments(
                  site.typeArguments,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          var closure = TypedClosure.resolveSlice(
            program, oStack, argBase, siteIdx, runtime, callTypeArguments,
          );
          if (closure == null) {
            closure = TypedClosure.resolveSingleNamedDefault(
              program, oStack[argBase], site, runtime, callTypeArguments,
            );
            if (closure != null) {
              if (argBase + 2 >= oStack.length) {
                oStack = state.growObjectStack(argBase + 3);
              }
              oStack[argBase + 2] = closure.defaults[1];
            }
          }
          if (closure != null) {
            if (!closure.descriptor.hasEnvironment) {
              oStack[argBase] = closure.captures.single;
            }
            ${enterCallee(calleeExpr: 'closure.function', setupChild: '''child.environment = closure.captures;
            child.flags |= TypedFrame.flagHasEnv;
            if (!(closure.plainCapturedEntry && callTypeArguments.isEmpty)) {
              child.typeEnvironmentReceiver = closure.descriptor.boundReceiver
                  ? closure.captures.single
                  : null;
              child.typeArguments = closure.entryTypeArguments(callTypeArguments);
              child.lexicalTypeEnvironmentReceiver =
                  closure.definingTypeEnvironmentReceiver;
              child.lexicalTypeArguments = closure.definingTypeArguments;
              child.lexicalTypeEnvironment = closure.definingTypeEnvironment;
              child.flags |= TypedFrame.flagHasTypeEnv;
            }''')}
          } else {
            final res = TypedClosure.invokeAtSlice(
              program, runtime, oStack, argBase, siteIdx, callTypeArguments,
            );
            final retReg = (ins >> 8) & 0xFF;
            if (retReg != 255) {
              oStack[oBase + retReg] = res;
            }
          }''',
    format: Format.abx,
    immediate: 'closureCall',
    mayThrow: true,
  );
  add(
    'callClosureObj',
    '''$stageObj1to3
          continue closureCall;''',
    format: Format.abxW2,
    immediate: 'closureCall',
    mayThrow: true,
  );
  add(
    'callExternal',
    '''final argBase = oBase + frame.function.objectLocals;
          final res = TypedInterop.invokeExternalSlice(
            program, runtime, oStack, argBase, (ins >> 16) & 0xFFFF, frame,
          );
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) oStack[oBase + retReg] = res;''',
    format: Format.abx,
    immediate: 'externalCall',
    mayThrow: true,
  );
  add(
    'callHost',
    '''final argBase = oBase + frame.function.objectLocals;
          final res = TypedInterop.callHostSlice(
            runtime, oStack, argBase, (ins >> 16) & 0xFFFF,
          );
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) oStack[oBase + retReg] = res;''',
    format: Format.abx,
    immediate: 'hostCall',
    mayThrow: true,
  );
  add(
    'callMethod',
    '''final argBase = oBase + frame.function.objectLocals;
          final res = TypedInterop.callMethodSlice(
            runtime, oStack, argBase, (ins >> 16) & 0xFFFF,
          );
          final retReg = (ins >> 8) & 0xFF;
          if (retReg != 255) oStack[oBase + retReg] = res;''',
    format: Format.abx,
    immediate: 'hostCall',
    mayThrow: true,
  );

  // Returns
  String returnPrologue(String storeToCaller) => '''
          final fn = frame.function;
          final oClear = fn.objectLocals;
          if (oClear > 0) {
            final end = oBase + oClear;
            for (var k = oBase; k < end; k++) {
              oStack[k] = null;
            }
          }
          final f = frame.flags;
          if (f != 0) {
            if (f == TypedFrame.flagHasEnv) {
              frame.environment = const [];
              frame.flags = 0;
            } else if (f == TypedFrame.flagHasTypeRecvOnly) {
              frame.typeEnvironmentReceiver = null;
              frame.flags = 0;
            } else {
              frame.clearMeta();
            }
          }
          final retReg = frame.returnReg;
          pc = frame.returnPc;
          final caller = frame.parent!;
          frame.parent = null;
          frame = caller;
          state.sp--;
          iBase = frame.iBase;
          dBase = frame.dBase;
          oBase = frame.oBase;
          $storeToCaller''';

  add(
    'intReturn',
    '''final returned = iStack[iBase + ((ins >> 8) & 0xFF)];
          if (frame.parent == null) return returned;
          ${returnPrologue('if (retReg != 255) iStack[iBase + retReg] = returned;')}''',
    terminates: true,
  );
  add(
    'boolReturn',
    '''final returned = iStack[iBase + ((ins >> 8) & 0xFF)];
          if (frame.parent == null) return returned != 0;
          ${returnPrologue('if (retReg != 255) iStack[iBase + retReg] = returned;')}''',
    terminates: true,
  );
  add(
    'doubleReturn',
    '''final returned = dStack[dBase + ((ins >> 8) & 0xFF)];
          if (frame.parent == null) return returned;
          ${returnPrologue('if (retReg != 255) dStack[dBase + retReg] = returned;')}''',
    terminates: true,
  );
  add(
    'objReturn',
    '''final returned = oStack[oBase + ((ins >> 8) & 0xFF)];
          if (frame.parent == null) return returned;
          ${returnPrologue('if (retReg != 255) oStack[oBase + retReg] = returned;')}''',
    terminates: true,
  );
  add(
    'returnNull',
    '''if (frame.parent == null) {
            frame.asyncGenerator?.complete();
            return null;
          }
          ${returnPrologue('if (retReg != 255) oStack[oBase + retReg] = null;')}''',
    terminates: true,
  );

  // --- Closures & Capture Cells ---
  add(
    'newCaptureCell',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedCaptureCell(oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'readCaptureCell',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as TypedCaptureCell).value;',
    mayThrow: true,
  );
  add(
    'writeCaptureCell',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedCaptureCell).value = oStack[oBase + ((ins >> 16) & 0xFF)];',
    mayThrow: true,
  );
  add(
    'createClosure',
    '''final argBase = oBase + frame.function.objectLocals;
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedClosure.createFromSlice(
            program,
            (ins >> 16) & 0xFFFF,
            oStack,
            argBase,
            runtime,
            frame.effectiveTypeEnvironmentReceiver,
            frame.effectiveTypeArguments,
            frame.typeEnvironment,
          );''',
    format: Format.abx,
    immediate: 'closureIndex',
    mayThrow: true,
  );
  add(
    'loadCapture',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = frame.environment[(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'captureIndex',
    mayThrow: true,
  );

  // --- Globals ---
  add(
    'loadGlobalInt',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = TypedGlobalState.loadInteger(runtime, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'storeGlobalInt',
    'TypedGlobalState.storeInteger(runtime, (ins >> 16) & 0xFFFF, iStack[iBase + ((ins >> 8) & 0xFF)]);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'loadGlobalDouble',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = TypedGlobalState.loadDouble(runtime, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'storeGlobalDouble',
    'TypedGlobalState.storeDouble(runtime, (ins >> 16) & 0xFFFF, dStack[dBase + ((ins >> 8) & 0xFF)]);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'loadGlobalBool',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = TypedGlobalState.loadBoolean(runtime, (ins >> 16) & 0xFFFF) ? 1 : 0;',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'storeGlobalBool',
    'TypedGlobalState.storeBoolean(runtime, (ins >> 16) & 0xFFFF, iStack[iBase + ((ins >> 8) & 0xFF)] != 0);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'loadGlobalObj',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedGlobalState.loadObject(runtime, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );
  add(
    'storeGlobalObj',
    'TypedGlobalState.storeObject(runtime, (ins >> 16) & 0xFFFF, oStack[oBase + ((ins >> 8) & 0xFF)]);',
    format: Format.abx,
    immediate: 'globalIndex',
    mayThrow: true,
  );

  // --- Object Creation, Hierarchy, Types ---
  add(
    'createClass',
    '''final w2 = code[pc++];
          final superReg = w2 & 0xFF;
          final typeDescReg = (w2 >> 8) & 0xFF;
          final superVal = superReg == 255 ? null : oStack[oBase + superReg] as \$Instance?;
          final rawTypeId = iStack[iBase + typeDescReg];
          final runtimeTypeId =
              runtime == null || runtime.isGroundDescriptor(rawTypeId)
              ? rawTypeId
              : runtime.resolveTypedEnvironmentType(
                  rawTypeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          final classId = (ins >> 16) & 0xFFFF;
          oStack[oBase + ((ins >> 8) & 0xFF)] = superVal == null
              ? TypedInstance.plain(program, classId, runtime, runtimeTypeId)
              : TypedInstance(program, classId, superVal, runtime, runtimeTypeId);''',
    format: Format.abxW2,
    immediate: 'classIndex',
    mayThrow: true,
  );
  add(
    'loadSuper',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).superclass;',
    mayThrow: true,
  );
  add(
    'loadThis',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance).dispatchRoot;',
    mayThrow: true,
  );
  add(
    'linkSuper',
    'TypedInstance.linkSuperclass(oStack[oBase + ((ins >> 8) & 0xFF)], oStack[oBase + ((ins >> 16) & 0xFF)] as TypedInstance);',
    mayThrow: true,
  );
  add(
    'isType',
    '''final w2 = code[pc++];
          final typeId = (ins >> 16) & 0xFFFF;
          final val = oStack[oBase + (w2 & 0xFF)];
          iStack[iBase + ((ins >> 8) & 0xFF)] = (runtime!.isGroundDescriptor(typeId) && val is! TypedHostFunction
              ? runtime.isTypedValueType(val, typeId)
              : runtime.isTypedValueTypeInCallableEnvironment(
                  val,
                  typeId,
                  frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                )) ? 1 : 0;''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'isGroundType',
    '''final w2 = code[pc++];
          iStack[iBase + ((ins >> 8) & 0xFF)] = runtime!.isTypedValueType(
            oStack[oBase + (w2 & 0xFF)],
            (ins >> 16) & 0xFFFF,
          ) ? 1 : 0;''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'assertType',
    '''if (runtime != null) {
            final val = oStack[oBase + ((ins >> 8) & 0xFF)];
            final typeId = (ins >> 16) & 0xFFFF;
            final ok = runtime.isGroundDescriptor(typeId) && val is! TypedHostFunction
                ? runtime.isTypedValueType(val, typeId)
                : runtime.isTypedValueTypeInCallableEnvironment(
                    val,
                    typeId,
                    frame.effectiveTypeArguments,
                    typeEnvironment: frame.typeEnvironment,
                    actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  );
            if (!ok) {
              TypedInterop.throwTypeError(runtime, val, typeId, frame);
            }
          }''',
    format: Format.abx,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'loadType',
    r'oStack[oBase + ((ins >> 8) & 0xFF)] = $TypeImpl((ins >> 16) & 0xFFFF, runtime);',
    format: Format.abx,
    immediate: 'typeId',
  );
  add(
    'loadTypeParam',
    r'''oStack[oBase + ((ins >> 8) & 0xFF)] = $TypeImpl(
            runtime!.resolveTypeParameterInEnvironment(
              (ins >> 16) & 0xFFFF,
              frame.typeEnvironmentOwnerType(runtime),
              frame.effectiveTypeArguments,
              typeEnvironment: frame.typeEnvironment,
            ),
            runtime,
          );''',
    format: Format.abx,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'resolveType',
    '''final typeId = (ins >> 16) & 0xFFFF;
          iStack[iBase + ((ins >> 8) & 0xFF)] =
              runtime == null || runtime.isGroundDescriptor(typeId)
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );''',
    format: Format.abx,
    immediate: 'typeId',
  );
  add(
    'setTypeEnv',
    'frame.typeEnvironmentReceiver = iStack[iBase + ((ins >> 8) & 0xFF)]; frame.flags |= TypedFrame.flagHasTypeEnv;',
  );
  add(
    'setCallTypeRecv',
    'frame.pendingTypeEnvironmentReceiver = oStack[oBase + ((ins >> 8) & 0xFF)]; frame.flags |= TypedFrame.flagHasTypeEnv;',
  );
  add(
    'setCallTypeArgs',
    '''final constant = (runtime!.typedConstant((ins >> 16) & 0xFFFF) as List).cast<int>();
          frame.pendingTypeArguments = runtime.resolveTypedCallTypeArguments(
            constant,
            actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
            callableTypeArguments: frame.effectiveTypeArguments,
            typeEnvironment: frame.typeEnvironment,
          );
          frame.flags |= TypedFrame.flagHasTypeEnv;''',
    format: Format.abx,
    immediate: 'runtimeConstant',
    mayThrow: true,
  );
  add(
    'runtimeTypeOf',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInterop.runtimeTypeOf(runtime, oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );

  // --- Boxed Collection Wrapping, Const Interning, Records ---
  add(
    'boxListTyped',
    '''final w2 = code[pc++];
          final typeId = (ins >> 16) & 0xFFFF;
          final runtimeTypeId =
              runtime == null || runtime.isGroundDescriptor(typeId)
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedNativeList.wrap(
            oStack[oBase + (w2 & 0xFF)] as List,
            runtimeTypeId: runtimeTypeId,
            runtime: runtime,
          );''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'boxMap',
    '''final w2 = code[pc++];
          final typeId = (ins >> 16) & 0xFFFF;
          final runtimeTypeId =
              runtime == null || runtime.isGroundDescriptor(typeId)
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedNativeMap.wrap(
            oStack[oBase + (w2 & 0xFF)] as Map<Object?, Object?>,
            runtimeTypeId: runtimeTypeId,
            runtime: runtime,
          );''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'boxSet',
    r'''final w2 = code[pc++];
          final typeId = (ins >> 16) & 0xFFFF;
          final runtimeTypeId =
              runtime == null || runtime.isGroundDescriptor(typeId)
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          oStack[oBase + ((ins >> 8) & 0xFF)] = $Set.wrap(
            oStack[oBase + (w2 & 0xFF)] as Set<Object?>,
            runtimeTypeId: runtimeTypeId,
            runtime: runtime,
          );''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'internConst',
    '''final w2 = code[pc++];
          final src = oStack[oBase + (w2 & 0xFF)];
          final typeId = (ins >> 16) & 0xFFFF;
          oStack[oBase + ((ins >> 8) & 0xFF)] = runtime == null
              ? src
              : runtime.internConst(
                  src,
                  runtime.isGroundDescriptor(typeId)
                      ? typeId
                      : runtime.resolveTypedEnvironmentType(
                          typeId,
                          actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                          callableTypeArguments: frame.effectiveTypeArguments,
                          typeEnvironment: frame.typeEnvironment,
                        ),
                );''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'createRecord',
    '''final w2 = code[pc++];
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedRecords.create(
            runtime!,
            oStack[oBase + (w2 & 0xFF)],
            (ins >> 16) & 0xFFFF,
            actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
            callableTypeArguments: frame.effectiveTypeArguments,
            typeEnvironment: frame.typeEnvironment,
          );''',
    format: Format.abxW2,
    immediate: 'runtimeConstant',
    mayThrow: true,
  );

  // --- Late Fields & Late Locals ---
  add(
    'uninitField',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedLateField.uninitialized;',
  );
  add(
    'loadLateField',
    'final w2 = code[pc++]; oStack[oBase + ((ins >> 8) & 0xFF)] = TypedLateField.read(oStack[oBase + (w2 & 0xFF)], (ins >> 16) & 0xFFFF);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeLateFinalField',
    'final w2 = code[pc++]; TypedLateField.writeFinal(oStack[oBase + ((ins >> 8) & 0xFF)], (ins >> 16) & 0xFFFF, oStack[oBase + (w2 & 0xFF)]);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'isUninitField',
    'final w2 = code[pc++]; iStack[iBase + ((ins >> 8) & 0xFF)] = TypedLateField.isUninitialized(oStack[oBase + (w2 & 0xFF)], (ins >> 16) & 0xFFFF) ? 1 : 0;',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'readNamedLateField',
    'final w2 = code[pc++]; oStack[oBase + ((ins >> 8) & 0xFF)] = TypedLateField.readNamed(oStack[oBase + (w2 & 0xFF)], program, (ins >> 16) & 0xFFFF);',
    format: Format.abxW2,
    immediate: 'objectConstant',
    mayThrow: true,
  );
  add(
    'writeNamedLateFinalField',
    'final w2 = code[pc++]; TypedLateField.writeNamedFinal(oStack[oBase + ((ins >> 8) & 0xFF)], oStack[oBase + (w2 & 0xFF)], program, (ins >> 16) & 0xFFFF);',
    format: Format.abxW2,
    immediate: 'objectConstant',
    mayThrow: true,
  );
  add(
    'createLateLocal',
    'final metadata = runtime!.typedConstant((ins >> 16) & 0xFFFF) as List; oStack[oBase + ((ins >> 8) & 0xFF)] = TypedLateLocal(metadata[0] as String, metadata[1] as bool);',
    format: Format.abx,
    immediate: 'runtimeConstant',
    mayThrow: true,
  );
  add(
    'setLateLocalInit',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedLateLocal).setInitializer(oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'readLateLocal',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = (oStack[oBase + ((ins >> 16) & 0xFF)] as TypedLateLocal).read(runtime!);',
    mayThrow: true,
  );
  add(
    'writeLateLocal',
    '(oStack[oBase + ((ins >> 8) & 0xFF)] as TypedLateLocal).write(oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );

  // --- Exceptions ---
  add(
    'enterTry',
    'TypedExceptions.enter(program, frame, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'exceptionRegion',
    mayThrow: true,
  );
  add('leaveTry', 'TypedExceptions.leave(frame);');
  add(
    'completeJump',
    'pc = TypedExceptions.jump(program, frame, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'completionJump',
    terminates: true,
  );
  add(
    'resumeCompletion',
    'pc = TypedExceptions.resume(frame, pc);',
    mayThrow: true,
    terminates: true,
  );
  add(
    'caughtException',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedExceptions.caught(frame);',
  );
  add(
    'caughtStackTrace',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedExceptions.trace(frame);',
  );
  add(
    'throwObj',
    '''final thrown = oStack[oBase + ((ins >> 8) & 0xFF)]!;
          final targetPc = TypedExceptions.throwInVm(frame, thrown, runtime);
          if (targetPc >= 0) {
            frame = state.frames[state.sp];
            iBase = frame.iBase;
            dBase = frame.dBase;
            oBase = frame.oBase;
            pc = targetPc;
            continue dispatch;
          }
          throw WrappedException(thrown);''',
    mayThrow: true,
    terminates: true,
  );
  add(
    'rethrowCaught',
    'TypedExceptions.rethrowCaught(program, frame, (ins >> 16) & 0xFFFF);',
    format: Format.abx,
    immediate: 'exceptionRegion',
    mayThrow: true,
    terminates: true,
  );
  add(
    'assertBool',
    'if (iStack[iBase + ((ins >> 8) & 0xFF)] == 0) { throw WrappedException(oStack[oBase + ((ins >> 16) & 0xFF)]!); }',
    mayThrow: true,
  );

  // --- Async & Generators ---
  add(
    'beginAsync',
    '''final typeId = (ins >> 16) & 0xFFFF;
          final runtimeTypeId = runtime == null
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          final dst = (ins >> 8) & 0xFF;
          final asyncState = TypedAsync.begin(frame, runtimeTypeId, runtime);
          if (dst != 255) oStack[oBase + dst] = asyncState;''',
    format: Format.abx,
    immediate: 'typeId',
  );
  add(
    'awaitObj',
    '''final w2 = code[pc++];
          final dstReg = (ins >> 8) & 0xFF;
          final typeId = (ins >> 16) & 0xFFFF;
          final subject = oStack[oBase + (w2 & 0xFF)];
          final awaitTypeId = runtime == null
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          frame.resumeReg = dstReg;
          final caller = frame.parent;
          final returnPc = frame.returnPc;
          final returnReg = frame.returnReg;
          final future = TypedAsync.suspend(
            program,
            frame,
            pc,
            subject,
            runtime,
            awaitTypeId,
            _resumeAsync,
          );
          if (caller == null) return future;
          frame = caller;
          iBase = frame.iBase;
          dBase = frame.dBase;
          oBase = frame.oBase;
          pc = returnPc;
          if (returnReg != 255) oStack[oBase + returnReg] = future;''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  for (final withValue in [true, false]) {
    add(
      withValue ? 'returnAsync' : 'returnAsyncNull',
      '''final returned = TypedAsync.complete(frame, ${withValue ? 'oStack[oBase + ((ins >> 8) & 0xFF)]' : 'null'});
          if (frame.parent == null) return returned;
          ${returnPrologue('if (retReg != 255) oStack[oBase + retReg] = returned;')}''',
      terminates: true,
    );
  }
  add(
    'beginSyncGen',
    '''final caller = frame.parent;
          final returnPc = frame.returnPc;
          final returnReg = frame.returnReg;
          final typeId = (ins >> 16) & 0xFFFF;
          final resolvedType = runtime == null
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          final iterable = TypedSyncIterable.begin(
            program, frame, pc, resolvedType, runtime, _resumeSync,
          );
          if (caller == null) return iterable;
          frame = caller;
          iBase = frame.iBase;
          dBase = frame.dBase;
          oBase = frame.oBase;
          pc = returnPc;
          if (returnReg != 255) oStack[oBase + returnReg] = iterable;''',
    format: Format.abx,
    immediate: 'typeId',
  );
  add('yieldSync', '''final yielded = oStack[oBase + ((ins >> 8) & 0xFF)];
          frame.snapshotFrom(state);
          frame.syncIterator!.suspend(yielded, pc);
          return null;''');
  add('yieldSyncStar', '''final delegated = oStack[oBase + ((ins >> 8) & 0xFF)];
          frame.snapshotFrom(state);
          frame.syncIterator!.delegate(delegated, pc);
          return null;''');
  add(
    'beginAsyncGen',
    '''final caller = frame.parent;
          final returnPc = frame.returnPc;
          final returnReg = frame.returnReg;
          final typeId = (ins >> 16) & 0xFFFF;
          final resolvedType = runtime == null
              ? typeId
              : runtime.resolveTypedEnvironmentType(
                  typeId,
                  actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
                  callableTypeArguments: frame.effectiveTypeArguments,
                  typeEnvironment: frame.typeEnvironment,
                );
          final stream = TypedAsyncGenerator.begin(
            program, frame, pc, resolvedType, runtime, _resumeAsync,
          );
          if (caller == null) return stream;
          frame = caller;
          iBase = frame.iBase;
          dBase = frame.dBase;
          oBase = frame.oBase;
          pc = returnPc;
          if (returnReg != 255) oStack[oBase + returnReg] = stream;''',
    format: Format.abx,
    immediate: 'typeId',
  );
  add('yieldAsync', '''final yielded = oStack[oBase + ((ins >> 8) & 0xFF)];
          frame.snapshotFrom(state);
          frame.asyncGenerator!.suspend(yielded, pc);
          return null;''', mayThrow: true);
  add(
    'yieldAsyncStar',
    '''final delegated = oStack[oBase + ((ins >> 8) & 0xFF)];
          frame.snapshotFrom(state);
          frame.asyncGenerator!.delegate(delegated, pc);
          return null;''',
    mayThrow: true,
  );

  // --- Bridges & Invocations ---
  add(
    'newBridgeSuperShim',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInterop.newBridgeSuperShim();',
    mayThrow: true,
  );
  add(
    'parentBridgeSuperShim',
    'TypedInterop.parentBridgeSuperShim(oStack[oBase + ((ins >> 8) & 0xFF)], oStack[oBase + ((ins >> 16) & 0xFF)]);',
    mayThrow: true,
  );
  add(
    'attachBridge',
    '''final w2 = code[pc++];
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInterop.attachBridge(
            runtime,
            oStack[oBase + (w2 & 0xFF)],
            oStack[oBase + ((w2 >> 8) & 0xFF)],
            (ins >> 16) & 0xFFFF,
            frame,
          );''',
    format: Format.abxW2,
    immediate: 'typeId',
    mayThrow: true,
  );
  add(
    'createInvocation',
    '''final w2 = code[pc++];
          oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInterop.createInvocation(
            runtime,
            oStack[oBase + (w2 & 0xFF)] as String,
            oStack[oBase + ((w2 >> 8) & 0xFF)] as String,
            oStack[oBase + ((w2 >> 16) & 0xFF)] as List,
            (ins >> 16) & 0xFFFF,
          );''',
    format: Format.abxW2,
    immediate: 'integer',
    mayThrow: true,
  );

  // --- Wide field accessors (>255 fields on one class) ---
  add(
    'loadFieldObjWide',
    'final w2 = code[pc++]; oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInstance.boxField((oStack[oBase + (w2 & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF]);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldIntWide',
    'final w2 = code[pc++]; iStack[iBase + ((ins >> 8) & 0xFF)] = TypedInstance.intField((oStack[oBase + (w2 & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF]);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldDoubleWide',
    'final w2 = code[pc++]; dStack[dBase + ((ins >> 8) & 0xFF)] = TypedInstance.doubleField((oStack[oBase + (w2 & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF]);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldBoolWide',
    'final w2 = code[pc++]; iStack[iBase + ((ins >> 8) & 0xFF)] = TypedInstance.boolField((oStack[oBase + (w2 & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF]) ? 1 : 0;',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'loadFieldStrWide',
    'final w2 = code[pc++]; oStack[oBase + ((ins >> 8) & 0xFF)] = TypedInstance.stringField((oStack[oBase + (w2 & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF]);',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldObjWide',
    'final w2 = code[pc++]; (oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF] = oStack[oBase + (w2 & 0xFF)];',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldIntWide',
    'final w2 = code[pc++]; (oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF] = iStack[iBase + (w2 & 0xFF)];',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldDoubleWide',
    'final w2 = code[pc++]; (oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF] = dStack[dBase + (w2 & 0xFF)];',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldBoolWide',
    'final w2 = code[pc++]; (oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF] = iStack[iBase + (w2 & 0xFF)] != 0;',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );
  add(
    'storeFieldStrWide',
    'final w2 = code[pc++]; (oStack[oBase + ((ins >> 8) & 0xFF)] as TypedInstance).values[(ins >> 16) & 0xFFFF] = oStack[oBase + (w2 & 0xFF)];',
    format: Format.abxW2,
    immediate: 'field',
    mayThrow: true,
  );

  // --- Overflow spills for giant functions (>250 regs in one bank) ---
  add(
    'extraLoadInt',
    'iStack[iBase + ((ins >> 8) & 0xFF)] = frame.extraIntSpills![(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'extraIntSpill',
  );
  add(
    'extraStoreInt',
    'frame.extraIntSpills![(ins >> 16) & 0xFFFF] = iStack[iBase + ((ins >> 8) & 0xFF)];',
    format: Format.abx,
    immediate: 'extraIntSpill',
  );
  add(
    'extraLoadDouble',
    'dStack[dBase + ((ins >> 8) & 0xFF)] = frame.extraDoubleSpills![(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'extraDoubleSpill',
  );
  add(
    'extraStoreDouble',
    'frame.extraDoubleSpills![(ins >> 16) & 0xFFFF] = dStack[dBase + ((ins >> 8) & 0xFF)];',
    format: Format.abx,
    immediate: 'extraDoubleSpill',
  );
  add(
    'extraLoadObj',
    'oStack[oBase + ((ins >> 8) & 0xFF)] = frame.extraObjectSpills![(ins >> 16) & 0xFFFF];',
    format: Format.abx,
    immediate: 'extraObjectSpill',
  );
  add(
    'extraStoreObj',
    'frame.extraObjectSpills![(ins >> 16) & 0xFFFF] = oStack[oBase + ((ins >> 8) & 0xFF)];',
    format: Format.abx,
    immediate: 'extraObjectSpill',
  );

  return ops;
}

void main(List<String> arguments) {
  final ops = specification();
  if (ops.length > 256 ||
      ops.map((op) => op.name).toSet().length != ops.length) {
    throw StateError(
      'Opcode names must be unique and fit in one byte (${ops.length})',
    );
  }

  final constants = StringBuffer(
    '''// GENERATED by tool/generate_typed_machine.dart. Do not edit.

enum TypedFormat { abc, abx, sax, abxW2 }

enum TypedImmediate {
  none,
  integer,
  intConstant,
  doubleConstant,
  objectConstant,
  branch,
  shortBranch,
  tinyBranch,
  function,
  classIndex,
  field,
  callSite,
  externalCall,
  closureIndex,
  captureIndex,
  closureCall,
  globalIndex,
  exceptionRegion,
  completionJump,
  typeId,
  runtimeConstant,
  hostCall,
  extraIntSpill,
  extraDoubleSpill,
  extraObjectSpill,
}

class TypedInstruction {
  const TypedInstruction(
    this.name,
    this.format,
    this.immediate,
    this.mayThrow,
    this.terminates,
  );
  final String name;
  final TypedFormat format;
  final TypedImmediate immediate;
  final bool mayThrow;
  final bool terminates;

  /// Number of 32-bit words occupied by this instruction.
  int get length => format == TypedFormat.abxW2 ? 2 : 1;
}

abstract final class TypedOp {
  /// Pack an `op:8 | a:8 | b:8 | c:8` 32-bit instruction word.
  static int abc(int op, [int a = 0, int b = 0, int c = 0]) =>
      ((op & 0xFF) | ((a & 0xFF) << 8) | ((b & 0xFF) << 16) | ((c & 0xFF) << 24))
          .toSigned(32);

  /// Pack an `op:8 | a:8 | bx:16` 32-bit instruction word.
  static int abx(int op, int a, int bx) =>
      ((op & 0xFF) | ((a & 0xFF) << 8) | ((bx & 0xFFFF) << 16)).toSigned(32);

  /// Pack an `op:8 | sax:24` 32-bit instruction word.
  static int sax(int op, int sax) =>
      ((op & 0xFF) | ((sax & 0xFFFFFF) << 8)).toSigned(32);

''',
  );
  for (var i = 0; i < ops.length; i++) {
    constants.writeln('  static const ${ops[i].name} = $i;');
  }
  constants.writeln('  static const instructions = <TypedInstruction>[');
  for (final op in ops) {
    constants.writeln(
      "    TypedInstruction('${op.name}', TypedFormat.${op.format.name}, TypedImmediate.${op.immediate}, ${op.mayThrow}, ${op.terminates}),",
    );
  }
  constants.writeln('  ];\n}');

  final machine = StringBuffer(
    '''// GENERATED by tool/generate_typed_machine.dart. Do not edit.
import 'typed_ops.g.dart';
import 'typed_program.dart';
import 'typed_function.dart';
import 'typed_frame.dart';
import 'typed_interop.dart';
import 'typed_instance.dart';
import 'typed_native_list.dart';
import 'typed_native_map.dart';
import 'typed_late_field.dart';
import 'typed_late_local.dart';
import 'typed_dispatch.dart';
import 'typed_closure.dart';
import 'typed_global_state.dart';
import 'typed_exception_state.dart';
import 'typed_collections.dart';
import 'typed_records.dart';
import 'typed_async.dart';
import 'typed_generator.dart';
import 'package:dart_eval/src/eval/bridge/runtime_bridge.dart';
import 'package:dart_eval/src/eval/runtime/class.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/stdlib/core.dart';

final \$bool _boxedTrue = \$bool(true);
final \$bool _boxedFalse = \$bool(false);

abstract final class TypedMachine {
  /// Public host boundary. Internal calls keep their machine representation.
  static Object? run(
    TypedProgram program, {
    List<int> intArguments = const [],
    List<double> doubleArguments = const [],
    List<bool> boolArguments = const [],
    List<Object?> objectArguments = const [],
    Runtime? runtime,
  }) => TypedInterop.exportExternal(
    runRaw(
      program,
      intArguments: intArguments,
      doubleArguments: doubleArguments,
      boolArguments: boolArguments,
      objectArguments: objectArguments,
      runtime: runtime,
    ),
    runtime: runtime,
  );

  /// Convenience entry for callers that already group arguments by bank.
  static Object? runRaw(
    TypedProgram program, {
    int? entryFunction,
    List<int> intArguments = const [],
    List<double> doubleArguments = const [],
    List<bool> boolArguments = const [],
    List<Object?> objectArguments = const [],
    Runtime? runtime,
  }) {
    final functionId = entryFunction ?? program.entryFunction;
    final entry = program.functions[functionId];
    final arguments = TypedEntry.prepare(
      entry,
      intArguments,
      doubleArguments,
      boolArguments,
      objectArguments,
      runtime,
    );
    return runEntry(program, arguments, functionId, runtime: runtime);
  }

  /// Prepared host entry. Reuses [Runtime.typedMachineState] across top-level
  /// and re-entrant host callbacks without per-call frame allocations.
  @pragma('vm:never-inline')
  static Object? runEntry(
    TypedProgram program,
    TypedEntry arguments,
    int functionId, {
    Runtime? runtime,
  }) {
    runtime?.prepareTypedRuntime();
    final state = runtime?.typedMachineState ?? TypedMachineState();
    final maxDepth = runtime?.maxCallDepth ?? state.maxCallDepth;
    final entry = program.functions[functionId];
    final prevSp = state.sp;
    final entrySp = prevSp + 1;
    if (entrySp >= maxDepth) throw StackOverflowError();
    if (entrySp >= state.frames.length) state.growFrames();
    var iBase = 0, dBase = 0, oBase = 0;
    if (prevSp >= 0) {
      final outer = state.frames[prevSp];
      final outerFn = outer.function;
      iBase = outer.iBase + outerFn.intFrameSize;
      dBase = outer.dBase + outerFn.doubleFrameSize;
      oBase = outer.oBase + outerFn.objectFrameSize;
    }
    state.ensureCapacity(iBase, dBase, oBase, entry);
    final iArgs = arguments.intArgs;
    for (var i = 0; i < iArgs.length; i++) {
      state.iStack[iBase + i] = iArgs[i];
    }
    final dArgs = arguments.doubleArgs;
    for (var i = 0; i < dArgs.length; i++) {
      state.dStack[dBase + i] = dArgs[i];
    }
    final oArgs = arguments.objectArgs;
    for (var i = 0; i < oArgs.length; i++) {
      state.oStack[oBase + i] = oArgs[i];
    }
    final root = state.frames[entrySp];
    root.function = entry;
    root.parent = null;
    root.returnPc = -1;
    root.returnReg = 255;
    root.iBase = iBase;
    root.dBase = dBase;
    root.oBase = oBase;
    root.attach(state, entrySp);
    if (entry.hasExtraSpills) root.ensureExtraSpills(entry);
    if (arguments.environment.isNotEmpty) {
      root.environment = arguments.environment;
      root.flags |= TypedFrame.flagHasEnv;
    }
    if (arguments.typeEnvironmentReceiver != null ||
        arguments.typeArguments.isNotEmpty ||
        arguments.lexicalTypeEnvironmentReceiver != null ||
        arguments.lexicalTypeArguments.isNotEmpty ||
        arguments.lexicalTypeEnvironment != null) {
      root.typeEnvironmentReceiver = arguments.typeEnvironmentReceiver;
      root.typeArguments = arguments.typeArguments;
      root.lexicalTypeEnvironmentReceiver =
          arguments.lexicalTypeEnvironmentReceiver;
      root.lexicalTypeArguments = arguments.lexicalTypeArguments;
      root.lexicalTypeEnvironment = arguments.lexicalTypeEnvironment;
      root.flags |= TypedFrame.flagHasTypeEnv;
    }
    final prevMaxDepth = state.enterMaxDepth(maxDepth);
    state.sp = entrySp;
    try {
      return _drive(state, program, root, entry.entry, runtime);
    } finally {
      state.enterMaxDepth(prevMaxDepth);
      final stillHere = identical(state.frames[entrySp], root);
      if (stillHere) {
        final oClear = entry.objectFrameSize;
        if (oClear > 0) {
          final end = oBase + oClear;
          final oStack = state.oStack;
          for (var k = oBase; k < end; k++) {
            oStack[k] = null;
          }
        }
        if (root.flags != 0) root.clearMeta();
        root.asyncState = null;
        root.syncIterator = null;
        root.asyncGenerator = null;
        root.parent = null;
        root.returnPc = -1;
      }
      state.sp = prevSp;
    }
  }

  /// Zero-allocation host callback entry for a 2-arg `fastDirect` closure
  /// returning an `int` (such as `List.sort` comparators).
  @pragma('vm:never-inline')
  static int runClosure2Int(
    TypedClosure closure,
    Object? arg0,
    Object? arg1,
    Runtime runtime,
  ) {
    final program = closure.program;
    final state = runtime.typedMachineState;
    final maxDepth = runtime.maxCallDepth;
    final entry = closure.function;
    final prevSp = state.sp;
    final entrySp = prevSp + 1;
    if (entrySp >= maxDepth) throw StackOverflowError();
    if (entrySp >= state.frames.length) state.growFrames();
    var iBase = 0, dBase = 0, oBase = 0;
    if (prevSp >= 0) {
      final outer = state.frames[prevSp];
      final outerFn = outer.function;
      iBase = outer.iBase + outerFn.intFrameSize;
      dBase = outer.dBase + outerFn.doubleFrameSize;
      oBase = outer.oBase + outerFn.objectFrameSize;
    }
    state.ensureCapacity(iBase, dBase, oBase, entry);
    final oStack = state.oStack;
    oStack[oBase] = closure;
    oStack[oBase + 1] = arg0;
    oStack[oBase + 2] = arg1;
    final root = state.frames[entrySp];
    root.function = entry;
    root.parent = null;
    root.returnPc = -1;
    root.returnReg = 255;
    root.iBase = iBase;
    root.dBase = dBase;
    root.oBase = oBase;
    root.attach(state, entrySp);
    if (entry.hasExtraSpills) root.ensureExtraSpills(entry);
    final captures = closure.captures;
    if (captures.isNotEmpty) {
      root.environment = captures;
      root.flags |= TypedFrame.flagHasEnv;
    }
    final prevMaxDepth = state.enterMaxDepth(maxDepth);
    state.sp = entrySp;
    try {
      final res = _drive(state, program, root, entry.entry, runtime);
      return res is \$int ? res.\$value : res as int;
    } finally {
      state.enterMaxDepth(prevMaxDepth);
      final stillHere = identical(state.frames[entrySp], root);
      if (stillHere) {
        final oClear = entry.objectFrameSize;
        if (oClear > 0) {
          final end = oBase + oClear;
          for (var k = oBase; k < end; k++) {
            oStack[k] = null;
          }
        }
        if (root.flags != 0) root.clearMeta();
        root.asyncState = null;
        root.syncIterator = null;
        root.asyncGenerator = null;
        root.parent = null;
        root.returnPc = -1;
      }
      state.sp = prevSp;
    }
  }

  static void _resumeAsync(
    TypedProgram program,
    TypedFrame frame,
    int pc,
    Object? value,
    Object? error,
    StackTrace? trace,
    Runtime? runtime,
  ) {
    final state = runtime?.typedMachineState ?? TypedMachineState();
    final maxDepth = runtime?.maxCallDepth ?? state.maxCallDepth;
    final prevSp = state.sp;
    final entrySp = prevSp + 1;
    if (entrySp >= maxDepth) throw StackOverflowError();
    if (entrySp >= state.frames.length) state.growFrames();
    var iBase = 0, dBase = 0, oBase = 0;
    if (prevSp >= 0) {
      final outer = state.frames[prevSp];
      final outerFn = outer.function;
      iBase = outer.iBase + outerFn.intFrameSize;
      dBase = outer.dBase + outerFn.doubleFrameSize;
      oBase = outer.oBase + outerFn.objectFrameSize;
    }
    final savedPooled = state.frames[entrySp];
    state.frames[entrySp] = frame;
    frame.iBase = iBase;
    frame.dBase = dBase;
    frame.oBase = oBase;
    frame.parent = null;
    frame.returnPc = -1;
    frame.returnReg = 255;
    frame.attach(state, entrySp);
    frame.restoreTo(state);
    final prevMaxDepth = state.enterMaxDepth(maxDepth);
    state.sp = entrySp;
    try {
      if (error != null) {
        final transfer = TypedExceptions.handle(
          frame.activeFrame,
          error,
          trace!,
          runtime,
          captureNativeTrace: false,
        );
        if (transfer == null) Error.throwWithStackTrace(error, trace);
        if (transfer.frame == null) return;
        _drive(state, program, transfer.frame!, transfer.pc, runtime);
        return;
      }
      if (frame.resumeReg != 255) {
        state.oStack[oBase + frame.resumeReg] = value;
        frame.resumeReg = 255;
      }
      _drive(state, program, frame, pc, runtime);
    } finally {
      state.enterMaxDepth(prevMaxDepth);
      if (identical(state.frames[entrySp], frame)) {
        final oClear = frame.function.objectFrameSize;
        if (oClear > 0) {
          final end = oBase + oClear;
          final oStack = state.oStack;
          for (var k = oBase; k < end; k++) {
            oStack[k] = null;
          }
        }
        state.frames[entrySp] = savedPooled;
      }
      state.sp = prevSp;
    }
  }

  static void _resumeSync(
    TypedProgram program,
    TypedFrame frame,
    int pc,
    Runtime? runtime,
    Object? error,
    StackTrace? trace,
  ) {
    final state = runtime?.typedMachineState ?? TypedMachineState();
    final maxDepth = runtime?.maxCallDepth ?? state.maxCallDepth;
    final prevSp = state.sp;
    final entrySp = prevSp + 1;
    if (entrySp >= maxDepth) throw StackOverflowError();
    if (entrySp >= state.frames.length) state.growFrames();
    var iBase = 0, dBase = 0, oBase = 0;
    if (prevSp >= 0) {
      final outer = state.frames[prevSp];
      final outerFn = outer.function;
      iBase = outer.iBase + outerFn.intFrameSize;
      dBase = outer.dBase + outerFn.doubleFrameSize;
      oBase = outer.oBase + outerFn.objectFrameSize;
    }
    final savedPooled = state.frames[entrySp];
    state.frames[entrySp] = frame;
    frame.iBase = iBase;
    frame.dBase = dBase;
    frame.oBase = oBase;
    frame.parent = null;
    frame.returnPc = -1;
    frame.returnReg = 255;
    frame.attach(state, entrySp);
    frame.restoreTo(state);
    final prevMaxDepth = state.enterMaxDepth(maxDepth);
    state.sp = entrySp;
    try {
      if (error != null) {
        final transfer = TypedExceptions.handle(
          frame.activeFrame,
          error,
          trace!,
          runtime,
          captureNativeTrace: false,
        );
        if (transfer == null) Error.throwWithStackTrace(error, trace);
        if (transfer.frame == null) return;
        _drive(state, program, transfer.frame!, transfer.pc, runtime);
        return;
      }
      _drive(state, program, frame, pc, runtime);
    } finally {
      state.enterMaxDepth(prevMaxDepth);
      if (identical(state.frames[entrySp], frame)) {
        final oClear = frame.function.objectFrameSize;
        if (oClear > 0) {
          final end = oBase + oClear;
          final oStack = state.oStack;
          for (var k = oBase; k < end; k++) {
            oStack[k] = null;
          }
        }
        state.frames[entrySp] = savedPooled;
      }
      state.sp = prevSp;
    }
  }

  @pragma('vm:never-inline')
  static Object? _drive(
    TypedMachineState state,
    TypedProgram program,
    TypedFrame root,
    int pc,
    Runtime? runtime,
  ) {
    var frame = root;
    while (true) {
      try {
        return _dispatch(state, program, frame, pc, runtime);
      } catch (error, trace) {
        final transfer = TypedExceptions.handle(
          root.activeFrame,
          error,
          trace,
          runtime,
        );
        if (transfer == null) rethrow;
        if (transfer.frame == null) return transfer.result;
        frame = transfer.frame!;
        pc = transfer.pc;
        if (transfer.returnReg != 255) {
          state.oStack[frame.oBase + transfer.returnReg] = transfer.result;
        }
      }
    }
  }

  @pragma('vm:never-inline')
  static Object? _dispatch(
    TypedMachineState state,
    TypedProgram program,
    TypedFrame frame,
    int pc,
    Runtime? runtime,
  ) {
    final code = program.code;
    var iStack = state.iStack;
    var dStack = state.dStack;
    var oStack = state.oStack;
    var iBase = frame.iBase;
    var dBase = frame.dBase;
    var oBase = frame.oBase;
    dispatch:
    while (true) {
      final ins = code[pc++];
      switch (ins & 0xFF) {
''',
  );

  for (final op in ops) {
    if (op.name == 'callPlain') {
      machine.writeln('        plainCall:');
    } else if (op.name == 'callVirtual') {
      machine.writeln('        virtualCall:');
    } else if (op.name == 'callClosure') {
      machine.writeln('        closureCall:');
    }
    machine.writeln('        case TypedOp.${op.name}:');
    final body = op.body.trimRight();
    machine.writeln('          $body');
    final last = body.split('\n').last.trimLeft();
    if (!last.startsWith('return ') &&
        !last.startsWith('return;') &&
        !last.startsWith('throw') &&
        !last.startsWith('continue ') &&
        op.name != 'rethrowCaught') {
      machine.writeln('          continue dispatch;');
    }
  }

  machine.writeln("""        default:
          throw StateError('Invalid typed opcode at instruction \${pc - 1}');
      }
    }
  }
}
""");

  final formatter = DartFormatter(languageVersion: Version(3, 8, 0));
  final outputs = {
    'lib/src/eval/runtime/typed/typed_ops.g.dart': formatter.format(
      constants.toString(),
    ),
    'lib/src/eval/runtime/typed/typed_machine.g.dart': formatter.format(
      '${machine.toString().trimRight()}\n',
    ),
  };
  for (final output in outputs.entries) {
    final file = File(output.key);
    if (arguments.contains('--check')) {
      final actual = file.existsSync()
          ? file.readAsStringSync().replaceAll('\r\n', '\n')
          : null;
      final expected = output.value.replaceAll('\r\n', '\n');
      if (actual != expected) {
        stderr.writeln('Generated file is stale: ${output.key}');
        exitCode = 1;
      }
    } else {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(output.value);
    }
  }
  stdout.writeln('${ops.length} typed instructions');
}
