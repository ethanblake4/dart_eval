import 'package:control_flow_graph/control_flow_graph.dart';
import 'representation.dart';

/// A private field-slot marker, distinct from an initialized nullable value.
final class LoadUninitializedField extends Operation {
  LoadUninitializedField(this.target);
  final SSA target;
  @override
  SSA get writesTo => target;
  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      LoadUninitializedField(writesTo ?? target);
}

/// Tests a late storage slot without reading its value or invoking a getter.
final class IsUninitializedField extends Operation {
  IsUninitializedField(this.target, this.object, this.index);
  final SSA target;
  final SSA object;
  final int index;
  @override
  SSA get writesTo => target;
  @override
  Set<SSA> get readsFrom => {object};
  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      IsUninitializedField(
        writesTo ?? target,
        readsFrom?.single ?? object,
        index,
      );
}

final class CreateClass extends Operation {
  final SSA target;
  final int library;
  final String name;
  final SSA $super;
  final SSA runtimeTypeDescriptor;
  final int valuesLength;

  CreateClass(
    this.target,
    this.library,
    this.name,
    this.$super,
    this.runtimeTypeDescriptor,
    this.valuesLength,
  );

  @override
  Set<SSA> get readsFrom => {$super, runtimeTypeDescriptor};

  @override
  SSA? get writesTo => target;

  @override
  String toString() =>
      '$target = createclass $library:$name $valuesLength super=${$super} type=$runtimeTypeDescriptor';

  @override
  bool operator ==(Object other) =>
      other is CreateClass &&
      target == other.target &&
      library == other.library &&
      name == other.name &&
      $super == other.$super &&
      runtimeTypeDescriptor == other.runtimeTypeDescriptor &&
      valuesLength == other.valuesLength;

  @override
  int get hashCode =>
      target.hashCode ^
      library.hashCode ^
      name.hashCode ^
      $super.hashCode ^
      runtimeTypeDescriptor.hashCode ^
      valuesLength.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands(
      [$super, runtimeTypeDescriptor],
      this.readsFrom,
      readsFrom,
    );
    return CreateClass(
      writesTo ?? target,
      library,
      name,
      inputs[0],
      inputs[1],
      valuesLength,
    );
  }
}

/// Connects a superclass before its constructor can dispatch on the receiver.
final class LinkSuperclass extends Operation {
  LinkSuperclass(this.subclass, this.superclass);
  final SSA subclass;
  final SSA superclass;

  @override
  Set<SSA> get readsFrom => {subclass, superclass};

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands(
      [subclass, superclass],
      this.readsFrom,
      readsFrom,
    );
    return LinkSuperclass(inputs[0], inputs[1]);
  }
}

final class SetPropertyStatic extends Operation {
  final SSA object;
  final int index;
  final SSA value;
  final bool isLateFinal;
  final String? fieldName;
  final bool isLateInitialization;

  /// The register bank [value] arrives in. Typed numeric stores can retain
  /// native values until an object read needs a box.
  final MachineRepresentation rep;

  SetPropertyStatic(
    this.object,
    this.index,
    this.value, {
    this.isLateFinal = false,
    this.fieldName,
    this.isLateInitialization = false,
    this.rep = MachineRepresentation.object,
  });

  @override
  Set<SSA> get readsFrom => {value, object};

  @override
  String toString() => 'setpropstatic $object:$index = $value';

  @override
  bool operator ==(Object other) =>
      other is SetPropertyStatic &&
      object == other.object &&
      index == other.index &&
      isLateFinal == other.isLateFinal &&
      fieldName == other.fieldName &&
      isLateInitialization == other.isLateInitialization &&
      rep == other.rep &&
      value == other.value;

  @override
  int get hashCode =>
      object.hashCode ^
      index.hashCode ^
      value.hashCode ^
      isLateFinal.hashCode ^
      fieldName.hashCode ^
      isLateInitialization.hashCode ^
      rep.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands([object, value], this.readsFrom, readsFrom);
    return SetPropertyStatic(
      inputs[0],
      index,
      inputs[1],
      isLateFinal: isLateFinal,
      fieldName: fieldName,
      isLateInitialization: isLateInitialization,
      rep: rep,
    );
  }
}

final class LoadPropertyStatic extends Operation {
  final SSA target;
  final SSA object;
  final int index;
  final bool isLate;
  final bool isFinal;
  final String? fieldName;

  /// The bank the read lands in; `object` yields a `$Value`, a scalar bank
  /// reads the field directly into it.
  final MachineRepresentation rep;

  LoadPropertyStatic(
    this.target,
    this.object,
    this.index, {
    this.isLate = false,
    this.isFinal = false,
    this.fieldName,
    this.rep = MachineRepresentation.object,
  });

  @override
  Set<SSA> get readsFrom => {object};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = getpropstatic $object:$index';

  @override
  bool operator ==(Object other) =>
      other is LoadPropertyStatic &&
      target == other.target &&
      object == other.object &&
      index == other.index &&
      isLate == other.isLate &&
      isFinal == other.isFinal &&
      fieldName == other.fieldName &&
      rep == other.rep;

  @override
  int get hashCode =>
      target.hashCode ^
      object.hashCode ^
      index.hashCode ^
      isLate.hashCode ^
      isFinal.hashCode ^
      fieldName.hashCode ^
      rep.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return LoadPropertyStatic(
      writesTo ?? target,
      readsFrom?.first ?? object,
      index,
      isLate: isLate,
      isFinal: isFinal,
      fieldName: fieldName,
      rep: rep,
    );
  }
}

final class LoadPropertyDynamic extends Operation {
  final SSA target;
  final SSA object;
  final String name;
  final int callerLibrary;
  final MachineRepresentation resultRep;

  LoadPropertyDynamic(
    this.target,
    this.object,
    this.name, {
    this.callerLibrary = -1,
    this.resultRep = MachineRepresentation.object,
  });

  @override
  Set<SSA> get readsFrom => {object};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = getpropdynamic $object:"$name"';

  @override
  bool operator ==(Object other) =>
      other is LoadPropertyDynamic &&
      target == other.target &&
      object == other.object &&
      name == other.name &&
      callerLibrary == other.callerLibrary &&
      resultRep == other.resultRep;

  @override
  int get hashCode =>
      target.hashCode ^ object.hashCode ^ name.hashCode ^ resultRep.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return LoadPropertyDynamic(
      writesTo ?? target,
      readsFrom?.first ?? object,
      name,
      callerLibrary: callerLibrary,
      resultRep: resultRep,
    );
  }
}

final class SetPropertyDynamic extends Operation {
  final SSA object;
  final String name;
  final SSA variable;
  final int callerLibrary;

  SetPropertyDynamic(
    this.object,
    this.name,
    this.variable, {
    this.callerLibrary = -1,
  });

  @override
  Set<SSA> get readsFrom => {object, variable};

  @override
  SSA? get writesTo => null;

  @override
  String toString() => 'setpropdynamic $object:"$name" = $variable';

  @override
  bool operator ==(Object other) =>
      other is SetPropertyDynamic &&
      variable == other.variable &&
      object == other.object &&
      name == other.name &&
      callerLibrary == other.callerLibrary;

  @override
  int get hashCode => variable.hashCode ^ object.hashCode ^ name.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return SetPropertyDynamic(
      readsFrom?.first ?? object,
      name,
      readsFrom?.last ?? variable,
      callerLibrary: callerLibrary,
    );
  }
}

/// The source-level receiver, distinct from its lexical superclass field view.
final class LoadThis extends Operation {
  LoadThis(this.target, this.object);
  final SSA target;
  final SSA object;
  @override
  Set<SSA> get readsFrom => {object};
  @override
  SSA get writesTo => target;
  @override
  String toString() => '$target = loadthis $object';
  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      LoadThis(writesTo ?? target, readsFrom?.first ?? object);
}

final class LoadSuper extends Operation {
  final SSA target;
  final SSA object;

  LoadSuper(this.target, this.object);

  @override
  Set<SSA> get readsFrom => {object};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = loadsuper $object';

  @override
  bool operator ==(Object other) =>
      other is LoadSuper && target == other.target && object == other.object;

  @override
  int get hashCode => target.hashCode ^ object.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return LoadSuper(writesTo ?? target, readsFrom?.first ?? object);
  }
}

final class DynamicEquals extends Operation {
  final SSA target;
  final SSA left;
  final SSA right;

  DynamicEquals(this.target, this.left, this.right);

  @override
  Set<SSA> get readsFrom => {left, right};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = $left dyneq $right';

  @override
  bool operator ==(Object other) =>
      other is DynamicEquals &&
      target == other.target &&
      left == other.left &&
      right == other.right;

  @override
  int get hashCode => target.hashCode ^ left.hashCode ^ right.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    return DynamicEquals(
      writesTo ?? target,
      readsFrom?.first ?? left,
      readsFrom?.last ?? right,
    );
  }
}

/// Specialized unboxed-argument shape recognized for [InvokeDynamic].
enum UnboxedCallKind {
  none,
  indexInt,
  indexStr,
  indexSetStr,
  bufWriteStr,
  bufWriteCharCode,
  toStringStr,
  indexIntToInt,
  indexIntToDouble,
  indexSetIntInt,
  indexSetIntDouble,
  indexSetIntObj,
  appendInt,
  appendDouble,
}

final class InvokeDynamic extends Operation {
  final SSA target;
  final SSA object;
  final String name;
  final List<SSA> args;
  final int positionalCount;
  final List<String> namedNames;
  final int callerLibrary;
  final List<int> typeArguments;
  final List<int> argumentTypes;
  final int returnTypeId;
  final UnboxedCallKind unboxedKind;

  InvokeDynamic(
    this.target,
    this.object,
    this.name,
    this.args, {
    int? positionalCount,
    this.namedNames = const [],
    this.callerLibrary = -1,
    this.typeArguments = const [],
    this.argumentTypes = const [],
    this.returnTypeId = -1,
    this.unboxedKind = UnboxedCallKind.none,
  }) : positionalCount = positionalCount ?? args.length;

  InvokeDynamic withUnboxedArgs(List<SSA> newArgs, UnboxedCallKind kind) =>
      InvokeDynamic(
        target,
        object,
        name,
        newArgs,
        positionalCount: positionalCount,
        namedNames: namedNames,
        callerLibrary: callerLibrary,
        typeArguments: typeArguments,
        argumentTypes: argumentTypes,
        returnTypeId: returnTypeId,
        unboxedKind: kind,
      );

  @override
  Set<SSA> get readsFrom => {...args, object};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = invokedynamic $object.$name $args';

  @override
  bool operator ==(Object other) =>
      other is InvokeDynamic &&
      target == other.target &&
      object == other.object &&
      name == other.name &&
      args == other.args &&
      positionalCount == other.positionalCount &&
      namedNames == other.namedNames &&
      callerLibrary == other.callerLibrary &&
      typeArguments == other.typeArguments &&
      argumentTypes == other.argumentTypes &&
      returnTypeId == other.returnTypeId &&
      unboxedKind == other.unboxedKind;

  @override
  int get hashCode =>
      target.hashCode ^
      object.hashCode ^
      name.hashCode ^
      object.hashCode ^
      args.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands([object, ...args], this.readsFrom, readsFrom);
    return InvokeDynamic(
      writesTo ?? target,
      inputs[0],
      name,
      inputs.sublist(1),
      positionalCount: positionalCount,
      namedNames: namedNames,
      callerLibrary: callerLibrary,
      typeArguments: typeArguments,
      argumentTypes: argumentTypes,
      returnTypeId: returnTypeId,
      unboxedKind: unboxedKind,
    );
  }
}

/// Canonicalizes a `const`-context value: [value] is replaced by the
/// canonical instance equal to it, or becomes the canonical instance.
/// Collections are made unmodifiable on first intern.
final class InternConst extends Operation {
  final SSA target;
  final SSA value;
  final int typeId;

  InternConst(this.target, this.value, {required this.typeId});

  @override
  Set<SSA> get readsFrom => {value};

  @override
  SSA? get writesTo => target;

  @override
  String toString() => '$target = internconst $value type=$typeId';

  @override
  bool operator ==(Object other) =>
      other is InternConst &&
      target == other.target &&
      value == other.value &&
      typeId == other.typeId;

  @override
  int get hashCode => target.hashCode ^ value.hashCode ^ typeId.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) => InternConst(
    writesTo ?? target,
    readsFrom?.first ?? value,
    typeId: typeId,
  );
}

/// `StringBuffer.write`: appends the reified `toString` of the object-bank
/// value to the buffer's native backing store.
/// Allocates a fresh empty `StringBuffer` wrapped in `$StringBuffer`.
final class BufferNew extends Operation {
  final SSA target;

  BufferNew(this.target);

  @override
  SSA get writesTo => target;

  @override
  String toString() => '$target = bufnew';

  @override
  bool operator ==(Object other) => other is BufferNew && target == other.target;

  @override
  int get hashCode => target.hashCode;

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) =>
      BufferNew(writesTo ?? target);
}

final class BufferWrite extends Operation {
  final SSA buffer;
  final SSA value;
  final bool isString;

  BufferWrite(this.buffer, this.value, {this.isString = false});

  @override
  Set<SSA> get readsFrom => {buffer, value};

  @override
  String toString() => 'bufwrite $buffer.write($value)';

  @override
  bool operator ==(Object other) =>
      other is BufferWrite &&
      buffer == other.buffer &&
      value == other.value &&
      isString == other.isString;

  @override
  int get hashCode => Object.hash(buffer, value, isString);

  @override
  Operation copyWith({Set<SSA>? readsFrom, SSA? writesTo}) {
    final inputs = renameOperands([buffer, value], this.readsFrom, readsFrom);
    return BufferWrite(inputs[0], inputs[1], isString: isString);
  }
}
