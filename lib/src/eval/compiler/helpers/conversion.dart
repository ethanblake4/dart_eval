import 'package:analyzer/dart/ast/ast.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/compiler/backend/representation.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'type_check.dart';
import 'package:dart_eval/src/eval/compiler/errors.dart';
import 'package:dart_eval/src/eval/compiler/macros/branch.dart';
import 'package:dart_eval/src/eval/compiler/statement/statement.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/variable.dart';
import 'package:dart_eval/src/eval/ir/logic.dart' as logic;
import 'package:dart_eval/src/eval/ir/memory.dart';
import 'package:dart_eval/src/eval/ir/numeric.dart';
import 'package:dart_eval/src/eval/ir/types.dart';
import '../values/abi.dart';
import '../invocation/accessors.dart';
import 'tearoff.dart';

/// Converts a field/variable initializer value for a slot of type [target].
/// Rejects statically-invalid initializers and emits the `int → double`
/// widening when required. Runtime checks are emitted except against
/// function-typed targets, where an [AssertType] can't validate an
/// implicitly-instantiated generic tear-off.
Variable convertInitializer(
  CompilerContext ctx,
  Variable value,
  TypeRef target, {
  AstNode? source,
  String? description,
}) {
  final conversion = value.type.assignmentConversionTo(ctx, target);
  switch (conversion) {
    case AssignmentConversion.invalid:
      return _instantiateGenericFunction(ctx, value, target) ??
          _implicitCallTearOff(ctx, value, target, source) ??
          (throw CompileError(
            description ?? 'Cannot assign ${value.type} to $target',
            source,
          ));
    case AssignmentConversion.intToDouble:
      return convertForAssignment(
        ctx,
        value,
        target,
        representation: Abi.storageSlot(target).bank,
        source: source,
      );
    case AssignmentConversion.none:
      return value;
    case AssignmentConversion.runtimeCheck:
      return target is FunctionTypeRef
          ? value
          : convertForAssignment(
              ctx,
              value,
              target,
              representation: Abi.storageSlot(target).bank,
              source: source,
            );
  }
}

/// Instantiation-to-context: a generic function value flowing into a
/// non-generic function slot unifies its parameters against the target
/// signature — `f<T>` assigned to `void Function(num)` becomes `f<num>`.
Variable? _instantiateGenericFunction(
  CompilerContext ctx,
  Variable value,
  TypeRef target,
) {
  final type = value.type;
  if (type is! FunctionTypeRef ||
      type.nullable ||
      type.signature.typeParameters.isEmpty) {
    return null;
  }
  final effectiveTarget = target.isTypeParameter
      ? ((target as TypeParameterTypeRef).parameter.bound ??
            CoreTypes.dynamic.ref(ctx))
      : target;
  if (effectiveTarget is! FunctionTypeRef ||
      effectiveTarget.signature.typeParameters.isNotEmpty) {
    return null;
  }
  final instantiated = instantiateRuntimeCallable(
    ctx,
    value,
    boundContext: effectiveTarget,
  );
  return identical(instantiated, value) ? null : instantiated;
}

/// The implicit `.call` tear-off: assigning a value of a class that declares
/// `call` into a function-typed slot produces a bound `value.call` closure
/// rather than storing the object. `is`/`as` checks are unaffected — the
/// object itself is still not a `Function`.
Variable? _implicitCallTearOff(
  CompilerContext ctx,
  Variable value,
  TypeRef target,
  AstNode? source, [
  TypeRef? boundContext,
]) {
  if (value.type.nullable) return null;
  // Type parameters coerce against their bound (`context<void Function()>(x)`
  // passes `T` as the target).
  var effectiveTarget = target.isTypeParameter
      ? ((target as TypeParameterTypeRef).parameter.bound ??
            CoreTypes.dynamic.ref(ctx))
      : target;
  // A `FutureOr<S>` slot accepts the non-Future member by `.call` tear-off —
  // `S` is the function-typed branch when the union names one.
  if (effectiveTarget is InterfaceTypeRef &&
      effectiveTarget.decl.isSpec(AsyncTypes.futureOr)) {
    final s = interfaceArgumentsOf(effectiveTarget).isEmpty
        ? CoreTypes.dynamic.ref(ctx)
        : interfaceArgumentsOf(effectiveTarget).first;
    effectiveTarget = s;
  }
  if (!effectiveTarget.isFunctionLike) {
    return null;
  }
  try {
    final context = boundContext ?? effectiveTarget;
    var tearOff = GetTarget.read(
      ctx,
      value,
      'call',
      source: source,
      boundContext: context,
    );
    // Known method reads may already have instantiated the tear-off.
    tearOff = _instantiateGenericFunction(ctx, tearOff, context) ?? tearOff;
    if (tearOff.type.isAssignableTo(
      ctx,
      context.hasSchemaHoles ? context : effectiveTarget,
      forceAllowDynamic: false,
    )) {
      return tearOff;
    }
  } on CompileError {
    return null;
  }
  return null;
}

/// Converts [value] for a write or call boundary with Dart assignment rules.
/// Runtime checks stay explicit in IR and therefore cannot disappear merely
/// because the destination is never read.
Variable convertForAssignment(
  CompilerContext ctx,
  Variable value,
  TypeRef target, {
  MachineRepresentation? representation,
  TypeRef? boundContext,
  AstNode? source,
  String? description,
}) {
  final conversion = value.type.assignmentConversionTo(ctx, target);
  // A target still carrying call-site inference placeholders can't reject
  // the value — the value constrains the placeholder instead (e.g. a
  // `yield` inside an `expand` callback whose `S` hasn't bound yet).
  if (conversion == AssignmentConversion.invalid &&
      target.hasInferenceVariables) {
    return _implicitCallTearOff(ctx, value, target, source, boundContext) ??
        value;
  }
  // int → double only applies to integer literals and compile-time constant
  // int expressions — never to an int-typed variable (which is a CE in Dart).
  if (conversion == AssignmentConversion.invalid ||
      (conversion == AssignmentConversion.intToDouble && !value.isConstInt)) {
    return _instantiateGenericFunction(ctx, value, target) ??
        _implicitCallTearOff(ctx, value, target, source, boundContext) ??
        (throw CompileError(
          description ?? 'Cannot assign ${value.type} to $target',
          source,
        ));
  }

  var converted = value;
  if (conversion == AssignmentConversion.intToDouble) {
    final intVar = converted.unboxIfNeeded(ctx, false);
    var widened = Variable.ssa(
      ctx,
      IntToDouble(ctx.svar('toDouble'), intVar.ssa),
      CoreTypes.double.ref(ctx),
      rep: ValueRep.double,
    );
    if ((representation ?? representationForType(target)) ==
        MachineRepresentation.object) {
      widened = widened.boxIfNeeded(ctx, source);
    }
    return widened;
  }
  if (conversion == AssignmentConversion.runtimeCheck) {
    converted = converted.boxIfNeeded(ctx, source);
    if (target.nullable) {
      macroBranch(
        ctx,
        null,
        condition: (ctx) {
          final isNull = Variable.ssa(
            ctx,
            IsNull(ctx.svar('conversion_null'), converted.ssa),
            CoreTypes.bool.ref(ctx),
            rep: ValueRep.bool,
          );
          return Variable.ssa(
            ctx,
            logic.LogicalNot(ctx.svar('conversion_nonnull'), isNull.ssa),
            isNull.type,
          );
        },
        thenBranch: (ctx, _) {
          compileTypeAssertion(ctx, converted, target, source: source);
          return StatementInfo();
        },
      );
    } else {
      compileTypeAssertion(ctx, converted, target, source: source);
    }
  }

  final targetRepresentation = representation ?? representationForType(target);
  final targetRep = repForType(target, targetRepresentation);
  if (conversion == AssignmentConversion.none) {
    // Unbox to the slot's bank, not the value's own natural rep: a
    // dynamic-typed value landing in a String slot must come out in the
    // string bank, not nativeObject.
    converted = targetRep == ValueRep.boxed
        ? converted.boxIfNeeded(ctx, source)
        : converted.boxed
        ? converted.toRep(
            ctx,
            targetRep,
            into: ctx.svar('unboxed'),
            source: source,
          )
        : converted;
    return converted.copyWith(rep: targetRep);
  }
  converted = converted.copyWith(type: target, rep: ValueRep.boxed);
  if (targetRep == ValueRep.boxed) return converted;
  return converted.toRep(
    ctx,
    targetRep,
    into: ctx.svar('unboxed'),
    source: source,
  );
}
