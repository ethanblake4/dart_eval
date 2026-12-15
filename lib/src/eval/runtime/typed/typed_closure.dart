import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'typed_closure_descriptor.dart';
import 'typed_frame.dart';
import 'typed_type_environment.dart';
import 'typed_function.dart';
import 'typed_interop.dart';
import 'typed_instance.dart';
import 'typed_machine.g.dart';
import 'typed_program.dart';

typedef _CheckedCallTypes = ({
  Runtime runtime,
  TypedTypeEnvironment environment,
  int? ownerType,
  List<int> parameters,
});

/// A captured binding stores its compiler-selected native representation.
final class TypedCaptureCell {
  TypedCaptureCell(this.value);
  Object? value;
}

/// An escaping closure owns its environment, independently of cached VM frames.
final class TypedClosure extends EvalFunction {
  @override
  String toString() {
    final runtime = this.runtime;
    if (runtime == null || descriptor.runtimeTypeId < 0) return 'Closure';
    return 'Closure: ${runtime.runtimeTypeToString($getRuntimeType(runtime))}';
  }

  TypedClosure._(
    this.program,
    this.descriptor,
    this.captures,
    this.runtime,
    this.definingTypeEnvironmentReceiver,
    List<int> definingTypeArguments, [
    this.definingTypeEnvironment,
    this._runtimeTypeIdOverride,
  ]) : definingTypeArguments = List.unmodifiable(definingTypeArguments),
       plainCapturedEntry =
           descriptor.captureCount > 0 &&
           !descriptor.boundReceiver &&
           descriptor.defaultTypeArguments.isEmpty &&
           definingTypeEnvironmentReceiver == null &&
           definingTypeArguments.isEmpty &&
           definingTypeEnvironment == null &&
           _runtimeTypeIdOverride == null,
       function = program.functions[descriptor.functionId] {
    final noTypeEnv =
        descriptor.defaultTypeArguments.isEmpty &&
        definingTypeEnvironmentReceiver == null &&
        definingTypeArguments.isEmpty &&
        definingTypeEnvironment == null &&
        function.typeParameterOwners.isEmpty &&
        descriptor.positionalCount == descriptor.requiredPositional &&
        descriptor.namedNames.isEmpty &&
        !descriptor.needsCovariantParameterChecks;
    fastDirect = noTypeEnv && descriptor.hasEnvironment && !descriptor.boundReceiver;
    fastBound =
        noTypeEnv &&
        !descriptor.hasEnvironment &&
        descriptor.boundReceiver &&
        function.argumentKinds.length == descriptor.argumentCount + 1 &&
        function.argumentKinds.every((k) => k == TypedArgumentKind.object) &&
        (function.resultKind == null ||
            function.resultKind == TypedArgumentKind.object);
  }

  final TypedProgram program;
  final TypedClosureDescriptor descriptor;
  final TypedFunction function;
  final List<Object?> captures;
  final Runtime? runtime;
  Object? definingTypeEnvironmentReceiver;
  final List<int> definingTypeArguments;
  final TypedTypeEnvironment? definingTypeEnvironment;
  final bool plainCapturedEntry;
  late bool fastDirect;
  late bool fastBound;
  final int? _runtimeTypeIdOverride;
  int? _resolvedRuntimeTypeId;
  int? get resolvedRuntimeTypeId => _resolvedRuntimeTypeId;
  List<int>? _resolvedDefaultTypeArguments;
  Runtime? _defaultTypeRuntime;
  TypedTypeEnvironment? _lastCallTypeEnvironment;
  _CheckedCallTypes? _checkedCallTypes;

  /// Exact calls have already resolved and checked omitted defaults.
  @pragma('vm:prefer-inline')
  List<int> entryTypeArguments(List<int> arguments) => arguments.isEmpty
      ? _resolvedDefaultTypeArguments ?? arguments
      : arguments;

  @pragma('vm:prefer-inline')
  TypedTypeEnvironment? typeEnvironmentForCall(List<int> arguments) {
    if (arguments.isEmpty || function.typeParameterOwners.isEmpty) {
      return definingTypeEnvironment;
    }
    final cached = _lastCallTypeEnvironment;
    // Incoming lists can be rebuilt or mutated; compare the immutable snapshot.
    if (cached != null && cached.arguments.length == arguments.length) {
      var index = 0;
      while (index < arguments.length &&
          cached.arguments[index] == arguments[index]) {
        index++;
      }
      if (index == arguments.length) return cached;
    }
    return _lastCallTypeEnvironment = TypedTypeEnvironment(
      function.typeParameterOwners,
      arguments,
      definingTypeEnvironment,
    );
  }

  // Bound methods with a boxed ABI can use the closure entry path by supplying
  // their receiver in place of its hidden environment argument.
  late final bool _canEnterBound =
      !descriptor.hasEnvironment &&
      descriptor.boundReceiver &&
      function.argumentKinds.length == descriptor.argumentCount + 1 &&
      function.argumentKinds.every(
        (kind) => kind == TypedArgumentKind.object,
      ) &&
      (function.resultKind == null ||
          function.resultKind == TypedArgumentKind.object);

  late final bool _canEnterSingleNamedDefault =
      descriptor.positionalCount == 1 &&
      descriptor.requiredPositional == 1 &&
      descriptor.namedNames.length == 1 &&
      descriptor.requiredNamed.isEmpty &&
      descriptor.namedDefaults.length == 1 &&
      descriptor.defaultThunks.isEmpty &&
      descriptor.hasEnvironment &&
      !descriptor.boundReceiver &&
      function.argumentKinds.length == 3 &&
      function.argumentKinds.every(
        (kind) => kind == TypedArgumentKind.object,
      ) &&
      (function.resultKind == null ||
          function.resultKind == TypedArgumentKind.object);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TypedClosure &&
          identical(program, other.program) &&
          identical(runtime, other.runtime) &&
          descriptor.functionId == other.descriptor.functionId &&
          !descriptor.hasEnvironment &&
          !other.descriptor.hasEnvironment &&
          descriptor.boundReceiver == other.descriptor.boundReceiver &&
          (!descriptor.boundReceiver ||
              identical(
                tearOffReceiverIdentity(captures.single),
                tearOffReceiverIdentity(other.captures.single),
              )) ||
      other is TypedClosure && _adapterEquals(other) ||
      other is TypedMember &&
          descriptor.boundReceiver &&
          descriptor.functionId == other.functionId &&
          identical(
            tearOffReceiverIdentity(captures.single),
            other.receiver.dispatchRoot,
          );

  /// Instantiation adapters (`f<X>` torn off under an enclosing generic and
  /// `f<int>` torn off directly) get distinct function ids but are the same
  /// value when they forward the same callable at the same signature.
  bool _adapterEquals(TypedClosure other) =>
      descriptor.isInstantiationAdapter &&
      other.descriptor.isInstantiationAdapter &&
      captures.single == other.captures.single &&
      _equalityTypeId == other._equalityTypeId;

  int get _equalityTypeId {
    final runtime = this.runtime;
    if (runtime == null) return descriptor.runtimeTypeId;
    return _resolvedRuntimeTypeId ??= _resolveRuntimeType(runtime);
  }

  @override
  int get hashCode {
    if (descriptor.hasEnvironment && !descriptor.isInstantiationAdapter) {
      return identityHashCode(this);
    }
    if (descriptor.isInstantiationAdapter) {
      return Object.hash(captures.single, _equalityTypeId);
    }
    // Match [TypedMember]: a bound tear-off produced by `x.m` and a bound
    // closure created directly must hash alike for canonicalization.
    if (descriptor.boundReceiver) {
      return Object.hash(
        identityHashCode(tearOffReceiverIdentity(captures.single)),
        descriptor.functionId,
      );
    }
    return Object.hash(
      identityHashCode(program),
      identityHashCode(runtime),
      descriptor.functionId,
      null,
    );
  }

  static TypedClosure bind(
    TypedProgram program,
    TypedClosureDescriptor descriptor,
    Object receiver, {
    Runtime? runtime,
    int? runtimeTypeId,
  }) => TypedClosure._(
    program,
    descriptor,
    [receiver],
    runtime,
    receiver,
    const [],
    null,
    runtimeTypeId,
  );

  /// Rebind a transferred closure without retaining the sending runtime.
  /// Captures are allocated first so recursive closures can be hydrated later.
  static TypedClosure restore(
    TypedProgram program,
    TypedClosureDescriptor descriptor,
    List<Object?> captures,
    Runtime runtime,
    Object? receiver,
    List<int> arguments,
    TypedTypeEnvironment? environment,
    int runtimeTypeId,
  ) => TypedClosure._(
    program,
    descriptor,
    captures,
    runtime,
    receiver,
    arguments,
    environment,
    runtimeTypeId,
  );
  static final _defaultArguments = Expando<List<$Value?>>();

  // Scalar constant conversion happens once per compiler descriptor, never on
  // the exact-call path or repeatedly for each omitted-argument invocation.
  // Thunk-produced defaults (closures, const objects) belong to a runtime, so
  // they're memoized per closure instance instead of per shared descriptor.
  List<$Value?>? _resolvedDefaults;
  TypedClosure? _defaultsSource;

  List<$Value?> get defaults {
    final source = _defaultsSource;
    if (source != null) {
      return _resolvedDefaults ??= List<$Value?>.unmodifiable([
        ...source.defaults.take(descriptor.positionalCount),
        for (final name in descriptor.namedNames)
          source.defaults[source.descriptor.positionalCount +
              source.descriptor.namedNames.indexOf(name)],
      ]);
    }
    final thunks = descriptor.defaultThunks;
    if (thunks.isEmpty) {
      return _defaultArguments[descriptor] ??= List<$Value?>.unmodifiable([
        for (final value in [
          ...descriptor.positionalDefaults,
          ...descriptor.namedDefaults,
        ])
          TypedInterop.boxExternal(value),
      ]);
    }
    return _resolvedDefaults ??= List<$Value?>.unmodifiable([
      for (final (index, value) in [
        ...descriptor.positionalDefaults,
        ...descriptor.namedDefaults,
      ].indexed)
        index < thunks.length && thunks[index] >= 0
            ? TypedInterop.boxExternal(
                TypedMachine.runRaw(
                  program,
                  entryFunction: thunks[index],
                  runtime: runtime,
                ),
              )
            : TypedInterop.boxExternal(value),
    ]);
  }

  @pragma('vm:never-inline')
  static TypedClosure createFromSlice(
    TypedProgram program,
    int index,
    List<Object?> oStack,
    int argBase,
    Runtime? runtime,
    Object? definingTypeEnvironmentReceiver,
    List<int> definingTypeArguments, [
    TypedTypeEnvironment? definingTypeEnvironment,
  ]) {
    final descriptor = program.closures[index];
    final count = descriptor.captureCount;
    final captures = count == 0
        ? const <Object?>[]
        : List<Object?>.generate(
            count,
            (i) => oStack[argBase + i],
            growable: false,
          );
    if (count > 0) {
      final end = argBase + count;
      for (var i = argBase; i < end; i++) {
        oStack[i] = null;
      }
    }
    return _finishCreate(
      program,
      descriptor,
      captures,
      runtime,
      definingTypeEnvironmentReceiver,
      definingTypeArguments,
      definingTypeEnvironment,
    );
  }

  @pragma('vm:never-inline')
  static TypedClosure create(
    TypedProgram program,
    int index,
    List<Object?> outgoing,
    Runtime? runtime,
    Object? definingTypeEnvironmentReceiver,
    List<int> definingTypeArguments, [
    TypedTypeEnvironment? definingTypeEnvironment,
  ]) {
    final descriptor = program.closures[index];
    final captures = descriptor.captureCount == 0
        ? const <Object?>[]
        : List<Object?>.generate(
            descriptor.captureCount,
            (i) => outgoing[i],
            growable: false,
          );
    if (descriptor.captureCount > 0) {
      outgoing.fillRange(0, descriptor.captureCount, null);
    }
    return _finishCreate(
      program,
      descriptor,
      captures,
      runtime,
      definingTypeEnvironmentReceiver,
      definingTypeArguments,
      definingTypeEnvironment,
    );
  }

  static TypedClosure _finishCreate(
    TypedProgram program,
    TypedClosureDescriptor descriptor,
    List<Object?> captures,
    Runtime? runtime,
    Object? definingTypeEnvironmentReceiver,
    List<int> definingTypeArguments,
    TypedTypeEnvironment? definingTypeEnvironment,
  ) {
    final closure = TypedClosure._(
      program,
      descriptor,
      captures,
      runtime,
      definingTypeEnvironmentReceiver,
      definingTypeArguments,
      definingTypeEnvironment,
    );
    if (descriptor.isInstantiationAdapter) {
      final captured = captures.single;
      final callable = captured is TypedMember
          ? captured.boundClosure
          : captured;
      if (callable is TypedClosure) {
        closure._defaultsSource = callable;
      }
      if (callable is TypedClosure && runtime != null) {
        final arguments = runtime.resolveTypedCallTypeArguments(
          descriptor.instantiationTypeArguments,
          actualOwnerType: closure._typeEnvironmentOwnerType(runtime),
          callableTypeArguments: definingTypeArguments,
          typeEnvironment: definingTypeEnvironment,
        );
        if (!callable.acceptsTypeArguments(arguments)) throw TypeError();
        callable._checkTypeArguments(arguments, runtime);
      }
    }
    return closure;
  }

  @pragma('vm:never-inline')
  static TypedClosure? resolveSlice(
    TypedProgram program,
    List<Object?> oStack,
    int argBase,
    int index,
    Runtime? runtime, [
    List<int>? resolvedTypeArguments,
  ]) {
    Object? receiver = oStack[argBase];
    if (receiver is TypedMember) receiver = receiver.boundClosure;
    if (receiver is! TypedClosure ||
        !identical(receiver.program, program) ||
        (receiver.runtime != null && !identical(receiver.runtime, runtime))) {
      return null;
    }
    final descriptor = receiver.descriptor;
    if (!descriptor.hasEnvironment && !receiver._canEnterBound) return null;
    final site = program.closureCalls[index];
    final typeArguments = receiver.typeArgumentsForCall(
      resolvedTypeArguments ?? site.typeArguments,
      runtime,
    );
    if (site.positionalCount != descriptor.positionalCount ||
        site.namedNames.length != descriptor.namedNames.length ||
        !receiver.acceptsTypeArguments(typeArguments)) {
      return null;
    }
    for (var i = 0; i < site.namedNames.length; i++) {
      if (site.namedNames[i] != descriptor.namedNames[i]) return null;
    }
    if (site.trusted &&
        (runtime == null || !descriptor.needsCovariantParameterChecks)) {
      receiver._checkTypeArguments(typeArguments, runtime);
    } else {
      receiver.checkExactArgumentsSlice(
        oStack,
        argBase + 1,
        descriptor.argumentCount,
        runtime,
        typeArguments,
      );
    }
    return receiver;
  }

  /// Exact calls need no argument vector, signature adapter or recursive Dart
  /// invocation. The hidden closure receiver already occupies R.
  @pragma('vm:never-inline')
  static TypedClosure? resolve(
    TypedProgram program,
    Object? receiver,
    int index,
    Runtime? runtime,
    Object? first,
    Object? rest, [
    List<int>? resolvedTypeArguments,
  ]) {
    if (receiver is TypedMember) receiver = receiver.boundClosure;
    if (receiver is! TypedClosure ||
        !identical(receiver.program, program) ||
        (receiver.runtime != null && !identical(receiver.runtime, runtime))) {
      return null;
    }
    final descriptor = receiver.descriptor;
    if (!descriptor.hasEnvironment && !receiver._canEnterBound) return null;
    final site = program.closureCalls[index];
    final typeArguments = receiver.typeArgumentsForCall(
      resolvedTypeArguments ?? site.typeArguments,
      runtime,
    );
    if (site.positionalCount != descriptor.positionalCount ||
        site.namedNames.length != descriptor.namedNames.length ||
        !receiver.acceptsTypeArguments(typeArguments)) {
      return null;
    }
    for (var i = 0; i < site.namedNames.length; i++) {
      if (site.namedNames[i] != descriptor.namedNames[i]) return null;
    }
    if (site.trusted &&
        (runtime == null || !descriptor.needsCovariantParameterChecks)) {
      receiver._checkTypeArguments(typeArguments, runtime);
    } else {
      receiver.checkExactArguments(
        descriptor.argumentCount,
        first,
        rest,
        runtime,
        typeArguments,
      );
    }
    return receiver;
  }

  /// A trusted one-argument call can supply a single omitted named default
  /// directly in the boxed closure registers, without building an adapter
  /// entry or starting a nested interpreter run.
  @pragma('vm:never-inline')
  static TypedClosure? resolveSingleNamedDefault(
    TypedProgram program,
    Object? receiver,
    TypedClosureCall site,
    Runtime? runtime,
    List<int> callTypeArguments,
  ) {
    if (!site.trusted ||
        site.positionalCount != 1 ||
        site.namedNames.isNotEmpty) {
      return null;
    }
    if (receiver is! TypedClosure ||
        !identical(receiver.program, program) ||
        (receiver.runtime != null && !identical(receiver.runtime, runtime))) {
      return null;
    }
    if (!receiver._canEnterSingleNamedDefault) {
      return null;
    }
    final typeArguments = receiver.typeArgumentsForCall(
      callTypeArguments,
      runtime,
    );
    if (!receiver.acceptsTypeArguments(typeArguments)) return null;
    receiver._checkTypeArguments(typeArguments, runtime);
    return receiver;
  }

  void checkExactArgumentsSlice(
    List<Object?> stack,
    int argBase,
    int count,
    Runtime? runtime, [
    List<int> typeArguments = const [],
  ]) {
    typeArguments = typeArgumentsForCall(typeArguments, runtime);
    _checkTypeArguments(typeArguments, runtime);
    final ownerType = _checkedOwnerType(runtime);
    final parameterTypes = _parameterTypesForCall(
      runtime,
      typeArguments,
      ownerType,
    );
    for (var i = 0; i < descriptor.parameterTypeIds.length; i++) {
      _checkArgument(
        stack[argBase + i],
        i,
        runtime,
        typeArguments,
        ownerType,
        parameterTypes,
      );
    }
  }

  void checkExactArguments(
    int count,
    Object? first,
    Object? rest,
    Runtime? runtime, [
    List<int> typeArguments = const [],
  ]) {
    typeArguments = typeArgumentsForCall(typeArguments, runtime);
    _checkTypeArguments(typeArguments, runtime);
    final ownerType = _checkedOwnerType(runtime);
    final parameterTypes = _parameterTypesForCall(
      runtime,
      typeArguments,
      ownerType,
    );
    for (var i = 0; i < descriptor.parameterTypeIds.length; i++) {
      final value = i == 0
          ? first
          : count == 2
          ? rest
          : (rest as List<Object?>)[i - 1];
      _checkArgument(
        value,
        i,
        runtime,
        typeArguments,
        ownerType,
        parameterTypes,
      );
    }
  }

  /// The checked-argument owner resolves once per call rather than per
  /// parameter; its runtime type is stable for the receiver's lifetime.
  /// Returns null when no parameter actually requires a runtime type check.
  int? _checkedOwnerType(Runtime? runtime) {
    if (runtime == null) return null;
    for (var index = 0; index < descriptor.parameterTypeIds.length; index++) {
      if (descriptor.parameterTypeIds[index] >= 0) {
        return _typeEnvironmentOwnerType(runtime);
      }
    }
    return null;
  }

  @pragma('vm:prefer-inline')
  int? _typeEnvironmentOwnerType(Runtime runtime) {
    final receiver = descriptor.boundReceiver
        ? captures.single
        : definingTypeEnvironmentReceiver;
    return switch (receiver) {
      TypedInstance() => receiver.dispatchRoot.$getRuntimeType(runtime),
      int() => receiver,
      _ => null,
    };
  }

  bool acceptsTypeArguments(List<int> typeArguments) =>
      typeArguments.isEmpty ||
      typeArguments.length == descriptor.typeParameterBounds.length;

  /// Only omitted generic arguments need defaults; ordinary calls reuse their
  /// argument list without resolving or allocating a type environment.
  @pragma('vm:prefer-inline')
  List<int> typeArgumentsForCall(List<int> arguments, Runtime? runtime) {
    if (descriptor.defaultTypeArguments.isEmpty || arguments.isNotEmpty) {
      return arguments;
    }
    if (runtime == null) {
      _resolvedDefaultTypeArguments = null;
      _defaultTypeRuntime = null;
      return arguments;
    }
    if (!identical(_defaultTypeRuntime, runtime)) {
      _resolvedDefaultTypeArguments = _resolveDefaultTypeArguments(runtime);
      _defaultTypeRuntime = runtime;
    }
    return _resolvedDefaultTypeArguments!;
  }

  List<int> _resolveDefaultTypeArguments(Runtime runtime) =>
      runtime.resolveTypedCallTypeArguments(
        descriptor.defaultTypeArguments,
        actualOwnerType: _typeEnvironmentOwnerType(runtime),
        callableTypeArguments: definingTypeArguments,
        typeEnvironment: definingTypeEnvironment,
      );

  void _checkTypeArguments(List<int> typeArguments, Runtime? runtime) {
    if (typeArguments.isEmpty || runtime == null) return;
    final environment = typeEnvironmentForCall(typeArguments);
    final ownerType = _typeEnvironmentOwnerType(runtime);
    final cached = _checkedCallTypes;
    // Parameter descriptors are cached only after this bounds check succeeds.
    if (function.typeParameterOwners.isNotEmpty &&
        cached != null &&
        identical(cached.runtime, runtime) &&
        identical(cached.environment, environment) &&
        cached.ownerType == ownerType) {
      return;
    }
    runtime.assertTypedTypeArguments(
      typeArguments,
      descriptor.typeParameterBounds,
      actualOwnerType: ownerType,
      typeEnvironment: environment,
    );
  }

  void _checkArgument(
    Object? value,
    int index,
    Runtime? runtime,
    List<int> typeArguments,
    int? ownerType, [
    List<int>? parameterTypes,
  ]) {
    final typeId = parameterTypes?[index] ?? descriptor.parameterTypeIds[index];
    if (typeId < 0) return;
    if (runtime != null) {
      if (!runtime.isTypedValueTypeInCallableEnvironment(
        value,
        typeId,
        parameterTypes != null
            ? const []
            : typeArguments.isEmpty
            ? definingTypeArguments
            : typeArguments,
        actualOwnerType: ownerType,
        typeEnvironment: parameterTypes == null
            ? typeEnvironmentForCall(typeArguments)
            : null,
      )) {
        final expectedType = runtime.resolveTypedEnvironmentType(
          typeId,
          actualOwnerType: ownerType,
          callableTypeArguments: parameterTypes != null
              ? const []
              : typeArguments.isEmpty
              ? definingTypeArguments
              : typeArguments,
          typeEnvironment: parameterTypes == null
              ? typeEnvironmentForCall(typeArguments)
              : null,
        );
        TypedInterop.throwTypeError(runtime, value, expectedType);
      }
      return;
    }
    if (value == null) {
      if (!descriptor.parameterNullable[index]) {
        throw TypeError();
      }
      return;
    }
    // Direct TypedProgram execution has no Runtime metadata. Preserve that
    // low-level API's existing behavior; Runtime entrypoints always provide
    // the descriptor service used for language-level checked invocation.
  }

  List<int>? _parameterTypesForCall(
    Runtime? runtime,
    List<int> arguments,
    int? ownerType,
  ) {
    if (runtime == null) return null;
    if (arguments.isNotEmpty && function.typeParameterOwners.isEmpty) {
      return null;
    }
    final environment = typeEnvironmentForCall(arguments);
    if (environment == null) return null;
    final cached = _checkedCallTypes;
    if (cached != null &&
        identical(cached.runtime, runtime) &&
        identical(cached.environment, environment) &&
        cached.ownerType == ownerType) {
      return cached.parameters;
    }
    final parameters = [
      for (final type in descriptor.parameterTypeIds)
        type < 0
            ? type
            : runtime.resolveTypedEnvironmentType(
                type,
                actualOwnerType: ownerType,
                callableTypeArguments: arguments.isEmpty
                    ? definingTypeArguments
                    : arguments,
                typeEnvironment: environment,
              ),
    ];
    _checkedCallTypes = (
      runtime: runtime,
      environment: environment,
      ownerType: ownerType,
      parameters: parameters,
    );
    return parameters;
  }

  /// Outlined slow path for `callClosure` (generic closures, named/default
  /// args, covariant checks, tear-offs, host `$Closure`s). Returns the pushed
  /// child frame when entering a VM closure directly, or `null` after storing
  /// any host-call return value into `caller`.
  @pragma('vm:never-inline')
  static TypedFrame? callSlow(
    TypedMachineState state,
    TypedProgram program,
    TypedFrame caller,
    int pc,
    int retReg,
    int siteIdx,
    Runtime? runtime,
  ) {
    final site = program.closureCalls[siteIdx];
    final argBase = caller.oBase + caller.function.objectLocals;
    final callTypeArguments = site.typeArguments.isEmpty || runtime == null
        ? site.typeArguments
        : runtime.resolveTypedCallTypeArguments(
            site.typeArguments,
            actualOwnerType: caller.typeEnvironmentOwnerType(runtime),
            callableTypeArguments: caller.effectiveTypeArguments,
            typeEnvironment: caller.typeEnvironment,
          );
    var oStack = state.oStack;
    var closure = resolveSlice(
      program,
      oStack,
      argBase,
      siteIdx,
      runtime,
      callTypeArguments,
    );
    if (closure == null) {
      closure = resolveSingleNamedDefault(
        program,
        oStack[argBase],
        site,
        runtime,
        callTypeArguments,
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
      final child = state.pushFrame(caller, closure.function, pc, retReg);
      child.environment = closure.captures;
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
      }
      return child;
    }
    final res = invokeAtSlice(
      program,
      runtime,
      oStack,
      argBase,
      siteIdx,
      callTypeArguments,
    );
    if (retReg != 255) {
      state.oStack[caller.oBase + retReg] = res;
    }
    return null;
  }

  @pragma('vm:never-inline')
  static $Value? invokeAtSlice(
    TypedProgram program,
    Runtime? runtime,
    List<Object?> oStack,
    int argBase,
    int index, [
    List<int>? resolvedTypeArguments,
  ]) {
    final site = program.closureCalls[index];
    final count = site.positionalCount + site.namedNames.length;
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
    return invokeAt(
      program,
      runtime,
      receiver,
      first,
      rest,
      index,
      resolvedTypeArguments,
    );
  }

  @pragma('vm:never-inline')
  static $Value? invokeAt(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    Object? first,
    Object? rest,
    int index, [
    List<int>? resolvedTypeArguments,
  ]) {
    final site = program.closureCalls[index];
    final typeArguments = resolvedTypeArguments ?? site.typeArguments;
    final count = site.positionalCount + site.namedNames.length;
    if (receiver is TypedClosure) {
      if (!receiver.descriptor.accepts(site.positionalCount, site.namedNames) ||
          !receiver.acceptsTypeArguments(typeArguments)) {
        throw NoSuchMethodError.withInvocation(
          receiver,
          _callInvocation(count, first, rest, site),
        );
      }
      return receiver.invoke(
        site.positionalCount,
        first,
        rest,
        namedNames: site.namedNames,
        typeArguments: typeArguments,
        runtime: runtime,
        trusted: site.trusted,
      );
    }
    final guest = receiver is TypedInstance
        ? receiver
        : receiver is $Bridge
        ? TypedInterop.bridgeGuest(receiver)
        : null;
    if (guest != null) {
      return guest.invoke(
        'call',
        site.positionalCount,
        first,
        rest,
        namedNames: site.namedNames,
        typeArguments: typeArguments,
        implicitCall: true,
        runtime: runtime,
      );
    }
    if (receiver is TypedMember) {
      if (!receiver.accepts(site.positionalCount, site.namedNames) ||
          !receiver.acceptsTypeArguments(typeArguments)) {
        throw NoSuchMethodError.withInvocation(
          receiver,
          _callInvocation(count, first, rest, site),
        );
      }
      return receiver.invokeClosure(
        site.positionalCount,
        first,
        rest,
        namedNames: site.namedNames,
        typeArguments: typeArguments,
        runtime: runtime,
        trusted: site.trusted,
      );
    }
    if (receiver is TypedMethodTearOff) {
      return receiver.invoke(
        site.positionalCount,
        first,
        rest,
        namedNames: site.namedNames,
        typeArguments: typeArguments,
        runtime: runtime,
      );
    }
    if (site.namedNames.isNotEmpty) {
      if (receiver is $Closure &&
          receiver.positionalParameterCount != null &&
          typeArguments.isEmpty) {
        return receiver.callNamed(
          runtime!,
          site.positionalCount,
          first,
          rest,
          site.namedNames,
        );
      }
      if (receiver is TypedHostFunction) {
        final values = TypedInterop.argList(count, first, rest);
        return receiver.invokeHost(
          runtime,
          values.sublist(0, site.positionalCount),
          named: {
            for (var i = 0; i < site.namedNames.length; i++)
              site.namedNames[i]: values[site.positionalCount + i],
          },
        );
      }
      throw UnsupportedError(
        'Named arguments require a typed closure or host function',
      );
    }
    return TypedInterop.call(runtime, receiver, count, first, rest);
  }

  static Invocation _callInvocation(
    int count,
    Object? first,
    Object? rest,
    TypedClosureCall site,
  ) {
    final values = TypedInterop.argList(count, first, rest);
    return Invocation.method(
      Symbol('call'),
      values.sublist(0, site.positionalCount),
      {
        for (var i = 0; i < site.namedNames.length; i++)
          Symbol(site.namedNames[i]): values[site.positionalCount + i],
      },
    );
  }

  /// Invoke with a register call vector: [first] is argument 0 and [rest] is
  /// argument 1 when `positionalCount + namedNames.length` is 2, or a
  /// borrowed `List<Object?>` of arguments 1..count-1 for more. Named values
  /// sit after positionals in the order of [namedNames]; when the call site
  /// names match the declaration order no map is materialized.
  $Value? invoke(
    int positionalCount,
    Object? first,
    Object? rest, {
    List<String> namedNames = const [],
    List<int> typeArguments = const [],
    Runtime? runtime,
    bool trusted = false,
  }) {
    final descriptor = this.descriptor;
    final count = positionalCount + namedNames.length;
    if (!descriptor.accepts(positionalCount, namedNames) ||
        !acceptsTypeArguments(typeArguments)) {
      // Calling a closure with an unsatisfiable signature is a
      // noSuchMethod on its `call` member.
      final values = TypedInterop.argList(count, first, rest);
      throw NoSuchMethodError.withInvocation(
        this,
        Invocation.method(Symbol('call'), values.sublist(0, positionalCount), {
          for (var i = 0; i < namedNames.length; i++)
            Symbol(namedNames[i]): values[positionalCount + i],
        }),
      );
    }
    final context = this.runtime ?? runtime;
    final effectiveTypeArguments = typeArgumentsForCall(
      this.runtime != null &&
              runtime != null &&
              !identical(this.runtime, runtime)
          ? [
              for (final type in typeArguments)
                this.runtime!.importRuntimeType(runtime, type),
            ]
          : typeArguments,
      context,
    );
    _checkTypeArguments(effectiveTypeArguments, context);
    final hiddenCount =
        (descriptor.hasEnvironment ? 1 : 0) +
        (descriptor.boundReceiver ? 1 : 0);
    assert(
      function.argumentKinds
          .take(hiddenCount)
          .every((kind) => kind == TypedArgumentKind.object),
    );
    if (count == 0 &&
        descriptor.positionalCount == 0 &&
        descriptor.namedNames.isEmpty &&
        function.argumentKinds.length == hiddenCount) {
      final objArgs = <Object?>[
        if (descriptor.hasEnvironment) this,
        if (descriptor.boundReceiver) captures.single,
      ];
      return _run(
        TypedEntry.direct(
          objectArgs: objArgs,
          environment: captures,
          typeEnvironmentReceiver: descriptor.boundReceiver
              ? captures.single
              : null,
          typeArguments: effectiveTypeArguments,
          lexicalTypeEnvironmentReceiver: definingTypeEnvironmentReceiver,
          lexicalTypeArguments: definingTypeArguments,
          lexicalTypeEnvironment: definingTypeEnvironment,
        ),
        context,
      );
    }
    Object? slot(int i) => i == 0
        ? first
        : count == 2
        ? rest
        : (rest as List<Object?>)[i - 1];
    final declNames = descriptor.namedNames;
    var namesInOrder = namedNames.length == declNames.length;
    if (namesInOrder) {
      for (var i = 0; i < namedNames.length; i++) {
        if (namedNames[i] != declNames[i]) {
          namesInOrder = false;
          break;
        }
      }
    }
    Object? namedValue(int i) {
      var supplied = namesInOrder ? i : -1;
      if (!namesInOrder) {
        for (var j = 0; j < namedNames.length; j++) {
          if (namedNames[j] == declNames[i]) {
            supplied = j;
            break;
          }
        }
      }
      return supplied < 0
          ? defaults[descriptor.positionalCount + i]
          : slot(positionalCount + supplied);
    }

    final values = <Object?>[
      if (descriptor.hasEnvironment) this,
      if (descriptor.boundReceiver) captures.single,
      for (var i = 0; i < positionalCount; i++) slot(i),
      for (var i = positionalCount; i < descriptor.positionalCount; i++)
        defaults[i],
      for (var i = 0; i < declNames.length; i++) namedValue(i),
    ];
    // Trusted sites skip the argument check — except bound method tear-offs
    // whose erased (covariant) parameters hide the callee's real contract.
    if (!trusted ||
        (context != null && descriptor.needsCovariantParameterChecks)) {
      final ownerType = _checkedOwnerType(context);
      final parameterTypes = _parameterTypesForCall(
        context,
        effectiveTypeArguments,
        ownerType,
      );
      for (var i = 0; i < descriptor.parameterTypeIds.length; i++) {
        // Defaults are evaluated under the callee's contract. Redirecting
        // factories can inherit a default outside their own checked type.
        // Only supplied arguments cross the callable's checked boundary.
        if (i >= positionalCount &&
            (i < descriptor.positionalCount ||
                !namesInOrder &&
                    !namedNames.contains(
                      declNames[i - descriptor.positionalCount],
                    ))) {
          continue;
        }
        _checkArgument(
          values[hiddenCount + i],
          i,
          context,
          effectiveTypeArguments,
          ownerType,
          parameterTypes,
        );
      }
    }
    for (var i = 0; i < values.length; i++) {
      values[i] = switch (function.argumentKinds[i]) {
        TypedArgumentKind.integer => (values[i] as $int).$value,
        TypedArgumentKind.doublePrecision => (values[i] as $double).$value,
        TypedArgumentKind.boolean => (values[i] as $bool).$value,
        TypedArgumentKind.string => (values[i] as $String).$value,
        TypedArgumentKind.object => values[i],
      };
    }
    return _run(
      TypedEntry.fromValues(
        function,
        values,
        environment: captures,
        typeEnvironmentReceiver: descriptor.boundReceiver
            ? captures.single
            : null,
        typeArguments: effectiveTypeArguments,
        lexicalTypeEnvironmentReceiver: definingTypeEnvironmentReceiver,
        lexicalTypeArguments: definingTypeArguments,
        lexicalTypeEnvironment: definingTypeEnvironment,
      ),
      context,
    );
  }

  /// An exact unary host callback needs no argument vector or default adaptation.
  $Value? _invokeHostUnary(Object? argument, Runtime runtime) {
    final context = this.runtime ?? runtime;
    final typeArguments = typeArgumentsForCall(const [], context);
    _checkTypeArguments(typeArguments, context);
    if (descriptor.parameterTypeIds.isNotEmpty) {
      final ownerType = _checkedOwnerType(context);
      final parameterTypes = _parameterTypesForCall(
        context,
        typeArguments,
        ownerType,
      );
      _checkArgument(
        argument,
        0,
        context,
        typeArguments,
        ownerType,
        parameterTypes,
      );
    }
    var integer = 0;
    var floating = 0.0;
    var boolean = false;
    Object? object;
    switch (function.argumentKinds.last) {
      case TypedArgumentKind.integer:
        integer = (argument as $int).$value;
      case TypedArgumentKind.doublePrecision:
        floating = (argument as $double).$value;
      case TypedArgumentKind.boolean:
        boolean = (argument as $bool).$value;
      case TypedArgumentKind.string:
        object = (argument as $String).$value;
      case TypedArgumentKind.object:
        object = argument;
    }
    final hasHidden = descriptor.hasEnvironment || descriptor.boundReceiver;
    final hidden = descriptor.hasEnvironment
        ? this
        : descriptor.boundReceiver
        ? captures.single
        : null;
    final lastKind = function.argumentKinds.last;
    final iArgs = lastKind == TypedArgumentKind.integer
        ? [integer]
        : lastKind == TypedArgumentKind.boolean
        ? [boolean ? 1 : 0]
        : const <int>[];
    final dArgs = lastKind == TypedArgumentKind.doublePrecision
        ? [floating]
        : const <double>[];
    final oArgs =
        (lastKind == TypedArgumentKind.object ||
            lastKind == TypedArgumentKind.string)
        ? (hasHidden ? <Object?>[hidden, object] : <Object?>[object])
        : (hasHidden ? <Object?>[hidden] : const <Object?>[]);
    return _run(
      TypedEntry.direct(
        intArgs: iArgs,
        doubleArgs: dArgs,
        objectArgs: oArgs,
        environment: captures,
        typeEnvironmentReceiver: descriptor.boundReceiver
            ? captures.single
            : null,
        typeArguments: typeArguments,
        lexicalTypeEnvironmentReceiver: definingTypeEnvironmentReceiver,
        lexicalTypeArguments: definingTypeArguments,
        lexicalTypeEnvironment: definingTypeEnvironment,
      ),
      context,
    );
  }

  $Value? _run(TypedEntry entry, Runtime? context) {
    final result = TypedMachine.runEntry(
      program,
      entry,
      descriptor.functionId,
      runtime: context,
    );
    return switch (function.resultKind) {
      null => null,
      TypedArgumentKind.integer => $int(result as int),
      TypedArgumentKind.doublePrecision => $double(result as double),
      TypedArgumentKind.boolean => $bool(result as bool),
      TypedArgumentKind.string => $String(result as String),
      TypedArgumentKind.object => result as $Value?,
    };
  }

  @override
  $Value? call(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final count = TypedInterop.callableCount(c);
    if (count == 1 &&
        descriptor.positionalCount == 1 &&
        descriptor.namedNames.isEmpty &&
        function.argumentKinds.length ==
            (descriptor.hasEnvironment || descriptor.boundReceiver ? 2 : 1)) {
      return _invokeHostUnary(r, runtime);
    }
    return invoke(count, r, TypedInterop.callableRest(s, c), runtime: runtime);
  }

  @override
  int $getRuntimeType(Runtime runtime) {
    if (descriptor.runtimeTypeId < 0) {
      return runtime.lookupType(CoreTypes.function);
    }
    final definingRuntime = this.runtime ?? runtime;
    final resolved = this.runtime == null
        ? _resolveRuntimeType(definingRuntime)
        : _resolvedRuntimeTypeId ??= _resolveRuntimeType(definingRuntime);
    return runtime.importRuntimeType(definingRuntime, resolved);
  }

  int _resolveRuntimeType(Runtime runtime) {
    return runtime.resolveTypedEnvironmentType(
      _runtimeTypeIdOverride ?? descriptor.runtimeTypeId,
      actualOwnerType: _typeEnvironmentOwnerType(runtime),
      typeEnvironment: definingTypeEnvironment,
      // Legacy callers without owner metadata retain positional lookup.
      callableTypeArguments: descriptor.typeParameterBounds.isEmpty
          ? definingTypeArguments
          : const [],
    );
  }

  /// Materialize this closure as a host Dart [Function] so bridge signatures
  /// like `void Function()` can consume it. Only positional-argument shapes
  /// up to five parameters are representable: a Dart closure with named
  /// parameters cannot be synthesized dynamically.
  @override
  Object get $reified {
    if (descriptor.namedNames.isNotEmpty) {
      throw UnimplementedError(
        'dart_eval cannot reify a closure with named parameters',
      );
    }
    Object? run(List<Object?> args) => TypedInterop.exportExternal(
      invoke(args.length, args.isEmpty ? null : args[0], switch (args.length) {
        0 || 1 => null,
        2 => args[1],
        _ => args.sublist(1),
      }, runtime: runtime),
      runtime: runtime,
    );
    return switch (descriptor.positionalCount) {
      0 => () => run(const []),
      1 => (Object? a) => run([a]),
      2 => (Object? a, Object? b) => run([a, b]),
      3 => (Object? a, Object? b, Object? c) => run([a, b, c]),
      4 => (Object? a, Object? b, Object? c, Object? d) => run([a, b, c, d]),
      5 => (Object? a, Object? b, Object? c, Object? d, Object? e) => run([
        a,
        b,
        c,
        d,
        e,
      ]),
      _ => throw UnimplementedError(
        'dart_eval cannot reify a closure with '
        '${descriptor.positionalCount} positional parameters',
      ),
    };
  }
}
