import 'dart:typed_data';

import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';
import 'typed_function.dart';
import 'typed_type_environment.dart';
import 'typed_exception_state.dart';
import 'typed_async.dart';
import 'typed_generator.dart';
import 'typed_instance.dart';

/// Argument packet prepared at the public host boundary before entering the
/// register-windowed typed machine.
class TypedEntry {
  const TypedEntry.empty()
    : intArgs = const [],
      doubleArgs = const [],
      objectArgs = const [],
      environment = const [],
      typeEnvironmentReceiver = null,
      typeArguments = const [],
      lexicalTypeEnvironmentReceiver = null,
      lexicalTypeArguments = const [],
      lexicalTypeEnvironment = null;

  TypedEntry.result(Object? r)
    : intArgs = const [],
      doubleArgs = const [],
      objectArgs = [r],
      environment = const [],
      typeEnvironmentReceiver = null,
      typeArguments = const [],
      lexicalTypeEnvironmentReceiver = null,
      lexicalTypeArguments = const [],
      lexicalTypeEnvironment = null;

  const TypedEntry.direct({
    this.intArgs = const [],
    this.doubleArgs = const [],
    this.objectArgs = const [],
    this.environment = const [],
    this.typeEnvironmentReceiver,
    this.typeArguments = const [],
    this.lexicalTypeEnvironmentReceiver,
    this.lexicalTypeArguments = const [],
    this.lexicalTypeEnvironment,
  });

  static TypedEntry prepare(
    TypedFunction function,
    List<int> integers,
    List<double> doubles,
    List<bool> booleans,
    List<Object?> objects,
    Runtime? runtime,
  ) {
    final layout = function.callLayout;
    final iArgs = layout.intCount == 0
        ? const <int>[]
        : List<int>.filled(layout.intCount, 0);
    final dArgs = layout.doubleCount == 0
        ? const <double>[]
        : List<double>.filled(layout.doubleCount, 0.0);
    final oArgs = layout.objectCount == 0
        ? const <Object?>[]
        : List<Object?>.filled(layout.objectCount, null);
    var integer = 0, floating = 0, boolean = 0, object = 0;
    for (var i = 0; i < function.argumentKinds.length; i++) {
      final location = layout.arguments[i];
      switch (function.argumentKinds[i]) {
        case TypedArgumentKind.integer:
          if (integer == integers.length) {
            throw ArgumentError('Missing int argument');
          }
          iArgs[location.index] = integers[integer++];
        case TypedArgumentKind.doublePrecision:
          if (floating == doubles.length) {
            throw ArgumentError('Missing double argument');
          }
          dArgs[location.index] = doubles[floating++];
        case TypedArgumentKind.boolean:
          if (boolean == booleans.length) {
            throw ArgumentError('Missing bool argument');
          }
          iArgs[location.index] = booleans[boolean++] ? 1 : 0;
        case TypedArgumentKind.string:
          if (object == objects.length) {
            throw ArgumentError('Missing String argument');
          }
          oArgs[location.index] = objects[object++] as String;
        case TypedArgumentKind.object:
          if (object == objects.length) {
            throw ArgumentError('Missing object argument');
          }
          oArgs[location.index] = TypedInterop.boxExternal(
            objects[object++],
            runtime: runtime,
          );
      }
    }
    if (integer != integers.length ||
        floating != doubles.length ||
        boolean != booleans.length ||
        object != objects.length) {
      throw ArgumentError('Too many typed entry arguments');
    }
    return TypedEntry.direct(
      intArgs: iArgs,
      doubleArgs: dArgs,
      objectArgs: oArgs,
    );
  }

  /// Values already have the physical representations in the signature.
  /// No boxing, argument rebinding, or host conversion occurs here.
  factory TypedEntry.fromValues(
    TypedFunction function,
    List<Object?> values, {
    List<Object?> environment = const [],
    Object? typeEnvironmentReceiver,
    List<int> typeArguments = const [],
    Object? lexicalTypeEnvironmentReceiver,
    List<int> lexicalTypeArguments = const [],
    TypedTypeEnvironment? lexicalTypeEnvironment,
  }) {
    if (values.length != function.argumentKinds.length) {
      throw ArgumentError(
        'Expected ${function.argumentKinds.length} arguments, got ${values.length}',
      );
    }
    final layout = function.callLayout;
    final iArgs = layout.intCount == 0
        ? const <int>[]
        : List<int>.filled(layout.intCount, 0);
    final dArgs = layout.doubleCount == 0
        ? const <double>[]
        : List<double>.filled(layout.doubleCount, 0.0);
    final oArgs = layout.objectCount == 0
        ? const <Object?>[]
        : List<Object?>.filled(layout.objectCount, null);
    for (var i = 0; i < values.length; i++) {
      final location = layout.arguments[i];
      final value = values[i];
      switch (function.argumentKinds[i]) {
        case TypedArgumentKind.integer:
          iArgs[location.index] = value as int;
        case TypedArgumentKind.boolean:
          iArgs[location.index] = (value as bool) ? 1 : 0;
        case TypedArgumentKind.doublePrecision:
          dArgs[location.index] = value as double;
        case TypedArgumentKind.string:
        case TypedArgumentKind.object:
          oArgs[location.index] = value;
      }
    }
    return TypedEntry.direct(
      intArgs: iArgs,
      doubleArgs: dArgs,
      objectArgs: oArgs,
      environment: environment,
      typeEnvironmentReceiver: typeEnvironmentReceiver,
      typeArguments: typeArguments,
      lexicalTypeEnvironmentReceiver: lexicalTypeEnvironmentReceiver,
      lexicalTypeArguments: lexicalTypeArguments,
      lexicalTypeEnvironment: lexicalTypeEnvironment,
    );
  }

  final List<int> intArgs;
  final List<double> doubleArgs;
  final List<Object?> objectArgs;
  final List<Object?> environment;
  final Object? typeEnvironmentReceiver;
  final List<int> typeArguments;
  final Object? lexicalTypeEnvironmentReceiver;
  final List<int> lexicalTypeArguments;
  final TypedTypeEnvironment? lexicalTypeEnvironment;
}

const TypedFunction _sentinelFunction = TypedFunction(0);

/// Flat typed register stacks and pre-allocated call-frame pool owned by a
/// [Runtime] (or an ad-hoc top-level machine run).
///
/// Re-entrant host callbacks push a nested root frame above [sp] on the exact
/// same stacks, eliminating per-callback frame and array allocations.
final class TypedMachineState {
  TypedMachineState({this.maxCallDepth = 10000});

  final int maxCallDepth;
  Int64List iStack = Int64List(2048);
  Float64List dStack = Float64List(1024);
  List<Object?> oStack = List<Object?>.filled(2048, null);
  int activeMaxDepth = 512;
  int safeFrames = 64;
  int safeI = 2048 - 256;
  int safeD = 1024 - 256;
  int safeO = 2048 - 256;
  late List<TypedFrame> frames = List<TypedFrame>.generate(
    64,
    (i) => TypedFrame._pooled(this, i),
    growable: false,
  );

  /// Index of the currently active frame in [frames], or -1 when idle.
  int sp = -1;

  @pragma('vm:prefer-inline')
  int enterMaxDepth(int maxDepth) {
    final prev = activeMaxDepth;
    activeMaxDepth = maxDepth;
    safeFrames = maxDepth < frames.length ? maxDepth : frames.length;
    return prev;
  }

  @pragma('vm:never-inline')
  List<TypedFrame> growFrames() {
    final nextLen = frames.length * 2;
    final next = List<TypedFrame>.generate(
      nextLen,
      (i) => i < frames.length ? frames[i] : TypedFrame._pooled(this, i),
      growable: false,
    );
    frames = next;
    safeFrames = activeMaxDepth < nextLen ? activeMaxDepth : nextLen;
    return next;
  }

  @pragma('vm:never-inline')
  Int64List growIntStack(int needed) {
    var nextLen = iStack.length * 2;
    while (nextLen < needed) {
      nextLen *= 2;
    }
    final next = Int64List(nextLen);
    next.setRange(0, iStack.length, iStack);
    iStack = next;
    safeI = nextLen - 256;
    return next;
  }

  @pragma('vm:never-inline')
  Float64List growDoubleStack(int needed) {
    var nextLen = dStack.length * 2;
    while (nextLen < needed) {
      nextLen *= 2;
    }
    final next = Float64List(nextLen);
    next.setRange(0, dStack.length, dStack);
    dStack = next;
    safeD = nextLen - 256;
    return next;
  }

  @pragma('vm:never-inline')
  List<Object?> growObjectStack(int needed) {
    var nextLen = oStack.length * 2;
    while (nextLen < needed) {
      nextLen *= 2;
    }
    final next = List<Object?>.filled(nextLen, null);
    next.setRange(0, oStack.length, oStack);
    oStack = next;
    safeO = nextLen - 256;
    return next;
  }

  /// Slow-path space check for call entry when any watermark is crossed.
  @pragma('vm:never-inline')
  void ensureCallSpace(
    int nextSp,
    int nextIBase,
    int nextDBase,
    int nextOBase,
    TypedFunction callee,
  ) {
    if (nextSp >= activeMaxDepth) throw StackOverflowError();
    if (nextSp >= frames.length) growFrames();
    final iNeed = nextIBase + callee.intFrameSize;
    if (iNeed > iStack.length) growIntStack(iNeed);
    final dNeed = nextDBase + callee.doubleFrameSize;
    if (dNeed > dStack.length) growDoubleStack(dNeed);
    final oNeed = nextOBase + callee.objectFrameSize;
    if (oNeed > oStack.length) growObjectStack(oNeed);
  }

  /// Outlined frame push for cold call paths (`$Bridge` overrides, slow
  /// closures, etc.), keeping the VM's `_dispatch` loop compact.
  @pragma('vm:never-inline')
  TypedFrame pushFrame(
    TypedFrame caller,
    TypedFunction callee,
    int returnPc,
    int returnReg,
  ) {
    final callerFn = caller.function;
    final nextSp = sp + 1;
    final nextIBase = caller.iBase + callerFn.intLocals;
    final nextDBase = caller.dBase + callerFn.doubleLocals;
    final nextOBase = caller.oBase + callerFn.objectLocals;
    if (nextSp >= safeFrames ||
        nextIBase > safeI ||
        nextDBase > safeD ||
        nextOBase > safeO) {
      ensureCallSpace(nextSp, nextIBase, nextDBase, nextOBase, callee);
    }
    final child = frames[nextSp];
    child.function = callee;
    child.parent = caller;
    child.returnPc = returnPc;
    child.returnReg = returnReg;
    child.iBase = nextIBase;
    child.dBase = nextDBase;
    child.oBase = nextOBase;
    if (callee.hasExtraSpills) child.ensureExtraSpills(callee);
    sp = nextSp;
    return child;
  }

  /// Outlined generic/type-env direct call entry (`call` opcode).
  @pragma('vm:never-inline')
  TypedFrame pushCallWithTypeEnv(
    TypedFrame caller,
    TypedFunction callee,
    int returnPc,
    int returnReg,
  ) {
    final typeEnvironmentReceiver = caller.pendingTypeEnvironmentReceiver;
    final typeArguments = caller.pendingTypeArguments;
    caller.pendingTypeEnvironmentReceiver = null;
    caller.pendingTypeArguments = const [];
    final child = pushFrame(caller, callee, returnPc, returnReg);
    if (typeEnvironmentReceiver != null || typeArguments.isNotEmpty) {
      child.typeEnvironmentReceiver = typeEnvironmentReceiver;
      child.typeArguments = typeArguments;
      child.flags |= TypedFrame.flagHasTypeEnv;
    }
    return child;
  }

  /// Outlined frame pop for cold return paths (`returnAsync`/`returnAsyncNull`).
  @pragma('vm:never-inline')
  TypedFrame popFrameObj(TypedFrame frame, Object? returned) {
    final oClear = frame.function.objectLocals;
    if (oClear > 0) {
      final start = frame.oBase;
      final end = start + oClear;
      for (var k = start; k < end; k++) {
        oStack[k] = null;
      }
    }
    if (frame.flags != 0) frame.clearMeta();
    final retReg = frame.returnReg;
    final caller = frame.parent!;
    frame.parent = null;
    sp--;
    if (retReg != 255) {
      oStack[caller.oBase + retReg] = returned;
    }
    return caller;
  }

  /// Ensure stacks can hold a frame at `[iBase, dBase, oBase]` for [fn].
  @pragma('vm:prefer-inline')
  void ensureCapacity(int iBase, int dBase, int oBase, TypedFunction fn) {
    final iNeed = iBase + fn.intFrameSize;
    if (iNeed > iStack.length) growIntStack(iNeed);
    final dNeed = dBase + fn.doubleFrameSize;
    if (dNeed > dStack.length) growDoubleStack(dNeed);
    final oNeed = oBase + fn.objectFrameSize;
    if (oNeed > oStack.length) growObjectStack(oNeed);
  }
}

/// One activation record in the typed machine's call stack.
///
/// Ordinary calls reuse pooled [TypedFrame] slots by stack depth in
/// [TypedMachineState.frames] with zero allocation. Only suspended async and
/// generator frames detach and snapshot their register slices.
class TypedFrame {
  TypedFrame(this.function, [this.parent]) : flags = 0;

  TypedFrame._pooled(this._state, this._slotIndex)
    : function = _sentinelFunction,
      flags = 0;

  static const int flagHasEnv = 1;
  static const int flagHasTypeEnv = 2;
  static const int flagHasExtraSpills = 4;
  static const int flagHasTypeRecvOnly = 8;

  TypedFunction function;
  TypedFrame? parent;
  int returnPc = -1;
  int returnReg = 255;
  int iBase = 0;
  int dBase = 0;
  int oBase = 0;
  int flags;

  /// Stack slot where an awaited result should be stored on async resume.
  int resumeReg = 255;

  /// Active machine state while this frame is on the call stack.
  TypedMachineState? _state;

  /// Index of this frame inside [_state.frames] while active.
  int _slotIndex = -1;

  TypedExceptionState? exceptions;
  TypedAsyncState? asyncState;
  TypedSyncIterator? syncIterator;
  TypedAsyncGenerator? asyncGenerator;

  List<Object?> environment = const [];
  Object? typeEnvironmentReceiver;
  List<int> typeArguments = const [];
  Object? lexicalTypeEnvironmentReceiver;
  List<int> lexicalTypeArguments = const [];
  TypedTypeEnvironment? lexicalTypeEnvironment;
  TypedTypeEnvironment? _typeEnvironment;
  Object? _ownerTypeReceiver;
  int? _ownerTypeId;

  Object? pendingTypeEnvironmentReceiver;
  List<int> pendingTypeArguments = const [];

  /// Saved register slices for suspended async / sync* / async* frames.
  Int64List? savedI;
  Float64List? savedD;
  List<Object?>? savedO;

  /// Overflow spills for giant functions exceeding 250 registers in one bank.
  Int64List? extraIntSpills;
  Float64List? extraDoubleSpills;
  List<Object?>? extraObjectSpills;

  @pragma('vm:prefer-inline')
  void attach(TypedMachineState state, int slotIndex) {
    _state = state;
    _slotIndex = slotIndex;
  }

  /// Allocate overflow spill buffers only for giant functions that need them.
  @pragma('vm:never-inline')
  void ensureExtraSpills(TypedFunction fn) {
    if (fn.extraIntSpills > 0 &&
        (extraIntSpills == null ||
            extraIntSpills!.length < fn.extraIntSpills)) {
      extraIntSpills = Int64List(fn.extraIntSpills);
    }
    if (fn.extraDoubleSpills > 0 &&
        (extraDoubleSpills == null ||
            extraDoubleSpills!.length < fn.extraDoubleSpills)) {
      extraDoubleSpills = Float64List(fn.extraDoubleSpills);
    }
    if (fn.extraObjectSpills > 0) {
      if (extraObjectSpills == null ||
          extraObjectSpills!.length < fn.extraObjectSpills) {
        extraObjectSpills = List<Object?>.filled(fn.extraObjectSpills, null);
      }
      flags |= flagHasExtraSpills;
    }
  }

  /// Clear optional metadata on return. Only called when [flags] != 0.
  @pragma('vm:never-inline')
  void clearMeta() {
    final f = flags;
    flags = 0;
    if ((f & flagHasEnv) != 0) {
      environment = const [];
    }
    if ((f & (flagHasTypeEnv | flagHasTypeRecvOnly)) != 0) {
      typeEnvironmentReceiver = null;
      if ((f & flagHasTypeEnv) != 0) {
        typeArguments = const [];
        _ownerTypeReceiver = null;
        _ownerTypeId = null;
        lexicalTypeEnvironmentReceiver = null;
        lexicalTypeArguments = const [];
        lexicalTypeEnvironment = null;
        _typeEnvironment = null;
        pendingTypeEnvironmentReceiver = null;
        pendingTypeArguments = const [];
      }
    }
    if ((f & flagHasExtraSpills) != 0) {
      final extra = extraObjectSpills;
      if (extra != null) {
        final count = function.extraObjectSpills;
        for (var i = 0; i < count; i++) {
          extra[i] = null;
        }
      }
    }
  }

  /// Leave this frame during exception unwinding, clearing its object slice
  /// and metadata and decrementing [TypedMachineState.sp].
  TypedFrame leave() {
    final state = _state;
    final fn = function;
    if (state != null) {
      final oClear = fn.objectFrameSize;
      if (oClear > 0) {
        final oStack = state.oStack;
        final end = oBase + oClear;
        for (var k = oBase; k < end; k++) {
          oStack[k] = null;
        }
      }
      state.sp = _slotIndex - 1;
    }
    returnPc = -1;
    returnReg = 255;
    if (flags != 0) clearMeta();
    final caller = parent!;
    parent = null;
    return caller;
  }

  /// Snapshot this frame's active register slice from [state] into
  /// [savedI]/[savedD]/[savedO], clear the stack's object slice, and replace
  /// this slot in [state.frames] so future calls never reuse this object.
  @pragma('vm:never-inline')
  void detachAsync() {
    final state = _state;
    if (state != null) {
      snapshotFrom(state);
      final oClear = function.objectFrameSize;
      if (oClear > 0) {
        final oStack = state.oStack;
        final end = oBase + oClear;
        for (var k = oBase; k < end; k++) {
          oStack[k] = null;
        }
      }
      if (_slotIndex >= 0 &&
          _slotIndex < state.frames.length &&
          identical(state.frames[_slotIndex], this)) {
        state.frames[_slotIndex] = TypedFrame._pooled(state, _slotIndex);
      }
      state.sp = _slotIndex - 1;
      _state = null;
      _slotIndex = -1;
    }
    parent = null;
    returnPc = -1;
  }

  /// Copy active register slice from [state] into saved snapshot buffers.
  @pragma('vm:never-inline')
  void snapshotFrom(TypedMachineState state) {
    final fn = function;
    if (fn.intFrameSize > 0) {
      final buf = (savedI != null && savedI!.length >= fn.intFrameSize)
          ? savedI!
          : (savedI = Int64List(fn.intFrameSize));
      buf.setRange(0, fn.intFrameSize, state.iStack, iBase);
    }
    if (fn.doubleFrameSize > 0) {
      final buf = (savedD != null && savedD!.length >= fn.doubleFrameSize)
          ? savedD!
          : (savedD = Float64List(fn.doubleFrameSize));
      buf.setRange(0, fn.doubleFrameSize, state.dStack, dBase);
    }
    if (fn.objectFrameSize > 0) {
      final buf = (savedO != null && savedO!.length >= fn.objectFrameSize)
          ? savedO!
          : (savedO = List<Object?>.filled(fn.objectFrameSize, null));
      buf.setRange(0, fn.objectFrameSize, state.oStack, oBase);
    }
  }

  /// Copy saved snapshot buffers back onto [state] at `[iBase, dBase, oBase]`.
  @pragma('vm:never-inline')
  void restoreTo(TypedMachineState state) {
    final fn = function;
    state.ensureCapacity(iBase, dBase, oBase, fn);
    if (fn.intFrameSize > 0 && savedI != null) {
      state.iStack.setRange(iBase, iBase + fn.intFrameSize, savedI!);
    }
    if (fn.doubleFrameSize > 0 && savedD != null) {
      state.dStack.setRange(dBase, dBase + fn.doubleFrameSize, savedD!);
    }
    if (fn.objectFrameSize > 0 && savedO != null) {
      state.oStack.setRange(oBase, oBase + fn.objectFrameSize, savedO!);
    }
  }

  /// Clone a suspended template frame for a fresh `sync*` iterator.
  TypedFrame cloneSuspended() {
    final copy = TypedFrame(function)
      ..environment = environment
      ..typeEnvironmentReceiver = typeEnvironmentReceiver
      ..typeArguments = typeArguments
      ..lexicalTypeEnvironmentReceiver = lexicalTypeEnvironmentReceiver
      ..lexicalTypeArguments = lexicalTypeArguments
      ..lexicalTypeEnvironment = lexicalTypeEnvironment
      ..flags = flags;
    if (savedI != null) copy.savedI = Int64List.fromList(savedI!);
    if (savedD != null) copy.savedD = Float64List.fromList(savedD!);
    if (savedO != null) {
      copy.savedO = List<Object?>.of(savedO!, growable: false);
    }
    if (extraIntSpills != null) {
      copy.extraIntSpills = Int64List.fromList(extraIntSpills!);
    }
    if (extraDoubleSpills != null) {
      copy.extraDoubleSpills = Float64List.fromList(extraDoubleSpills!);
    }
    if (extraObjectSpills != null) {
      copy.extraObjectSpills = List<Object?>.of(
        extraObjectSpills!,
        growable: false,
      );
    }
    return copy;
  }

  /// Consulted after a native unwind; returns the innermost active frame.
  TypedFrame get activeFrame {
    final state = _state;
    if (state != null && state.sp >= _slotIndex && state.sp >= 0) {
      return state.frames[state.sp];
    }
    return this;
  }

  TypedTypeEnvironment? get typeEnvironment {
    final owners = function.typeParameterOwners;
    if (owners.isEmpty || typeArguments.isEmpty) return lexicalTypeEnvironment;
    flags |= flagHasTypeEnv;
    return _typeEnvironment ??= TypedTypeEnvironment(
      owners,
      typeArguments,
      lexicalTypeEnvironment,
    );
  }

  Object? get effectiveTypeEnvironmentReceiver =>
      typeEnvironmentReceiver ?? lexicalTypeEnvironmentReceiver;

  List<int> get effectiveTypeArguments =>
      typeArguments.isEmpty ? lexicalTypeArguments : typeArguments;

  /// Resolved `dispatchRoot` runtime type of [effectiveTypeEnvironmentReceiver],
  /// or null when the receiver is not a TypedInstance.
  int? typeEnvironmentOwnerType(Runtime runtime) {
    final receiver = effectiveTypeEnvironmentReceiver;
    if (!identical(_ownerTypeReceiver, receiver)) {
      flags |= flagHasTypeEnv;
      _ownerTypeReceiver = receiver;
      _ownerTypeId = switch (receiver) {
        TypedInstance() => receiver.dispatchRoot.$getRuntimeType(runtime),
        int() => receiver,
        _ => null,
      };
    }
    return _ownerTypeId;
  }
}
