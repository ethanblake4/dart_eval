import 'package:control_flow_graph/control_flow_graph.dart';
import 'representation.dart';

final class NewList extends Operation {
  final SSA target;

  /// Element backing kind: 0 = boxed `Object?`, 1 = unboxed `int`,
  /// 2 = unboxed `double`.
  final int elementKind;

  NewList(this.target, {this.elementKind = 0});

  @override
  SSA? get writesTo => target;

  @override
  String toString() =>
      elementKind == 0 ? '$target = []' : '$target = []<$elementKind>';

  @override
  bool operator ==(Object other) =>
      other is NewList &&
      target == other.target &&
      elementKind == other.elementKind;

  @override
  int get hashCode => Object.hash(target, elementKind);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return NewList(writesTo ?? target, elementKind: elementKind);
  }
}

final class IndexList extends Operation {
  final SSA target;
  final SSA list;
  final SSA index;
  final MachineRepresentation? unboxedResult;

  IndexList(this.target, this.list, this.index, {this.unboxedResult});

  @override
  Set<SSA> get readsFrom => {list, index};

  @override
  SSA? get writesTo => target;

  @override
  OpType get type => CollectionOp.indexInto;

  @override
  String toString() => unboxedResult == null
      ? '$target = indexlist $list[$index]'
      : '$target = indexlist.${unboxedResult!.name} $list[$index]';

  @override
  bool operator ==(Object other) =>
      other is IndexList &&
      target == other.target &&
      list == other.list &&
      index == other.index &&
      unboxedResult == other.unboxedResult;

  @override
  int get hashCode => Object.hash(target, list, index, unboxedResult);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final newReadsFrom = renameOperands(
      [list, index],
      this.readsFrom,
      readsFrom,
    );
    return IndexList(
      writesTo ?? target,
      newReadsFrom[0],
      newReadsFrom[1],
      unboxedResult: unboxedResult,
    );
  }
}

final class NewMap extends Operation {
  final SSA target;

  /// Backs the store with const-collection key semantics: evaluated keys
  /// hash and compare by identity so guest `hashCode`/`==` overrides are
  /// never invoked for `const {k: v}` literals.
  final bool constBacking;

  /// String keys use their wrapper's native equality and hash code.
  final bool stringKeys;

  NewMap(this.target, {this.constBacking = false, this.stringKeys = false});

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = {}';

  @override
  bool operator ==(Object other) =>
      other is NewMap &&
      target == other.target &&
      constBacking == other.constBacking &&
      stringKeys == other.stringKeys;

  @override
  int get hashCode => Object.hash(target, constBacking, stringKeys);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return NewMap(
      writesTo ?? target,
      constBacking: constBacking,
      stringKeys: stringKeys,
    );
  }
}

final class IndexMap extends Operation {
  final SSA target;
  final SSA map;
  final SSA key;
  final bool stringKey;

  IndexMap(this.target, this.map, this.key, {this.stringKey = false});

  @override
  Set<SSA> get readsFrom => {map, key};

  @override
  SSA? get writesTo => target;

  @override
  OpType get type => CollectionOp.indexInto;

  @override
  String toString() => stringKey
      ? '$target = indexmap.str $map[$key]'
      : '$target = indexmap $map[$key]';

  @override
  bool operator ==(Object other) =>
      other is IndexMap &&
      target == other.target &&
      map == other.map &&
      key == other.key &&
      stringKey == other.stringKey;

  @override
  int get hashCode => Object.hash(target, map, key, stringKey);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final newReadsFrom = renameOperands([map, key], this.readsFrom, readsFrom);
    return IndexMap(
      writesTo ?? target,
      newReadsFrom[0],
      newReadsFrom[1],
      stringKey: stringKey,
    );
  }
}

final class ListSet extends Operation {
  final SSA list;
  final SSA index;
  final SSA value;
  final MachineRepresentation? unboxedValue;

  ListSet(this.list, this.index, this.value, {this.unboxedValue});

  @override
  Set<SSA> get readsFrom => {list, index, value};

  @override
  OpType get type => CollectionOp.indexInto;

  @override
  String toString() => unboxedValue == null
      ? 'listset $list[$index] = $value'
      : 'listset.${unboxedValue!.name} $list[$index] = $value';

  @override
  bool operator ==(Object other) =>
      other is ListSet &&
      list == other.list &&
      index == other.index &&
      value == other.value &&
      unboxedValue == other.unboxedValue;

  @override
  int get hashCode => Object.hash(list, index, value, unboxedValue);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final newReadsFrom = renameOperands(
      [list, index, value],
      this.readsFrom,
      readsFrom,
    );
    return ListSet(
      newReadsFrom[0],
      newReadsFrom[1],
      newReadsFrom[2],
      unboxedValue: unboxedValue,
    );
  }
}

final class MapSet extends Operation {
  final SSA map;
  final SSA key;
  final SSA value;

  MapSet(this.map, this.key, this.value);

  @override
  Set<SSA> get readsFrom => {map, key, value};

  @override
  OpType get type => CollectionOp.indexInto;

  @override
  String toString() => 'mapset $map[$key] = $value';

  @override
  bool operator ==(Object other) =>
      other is MapSet &&
      map == other.map &&
      key == other.key &&
      value == other.value;

  @override
  int get hashCode => map.hashCode ^ key.hashCode ^ value.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final newReadsFrom = renameOperands(
      [map, key, value],
      this.readsFrom,
      readsFrom,
    );
    return MapSet(newReadsFrom[0], newReadsFrom[1], newReadsFrom[2]);
  }
}

/// Appends a value to an existing list; the list identity does not change.
final class ListAppend extends Operation {
  final SSA list;
  final SSA value;
  final MachineRepresentation? unboxedValue;

  ListAppend(this.list, this.value, {this.unboxedValue});

  @override
  Set<SSA> get readsFrom => {list, value};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands([list, value], this.readsFrom, readsFrom);
    return ListAppend(inputs[0], inputs[1], unboxedValue: unboxedValue);
  }

  @override
  String toString() => unboxedValue == null
      ? 'append $list, $value'
      : 'append.${unboxedValue!.name} $list, $value';
}

final class NewRecord extends Operation {
  final SSA target;
  final SSA fields;
  final int fieldIndices;
  final int typeId;

  /// Whether the runtime type must be reified from the field values. Skipped
  /// when every field has a fixed runtime type ([TypeRef.hasFixedRuntimeType]).
  final bool reify;

  NewRecord(
    this.target,
    this.fields,
    this.fieldIndices,
    this.typeId, {
    this.reify = true,
  });

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {fields};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) => NewRecord(
    writesTo ?? target,
    readsFrom?.single ?? fields,
    fieldIndices,
    typeId,
    reify: reify,
  );

  @override
  String toString() => '$target = record $fields, $fieldIndices, $typeId';
}

final class NewSet extends Operation {
  final SSA target;

  /// See [NewMap.constBacking].
  final bool constBacking;

  NewSet(this.target, {this.constBacking = false});

  @override
  SSA get writesTo => target;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      NewSet(writesTo ?? target, constBacking: constBacking);

  @override
  String toString() => '$target = set {}';
}

final class SetAdd extends Operation {
  final SSA set;
  final SSA value;

  /// Present when the `Set.add` boolean result is consumed.
  final SSA? target;

  SetAdd(this.set, this.value, {this.target});

  @override
  Set<SSA> get readsFrom => {set, value};

  @override
  SSA? get writesTo => target;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands([set, value], this.readsFrom, readsFrom);
    return SetAdd(inputs[0], inputs[1], target: writesTo ?? target);
  }

  @override
  String toString() =>
      target == null ? 'setadd $set, $value' : '$target = setadd $set, $value';
}

final class IterableLength extends Operation {
  final SSA target;
  final SSA iterable;

  IterableLength(this.target, this.iterable);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {iterable};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IterableLength(writesTo ?? target, readsFrom?.single ?? iterable);

  @override
  String toString() => '$target = length $iterable';
}

final class ListLength extends Operation {
  final SSA target;
  final SSA list;

  ListLength(this.target, this.list);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {list};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      ListLength(writesTo ?? target, readsFrom?.single ?? list);

  @override
  String toString() => '$target = length $list';
}

/// `Set.toList()`: materializes a native set into a native list so its
/// elements can be iterated by index.
final class SetToList extends Operation {
  final SSA target;
  final SSA set;

  SetToList(this.target, this.set);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {set};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      SetToList(writesTo ?? target, readsFrom?.single ?? set);

  @override
  String toString() => '$target = setToList $set';
}

/// `Map.keys.toList()`: materializes a native map's keys into a native list
/// so entries can be iterated by index.
final class MapKeys extends Operation {
  final SSA target;
  final SSA map;

  MapKeys(this.target, this.map);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {map};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      MapKeys(writesTo ?? target, readsFrom?.single ?? map);

  @override
  String toString() => '$target = mapKeys $map';
}

/// `value is List` at the VM level: true for raw natives and the canonical
/// `$List` wrapper, false for evaluated-class implementations.
/// Only internal wrappers whose index reads produce canonical guest values.
final class IsCanonicalList extends Operation {
  IsCanonicalList(this.target, this.value);

  final SSA target;
  final SSA value;

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {value};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IsCanonicalList(writesTo ?? target, readsFrom?.single ?? value);

  @override
  String toString() => '$target = isCanonicalList $value';
}

final class IsNativeList extends Operation {
  final SSA target;
  final SSA value;

  IsNativeList(this.target, this.value);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {value};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IsNativeList(writesTo ?? target, readsFrom?.single ?? value);

  @override
  String toString() => '$target = isNativeList $value';
}

/// `value is Set` at the VM level: raw natives and `$Set` only.
final class IsNativeSet extends Operation {
  final SSA target;
  final SSA value;

  IsNativeSet(this.target, this.value);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {value};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IsNativeSet(writesTo ?? target, readsFrom?.single ?? value);

  @override
  String toString() => '$target = isNativeSet $value';
}

/// `value is Map` at the VM level: raw natives and `$Map` only.
final class IsNativeMap extends Operation {
  final SSA target;
  final SSA value;

  IsNativeMap(this.target, this.value);

  @override
  SSA get writesTo => target;

  @override
  Set<SSA> get readsFrom => {value};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IsNativeMap(writesTo ?? target, readsFrom?.single ?? value);

  @override
  String toString() => '$target = isNativeMap $value';
}
