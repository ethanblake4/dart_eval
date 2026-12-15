import 'dart:async';
import 'dart:collection';

import 'package:dart_eval/src/eval/runtime/class.dart';
import 'package:dart_eval/src/eval/bridge/runtime_bridge.dart';
import 'package:dart_eval/src/eval/runtime/function.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:dart_eval/src/eval/shared/stdlib/core/error_hooks.dart';
import 'package:dart_eval/src/eval/shared/stdlib/core/symbol_literal.dart';
import 'package:dart_eval/src/eval/shared/types.dart';
import 'typed_instance.dart';
import 'typed_collections.dart';
import 'typed_host_collections.dart';
import 'typed_program.dart';
import 'typed_frame.dart';
import 'typed_closure.dart';
import 'typed_call_site.dart';
import 'typed_async.dart';
import 'typed_exception_state.dart';
import 'typed_records.dart';

/// The dynamic-call boundary uses boxed language values exclusively.
///
/// The compiler emits every scalar box and unbox operation. Host functions must
/// use an explicit bridge wrapper, such as $Function or $Closure.
abstract final class TypedInterop {
  /// Outlined non-ground type resolution in the active frame's type environment.
  @pragma('vm:never-inline')
  static int resolveEnvType(Runtime runtime, int typeId, TypedFrame frame) =>
      runtime.resolveTypedEnvironmentType(
        typeId,
        actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
        callableTypeArguments: frame.effectiveTypeArguments,
        typeEnvironment: frame.typeEnvironment,
      );

  /// Outlined non-ground / host-function `is` check in the active frame.
  @pragma('vm:never-inline')
  static bool isValueTypeEnv(
    Runtime runtime,
    Object? value,
    int typeId,
    TypedFrame frame,
  ) => runtime.isTypedValueTypeInCallableEnvironment(
    value,
    typeId,
    frame.effectiveTypeArguments,
    typeEnvironment: frame.typeEnvironment,
    actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
  );

  /// Outlined `assertType` check for non-ground descriptors or failed casts.
  @pragma('vm:never-inline')
  static void assertTypeSlow(
    Runtime runtime,
    Object? value,
    int typeId,
    TypedFrame frame,
  ) {
    final ok = runtime.isGroundDescriptor(typeId) && value is! TypedHostFunction
        ? runtime.isTypedValueType(value, typeId)
        : isValueTypeEnv(runtime, value, typeId, frame);
    if (!ok) {
      throwTypeError(runtime, value, typeId, frame);
    }
  }

  /// Outlined reified type parameter lookup (`loadTypeParam`).
  @pragma('vm:never-inline')
  static $TypeImpl loadTypeParam(Runtime runtime, int typeId, TypedFrame frame) =>
      $TypeImpl(
        runtime.resolveTypeParameterInEnvironment(
          typeId,
          frame.typeEnvironmentOwnerType(runtime),
          frame.effectiveTypeArguments,
          typeEnvironment: frame.typeEnvironment,
        ),
        runtime,
      );

  /// Outlined generic call type-argument setup (`setCallTypeArgs`).
  @pragma('vm:never-inline')
  static void setCallTypeArgs(Runtime runtime, int constIdx, TypedFrame frame) {
    final constant = (runtime.typedConstant(constIdx) as List).cast<int>();
    frame.pendingTypeArguments = runtime.resolveTypedCallTypeArguments(
      constant,
      actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
      callableTypeArguments: frame.effectiveTypeArguments,
      typeEnvironment: frame.typeEnvironment,
    );
    frame.flags |= TypedFrame.flagHasTypeEnv;
  }

  /// Outlined constant interning (`internConst`).
  @pragma('vm:never-inline')
  static Object? internConst(
    Runtime? runtime,
    Object? src,
    int typeId,
    TypedFrame frame,
  ) {
    if (runtime == null) return src;
    final resolved = runtime.isGroundDescriptor(typeId)
        ? typeId
        : resolveEnvType(runtime, typeId, frame);
    return runtime.internConst(src, resolved);
  }

  /// Outlined record creation (`createRecord`).
  @pragma('vm:never-inline')
  static Object? createRecord(
    Runtime runtime,
    Object? fields,
    int constIdx,
    TypedFrame frame,
  ) => TypedRecords.create(
    runtime,
    fields,
    constIdx,
    actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
    callableTypeArguments: frame.effectiveTypeArguments,
    typeEnvironment: frame.typeEnvironment,
  );

  /// Construct cast diagnostics only after the existing type check fails.
  @pragma('vm:never-inline')
  static Never throwTypeError(
    Runtime runtime,
    Object? value,
    int expectedType, [
    TypedFrame? frame,
  ]) {
    if (frame != null) {
      expectedType = runtime.resolveTypedEnvironmentType(
        expectedType,
        callableTypeArguments: frame.effectiveTypeArguments,
        typeEnvironment: frame.typeEnvironment,
        actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
      );
    }
    throw TypedTypeError(runtime, value, expectedType);
  }

  @pragma('vm:never-inline')
  static $Invocation createInvocation(
    Runtime? runtime,
    String name,
    String library,
    List payload,
    int kind,
  ) {
    final member = guestMemberSymbol(name, library, runtime: runtime);
    final Invocation invocation;
    if (kind == 0) {
      invocation = Invocation.getter(member);
    } else if (kind == 1) {
      invocation = Invocation.setter(member, payload.single);
    } else if (kind == 2) {
      final positional = (payload[0] as List).cast<Object?>();
      final named = <Symbol, Object?>{
        for (final entry in (payload[1] as Map).entries)
          Symbol((entry.key as $String).$value): entry.value,
      };
      final types = (payload[2] as List).cast<Type>();
      invocation = types.isEmpty
          ? Invocation.method(member, positional, named)
          : Invocation.genericMethod(member, types, positional, named);
    } else {
      throw StateError('Unknown invocation kind $kind');
    }
    return $Invocation.wrap(languageInvocation(invocation));
  }

  /// Preserve the statically known type arguments of a native bridge value.
  /// Generated generic wrappers otherwise report only their raw class type.
  static V annotateBridgeType<V extends $Value>(
    V value,
    Runtime runtime,
    int runtimeType,
  ) {
    Runtime.bridgeData[value] = BridgeData(runtime, runtimeType, null);
    return value;
  }

  /// A generic function is not a non-generic SDK callback. Validate before
  /// constructing lazy iterables, without wrapping the callback itself.
  static EvalCallable nonGenericCallable(Object? value) {
    final callable = (value as $Value?) as EvalCallable;
    final descriptor = switch (callable) {
      TypedClosure() => callable.descriptor,
      TypedMember() => callable.receiver.program.boundReceiverDescriptor(
        callable.functionId,
      ),
      _ => null,
    };
    if (descriptor != null && descriptor.typeParameterBounds.isNotEmpty) {
      throw TypeError();
    }
    return callable;
  }

  /// Guest Stream implementations keep their own listen dispatch.
  /// Native SDK argument boundaries opt into exporting errors.
  static Stream<Object?> stream(
    Object? value,
    Runtime runtime, {
    bool exportErrors = false,
  }) {
    final guest = value is TypedInstance
        ? value
        : value is $Value && value.$value is $Bridge
        ? bridgeGuest(value.$value as $Bridge)
        : null;
    return guest != null
        ? _GuestHostStream(guest, runtime, exportErrors: exportErrors)
        : (value as $Value).$value as Stream<Object?>;
  }

  /// Native payloads retain their own generic checks. Guest payloads must
  /// satisfy the formal descriptor before the statically emitted conversion
  /// creates a lazy native collection view.
  static T exportStreamPayload<T>(
    Object? value,
    Runtime runtime,
    int expectedType,
    T Function(Object?) export,
  ) {
    if (value is! $Value) return value as T;
    if (!runtime.isTypedValueType(value, expectedType)) {
      throwTypeError(runtime, value, expectedType);
    }
    return export(value);
  }

  /// Reuse the checked collection export for writes; adapt nested reads only
  /// when its host generic type has been erased.
  static List<E> exportStreamList<E>(
    Object? value,
    Runtime runtime,
    E Function(Object?) exportElement,
  ) {
    final native = exportExternal(value, runtime: runtime) as List;
    return native is List<E>
        ? native
        : _ExportedStreamList<E>(native.cast<Object?>(), exportElement);
  }

  /// Adapts guest iterators returned to an SDK superclass implementation.
  static Iterator<T> exportIterator<T>(Object? value, Runtime runtime) {
    if (value is $Iterator) {
      return _ExportedIterator<T>(value.$value, runtime);
    }
    if (value is Iterator<T>) return value;
    return _GuestHostIterator<T>(value, runtime);
  }

  /// Export iterable elements lazily at a native SDK boundary.
  static Iterable<T> exportIterable<T>(Object? value, Runtime runtime) {
    if (value is TypedInstance) {
      final Object? bridge = value.bridge;
      if (bridge is Iterable<T>) return bridge;
      return _GuestHostIterable<T>(value, runtime);
    }
    final iterable = exportExternal(value, runtime: runtime) as Iterable;
    return iterable.map(
      (element) => exportExternal(element, runtime: runtime) as T,
    );
  }

  /// Export a reified Sink contract to an SDK interface parameter.
  /// Guest implementations retain their receiver; erased native sinks retain
  /// their delegate's own checks and exceptions behind a typed interface.
  static Sink<T> exportSink<T>(
    Object? value,
    Runtime runtime,
    int expectedType,
  ) {
    if (!runtime.isTypedValueType(value, expectedType)) {
      throwTypeError(runtime, value, expectedType);
    }
    final native = exportExternal(value, runtime: runtime);
    if (native is Sink<T>) return native;
    return _ExportedSink<T>(
      value,
      native is Sink ? native : null,
      runtime,
      runtime.runtimeTypeArgumentAt(expectedType, 0),
    );
  }

  /// The host-side value of an object-bank slot: `$Value`s unwrap to their
  /// reified form, raw host objects pass through.
  static Object? reify(Object? value) =>
      value is $Value ? value.$reified : value;

  static $Value runtimeTypeOf(Runtime? runtime, Object? value) {
    final target = _runtime(runtime);
    return $TypeImpl(
      value == null
          ? target.lookupType(CoreTypes.nullType)
          : (value as $Value).$getRuntimeType(target),
      target,
    );
  }

  static BridgeSuperShim newBridgeSuperShim() => BridgeSuperShim();

  static void parentBridgeSuperShim(Object? shim, Object? parent) {
    (shim as BridgeSuperShim).bridge = parent as $Bridge;
  }

  static $Instance attachBridge(
    Runtime? runtime,
    Object? host,
    Object? subclass,
    int typeId,
    TypedFrame frame,
  ) {
    final target = _runtime(runtime);
    final instance = host as $Instance;
    Runtime.bridgeData[instance] = BridgeData(
      target,
      target.resolveTypedEnvironmentType(
        typeId,
        actualOwnerType: frame.typeEnvironmentOwnerType(target),
        callableTypeArguments: frame.effectiveTypeArguments,
        typeEnvironment: frame.typeEnvironment,
      ),
      subclass as $Instance?,
    );
    if (subclass == null && instance is $StringBuffer$bridge) {
      final wrapper = $StringBuffer.wrap(instance);
      Runtime.bridgeData[wrapper] = Runtime.bridgeData[instance];
      return wrapper;
    }
    return instance;
  }

  /// Invoke an external bridge function reading its arguments directly from
  /// `oStack[argBase .. argBase + count - 1]` and clearing the slice.
  @pragma('vm:never-inline')
  static $Value? invokeExternalSlice(
    TypedProgram program,
    Runtime? runtime,
    List<Object?> oStack,
    int argBase,
    int siteIndex,
    TypedFrame frame,
  ) {
    final site = program.externalCalls[siteIndex];
    final count = site.argumentCount;
    final Object? first = count > 0 ? oStack[argBase] : null;
    final Object? second = count > 1 ? oStack[argBase + 1] : null;
    final Object? rest = count < 3
        ? null
        : count == 3
        ? oStack[argBase + 2]
        : List<Object?>.generate(
            count - 2,
            (i) => oStack[argBase + 2 + i],
            growable: false,
          );
    final end = argBase + count;
    for (var i = argBase; i < end; i++) {
      oStack[i] = null;
    }
    return invokeExternal(
      program,
      runtime,
      first,
      second,
      rest,
      siteIndex,
      frame,
    );
  }

  /// Invoke a host callable at `oStack[argBase]` with [count] arguments at
  /// `oStack[argBase + 1 .. argBase + count]`, clearing the slice.
  @pragma('vm:never-inline')
  static $Value? callHostSlice(
    Runtime? runtime,
    List<Object?> oStack,
    int argBase,
    int count,
  ) {
    final receiver = oStack[argBase];
    final Object? first = count > 0 ? oStack[argBase + 1] : null;
    final Object? rest = count < 2
        ? null
        : count == 2
        ? oStack[argBase + 2]
        : List<Object?>.generate(
            count - 1,
            (i) => oStack[argBase + 2 + i],
            growable: false,
          );
    final end = argBase + count + 1;
    for (var i = argBase; i < end; i++) {
      oStack[i] = null;
    }
    return call(runtime, receiver, count, first, rest);
  }

  /// Invoke a named host method where `oStack[argBase]` is receiver,
  /// `oStack[argBase + 1]` is method name String, and `oStack[argBase + 2 ..]`
  /// are [count] arguments, clearing the slice.
  @pragma('vm:never-inline')
  static $Value? callMethodSlice(
    Runtime? runtime,
    List<Object?> oStack,
    int argBase,
    int count,
  ) {
    final receiver = oStack[argBase];
    final name = oStack[argBase + 1] as String;
    final Object? first = count > 0 ? oStack[argBase + 2] : null;
    final Object? rest = count < 2
        ? null
        : count == 2
        ? oStack[argBase + 3]
        : List<Object?>.generate(
            count - 1,
            (i) => oStack[argBase + 3 + i],
            growable: false,
          );
    final end = argBase + count + 2;
    for (var i = argBase; i < end; i++) {
      oStack[i] = null;
    }
    return invoke(runtime, receiver, name, count, first, rest);
  }

  /// Resolve metadata outside the switch so its table does not stay live in
  /// the arithmetic loop. Generated bridges consume canonical R/S/C directly.
  @pragma('vm:never-inline')
  static $Value? invokeExternal(
    TypedProgram program,
    Runtime? runtime,
    Object? first,
    Object? second,
    Object? rest,
    int siteIndex,
    TypedFrame frame,
  ) {
    final target = _runtime(runtime);
    final site = program.externalCalls[siteIndex];
    if (site.constructorTypeId < 0) {
      final previous = target.bridgeCallReturnTypeId;
      target.bridgeCallReturnTypeId = site.returnTypeId < 0
          ? null
          : target.resolveTypedEnvironmentType(
              site.returnTypeId,
              actualOwnerType: frame.typeEnvironmentOwnerType(target),
              callableTypeArguments: frame.effectiveTypeArguments,
              typeEnvironment: frame.typeEnvironment,
            );
      try {
        final result = target.invokeTypedExternal(
          site.externalFunctionId,
          site.argumentCount,
          first,
          second,
          rest,
        );
        return annotateBridgeFuture(target, result, site.returnTypeId, frame)
            as $Value?;
      } finally {
        target.bridgeCallReturnTypeId = previous;
      }
    }
    final previous = target.bridgeConstructorTypeId;
    target.bridgeConstructorTypeId = target.resolveTypedEnvironmentType(
      site.constructorTypeId,
      actualOwnerType: frame.typeEnvironmentOwnerType(target),
      callableTypeArguments: frame.effectiveTypeArguments,
      typeEnvironment: frame.typeEnvironment,
    );
    try {
      return target.invokeTypedExternal(
        site.externalFunctionId,
        site.argumentCount,
        first,
        second,
        rest,
      );
    } finally {
      target.bridgeConstructorTypeId = previous;
    }
  }

  /// A bridge call's declared result supplies the type argument erased by a
  /// host-created Future wrapper. Keep wrappers that already carry a type.
  static Object? annotateBridgeFuture(
    Runtime? runtime,
    Object? result,
    int returnTypeId,
    TypedFrame frame,
  ) {
    if (runtime == null ||
        returnTypeId < 0 ||
        result is! $Future ||
        result.runtimeTypeId != null ||
        Runtime.bridgeData[result] != null) {
      return result;
    }
    final type = runtime.resolveTypedEnvironmentType(
      returnTypeId,
      actualOwnerType: frame.typeEnvironmentOwnerType(runtime),
      callableTypeArguments: frame.effectiveTypeArguments,
      typeEnvironment: frame.typeEnvironment,
    );
    return $Future.wrap(result.$value, runtimeTypeId: type, runtime: runtime);
  }

  /// Materialize a `first`/`rest` register pair as a positional vector.
  ///
  /// [first] is argument 0. [rest] is argument 1 when [count] is 2, a
  /// (possibly borrowed) `List<Object?>` of arguments 1..count-1 when
  /// [count] exceeds 2, and ignored otherwise. Cold host-facing paths only.
  static List<$Value?> argList(int count, Object? first, Object? rest) {
    if (count == 0) return const [];
    if (count == 1) return [first as $Value?];
    if (count == 2) return [first as $Value?, rest as $Value?];
    final tail = rest as List<Object?>;
    return [
      first as $Value?,
      for (var i = 0; i < count - 1; i++) tail[i] as $Value?,
    ];
  }

  /// Materialize [EvalCallable.call] R/S/C arguments as a list. Cold paths
  /// only: `Function.apply`, argument checking, and error construction.
  static List<$Value?> callableArgs(Object? r, Object? s, Object? c) {
    if (c is int) {
      return switch (c) {
        0 => const [],
        1 => [r as $Value?],
        _ => [r as $Value?, s as $Value?],
      };
    }
    final tail = c as List<Object?>;
    return [
      r as $Value?,
      s as $Value?,
      for (var i = 0; i < tail.length; i++) tail[i] as $Value?,
    ];
  }

  /// Supplied argument count encoded in [EvalCallable.call]'s C slot.
  static int callableCount(Object? c) => c is int ? c : 2 + (c as List).length;

  /// Convert an [EvalCallable.call] S/C pair into the `rest` register form:
  /// S itself for two arguments, a `List<Object?>` of arguments 1..n-1 for
  /// more, or null below two.
  static Object? callableRest(Object? s, Object? c) {
    if (c is int) return c == 2 ? s : null;
    return [s, ...c as List<Object?>];
  }

  /// Split a positional vector into the `first`/`rest` register pair.
  static (Object?, Object?) splitVector(List<Object?> args) =>
      switch (args.length) {
        0 => (null, null),
        1 => (args[0], null),
        2 => (args[0], args[1]),
        _ => (args[0], args.sublist(1)),
      };

  /// Convert a `first`/`rest`/`count` register call into the
  /// [EvalCallable.call] ABI (arguments 0/1 in R/S; C is the `int` argument
  /// count below three arguments, else a `List<Object?>` of arguments 2..n-1).
  ///
  /// The tail list is a snapshot: [EvalCallable] implementations may retain
  /// or reenter past their arguments.
  static $Value? callCallable(
    Runtime? runtime,
    Object? receiver,
    int count,
    Object? first,
    Object? rest, {
    EvalCallable? callable,
  }) {
    final r = count > 0 ? first : null;
    final s = switch (count) {
      2 => rest,
      > 2 => (rest as List<Object?>)[0],
      _ => null,
    };
    final c = count < 3
        ? count
        : List<Object?>.generate(
            count - 2,
            (i) => (rest as List<Object?>)[i + 1],
            growable: false,
          );
    return (callable ?? receiver as EvalCallable).call(
      _runtime(runtime),
      receiver as $Value?,
      r,
      s,
      c,
    );
  }

  @pragma('vm:never-inline')
  static $Value? call(
    Runtime? runtime,
    Object? receiver,
    int count,
    Object? first,
    Object? rest,
  ) => switch (receiver) {
    TypedClosure() => receiver.invoke(count, first, rest, runtime: runtime),
    TypedHostFunction() => receiver.invokeHost(
      runtime,
      argList(count, first, rest),
    ),
    TypedMember() => receiver.invokeClosure(
      count,
      first,
      rest,
      runtime: runtime,
    ),
    TypedInstance() => receiver.invoke(
      'call',
      count,
      first,
      rest,
      implicitCall: true,
      runtime: runtime,
    ),
    $Bridge() => switch (bridgeGuest(receiver)) {
      final TypedInstance guest => guest.invoke(
        'call',
        count,
        first,
        rest,
        implicitCall: true,
        runtime: runtime,
      ),
      _ => _runtime(
        runtime,
      ).invokeTypedObject(receiver, 'call', count, first, rest),
    },
    _ => _runtime(
      runtime,
    ).invokeTypedObject(receiver, 'call', count, first, rest),
  };

  /// Bridge constructors can expose the native wrapper of a guest subclass.
  static TypedInstance? bridgeGuest($Bridge receiver) {
    final guest = Runtime.bridgeData[receiver]?.subclass;
    return guest is TypedInstance ? guest : null;
  }

  @pragma('vm:never-inline')
  static $Value? invoke(
    Runtime? runtime,
    Object? receiver,
    String name,
    int positionalCount,
    Object? first,
    Object? rest, {
    List<String> namedNames = const [],
  }) {
    if (receiver == null) {
      final count = positionalCount + namedNames.length;
      if (name == 'toString' && count == 0) return $String('null');
      if (name == 'noSuchMethod' &&
          positionalCount == 1 &&
          namedNames.isEmpty) {
        return call(runtime, $Object.noSuchMethodTearOff(null), 1, first, null);
      }
      throw NoSuchMethodError.withInvocation(
        null,
        Invocation.method(Symbol(name), [
          for (final argument in argList(count, first, rest))
            argument?.$reified,
        ]),
      );
    }
    return receiver is TypedInstance
        ? receiver.invoke(
            name,
            positionalCount,
            first,
            rest,
            namedNames: namedNames,
            runtime: runtime,
          )
        : _runtime(runtime).invokeTypedObject(
            receiver,
            name,
            positionalCount + namedNames.length,
            first,
            rest,
          );
  }

  static $Value? getProperty(Runtime? runtime, Object? receiver, String name) {
    if (receiver == null) {
      return switch (name) {
        'hashCode' => $int(null.hashCode),
        'noSuchMethod' => $Object.noSuchMethodTearOff(null),
        'toString' => const $Function(_nullToString),
        _ => throw NoSuchMethodError.withInvocation(
          null,
          Invocation.getter(Symbol(name)),
        ),
      };
    }
    final value = receiver is TypedInstance
        ? receiver.getProperty(name, runtime: runtime)
        : (receiver as $Instance).$getProperty(_runtime(runtime), name);
    return value is $null ? null : value;
  }

  static $Value? _nullToString(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) => c == 0 ? $String('null') : throw ArgumentError('Expected no arguments');

  static void setProperty(
    Runtime? runtime,
    Object? receiver,
    String name,
    $Value? value,
  ) {
    if (receiver == null) {
      throw NoSuchMethodError.withInvocation(
        null,
        Invocation.setter(Symbol('$name='), value?.$reified),
      );
    }
    if (receiver is TypedInstance) {
      receiver.setProperty(name, value, runtime: runtime);
    } else {
      (receiver as $Instance).$setProperty(
        _runtime(runtime),
        name,
        value ?? const $null(),
      );
    }
  }

  @pragma('vm:never-inline')
  static bool equals(Runtime? runtime, Object? left, Object? right) {
    final a = left as $Value?, b = right as $Value?;
    if (isNull(a) || isNull(b)) return isNull(a) && isNull(b);
    if (a is EvalFunction) return a == b;
    // $Object is the explicit adapter for a native host object's operators.
    // Subclasses may override bridge dispatch and must use their own methods.
    if (a.runtimeType == $Object) {
      return (a as $Object).$value == exportExternal(b, runtime: runtime);
    }
    return toBool(invoke(runtime, a, '==', 1, b, null));
  }

  static bool isNull(Object? value) => value == null || value is $null;

  @pragma('vm:never-inline')
  static int toInt(Object? value) => (value as $int).$value;
  @pragma('vm:never-inline')
  static double toDouble(Object? value) => (value as $double).$value;
  @pragma('vm:never-inline')
  static bool toBool(Object? value) => (value as $bool).$value;
  @pragma('vm:never-inline')
  static String toStringValue(Object? value) => (value as $String).$value;

  /// Normalize once when a host enters the typed machine.
  static $Value? boxExternal(
    Object? value, {
    Runtime? runtime,
    int? runtimeTypeId,
  }) => switch (value) {
    null || $null() => null,
    $Value() => value,
    int() => $int(value),
    double() => $double(value),
    bool() => $bool(value),
    String() => $String(value),
    Function() => TypedHostFunction(value),
    List() || Map() || Set() => TypedHostCollections.box(
      value,
      runtime,
      runtimeTypeId: runtimeTypeId,
    ),
    Error() || Exception() =>
      runtime?.wrapRegistered(value) ??
          TypedExceptionState.boxException(value, runtime),
    _ => runtime == null ? $Object(value) : runtime.wrap(value),
  };

  /// Export scalar wrappers once when control returns to host Dart.
  /// Guest-only instances retain their identity; bridge subclasses expose their
  /// existing native bridge object.
  static Object? exportExternal(Object? value, {Runtime? runtime}) =>
      switch (value) {
        $null() => null,
        TypedHostFunction() => value.function,
        TypedInstance() => value.bridge ?? value,
        EvalFunction() => value,
        $List() => TypedHostCollections.export(value.$value, value, runtime),
        $Map() => TypedHostCollections.export(value.$value, value, runtime),
        $Set() => TypedHostCollections.export(value.$value, value, runtime),
        $Value() => TypedCollections.exportNativeValue(runtime, value),
        _ => value,
      };

  static Runtime _runtime(Runtime? runtime) =>
      runtime ??
      (throw StateError('A Runtime is required to invoke dart_eval objects'));
}

final class TypedTypeError extends TypeError {
  TypedTypeError(this._runtime, this._value, this._expectedType);

  final Runtime _runtime;
  final Object? _value;
  final int _expectedType;

  late final String actual = _value == null
      ? 'Null'
      : _value is $Value
      ? _runtime.runtimeTypeToString(_value.$getRuntimeType(_runtime))
      : _value.runtimeType.toString();
  late final String expected = _runtime.runtimeTypeToString(_expectedType);

  @override
  String toString() => "type '$actual' is not a subtype of type '$expected'";
}

final class _ExportedStreamList<E> extends ListBase<E> {
  _ExportedStreamList(this.backing, this.exportElement);
  final List<Object?> backing;
  final E Function(Object?) exportElement;

  @override
  int get length => backing.length;
  @override
  set length(int value) => backing.length = value;
  @override
  E operator [](int index) => exportElement(backing[index]);
  @override
  void operator []=(int index, E value) => backing[index] = value;
  @override
  void add(E value) => backing.add(value);
}

final class _GuestHostStream extends Stream<Object?> {
  _GuestHostStream(this.receiver, this.runtime, {this.exportErrors = false});
  final TypedInstance receiver;
  final Runtime runtime;
  final bool exportErrors;

  @override
  StreamSubscription<Object?> listen(
    void Function(Object?)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final member = receiver.resolve(TypedMemberKind.method, 'listen');
    final closure = member?.boundClosure;
    final descriptor = closure?.descriptor;
    EvalFunction callback(EvalCallableFunc function, int index, int arity) {
      final wrapped = $Closure.withNamed(
        function,
        null,
        positionalParameterCount: arity,
        namedParameters: const [],
      );
      if (descriptor == null ||
          index < 0 ||
          index >= descriptor.parameterTypeIds.length ||
          descriptor.parameterTypeIds[index] < 0) {
        return wrapped;
      }
      final type = runtime.resolveTypedEnvironmentType(
        descriptor.parameterTypeIds[index],
        actualOwnerType: member!.receiver.$getRuntimeType(runtime),
        callableTypeArguments: closure!.definingTypeArguments,
        typeEnvironment: closure.definingTypeEnvironment,
      );
      if (!runtime.isTypedFunctionTypeDescriptor(type)) return wrapped;
      return TypedCheckedFunction(runtime, type, wrapped);
    }

    int namedIndex(String name) => descriptor == null
        ? -1
        : descriptor.positionalCount + descriptor.namedNames.indexOf(name);
    final subscription = receiver.invoke(
      'listen',
      1,
      onData == null
          ? null
          : callback(
              (runtime, target, r, s, c) {
                onData(r);
                return null;
              },
              0,
              1,
            ),
      [
        onError == null
            ? null
            : callback(
                (runtime, target, r, s, c) {
                  final trace =
                      (s as $StackTrace?)?.$value ?? StackTrace.current;
                  final error = exportErrors
                      ? TypedInterop.exportExternal(r, runtime: runtime)
                      : r;
                  if (onError is void Function(Object, StackTrace)) {
                    onError(error!, trace);
                  } else {
                    Function.apply(onError, [error]);
                  }
                  return null;
                },
                namedIndex('onError'),
                2,
              ),
        onDone == null
            ? null
            : callback(
                (runtime, target, r, s, c) {
                  onDone();
                  return null;
                },
                namedIndex('onDone'),
                0,
              ),
        cancelOnError == null ? null : $bool(cancelOnError),
      ],
      namedNames: const ['onError', 'onDone', 'cancelOnError'],
      runtime: runtime,
    );
    return subscription is TypedInstance
        ? _GuestHostSubscription(subscription, runtime)
        : subscription!.$value as StreamSubscription<Object?>;
  }
}

final class _GuestHostSubscription implements StreamSubscription<Object?> {
  _GuestHostSubscription(this.receiver, this.runtime);
  final TypedInstance receiver;
  final Runtime runtime;

  TypedMember? _member(String name) =>
      receiver.resolve(TypedMemberKind.method, name);

  int? _parameterType(TypedMember? member) {
    final closure = member?.boundClosure;
    if (closure == null || closure.descriptor.parameterTypeIds.isEmpty) {
      return null;
    }
    final type = closure.descriptor.parameterTypeIds.first;
    if (type < 0) return null;
    return runtime.resolveTypedEnvironmentType(
      type,
      actualOwnerType: member!.receiver.$getRuntimeType(runtime),
      callableTypeArguments: closure.definingTypeArguments,
      typeEnvironment: closure.definingTypeEnvironment,
    );
  }

  EvalFunction _callback(String name, int arity, EvalCallableFunc function) {
    final callback = $Closure.withNamed(
      function,
      null,
      positionalParameterCount: arity,
      namedParameters: const [],
    );
    final type = _parameterType(_member(name));
    return type != null && runtime.isTypedFunctionTypeDescriptor(type)
        ? TypedCheckedFunction(runtime, type, callback)
        : callback;
  }

  Future<Object?> _future(Object? value) =>
      TypedAsyncState(-1, runtime).complete(value);

  @override
  Future<void> cancel() => _future(
    receiver.invoke('cancel', 0, null, null, runtime: runtime),
  ).then<void>((_) {});

  @override
  void pause([Future<void>? resumeSignal]) {
    receiver.invoke(
      'pause',
      resumeSignal == null ? 0 : 1,
      resumeSignal == null
          ? null
          : $Future<void>.wrap(
              resumeSignal,
              runtimeTypeId: _parameterType(_member('pause')),
              runtime: runtime,
            ),
      null,
      runtime: runtime,
    );
  }

  @override
  void resume() => receiver.invoke('resume', 0, null, null, runtime: runtime);

  @override
  bool get isPaused =>
      TypedInterop.toBool(receiver.getProperty('isPaused', runtime: runtime));

  @override
  void onData(void Function(Object?)? handleData) => receiver.invoke(
    'onData',
    1,
    handleData == null
        ? null
        : _callback('onData', 1, (runtime, target, r, s, c) {
            handleData(r);
            return null;
          }),
    null,
    runtime: runtime,
  );

  @override
  void onError(Function? handleError) => receiver.invoke(
    'onError',
    1,
    handleError == null
        ? null
        : _callback('onError', 2, (runtime, target, r, s, c) {
            if (handleError is void Function(Object, StackTrace)) {
              handleError(
                r!,
                (s as $StackTrace?)?.$value ?? StackTrace.current,
              );
            } else {
              Function.apply(handleError, [r]);
            }
            return null;
          }),
    null,
    runtime: runtime,
  );

  @override
  void onDone(void Function()? handleDone) => receiver.invoke(
    'onDone',
    1,
    handleDone == null
        ? null
        : _callback('onDone', 0, (runtime, target, r, s, c) {
            handleDone();
            return null;
          }),
    null,
    runtime: runtime,
  );

  @override
  Future<E> asFuture<E>([E? futureValue]) =>
      _future(
        receiver.invoke(
          'asFuture',
          1,
          TypedInterop.boxExternal(futureValue, runtime: runtime),
          null,
          runtime: runtime,
        ),
      ).then<E>(
        (value) => TypedInterop.exportExternal(value, runtime: runtime) as E,
      );
}

final class _GuestHostIterable<T> extends Iterable<T> {
  _GuestHostIterable(this.receiver, this.runtime);
  final TypedInstance receiver;
  final Runtime runtime;

  @override
  Iterator<T> get iterator => TypedInterop.exportIterator<T>(
    TypedInterop.getProperty(runtime, receiver, 'iterator'),
    runtime,
  );
}

final class _ExportedSink<T> implements Sink<T> {
  _ExportedSink(this.receiver, this.delegate, this.runtime, this.payloadType);

  final Object? receiver;
  final Sink? delegate;
  final Runtime runtime;
  final int? payloadType;

  @override
  void add(T event) {
    final boxed = TypedInterop.boxExternal(
      event,
      runtime: runtime,
      runtimeTypeId: payloadType,
    );
    if (payloadType case final type?) {
      if (!runtime.isTypedValueType(boxed, type)) {
        TypedInterop.throwTypeError(runtime, boxed, type);
      }
    }
    if (delegate case final sink?) {
      sink.add(event);
    } else {
      TypedInterop.invoke(runtime, receiver, 'add', 1, boxed, null);
    }
  }

  @override
  void close() {
    if (delegate case final sink?) {
      sink.close();
    } else {
      TypedInterop.invoke(runtime, receiver, 'close', 0, null, null);
    }
  }
}

final class _ExportedIterator<T> implements Iterator<T> {
  _ExportedIterator(this.iterator, this.runtime);
  final Iterator<Object?> iterator;
  final Runtime runtime;

  @override
  bool moveNext() => iterator.moveNext();

  @override
  T get current =>
      TypedInterop.exportExternal(iterator.current, runtime: runtime) as T;
}

final class _GuestHostIterator<T> implements Iterator<T> {
  _GuestHostIterator(this.receiver, this.runtime);
  final Object? receiver;
  final Runtime runtime;

  @override
  bool moveNext() => TypedInterop.toBool(
    TypedInterop.invoke(runtime, receiver, 'moveNext', 0, null, null),
  );

  @override
  T get current =>
      TypedInterop.exportExternal(
            TypedInterop.getProperty(runtime, receiver, 'current'),
            runtime: runtime,
          )
          as T;
}

/// Explicit adapter for a native Dart function at the public host boundary.
final class TypedHostFunction extends EvalFunction {
  TypedHostFunction(this.function);
  final Function function;

  $Value? invokeHost(
    Runtime? runtime,
    List<$Value?> arguments, {
    Map<String, $Value?> named = const {},
  }) => TypedInterop.boxExternal(
    Function.apply(
      function,
      arguments
          .map((value) => TypedInterop.exportExternal(value, runtime: runtime))
          .toList(),
      named.isEmpty
          ? null
          : {
              for (final entry in named.entries)
                Symbol(entry.key): TypedInterop.exportExternal(
                  entry.value,
                  runtime: runtime,
                ),
            },
    ),
    runtime: runtime,
  );

  @override
  $Value? call(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) => invokeHost(runtime, TypedInterop.callableArgs(r, s, c));

  @override
  int $getRuntimeType(Runtime runtime) =>
      runtime.lookupType(CoreTypes.function);
}

/// Adds the structural checks missing from legacy [$Closure]/[$Function]
/// values when they enter through a typed export.
final class TypedCheckedFunction extends EvalFunction {
  TypedCheckedFunction(this.runtime, this.expectedType, this.function);

  final Runtime runtime;
  final int expectedType;
  final EvalFunction function;

  // Monomorphic cache: if every argument's runtime type matches the last
  // validated call, the structural argument check repeats a verdict that is
  // deterministic per (argument runtime type, expected descriptor) pair.
  List<int>? _lastArgTypeIds;

  @override
  $Value? call(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final args = TypedInterop.callableArgs(r, s, c);
    final last = _lastArgTypeIds;
    var hit = false;
    if (last != null && last.length == args.length) {
      hit = true;
      for (var i = 0; i < args.length; i++) {
        final arg = args[i];
        if ((arg == null ? -1 : arg.$getRuntimeType(this.runtime)) != last[i]) {
          hit = false;
          break;
        }
      }
    }
    if (!hit) {
      // Only a passing check seeds the cache; a throw stores nothing.
      this.runtime.assertTypedFunctionAdapterArguments(expectedType, args);
      _lastArgTypeIds = [
        for (final arg in args)
          arg == null ? -1 : arg.$getRuntimeType(this.runtime),
      ];
    }
    final result = function.call(this.runtime, target, r, s, c);
    return this.runtime.validateTypedFunctionAdapterResult(
      expectedType,
      result,
    );
  }

  @override
  int $getRuntimeType(Runtime runtime) => expectedType;
}
