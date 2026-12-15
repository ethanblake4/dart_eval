import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/bridge/runtime_bridge.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart'
    show TypedRuntimeInterop;
import 'package:dart_eval/stdlib/core.dart';
import 'package:dart_eval/src/eval/shared/stdlib/core/error_hooks.dart';
import 'package:dart_eval/src/eval/shared/stdlib/core/symbol_literal.dart';

import 'typed_call_site.dart';
import 'typed_closure.dart';
import 'typed_class.dart';
import 'typed_function.dart';
import 'typed_interop.dart';
import 'typed_machine.g.dart';
import 'typed_program.dart';

/// Superclass links represent the same receiver when comparing tear-offs.
Object? tearOffReceiverIdentity(Object? receiver) =>
    receiver is TypedInstance ? receiver.dispatchRoot : receiver;

Invocation _typedMethodInvocation(
  String name,
  int positionalCount,
  Object? first,
  Object? rest,
  List<String> namedNames,
  List<int> typeArguments,
  Runtime? runtime,
  String callerLibrary,
) {
  final count = positionalCount + namedNames.length;
  final values = TypedInterop.argList(count, first, rest);
  final namedArguments = {
    for (var i = 0; i < namedNames.length; i++)
      Symbol(namedNames[i]): values[positionalCount + i],
  };
  final arguments = values.sublist(0, positionalCount);
  return languageInvocation(
    typeArguments.isEmpty
        ? Invocation.method(
            guestMemberSymbol(name, callerLibrary, runtime: runtime),
            arguments,
            namedArguments,
          )
        : Invocation.genericMethod(
            guestMemberSymbol(name, callerLibrary, runtime: runtime),
            [for (final type in typeArguments) $TypeImpl(type, runtime)],
            arguments,
            namedArguments,
          ),
  );
}

/// An evaluated object whose members belong to a typed program.
final class TypedInstance implements $Instance {
  static final $bool _boxedTrue = $bool(true);
  static final $bool _boxedFalse = $bool(false);

  /// Scalar field writes can defer boxing until an object read.
  @pragma('vm:prefer-inline')
  static Object? boxField(Object? value) => switch (value) {
    int() => $int(value),
    double() => $double(value),
    bool() => value ? _boxedTrue : _boxedFalse,
    String() => $String(value),
    _ => value,
  };

  @pragma('vm:prefer-inline')
  static int intField(Object? value) =>
      value is int ? value : (value as $int).$value;

  @pragma('vm:prefer-inline')
  static double doubleField(Object? value) =>
      value is double ? value : (value as $double).$value;

  @pragma('vm:prefer-inline')
  static bool boolField(Object? value) =>
      value is bool ? value : (value as $bool).$value;

  @pragma('vm:prefer-inline')
  static String stringField(Object? value) =>
      value is String ? value : (value as $String).$value;

  /// Fast constructor for non-bridge classes with no superclass.
  @pragma('vm:prefer-inline')
  TypedInstance.plain(
    this.program,
    this.classId,
    this.runtime,
    this.runtimeTypeId,
  ) : superclass = null,
      values = List<Object?>.filled(program.classes[classId].valueCount, null);

  @pragma('vm:never-inline')
  TypedInstance(
    this.program,
    this.classId, [
    $Instance? superclass,
    this.runtime,
    this.runtimeTypeId,
  ]) : superclass = superclass is $Bridge
           ? Runtime.bridgeData[superclass]!.subclass
           : superclass,
       values = List<Object?>.filled(
         program.classes[classId].valueCount,
         null,
       ) {
    if (superclass is $Bridge) {
      final data = Runtime.bridgeData[superclass]!;
      Runtime.bridgeData[superclass] = BridgeData(
        data.runtime,
        data.$runtimeType,
        this,
      );
    }
    var parent = this.superclass;
    while (parent is TypedInstance) {
      parent._dispatchRoot = this;
      parent = parent.superclass;
    }
  }

  final TypedProgram program;
  final Runtime? runtime;
  final int classId;
  $Instance? superclass;

  /// Constructor calls connect each parent before running its body.
  static void linkSuperclass(Object? subclass, TypedInstance superclass) {
    if (subclass == null) return;
    final child = subclass as TypedInstance;
    child.superclass = superclass;
    superclass._dispatchRoot = child.dispatchRoot;
  }

  /// Canonical boxed values or native scalar values written by typed stores.
  final List<Object?> values;
  TypedInstance? _dispatchRoot;
  final int? runtimeTypeId;
  // Most short-lived receivers use at most two members.
  Map<TypedMemberKind, Map<String, TypedMember?>>? _members;
  TypedMemberKind? _firstMemberKind;
  String? _firstMemberKey;
  TypedMember? _firstMember;
  TypedMemberKind? _secondMemberKind;
  String? _secondMemberKey;
  TypedMember? _secondMember;

  // Single-entry memo for $getRuntimeType, keyed on the runtime and the
  // dispatch root identity (the root can change when a subclass instance
  // links this object into its superclass chain).
  Runtime? _cachedTypeRuntime;
  TypedInstance? _cachedTypeRoot;
  int _cachedTypeId = -1;

  TypedClass get descriptor => program.classes[classId];
  TypedInstance get dispatchRoot => _dispatchRoot ?? this;

  /// Superclass parts of a transferred receiver retain virtual dispatch.
  void restoreDispatchRoot(TypedInstance root) {
    _dispatchRoot = identical(root, this) ? null : root;
  }

  $Value? _noSuchMethod(Invocation invocation, Runtime? runtime) {
    final handler = resolve(TypedMemberKind.method, 'noSuchMethod');
    if (handler != null) {
      return handler.invokeClosure(
        1,
        $Invocation.wrap(invocation),
        null,
        runtime: runtime,
      );
    }
    throw formatLanguageNoSuchMethodError(
      NoSuchMethodError.withInvocation(dispatchRoot, invocation),
      invocation,
    );
  }

  /// Cache resolution separately from register argument transfer and frame entry.
  TypedMember? resolve(
    TypedMemberKind kind,
    String name, {
    String callerLibrary = '',
  }) {
    final root = dispatchRoot;
    final cacheKey = name.startsWith('_') ? '$callerLibrary::$name' : name;
    if (root._members case final members?) {
      final cache = members[kind] ??= {};
      final cached = cache[cacheKey];
      if (cached != null || cache.containsKey(cacheKey)) return cached;
      return cache[cacheKey] = _resolveUncached(
        kind,
        name,
        callerLibrary: callerLibrary,
      );
    }
    if (root._firstMemberKind == kind && root._firstMemberKey == cacheKey) {
      return root._firstMember;
    }
    if (root._secondMemberKind == kind && root._secondMemberKey == cacheKey) {
      return root._secondMember;
    }
    final member = _resolveUncached(kind, name, callerLibrary: callerLibrary);
    if (root._firstMemberKind == null) {
      root._firstMemberKind = kind;
      root._firstMemberKey = cacheKey;
      root._firstMember = member;
    } else if (root._secondMemberKind == null) {
      root._secondMemberKind = kind;
      root._secondMemberKey = cacheKey;
      root._secondMember = member;
    } else {
      final members = <TypedMemberKind, Map<String, TypedMember?>>{};
      members[root._firstMemberKind!] = {
        root._firstMemberKey!: root._firstMember,
      };
      (members[root._secondMemberKind!] ??= {})[root._secondMemberKey!] =
          root._secondMember;
      (members[kind] ??= {})[cacheKey] = member;
      root._members = members;
    }
    return member;
  }

  /// Lookup without consulting or populating the member cache.
  TypedMember? _resolveUncached(
    TypedMemberKind kind,
    String name, {
    String callerLibrary = '',
  }) {
    final root = dispatchRoot;
    var owner = root;
    while (true) {
      final members = switch (kind) {
        TypedMemberKind.method => owner.descriptor.methods,
        TypedMemberKind.getter => owner.descriptor.getters,
        TypedMemberKind.setter => owner.descriptor.setters,
      };
      final function = name.startsWith('_')
          ? members['$callerLibrary::$name'] ??
                (owner.descriptor.library == callerLibrary
                    ? members[name]
                    : null)
          : members[name];
      if (function != null) {
        return TypedMember(owner, function);
      }
      final parent = owner.superclass;
      if (parent is! TypedInstance) return null;
      owner = parent;
    }
  }

  /// Explicit host entry. Arguments travel in the register-call layout:
  /// [first] is argument 0 and [rest] is argument 1 when two arguments are
  /// supplied or a (borrowed) `List<Object?>` of arguments 1..count-1 for
  /// more. Typed bytecode calls enter their callee in the dispatch loop.
  $Value? invoke(
    String name,
    int positionalCount,
    Object? first,
    Object? rest, {
    List<String> namedNames = const [],
    String callerLibrary = '',
    List<int> typeArguments = const [],
    bool implicitCall = false,
    Runtime? runtime,
  }) {
    final member = resolve(
      TypedMemberKind.method,
      name,
      callerLibrary: callerLibrary,
    );
    if (member != null) {
      if (!member.accepts(positionalCount, namedNames) ||
          !member.acceptsTypeArguments(typeArguments)) {
        return _noSuchMethod(
          _typedMethodInvocation(
            name,
            positionalCount,
            first,
            rest,
            namedNames,
            typeArguments,
            runtime,
            callerLibrary,
          ),
          runtime,
        );
      }
      return member.invokeClosure(
        positionalCount,
        first,
        rest,
        namedNames: namedNames,
        typeArguments: typeArguments,
        runtime: runtime,
      );
    }
    // An implicit object call requires a method named call. Explicit member
    // invocation may instead read a callable field or getter.
    final getter = implicitCall
        ? null
        : resolve(TypedMemberKind.getter, name, callerLibrary: callerLibrary);
    if (getter != null) {
      final callable = getter.invoke(0, null, null, runtime: runtime);
      if (callable is TypedInstance) {
        // Dynamic member invocation forwards a getter result to its explicit
        // call member; a function-expression invocation uses implicitCall.
        return callable.invoke(
          'call',
          positionalCount,
          first,
          rest,
          namedNames: namedNames,
          typeArguments: typeArguments,
          runtime: runtime,
        );
      }
      if (callable is TypedClosure) {
        if (!callable.acceptsTypeArguments(typeArguments)) {
          return _noSuchMethod(
            _typedMethodInvocation(
              name,
              positionalCount,
              first,
              rest,
              namedNames,
              typeArguments,
              runtime,
              callerLibrary,
            ),
            runtime,
          );
        }
        return callable.invoke(
          positionalCount,
          first,
          rest,
          namedNames: namedNames,
          typeArguments: typeArguments,
          runtime: runtime,
        );
      }
      if (callable is TypedMember) {
        if (!callable.acceptsTypeArguments(typeArguments)) {
          return _noSuchMethod(
            _typedMethodInvocation(
              name,
              positionalCount,
              first,
              rest,
              namedNames,
              typeArguments,
              runtime,
              callerLibrary,
            ),
            runtime,
          );
        }
        return callable.invokeClosure(
          positionalCount,
          first,
          rest,
          namedNames: namedNames,
          typeArguments: typeArguments,
          runtime: runtime,
        );
      }
      if (namedNames.isEmpty && typeArguments.isEmpty) {
        return TypedInterop.call(
          runtime,
          callable,
          positionalCount,
          first,
          rest,
        );
      }
      return _noSuchMethod(
        _typedMethodInvocation(
          name,
          positionalCount,
          first,
          rest,
          namedNames,
          typeArguments,
          runtime,
          callerLibrary,
        ),
        runtime,
      );
    }
    var parent = superclass;
    while (parent is TypedInstance) {
      parent = parent.superclass;
    }
    if (parent != null &&
        (!implicitCall || dispatchRoot.descriptor.hasBridgeCallMethod)) {
      if (namedNames.isNotEmpty) {
        throw UnsupportedError('Named bridge method arguments');
      }
      final previous = runtime?.bridgeCallTypeArguments;
      if (runtime != null) runtime.bridgeCallTypeArguments = typeArguments;
      try {
        return TypedInterop.invoke(
          runtime,
          parent,
          name,
          positionalCount,
          first,
          rest,
        );
      } finally {
        if (runtime != null) runtime.bridgeCallTypeArguments = previous!;
      }
    }
    if (name == '==' || name == '!=') {
      if (namedNames.isNotEmpty) {
        throw ArgumentError('Unexpected named arguments');
      }
      if (positionalCount != 1) {
        throw ArgumentError('Expected one argument');
      }
      final other = first;
      final equal = identical(
        dispatchRoot,
        other is TypedInstance ? other.dispatchRoot : other,
      );
      return $bool(name == '==' ? equal : !equal);
    }
    if (name == 'toString' && positionalCount == 0 && namedNames.isEmpty) {
      return $String("Instance of '${dispatchRoot.descriptor.name}'");
    }
    if (name == 'noSuchMethod' &&
        positionalCount == 1 &&
        namedNames.isEmpty &&
        typeArguments.isEmpty) {
      return _noSuchMethod((first as $Value).$reified as Invocation, runtime);
    }
    return _noSuchMethod(
      _typedMethodInvocation(
        name,
        positionalCount,
        first,
        rest,
        namedNames,
        typeArguments,
        runtime,
        callerLibrary,
      ),
      runtime,
    );
  }

  /// Bridge wrappers pass their declared ABI as one ordered argument vector,
  /// including values for named parameters. Reconstruct the guest call shape
  /// when a native method dispatches back into an evaluated override.
  $Value? invokeBridge(
    String name,
    List<$Value?> arguments, {
    Runtime? runtime,
  }) {
    final member = resolve(TypedMemberKind.method, name);
    if (member != null) {
      return member.invokeBridgeArguments(arguments, runtime: runtime);
    }
    final (first, rest) = TypedInterop.splitVector(arguments);
    return invoke(name, arguments.length, first, rest, runtime: runtime);
  }

  @override
  $Value? $getProperty(Runtime runtime, String identifier) =>
      getProperty(identifier, runtime: runtime);

  bool _hasNoSuchMethodForwarder(String name, String callerLibrary) {
    final key = name.startsWith('_') ? '$callerLibrary::$name' : name;
    var owner = dispatchRoot;
    while (true) {
      if (owner.descriptor.noSuchMethodForwarders.contains(key)) return true;
      final parent = owner.superclass;
      if (parent is! TypedInstance) return false;
      owner = parent;
    }
  }

  TypedMethodTearOff _methodTearOff(String name, String callerLibrary) =>
      TypedMethodTearOff(this, name, callerLibrary);

  $Value? getProperty(
    String identifier, {
    String callerLibrary = '',
    Runtime? runtime,
  }) {
    final getter = resolve(
      TypedMemberKind.getter,
      identifier,
      callerLibrary: callerLibrary,
    );
    if (getter != null) {
      return getter.invoke(0, null, null, runtime: runtime);
    }
    final method = resolve(
      TypedMemberKind.method,
      identifier,
      callerLibrary: callerLibrary,
    );
    if (method != null) {
      return method;
    }
    if (_hasNoSuchMethodForwarder(identifier, callerLibrary)) {
      return _methodTearOff(identifier, callerLibrary);
    }
    var parent = superclass;
    while (parent is TypedInstance) {
      parent = parent.superclass;
    }
    if (parent != null && runtime != null) {
      return parent.$getProperty(runtime, identifier);
    }
    return switch (identifier) {
      'hashCode' => $int(identityHashCode(dispatchRoot)),
      '==' ||
      '!=' ||
      'toString' ||
      'noSuchMethod' => _methodTearOff(identifier, callerLibrary),
      _ => _noSuchMethod(
        languageInvocation(
          Invocation.getter(
            guestMemberSymbol(identifier, callerLibrary, runtime: runtime),
          ),
        ),
        runtime,
      ),
    };
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) =>
      setProperty(identifier, value, runtime: runtime);

  void setProperty(
    String identifier,
    $Value? value, {
    String callerLibrary = '',
    Runtime? runtime,
  }) {
    final setter = resolve(
      TypedMemberKind.setter,
      identifier,
      callerLibrary: callerLibrary,
    );
    if (setter != null) {
      setter.invokeClosure(1, value, null, runtime: runtime);
      return;
    }
    var parent = superclass;
    while (parent is TypedInstance) {
      parent = parent.superclass;
    }
    if (parent != null && runtime != null) {
      parent.$setProperty(runtime, identifier, value ?? const $null());
      return;
    }
    _noSuchMethod(
      languageInvocation(
        Invocation.setter(
          guestMemberSymbol('$identifier=', callerLibrary, runtime: runtime),
          value,
        ),
      ),
      runtime,
    );
  }

  @override
  int $getRuntimeType(Runtime runtime) {
    final root = dispatchRoot;
    if (identical(_cachedTypeRuntime, runtime) &&
        identical(_cachedTypeRoot, root)) {
      return _cachedTypeId;
    }
    final origin = root.runtime;
    final typeId =
        root.runtimeTypeId ??
        (origin ?? runtime).lookupType(
          BridgeTypeSpec(root.descriptor.library, root.descriptor.name),
        );
    final resolved = origin == null
        ? typeId
        : runtime.importRuntimeType(origin, typeId);
    _cachedTypeRuntime = runtime;
    _cachedTypeRoot = root;
    _cachedTypeId = resolved;
    return resolved;
  }

  $Bridge? get bridge {
    var parent = superclass;
    while (parent is TypedInstance) {
      parent = parent.superclass;
    }
    return parent is BridgeSuperShim ? parent.bridge : null;
  }

  @override
  Object get $value =>
      bridge ?? (throw UnsupportedError('Typed instances have no host value'));

  @override
  Object get $reified => $value;
}

/// A method without a concrete body retains its source call shape for dispatch.
final class TypedMethodTearOff extends $Function {
  TypedMethodTearOff(this.receiver, this.name, this.callerLibrary)
    : super(
        (runtime, target, r, s, c) => receiver.invoke(
          name,
          TypedInterop.callableCount(c),
          r,
          TypedInterop.callableRest(s, c),
          callerLibrary: callerLibrary,
          runtime: runtime,
        ),
      );

  final TypedInstance receiver;
  final String name;
  final String callerLibrary;

  @override
  bool operator ==(Object other) =>
      other is TypedMethodTearOff &&
      identical(receiver.dispatchRoot, other.receiver.dispatchRoot) &&
      name == other.name &&
      (!name.startsWith('_') || callerLibrary == other.callerLibrary);

  @override
  int get hashCode => Object.hash(
    identityHashCode(receiver.dispatchRoot),
    name,
    name.startsWith('_') ? callerLibrary : null,
  );

  $Value? invoke(
    int positionalCount,
    Object? first,
    Object? rest, {
    List<String> namedNames = const [],
    List<int> typeArguments = const [],
    Runtime? runtime,
  }) => receiver.invoke(
    name,
    positionalCount,
    first,
    rest,
    namedNames: namedNames,
    typeArguments: typeArguments,
    callerLibrary: callerLibrary,
    runtime: runtime,
  );
}

/// A resolved member also serves as an explicit bound method bridge adapter.
final class TypedMember extends EvalFunction {
  @override
  bool operator ==(Object other) =>
      (other is TypedMember &&
          identical(receiver.dispatchRoot, other.receiver.dispatchRoot) &&
          functionId == other.functionId) ||
      (other is TypedClosure &&
          other.descriptor.boundReceiver &&
          functionId == other.descriptor.functionId &&
          identical(
            receiver.dispatchRoot,
            tearOffReceiverIdentity(other.captures.single),
          ));

  @override
  int get hashCode =>
      Object.hash(identityHashCode(receiver.dispatchRoot), functionId);

  TypedMember(this.receiver, this.functionId)
    : function = receiver.program.functions[functionId];

  final TypedInstance receiver;
  final int functionId;
  final TypedFunction function;
  late final TypedClosure? boundClosure = _bindClosure();

  bool accepts(int positionalCount, Iterable<String> namedNames) =>
      boundClosure?.descriptor.accepts(positionalCount, namedNames) ??
      namedNames.isEmpty;

  bool acceptsTypeArguments(List<int> typeArguments) =>
      boundClosure?.acceptsTypeArguments(typeArguments) ??
      typeArguments.isEmpty;

  bool acceptsArgumentTypes(List<int> types) {
    final parameters = boundClosure?.descriptor.parameterTypeIds;
    if (parameters == null || types.length != parameters.length) return false;
    for (var i = 0; i < types.length; i++) {
      if (parameters[i] >= 0 && types[i] != parameters[i]) return false;
    }
    return true;
  }

  void checkExactArguments(
    int count,
    Object? first,
    Object? rest,
    Runtime? runtime, [
    List<int> typeArguments = const [],
  ]) {
    boundClosure?.checkExactArguments(
      count,
      first,
      rest,
      runtime,
      typeArguments,
    );
  }

  void checkExactArgumentsSlice(
    List<Object?> stack,
    int argBase,
    int count,
    Runtime? runtime, [
    List<int> typeArguments = const [],
  ]) {
    boundClosure?.checkExactArgumentsSlice(
      stack,
      argBase,
      count,
      runtime,
      typeArguments,
    );
  }

  TypedClosure? _bindClosure() {
    final descriptor = receiver.program.boundReceiverDescriptor(functionId);
    if (descriptor == null) return null;
    return TypedClosure.bind(
      receiver.program,
      descriptor,
      receiver,
      runtime: receiver.runtime,
      runtimeTypeId:
          receiver.dispatchRoot.descriptor.methodRuntimeTypes[functionId],
    );
  }

  $Value? invokeClosure(
    int positionalCount,
    Object? first,
    Object? rest, {
    List<String> namedNames = const [],
    List<int> typeArguments = const [],
    Runtime? runtime,
    bool trusted = false,
  }) {
    final closure = boundClosure;
    if (closure != null) {
      return closure.invoke(
        positionalCount,
        first,
        rest,
        namedNames: namedNames,
        typeArguments: typeArguments,
        runtime: runtime,
        trusted: trusted,
      );
    }
    if (namedNames.isNotEmpty) {
      throw UnsupportedError('Method has no named argument metadata');
    }
    return invoke(positionalCount, first, rest, runtime: runtime);
  }

  $Value? invokeBridgeArguments(List<$Value?> arguments, {Runtime? runtime}) {
    final closure = boundClosure;
    if (closure != null && runtime != null) {
      List<$Value?>? imported;
      for (var i = 0; i < arguments.length; i++) {
        final argument = _importBridgeArgument(
          arguments[i],
          i,
          closure,
          runtime,
        );
        if (!identical(argument, arguments[i])) {
          (imported ??= List.of(arguments))[i] = argument;
        }
      }
      arguments = imported ?? arguments;
    }
    final (first, rest) = TypedInterop.splitVector(arguments);
    if (closure == null ||
        arguments.length != closure.descriptor.argumentCount) {
      return invokeClosure(arguments.length, first, rest, runtime: runtime);
    }
    // The vector is in declaration order, so its named tail already matches
    // the descriptor's names.
    return closure.invoke(
      closure.descriptor.positionalCount,
      first,
      rest,
      namedNames: closure.descriptor.namedNames,
      runtime: runtime,
    );
  }

  $Value? _importBridgeArgument(
    $Value? argument,
    int index,
    TypedClosure closure,
    Runtime runtime,
  ) {
    if (argument is! $Function &&
        argument is! $Closure &&
        argument is! $Iterable) {
      return argument;
    }
    final parameters = closure.descriptor.parameterTypeIds;
    if (index >= parameters.length || parameters[index] < 0) return argument;
    final type = runtime.resolveTypedEnvironmentType(
      parameters[index],
      actualOwnerType: receiver.$getRuntimeType(runtime),
      callableTypeArguments: closure.definingTypeArguments,
      typeEnvironment: closure.definingTypeEnvironment,
    );
    if (argument is $Iterable) {
      final descriptor = runtime.descriptorFor(type);
      // Native bridge signatures erase SDK type parameters. A raw iterable
      // can adopt that declaration's contract only with checked element reads.
      if (argument.$getRuntimeType(runtime) ==
              runtime.lookupType(CoreTypes.iterable) &&
          descriptor.length == 3 &&
          descriptor[0] == runtime.lookupType(CoreTypes.iterable)) {
        return $Iterable.wrap(
          argument.$value.map((value) {
            runtime.assertTypedTypeArgument(value, type, 0);
            return value;
          }),
          runtimeTypeId: type,
          runtime: runtime,
        );
      }
      return argument;
    }
    // Generated bridge callbacks have no structural signature. Import them
    // using the same checked positional adapter as typed export callbacks.
    return runtime.isSupportedTypedFunctionAdapterDescriptor(type)
        ? TypedCheckedFunction(runtime, type, argument as EvalFunction)
        : argument;
  }

  $Value? invoke(int count, Object? first, Object? rest, {Runtime? runtime}) {
    final result = TypedMachine.runRaw(
      receiver.program,
      entryFunction: functionId,
      objectArguments: [receiver, ...TypedInterop.argList(count, first, rest)],
      runtime: receiver.runtime ?? runtime,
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
  ) => invokeClosure(
    TypedInterop.callableCount(c),
    r,
    TypedInterop.callableRest(s, c),
    runtime: runtime,
  );

  @override
  int $getRuntimeType(Runtime runtime) {
    return boundClosure?.$getRuntimeType(runtime) ??
        runtime.lookupType(CoreTypes.function);
  }
}
