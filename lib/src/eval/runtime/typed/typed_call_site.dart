import 'dart:typed_data';

import 'package:dart_eval/src/eval/runtime/runtime.dart';

import 'typed_closure_descriptor.dart';
import 'typed_function.dart';

/// Member dispatch metadata. Argument count excludes the receiver.
enum TypedMemberKind { method, getter, setter }

/// Precomputed host-method fast-path tag for a [TypedCallSite].
abstract final class TypedHostFastKind {
  static const int none = 0;
  static const int bufWrite = 1;
  static const int bufWriteCharCode = 2;
  static const int toStringMethod = 3;
  static const int iteratorGetter = 4;
  static const int moveNextMethod = 5;
  static const int currentGetter = 6;
  static const int isEmptyGetter = 7;
  static const int isNotEmptyGetter = 8;
  static const int lengthGetter = 9;
  static const int toListMethod = 10;
  static const int containsKeyMethod = 11;
  static const int removeMethod = 12;
  static const int indexSetMethod = 13;
  static const int removeLastMethod = 14;
  static const int valuesGetter = 15;

  static int classify(TypedCallSite site) {
    if (site.namedNames.isNotEmpty || site.typeArguments.isNotEmpty) {
      return none;
    }
    if (site.positionalCount != site.argumentCount) return none;
    switch (site.kind) {
      case TypedMemberKind.method:
        return switch (site.name) {
          'write' when site.argumentCount == 1 => bufWrite,
          'writeCharCode' when site.argumentCount == 1 => bufWriteCharCode,
          'toString' when site.argumentCount == 0 => toStringMethod,
          'moveNext' when site.argumentCount == 0 => moveNextMethod,
          'toList' when site.argumentCount == 0 => toListMethod,
          'containsKey' when site.argumentCount == 1 => containsKeyMethod,
          'remove' when site.argumentCount == 1 => removeMethod,
          '[]=' when site.argumentCount == 2 => indexSetMethod,
          'removeLast' when site.argumentCount == 0 => removeLastMethod,
          _ => none,
        };
      case TypedMemberKind.getter:
        if (site.argumentCount != 0) return none;
        return switch (site.name) {
          'iterator' => iteratorGetter,
          'current' => currentGetter,
          'isEmpty' => isEmptyGetter,
          'isNotEmpty' => isNotEmptyGetter,
          'length' => lengthGetter,
          'values' => valuesGetter,
          _ => none,
        };
      case TypedMemberKind.setter:
        return none;
    }
  }
}

/// Per-call-site class-indexed inline cache for fast O(1) monomorphic and
/// polymorphic virtual dispatch on [TypedInstance] receivers.
final class TypedCallSiteCache {
  TypedCallSiteCache(int classCount, this.runtime)
    : functions = List<TypedFunction?>.filled(classCount, null),
      tag = Int16List(classCount)..fillRange(0, classCount, -1),
      descriptors = List<TypedClosureDescriptor?>.filled(classCount, null);

  final Runtime? runtime;
  final List<TypedFunction?> functions;

  /// Encoded dispatch tag per `dispatchRoot.classId`:
  /// - `0`: 0 hops from dispatchRoot, statically trusted arguments (hottest case)
  /// - `> 0`: `tag` hops from dispatchRoot, statically trusted arguments
  /// - `-1`: uncached
  /// - `-2`: uncacheable (fall back to slow path)
  /// - `<= -3`: untrusted arguments, `hops = -(tag + 3)`
  final Int16List tag;

  /// Only populated for entries where [tag] <= -3.
  final List<TypedClosureDescriptor?> descriptors;
}

final class TypedCallSite {
  const TypedCallSite(
    this.name, {
    required this.argumentCount,
    int? positionalCount,
    this.namedNames = const [],
    this.callerLibrary = '',
    this.typeArguments = const [],
    this.argumentTypes = const [],
    this.returnTypeId = -1,
    this.kind = TypedMemberKind.method,
  }) : positionalCount = positionalCount ?? argumentCount;

  final String name;
  final int argumentCount;
  final int positionalCount;
  final List<String> namedNames;
  final String callerLibrary;
  final List<int> typeArguments;

  /// Compiler-proven concrete argument types, or -1 where no proof exists.
  /// An empty list supplies no proof for calls with arguments.
  final List<int> argumentTypes;

  /// Declared bridge result type, or -1 for ordinary dynamic dispatch.
  final int returnTypeId;
  final TypedMemberKind kind;

  /// The fixed shape required by the checked native append instruction.
  bool get isListAppend =>
      kind == TypedMemberKind.method &&
      name == 'add' &&
      argumentCount == 1 &&
      positionalCount == 1 &&
      namedNames.isEmpty &&
      typeArguments.isEmpty;

  /// The fixed shape required by the native indexed-read instruction.
  bool get isIndexRead =>
      kind == TypedMemberKind.method &&
      name == '[]' &&
      argumentCount == 1 &&
      positionalCount == 1 &&
      namedNames.isEmpty &&
      typeArguments.isEmpty;

  /// The fixed shape required by the native indexed-write instructions.
  bool get isIndexSet =>
      kind == TypedMemberKind.method &&
      name == '[]=' &&
      argumentCount == 2 &&
      positionalCount == 2 &&
      namedNames.isEmpty &&
      typeArguments.isEmpty;
}
