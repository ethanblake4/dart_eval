/// Representation of an argument before assigning call registers.
enum TypedArgumentKind { integer, doublePrecision, boolean, string, object }

/// Physical stack banks for the register-windowed typed VM.
/// Booleans share the integer bank as 0/1; strings share the object bank.
enum TypedRegisterBank { integer, doublePrecision, object }

/// A parameter's bank and register index inside the callee's register window.
class TypedArgumentLocation {
  const TypedArgumentLocation(this.bank, this.index);

  final TypedRegisterBank bank;
  final int index;
}

/// Maps source-order parameters onto sequential per-bank registers in the
/// callee's register window (0, 1, 2, ... per bank). No overflow list exists.
class TypedCallLayout {
  factory TypedCallLayout(List<TypedArgumentKind> kinds) {
    var intCount = 0;
    var doubleCount = 0;
    var objectCount = 0;
    final locations = List<TypedArgumentLocation>.generate(kinds.length, (i) {
      return switch (kinds[i]) {
        TypedArgumentKind.integer || TypedArgumentKind.boolean =>
          TypedArgumentLocation(TypedRegisterBank.integer, intCount++),
        TypedArgumentKind.doublePrecision => TypedArgumentLocation(
          TypedRegisterBank.doublePrecision,
          doubleCount++,
        ),
        TypedArgumentKind.string || TypedArgumentKind.object =>
          TypedArgumentLocation(TypedRegisterBank.object, objectCount++),
      };
    }, growable: false);
    return TypedCallLayout._(
      List.unmodifiable(locations),
      intCount,
      doubleCount,
      objectCount,
    );
  }

  const TypedCallLayout._(
    this.arguments,
    this.intCount,
    this.doubleCount,
    this.objectCount,
  );

  final List<TypedArgumentLocation> arguments;
  final int intCount;
  final int doubleCount;
  final int objectCount;
}

/// Layout of a function's register window and source-order argument signature.
///
/// Each function owns registers `0 .. *Locals - 1` for its own locals, and
/// stages outgoing call arguments in `*Locals .. *FrameSize - 1`. Callees enter
/// with their register window base shifted by `*Locals`, so arguments arrive in
/// callee registers `0, 1, 2, ...` with zero copying and calls never clobber
/// caller registers.
class TypedFunction {
  const TypedFunction(
    this.entry, {
    this.intLocals = 0,
    this.doubleLocals = 0,
    this.objectLocals = 0,
    int? intFrameSize,
    int? doubleFrameSize,
    int? objectFrameSize,
    this.extraIntSpills = 0,
    this.extraDoubleSpills = 0,
    this.extraObjectSpills = 0,
    this.argumentKinds = const [],
    this.typeParameterOwners = const [],
    this.resultKind = TypedArgumentKind.object,
    this.debugName,
  }) : intFrameSize = intFrameSize ?? intLocals,
       doubleFrameSize = doubleFrameSize ?? doubleLocals,
       objectFrameSize = objectFrameSize ?? objectLocals;

  /// Instruction index into [TypedProgram.code].
  final int entry;

  /// Source display name, retained only for exception diagnostics.
  final String? debugName;

  /// Local register counts per bank; callee windows start at `base + *Locals`.
  final int intLocals, doubleLocals, objectLocals;

  /// Total window size per bank (`*Locals + maxOutgoing*Args`).
  final int intFrameSize, doubleFrameSize, objectFrameSize;

  /// Overflow spill counts for unusually large functions exceeding 250 regs.
  final int extraIntSpills, extraDoubleSpills, extraObjectSpills;

  final List<TypedArgumentKind> argumentKinds;

  /// Descriptor owner IDs parallel to this function's type parameters.
  final List<int> typeParameterOwners;

  /// Null denotes a void result.
  final TypedArgumentKind? resultKind;

  TypedCallLayout get callLayout => TypedCallLayout(argumentKinds);

  bool get hasExtraSpills =>
      extraIntSpills != 0 || extraDoubleSpills != 0 || extraObjectSpills != 0;

  /// Whether any instruction in this function can inspect the frame's type
  /// environment (`typeEnvironmentReceiver` / `typeArguments`). Defaults to
  /// true for standalone functions; [TypedProgram] computes the exact value.
  bool get usesTypeEnv => true;

  List<int> get layout => [
    entry,
    intLocals,
    doubleLocals,
    objectLocals,
    intFrameSize,
    doubleFrameSize,
    objectFrameSize,
    extraIntSpills,
    extraDoubleSpills,
    extraObjectSpills,
  ];
}
