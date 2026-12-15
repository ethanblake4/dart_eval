import 'package:analyzer/dart/ast/ast.dart';
import 'package:control_flow_graph/control_flow_graph.dart' show Assign, SSA;
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'deferred.dart';
import 'package:dart_eval/src/eval/compiler/builtins.dart';
import 'package:dart_eval/src/eval/compiler/helpers/argument_list.dart';
import 'package:dart_eval/src/eval/compiler/helpers/const.dart';
import 'package:dart_eval/src/eval/compiler/member/call_signature.dart';
import 'package:dart_eval/src/eval/compiler/member/member.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/variable.dart';
import 'package:dart_eval/src/eval/ir/bridge.dart';
import 'package:dart_eval/src/eval/ir/closures.dart';
import 'package:dart_eval/src/eval/ir/collection.dart';
import 'package:dart_eval/src/eval/ir/flow.dart';
import 'package:dart_eval/src/eval/ir/logic.dart' as logic;
import 'package:dart_eval/src/eval/ir/numeric.dart' show ParseNumber;
import 'package:dart_eval/src/eval/ir/objects.dart';
import 'package:dart_eval/src/eval/ir/representation.dart'
    show MachineRepresentation;
import 'package:dart_eval/src/eval/ir/types.dart';
import '../values/abi.dart';
import 'binder.dart';
import 'resolver.dart';
import 'intrinsics.dart' show prepareStringBufferValue;
import 'bound_call.dart';
import '../variable/value_facts.dart';
import '../helpers/type_check.dart';

/// Who supplies omitted arguments and how supplied arguments reach the callee.
enum BindingPolicy {
  callerFillsDefaults,
  calleeBinds,
  bridgeVector,
  untypedLegacy,
}

/// What is called — the resolver's output: a value holding only the
/// information resolution established (offsets, resolved members,
/// receivers). [emit] produces the IR ops and the result value; binding
/// runs before it, so `emit` never does member lookup. [signature] is
/// statically known on most targets and `null` for dynamic ones.
sealed class CallTarget {
  const CallTarget();

  CallSignature? get signature;

  BindingPolicy get policy => switch (this) {
    StaticCall(:final externalIndex) when externalIndex != null =>
      BindingPolicy.bridgeVector,
    StaticCall() => BindingPolicy.callerFillsDefaults,
    ConstructorCall(:final externalIndex) when externalIndex != null =>
      BindingPolicy.bridgeVector,
    ConstructorCall() => BindingPolicy.callerFillsDefaults,
    BridgeCall() => BindingPolicy.bridgeVector,
    VirtualCall() ||
    ClosureCall() ||
    DynamicCall() ||
    MemberValueCall() ||
    NoSuchMethodCall() => BindingPolicy.calleeBinds,
    EqualityCall() => BindingPolicy.untypedLegacy,
  };

  /// The callee's declared machine layout when this target has a fixed body.
  /// Dynamic and virtual calls expose a boxed invocation boundary instead.
  CallableAbi? declaredAbi(CompilerContext ctx) => null;

  Variable emit(CompilerContext ctx, BoundCall call);
}

/// A compile-time-known function body: top-level functions, static
/// methods, extension members (receiver as argument 0), devirtualized
/// methods, and super methods.
final class StaticCall extends CallTarget {
  const StaticCall(
    this.offset, {
    this.member,
    this.receiver,
    this.ownerLink,
    this.typeEnvironmentReceiver,
    this.typeArgumentPrefix = const [],
    CallSignature? signature,
    this.declaringLink,
    this.externalIndex,
    this.sourceDeclaration,
    this.bridgeFunction,
  }) : _signature = signature;

  /// The resolved call offset; null only when [externalIndex] is set —
  /// bridge members call through `bridgeStaticFunctionIndices`.
  final DeferredOrOffset? offset;

  /// A host-side function: emits `InvokeExternal` rather than `Call`.
  final int? externalIndex;
  final Member? member;

  /// The resolved source declaration, retained for its declared ABI.
  final Declaration? sourceDeclaration;
  final BridgeFunctionDef? bridgeFunction;

  /// For devirtualized methods: the chain link declaring the
  /// implementation — used to bind the implementation's signature
  /// (defaults, context types) rather than the interface's.
  final TypeRef? declaringLink;

  /// An instance receiver prepended to the argument vector (super calls
  /// and devirtualized methods).
  final Variable? receiver;

  /// For devirtualized calls whose body uses `super`: the receiver link
  /// [StaticCall.emit] positions at the declaring owner — `(from, owner)`
  /// chain links — emitted as `LoadSuper` hops at emission time.
  final (TypeRef from, TypeRef owner)? ownerLink;

  /// A boxed receiver carried for runtime generic checks.
  final Variable? typeEnvironmentReceiver;

  /// Callable owner bindings that precede a method's own type arguments.
  final List<int> typeArgumentPrefix;

  final CallSignature? _signature;

  @override
  CallSignature? get signature => _signature ?? member?.signature;

  @override
  CallableAbi? declaredAbi(CompilerContext ctx) {
    // Call-site type substitution may narrow the language result, but the
    // representation comes from the callee's declared machine layout.
    if (member != null) return CallableAbi.of(member!);
    if (sourceDeclaration is FunctionDeclaration) {
      return CallableAbi.ofFunction(
        ctx,
        offset!.file!,
        sourceDeclaration! as FunctionDeclaration,
      );
    }
    return null;
  }

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    final s = ctx.svar('method_result');
    final resultRep = declaredAbi(ctx)?.result ?? ValueRep.boxed;
    final index = externalIndex;
    if (index != null) {
      if (call.positional.length == 1 &&
          call.named.isEmpty &&
          member is BridgeMember &&
          member!.name.name == 'parse' &&
          member!.owner is TypeDeclMemberOwner) {
        final decl = (member!.owner as TypeDeclMemberOwner).decl;
        final arg = call.positional.single;
        if (decl.libraryUri == 'dart:core' &&
            arg.type.isAssignableTo(
              ctx,
              CoreTypes.string.ref(ctx),
              forceAllowDynamic: false,
            )) {
          if (decl.name == 'int') {
            final src = arg.unboxIfNeeded(ctx, false);
            ctx.pushOp(
              ParseNumber(s, src.ssa, MachineRepresentation.integer),
            );
            return Variable.of(ctx, s, call.returnType, rep: ValueRep.int);
          } else if (decl.name == 'double') {
            final src = arg.unboxIfNeeded(ctx, false);
            ctx.pushOp(
              ParseNumber(s, src.ssa, MachineRepresentation.doublePrecision),
            );
            return Variable.of(ctx, s, call.returnType, rep: ValueRep.double);
          }
        }
      }
      ctx.pushOp(
        InvokeExternal(
          s,
          index,
          call.vector(),
          returnTypeId: ctx.runtimeTypes.idOf(call.returnType),
        ),
      );
      return Variable.of(ctx, s, call.returnType, rep: resultRep);
    }
    _checkImplementationArguments(ctx, call);
    final link = ownerLink;
    final ownerNeedsTypeEnvironment =
        member?.declaringDecl?.typeParameters.isNotEmpty ?? true;
    ctx.pushOp(
      Call(
        offset!,
        [
          if (receiver != null)
            link != null
                ? ownerLinkSsa(ctx, receiver!.ssa, link.$1, link.$2)
                : receiver!.ssa,
          ...call.vector(),
        ],
        result: s,
        typeArguments: typeArgumentPrefix.isEmpty
            ? call.runtimeTypeArguments
            : [...typeArgumentPrefix, ...call.runtimeTypeArguments],
        typeEnvironmentReceiver: ownerNeedsTypeEnvironment
            ? typeEnvironmentReceiver?.boxIfNeeded(ctx).ssa
            : null,
      ),
    );
    final result = Variable.of(ctx, s, call.returnType, rep: resultRep);
    if (receiver != null &&
        member != null &&
        ctx.memberLookup.methodResultNeedsCovariantCheck(member!)) {
      compileTypeAssertion(ctx, result.boxIfNeeded(ctx), call.returnType);
    }
    return result;
  }

  // Direct calls bypass dynamic dispatch's argument checks. An inherited
  // implementation can accept less than the interface used to bind the call.
  void _checkImplementationArguments(CompilerContext ctx, BoundCall call) {
    final implementation = member?.signature;
    if (receiver == null || implementation == null || _signature == null) {
      return;
    }
    final substitution = implementation.substitutionFor(call.typeArguments);
    final interfaceSubstitution = _signature.substitutionFor(
      call.typeArguments,
    );
    void check(Variable value, TypeRef type, TypeRef interfaceType) {
      final expected = type.substituteTypeParameters(substitution);
      if (expected ==
              interfaceType.substituteTypeParameters(interfaceSubstitution) ||
          expected.requiresTypeEnvironment ||
          value.type.isAssignableTo(ctx, expected, forceAllowDynamic: false)) {
        return;
      }
      ctx.pushOp(
        AssertType(value.boxIfNeeded(ctx).ssa, ctx.runtimeTypes.idOf(expected)),
      );
    }

    for (var i = 0; i < call.positional.length; i++) {
      check(
        call.positional[i],
        implementation.positional[i].type,
        _signature.positional[i].type,
      );
    }
    for (final (name, value) in call.named) {
      final parameter = implementation.named.firstWhere((p) => p.name == name);
      final interfaceParameter = _signature.named.firstWhere(
        (p) => p.name == name,
      );
      check(value, parameter.type, interfaceParameter.type);
    }
  }
}

/// A function-typed value invoked dynamically — `f(args)`, `x.call(args)`.
/// When the exact function is statically known ([known]), a direct `Call`
/// replaces the `InvokeClosure`.
final class ClosureCall extends CallTarget {
  const ClosureCall({this.callee, this.known});

  /// The callee value; null when [known] dispatches statically.
  final Variable? callee;

  /// A statically known target — `getDirectCall` on a
  /// reference-typed callee.
  final StaticCall? known;

  /// The known target's signature, else the callee's own callable
  /// signature (a tear-off's `methodSignature`).
  @override
  CallSignature? get signature => known?.signature ?? callee?.methodSignature;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    if (known != null) {
      return known!.emit(ctx, call);
    }
    final target = ctx.svar('closure_result');
    // Prefer the callee snapshotted at bind time — the binder copies it
    // before the arguments evaluate; the path below remains for bound
    // calls built outside [ArgumentBinder.bindSuppliedOnly]. The callee
    // sits in object position at the call boundary: boxing in place
    // would double-define the SSA, so unboxed values box into a fresh
    // slot.
    final closure =
        call.callee ??
        () {
          final boxed = callee!.boxed ? callee! : callee!.boxIntoFreshSlot(ctx);
          return Variable.ssa(
            ctx,
            Assign(ctx.svar('closure_target'), boxed.ssa),
            boxed.type,
            rep: boxed.rep,
          );
        }();
    ctx.pushOp(
      InvokeClosure(
        target,
        closure.ssa,
        [for (final arg in call.positional) arg.ssa],
        {for (final entry in call.named) entry.$1: entry.$2.ssa},
        typeArguments: call.runtimeTypeArguments,
        trusted: call.trusted,
      ),
    );
    return Variable.of(ctx, target, call.returnType, rep: ValueRep.boxed);
  }
}

/// `new`/`const` object construction, dot shorthands, type-alias
/// construction, super-constructor calls, and enum constants.
final class ConstructorCall extends CallTarget {
  const ConstructorCall({
    required this.staticType,
    this.instantiatedType,
    this.name = '',
    this.offset,
    this.constructor,
    this.isConst = false,
    this.externalIndex,
    this.classBridge,
    this.implicitDefault = false,
    this.leadingArguments,
    this.subclass,
    this.signature,
    this.bridgeFunction,
  });

  /// The declaring class.
  final TypeRef staticType;

  /// The applied type arguments delivered to the callee.
  /// Resolved before binding when known, otherwise supplied by BoundCall.
  final TypeRef? instantiatedType;

  /// Constructor name (`''` for the unnamed/default constructor).
  final String name;

  /// The resolved call offset for non-bridge constructors.
  final DeferredOrOffset? offset;
  final ConstructorDeclaration? constructor;
  final bool isConst;

  /// Bridge constructors call the host: [externalIndex] is the
  /// `bridgeStaticFunctionIndices` entry; a non-`wrap` [classBridge]
  /// instantiates through `BridgeInstantiate`.
  final int? externalIndex;
  final BridgeClassDef? classBridge;
  final BridgeFunctionDef? bridgeFunction;

  /// A class with no declared constructors gets a synthesized `Name.` body
  /// taking only the runtime-type argument.
  final bool implicitDefault;

  /// Arguments supplied by the caller before declared parameters, such as
  /// an enum constant's index and name.
  final List<SSA>? leadingArguments;

  /// A super call connects its new instance to this already allocated child.
  final SSA? subclass;

  bool get _isFactory => constructor?.factoryKeyword != null;

  @override
  final CallSignature? signature;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    var instantiatedType = this.instantiatedType;
    // Explicit variance permits argument inference to refine a contextual
    // application. Legacy applications already carry their enclosing bindings.
    final refineArguments =
        constructor != null &&
        (nominalDeclOf(instantiatedType ?? staticType)?.typeParameters.any(
              (parameter) => parameter.hasExplicitVariance,
            ) ??
            false);
    if (refineArguments ||
        instantiatedType == null ||
        instantiatedType.hasSchemaHoles) {
      instantiatedType = call.returnType;
    }
    if (instantiatedType is InterfaceTypeRef &&
        instantiatedType.arguments.isEmpty &&
        instantiatedType.decl.typeParameters.isNotEmpty) {
      instantiatedType = instantiatedType.copyWith(
        arguments: instantiatedType.decl.defaultTypeArguments,
      );
    }
    var result = ctx.svar('instance');
    if (externalIndex != null) {
      if (staticType.isSpec(CoreTypes.stringBuffer) &&
          name.isEmpty &&
          call.positional.isEmpty &&
          call.named.isEmpty) {
        ctx.pushOp(BufferNew(result));
      } else {
        var arguments = call.vector();
        if (staticType.isSpec(CoreTypes.stringBuffer) &&
            name.isEmpty &&
            call.positional.isNotEmpty) {
          final value = call.positional.first;
          final prepared = prepareStringBufferValue(ctx, value);
          if (!identical(prepared, value)) {
            arguments = [...arguments];
            arguments[0] = prepared.boxIfNeeded(ctx).ssa;
          }
        }
        if (classBridge is BridgeClassDef) {
          final subclass = BuiltinValue().push(ctx);
          ctx.pushOp(
            BridgeInstantiate(
              result,
              externalIndex!,
              subclass.ssa,
              arguments,
              // The attached type carries the invocation's generic arguments for
              // wrappers and native superclass bridges alike.
              runtimeTypeId: ctx.runtimeTypes.idOf(
                instantiatedType is InterfaceTypeRef
                    ? instantiatedType
                    : staticType,
              ),
            ),
          );
        } else {
          ctx.pushOp(InvokeExternal(result, externalIndex!, arguments));
        }
      }
    } else {
      final callArguments = <SSA>[
        // Generative enum constructors carry the constant's index and name.
        if (leadingArguments != null)
          ...leadingArguments!
        else if (constructor != null &&
            !_isFactory &&
            constructor!.parent?.parent is EnumDeclaration) ...[
          BuiltinValue().push(ctx).ssa,
          BuiltinValue().push(ctx).ssa,
        ],
        if (!implicitDefault) ...call.vector(),
        // Generative constructors take a hidden trailing runtime-type arg;
        // the implicit default's synthesized body takes it as its only arg.
        if (implicitDefault || (constructor != null && !_isFactory)) ...[
          pushRuntimeTypeId(ctx, instantiatedType),
          subclass ?? BuiltinValue().push(ctx).ssa,
        ],
      ];
      ctx.pushOp(
        Call(
          offset!,
          callArguments,
          result: result,
          // Factories have no receiver, so the class's instantiated type
          // arguments are delivered through the callable-type-argument
          // channel.
          typeArguments: _isFactory
              ? [
                  for (final arg in interfaceArgumentsOf(instantiatedType))
                    ctx.runtimeTypes.idOf(arg),
                ]
              : const [],
        ),
      );
    }
    if (isConst) {
      result = pushInternConst(ctx, result, instantiatedType);
    }
    return Variable.of(
      ctx,
      result,
      instantiatedType,
      rep: ValueRep.boxed,
      facts: ValueFacts(
        // A factory may return any subtype — the result is not exactly the
        // declared class.
        exact: _isFactory ? null : instantiatedType,
        possibleClasses: [instantiatedType],
      ),
    );
  }
}

/// An instance member invoked through the receiver's static type.
/// [member] is the interface member resolution found for [name] — the
/// signature supplied arguments are checked against; the runtime still
/// picks the override.
final class VirtualCall extends CallTarget {
  const VirtualCall({
    required this.receiver,
    required this.name,
    this.member,
    CallSignature? signature,
  }) : _signature = signature;

  final Variable receiver;
  final String name;

  /// The interface member resolved on the receiver's static type — null
  /// only when no declaration could be found (an untyped `noSuchMethod`
  /// dispatch remains possible).
  final Member? member;

  /// A signature merged over several interface candidates — the combined
  /// member signature of a type implementing several interfaces declaring
  /// [name]. Already substituted at the receiver's view.
  final CallSignature? _signature;

  @override
  CallSignature? get signature => _signature ?? member?.signature;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    final result = _emitDynamicCall(ctx, call, receiver, name);
    if (member != null &&
        ctx.memberLookup.methodResultNeedsCovariantCheck(member!)) {
      compileTypeAssertion(ctx, result, call.returnType);
    }
    return result;
  }
}

Variable _emitDynamicCall(
  CompilerContext ctx,
  BoundCall call,
  Variable receiver,
  String name,
) {
  final s = ctx.svar('method_result');
  final arguments = call.vector();
  final values = [...call.positional, for (final entry in call.named) entry.$2];
  ctx.pushOp(
    InvokeDynamic(
      s,
      receiver.boxIfNeeded(ctx).ssa,
      name,
      arguments,
      positionalCount: call.positional.length,
      namedNames: [for (final entry in call.named) entry.$1],
      callerLibrary: ctx.library,
      typeArguments: call.runtimeTypeArguments,
      argumentTypes: values.length == arguments.length
          ? [
              for (final value in values)
                _isGroundNominalType(value.type)
                    ? ctx.runtimeTypes.idOf(value.type)
                    : -1,
            ]
          : const [],
    ),
  );
  return Variable.of(ctx, s, call.returnType, rep: ValueRep.boxed);
}

// Concrete nominal types can be compared with the selected method's declared
// parameter ids. Structural and environment-dependent types keep runtime checks.
bool _isGroundNominalType(TypeRef type) =>
    type is InterfaceTypeRef &&
    !type.isSpec(CoreTypes.dynamic) &&
    !type.isSpec(CoreTypes.voidType) &&
    interfaceArgumentsOf(type).every(_isGroundNominalType);

/// A bridge function, constructor, or member.
final class BridgeCall extends CallTarget {
  const BridgeCall({
    this.receiver,
    this.name = '',
    this.externalIndex,
    this.member,
    CallSignature? signature,
  }) : _signature = signature;

  /// The receiver for an instance bridge member; null for statics.
  final Variable? receiver;
  final String name;

  /// `bridgeStaticFunctionIndices` index for static calls; null emits an
  /// `InvokeDynamic` for an instance member instead.
  final int? externalIndex;

  /// The resolved bridge member, when the call resolved statically.
  final Member? member;
  final CallSignature? _signature;

  @override
  CallSignature? get signature => _signature ?? member?.signature;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    final s = ctx.svar('method_result');
    final index = externalIndex;
    if (index != null) {
      ctx.pushOp(InvokeExternal(s, index, call.vector()));
    } else {
      // Instance bridge members use the legacy padded ABI: named arguments
      // were flattened into the positional vector in declaration order.
      var argsVector = call.vector();
      if (name == 'add' &&
          call.positional.length == 1 &&
          call.named.isEmpty &&
          argsVector.length == 1 &&
          receiver != null &&
          receiver!.type.isSpec(CoreTypes.list)) {
        final typeArgs = interfaceArgumentsOf(receiver!.type);
        final arg = call.positional.single;
        if (typeArgs.isNotEmpty &&
            arg.rep == ValueRep.boxed &&
            !typeArgs.first.nullable &&
            !arg.type.nullable &&
            ((typeArgs.first.isSpec(CoreTypes.int) &&
                    arg.type.isSpec(CoreTypes.int)) ||
                (typeArgs.first.isSpec(CoreTypes.double) &&
                    arg.type.isSpec(CoreTypes.double)))) {
          argsVector = [arg.unboxIfNeeded(ctx, false).boxIfNeeded(ctx).ssa];
        }
      }
      ctx.pushOp(
        InvokeDynamic(
          s,
          receiver!.boxIfNeeded(ctx).ssa,
          name,
          argsVector,
          positionalCount: argsVector.length,
          namedNames: const [],
          callerLibrary: ctx.library,
          typeArguments: call.runtimeTypeArguments,
          returnTypeId: ctx.runtimeTypes.idOf(call.returnType),
        ),
      );
    }
    return Variable.of(ctx, s, call.returnType, rep: ValueRep.boxed);
  }
}

/// The SSA of [receiver]'s inheritance-chain link owned by [owner], emitting
/// a `LoadSuper` hop per level. [from] is the receiver's static type and
/// [owner] a link found on its chain (e.g. via
/// [MemberLookup.implementationOwner]). Method and accessor bodies take
/// `this` as the declaring class's link — the same binding
/// `TypedDispatch.resolve` performs — so direct calls must hand them that
/// link rather than the dispatch root.
SSA ownerLinkSsa(
  CompilerContext ctx,
  SSA receiver,
  TypeRef from,
  TypeRef owner,
) {
  final links = [from, ...ctx.typeSystem.superclassChain(from)];
  var ssa = receiver;
  for (var i = 0; i < links.length; i++) {
    final link = links[i];
    if (link.file == owner.file && link.name == owner.name) return ssa;
    if (i + 1 >= links.length) return receiver; // owner isn't on the chain
    final parent = links[i + 1];
    ssa = Variable.ssa(
      ctx,
      LoadSuper(ctx.svar('super'), ssa),
      parent,
      facts: ValueFacts(possibleClasses: [parent]),
    ).ssa;
  }
  return ssa;
}

/// A `dynamic` receiver: all arguments boxed, tear-offs materialized, no
/// signature.
final class DynamicCall extends CallTarget {
  const DynamicCall({required this.receiver, required this.name});

  final Variable receiver;
  final String name;

  @override
  CallSignature? get signature => null;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) =>
      _emitDynamicCall(ctx, call, receiver, name);
}

/// `==`/`!=` without an applicable extension member.
final class EqualityCall extends CallTarget {
  const EqualityCall({
    required this.left,
    required this.right,
    this.negated = false,
  });

  final Variable left;
  final Variable right;
  final bool negated;

  @override
  CallSignature? get signature => null;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    // Operands arrive materialized (torn off) — the resolver performs the
    // unmaterialized-reference checks first, and `tearOff` keeps the method
    // offset so re-checking here would create a second closure.
    final boxed = Variable.boxUnboxMultiple(ctx, [left, right], true);
    var result = ctx.svar('equals_result');
    ctx.pushOp(DynamicEquals(result, boxed.first.ssa, boxed.last.ssa));
    if (negated) {
      final negated = ctx.svar('not_equal_result');
      ctx.pushOp(logic.LogicalNot(negated, result));
      result = negated;
    }
    final boolType = call.returnType;
    return Variable.of(ctx, result, boolType, rep: unboxedRepOf(boolType));
  }
}

/// Calling the *value* held by a field, getter, or record field: read the
/// member, then invoke the result as a closure.
final class MemberValueCall extends CallTarget {
  const MemberValueCall({required this.read, this.valueType});

  /// Reads the member value (a getter invocation or field load).
  final Variable Function(CompilerContext ctx) read;

  /// The declared member type, available before its value is read.
  final TypeRef? valueType;

  @override
  CallSignature? get signature => null;

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    final callee = read(ctx);
    final result = ClosureCall(callee: callee).emit(ctx, call);
    // Binding already instantiated a declared generic function signature.
    if (valueType case FunctionTypeRef(
      :final signature,
    ) when signature.typeParameters.isNotEmpty) {
      return result;
    }
    // The bound call was computed without knowing the callee; the freshly
    // read value may carry callable metadata that refines the result type.
    final refined = callResultType(
      ctx,
      callee: callee,
      dispatch: null,
      argTypes: [for (final arg in call.positional) arg.type],
      namedArgTypes: {for (final entry in call.named) entry.$1: entry.$2.type},
    );
    return refined == null ? result : result.copyWith(type: refined);
  }
}

/// A missing `super` member or a checked abstract-member forwarder — builds
/// the corresponding invocation and dispatches to `noSuchMethod` on `this`.
final class NoSuchMethodCall extends CallTarget {
  const NoSuchMethodCall({
    required this.name,
    this.getterShaped = false,
    this.restricted = false,
    this.receiver,
  });

  final String name;
  final bool getterShaped;
  final bool restricted;
  final Variable? receiver;

  @override
  CallSignature? get signature => null;

  Variable _dispatchInvocation(CompilerContext ctx, Variable invocation) {
    final receiver = this.receiver ?? ctx.lookupLocal('#this')!;
    if (restricted) {
      final core =
          ctx.bridgeStaticFunctionIndices[ctx.libraryMap['dart:core']!]!;
      final error = Variable.ssa(
        ctx,
        InvokeExternal(
          ctx.svar('noSuchMethodError'),
          core['NoSuchMethodError.withInvocation']!,
          [receiver.boxIfNeeded(ctx).ssa, invocation.ssa],
        ),
        CoreTypes.noSuchMethodError.ref(ctx),
      );
      final result = Variable.never(ctx);
      ctx.pushOp(Throw(error.ssa));
      return result;
    }
    return CallResolver(
      ctx,
    ).invokeOperator(receiver, 'noSuchMethod', [invocation]).result;
  }

  Variable _createInvocation(
    CompilerContext ctx,
    InvocationKind kind,
    String member,
    List<Variable> values,
  ) {
    final payload = Variable.ssa(
      ctx,
      NewList(ctx.svar('invocation_payload')),
      CoreTypes.list.ref(ctx),
      rep: ValueRep.nativeList,
    );
    for (final value in values) {
      ctx.pushOp(ListAppend(payload.ssa, value.ssa));
    }
    return Variable.ssa(
      ctx,
      CreateInvocation(
        ctx.svar('inv'),
        kind,
        BuiltinValue(stringval: member).push(ctx).ssa,
        BuiltinValue(stringval: ctx.libraryUri(ctx.library)).push(ctx).ssa,
        payload.ssa,
      ),
      CoreTypes.invocation.ref(ctx),
    );
  }

  /// The `Invocation.getter` + `noSuchMethod` read producing the callable
  /// member value — evaluated before argument binding on the getter-shaped
  /// `super.m(...)` path.
  Variable emitGetterValue(CompilerContext ctx) {
    final invocation = _createInvocation(ctx, InvocationKind.getter, name, []);
    return _dispatchInvocation(ctx, invocation);
  }

  /// A missing superclass setter dispatches on `this`, preserving the
  /// setter-shaped invocation and the original assigned value.
  void emitSetter(CompilerContext ctx, Variable value) {
    final invocation = _createInvocation(ctx, InvocationKind.setter, '$name=', [
      value.boxIfNeeded(ctx),
    ]);
    _dispatchInvocation(ctx, invocation);
  }

  @override
  Variable emit(CompilerContext ctx, BoundCall call) {
    // An abstract getter produces a getter-shaped Invocation; the fetched
    // value is then invoked as a closure.
    if (getterShaped) {
      final getterValue = emitGetterValue(ctx);
      final result = ClosureCall(callee: getterValue).emit(ctx, call);
      final refined = callResultType(
        ctx,
        callee: getterValue,
        dispatch: null,
        argTypes: [for (final arg in call.positional) arg.type],
        namedArgTypes: {
          for (final entry in call.named) entry.$1: entry.$2.type,
        },
      );
      return refined == null ? result : result.copyWith(type: refined);
    }

    final listType = CoreTypes.list
        .ref(ctx)
        .copyWith(arguments: [CoreTypes.dynamic.ref(ctx)]);
    final list = Variable.ssa(
      ctx,
      NewList(ctx.svar('list')),
      listType,
      rep: ValueRep.nativeList,
    );
    for (final arg in call.positional) {
      ctx.pushOp(ListAppend(list.ssa, arg.boxIfNeeded(ctx).ssa));
    }
    final types = Variable.ssa(
      ctx,
      NewList(ctx.svar('invocation_types')),
      CoreTypes.list.ref(ctx).copyWith(arguments: [CoreTypes.type.ref(ctx)]),
      rep: ValueRep.nativeList,
    );
    for (final typeId in call.runtimeTypeArguments) {
      final type = Variable.ssa(
        ctx,
        LoadTypeParameter(ctx.svar('invocation_type'), typeId),
        CoreTypes.type.ref(ctx),
      );
      ctx.pushOp(ListAppend(types.ssa, type.ssa));
    }
    final mapType = CoreTypes.map
        .ref(ctx)
        .copyWith(
          arguments: [CoreTypes.string.ref(ctx), CoreTypes.dynamic.ref(ctx)],
        );
    final map = Variable.ssa(
      ctx,
      NewMap(ctx.svar('map')),
      mapType,
      rep: ValueRep.nativeMap,
    );
    for (final entry in call.named) {
      ctx.pushOp(
        MapSet(
          map.ssa,
          BuiltinValue(stringval: entry.$1).push(ctx).boxIfNeeded(ctx).ssa,
          entry.$2.boxIfNeeded(ctx).ssa,
        ),
      );
    }
    final invocation = _createInvocation(ctx, InvocationKind.method, name, [
      list,
      map,
      types,
    ]);
    return _dispatchInvocation(ctx, invocation);
  }
}
