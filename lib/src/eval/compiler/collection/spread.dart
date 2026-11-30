import 'package:analyzer/dart/ast/ast.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'package:dart_eval/src/eval/compiler/errors.dart';
import 'package:dart_eval/src/eval/compiler/expression/expression.dart';
import 'package:dart_eval/src/eval/compiler/helpers/conversion.dart';
import 'package:dart_eval/src/eval/compiler/backend/representation.dart';
import 'package:dart_eval/src/eval/compiler/macros/branch.dart';
import 'package:dart_eval/src/eval/compiler/macros/loop.dart';
import 'package:dart_eval/src/eval/compiler/statement/statement.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/variable.dart';
import 'package:dart_eval/src/eval/ir/collection.dart';
import 'package:dart_eval/src/eval/ir/logic.dart' as logic;
import 'package:dart_eval/src/eval/ir/memory.dart';
import '../values/value_rep.dart';
import '../invocation/accessors.dart';
import '../invocation/resolver.dart';

/// Iterates a spread source once, placing iterator creation inside the null guard.
List<TypeRef> compileCollectionSpread(
  SpreadElement element,
  Variable target,
  CompilerContext ctx, {
  required bool isMap,
  required bool isSet,
  bool box = true,
  Variable? source,
}) {
  final requiredType = (isMap ? CoreTypes.map : CoreTypes.iterable).ref(ctx);
  // The source is an Iterable<E> for both Lists and Sets. Nullable spreads
  // also permit nullable source expressions under their downward context.
  final sourceContext = requiredType
      .copyWith(arguments: interfaceArgumentsOf(target.type))
      .withNullable(element.isNullAware);
  final collection =
      source ?? compileExpression(element.expression, ctx, sourceContext);
  if (element.isNullAware && collection.type.isSpec(CoreTypes.nullType)) {
    return const [];
  }
  final sourceType = collection.type.withNullable(false);
  if (!sourceType.isAssignableTo(ctx, requiredType)) {
    throw CompileError(
      'Cannot spread ${collection.type} into ${target.type}',
      element,
    );
  }
  final sourceView = ctx.typeSystem.asInstanceOf(
    sourceType,
    ctx.types.bySpec(isMap ? CoreTypes.map : CoreTypes.iterable),
  );
  final sourceArgs = sourceView == null
      ? const <TypeRef>[]
      : interfaceArgumentsOf(sourceView);
  final types = [
    for (var i = 0; i < (isMap ? 2 : 1); i++)
      sourceArgs.length > i ? sourceArgs[i] : CoreTypes.dynamic.ref(ctx),
  ];
  for (var i = 0; i < types.length; i++) {
    if (!types[i].isAssignableTo(ctx, interfaceArgumentsOf(target.type)[i])) {
      throw CompileError(
        'Spread element type ${types[i]} is not assignable to ${interfaceArgumentsOf(target.type)[i]}',
        element,
      );
    }
  }
  StatementInfo append(CompilerContext ctx, TypeRef? _) {
    // Dynamic spread sources need a shape check before reading `iterator`.
    // Element checks below still validate their key and value types.
    final checked =
        sourceType.assignmentConversionTo(ctx, requiredType) ==
            AssignmentConversion.runtimeCheck
        ? convertForAssignment(
            ctx,
            collection,
            requiredType,
            representation: MachineRepresentation.object,
            source: element,
          )
        : collection;
    final nonNull = checked
        .copyWith(type: checked.type.withNullable(false))
        .boxIfNeeded(ctx);
    final iterable = isMap ? GetTarget.read(ctx, nonNull, 'entries') : nonNull;
    final iterator = GetTarget.read(ctx, iterable, 'iterator');
    return macroLoop(
      ctx,
      null,
      condition: (ctx) =>
          CallResolver(ctx).invokeOperator(iterator, 'moveNext', []).result,
      body: (ctx, _) {
        final current = GetTarget.read(ctx, iterator, 'current');
        if (isMap) {
          final key = convertForAssignment(
            ctx,
            GetTarget.read(ctx, current, 'key'),
            interfaceArgumentsOf(target.type)[0],
            representation: box ? MachineRepresentation.object : null,
            source: element,
          );
          final value = convertForAssignment(
            ctx,
            GetTarget.read(ctx, current, 'value'),
            interfaceArgumentsOf(target.type)[1],
            representation: box ? MachineRepresentation.object : null,
            source: element,
          );
          ctx.pushOp(MapSet(target.ssa, key.ssa, value.ssa));
        } else {
          final value = convertForAssignment(
            ctx,
            current,
            interfaceArgumentsOf(target.type)[0],
            representation: box ? MachineRepresentation.object : null,
            source: element,
          );
          ctx.pushOp(
            isSet
                ? SetAdd(target.ssa, value.ssa)
                : ListAppend(target.ssa, value.ssa),
          );
        }
        return StatementInfo();
      },
    );
  }

  if (element.isNullAware) {
    macroBranch(
      ctx,
      null,
      condition: (ctx) {
        final nullTest = Variable.ssa(
          ctx,
          IsNull(ctx.svar('spread_is_null'), collection.ssa),
          CoreTypes.bool.ref(ctx),
          rep: ValueRep.bool,
        );
        return Variable.ssa(
          ctx,
          logic.LogicalNot(ctx.svar('spread_not_null'), nullTest.ssa),
          nullTest.type,
        );
      },
      thenBranch: append,
    );
  } else {
    if (collection.type.nullable) {
      throw CompileError(
        'A nullable collection requires a null-aware spread',
        element,
      );
    }
    append(ctx, null);
  }
  return types;
}

List<TypeRef> compileSpreadElementForList(
  SpreadElement element,
  Variable list,
  CompilerContext ctx,
  bool box,
) => compileCollectionSpread(
  element,
  list,
  ctx,
  isMap: false,
  isSet: false,
  box: box,
);
