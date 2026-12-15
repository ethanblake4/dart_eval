import 'package:analyzer/dart/ast/ast.dart';
import 'package:control_flow_graph/control_flow_graph.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/bridge/declaration.dart';
import 'package:dart_eval/src/eval/compiler/member/member.dart';
import 'package:dart_eval/src/eval/compiler/member/call_signature.dart';
import 'package:dart_eval/src/eval/compiler/member/member_name.dart';
import 'package:dart_eval/src/eval/compiler/builtins.dart';
import 'package:dart_eval/src/eval/compiler/helpers/assert.dart';
import 'package:dart_eval/src/eval/compiler/helpers/conversion.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'package:dart_eval/src/eval/compiler/helpers/mixin_application.dart';
import '../helpers/deferred_import.dart';
import '../helpers/primary_constructor.dart';
import '../helpers/bridge_mixin.dart';
import '../helpers/field_storage.dart';
import '../helpers/external.dart';
import '../invocation/binder.dart';
import '../invocation/call.dart';
import '../invocation/bound_call.dart';
import '../invocation/targets.dart';
import 'package:dart_eval/src/eval/compiler/errors.dart';
import 'package:dart_eval/src/eval/compiler/expression/expression.dart';
import 'package:dart_eval/src/eval/compiler/helpers/argument_list.dart';
import 'package:dart_eval/src/eval/compiler/helpers/fpl.dart';
import 'package:dart_eval/src/eval/compiler/helpers/return.dart';
import '../invocation/deferred.dart';
import 'package:dart_eval/src/eval/compiler/statement/block.dart';
import 'package:dart_eval/src/eval/compiler/statement/statement.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/ir/bridge.dart';
import 'package:dart_eval/src/eval/ir/flow.dart';
import 'package:dart_eval/src/eval/ir/objects.dart';
import 'package:dart_eval/src/eval/ir/types.dart';
import 'package:dart_eval/src/eval/ir/function.dart';
import 'package:dart_eval/src/eval/compiler/backend/representation.dart';

import '../variable.dart';
import '../variable/value_facts.dart';
import '../values/abi.dart';

void compileConstructorDeclaration(
  CompilerContext ctx,
  ConstructorDeclaration d,
  Declaration parent,
  List<FieldDeclaration> fields, {
  Map<ClassMember, int> memberLibraries = const {},
}) {
  final parentName = declarationName(parent);
  final dName = ctorNameOf(d.name?.lexeme);
  final n = '$parentName.$dName';
  final isEnum = parent is EnumDeclaration && d.factoryKeyword == null;

  if (d.factoryKeyword != null && d.initializers.isNotEmpty) {
    throw CompileError('Factory constructors cannot have initializers', d);
  }

  final functionId = ctx.beginFunction(
    '$n()',
    displayName: 'new $parentName${dName.isEmpty ? '' : '.$dName'}',
  );
  ctx.topLevelDeclarationPositions[ctx.library]![n] = functionId;

  ctx.beginScope();

  if (d.factoryKeyword != null) {
    ctx.functionTypeParameters[functionId] = [
      for (final ref in declaredTypeParameterRefs(
        ctx,
        TypeParameterOwner(
          TypeParameterOwnerKind.classLike,
          ctx.library,
          parentName,
        ),
        classLikeClauses(parent).$4?.typeParameters ?? const <TypeParameter>[],
      ))
        ref.parameter,
    ];
  }

  if (isEnum) {
    ctx.pushOp(Parameter(SSA('arg_0'), 0));
    ctx.pushOp(Parameter(SSA('arg_1'), 1));
  }

  SuperConstructorInvocation? $superInitializer;
  RedirectingConstructorInvocation? $redirectingInitializer;
  final otherInitializers = <ConstructorInitializer>[];
  for (final initializer in d.initializers) {
    if (initializer is SuperConstructorInvocation) {
      $superInitializer = initializer;
    } else if (initializer is RedirectingConstructorInvocation) {
      if (d.initializers.length > 1) {
        throw CompileError(
          'Redirecting constructor invocation must be the only initializer',
          d,
        );
      }
      $redirectingInitializer = initializer;
    } else if ($superInitializer != null) {
      throw CompileError(
        'Super constructor invocation must be last in the initializer list',
        d,
      );
    } else {
      otherInitializers.add(initializer);
    }
  }

  final fieldIndexInfo = _getFieldIndices(
    fields,
    parent is EnumDeclaration ? 2 : 0,
  );
  final fieldIndices = {
    if (parent is EnumDeclaration) ...{'index': 0, 'name': 1},
    ...fieldIndexInfo.indices,
  };

  final fieldIdx = fieldIndexInfo.count;

  final fieldFormals = <String, SSA>{};
  // The factory's own signature is the checked boundary. Its target may
  // accept wider types or extra optional parameters.
  final redirectTarget = _redirectTarget(ctx, d);
  final resolvedParams = resolveFPLDefaults(
    ctx,
    d.parameters,
    false,
    allowUnboxed: true,
    isEnum: isEnum,
    parameterHost: d,
  );
  final parameterTypes = ctx.functionParameterTypes[ctx.currentFunctionId!]!;
  final clsType = TypeRef.lookupDeclaration(ctx, ctx.library, parent);
  final abi = CallableAbi.ofConstructor(
    ctx,
    d,
    parameterTypes,
    leadingBoxed: isEnum ? 2 : 0,
    hiddenTypeId: d.factoryKeyword == null,
  );

  final superParams = (positional: <String>[], named: <String>{});
  var i = isEnum ? 2 : 0;

  for (final p in resolvedParams) {
    if ($redirectingInitializer != null && p is! RegularFormalParameter) {
      throw CompileError(
        'Redirecting constructor invocation cannot have super or this parameters',
        d,
      );
    }
    final type = parameterTypes[i - (isEnum ? 2 : 0)];
    var vrep = Variable.of(ctx, SSA('arg_$i'), type, rep: abi.parameters[i]);
    if (p is FieldFormalParameter) {
      vrep = vrep.boxIfNeeded(ctx);
      // Preserve the field's boxed value when initializer expressions unbox
      // the parameter's local slot.
      fieldFormals[p.name.lexeme] = vrep
          .copyIntoFreshSlot(ctx, 'field_initializer')
          .ssa;
    } else if (p is SuperFormalParameter) {
      vrep = vrep.boxIfNeeded(ctx);
      if (p.isNamed) {
        superParams.named.add(p.name.lexeme);
      } else {
        // Forward by parameter position. Wildcard names can repeat or be
        // shared with an unrelated positional parameter.
        final name = '#super_$i';
        ctx.setLocal(name, vrep.copyWith(), isFinal: true);
        superParams.positional.add(name);
      }
    }

    ctx
        .setLocal(
          p.name!.lexeme,
          vrep,
          isFinal:
              p.isFinal ||
              p is FieldFormalParameter ||
              p is SuperFormalParameter,
        )
        .captureBinding(ctx, p);

    i++;
  }

  SSA? runtimeTypeArgument;
  SSA? subclassArgument;
  if (d.factoryKeyword == null) {
    runtimeTypeArgument = SSA('arg_$i');
    ctx.pushOp(
      Parameter(
        runtimeTypeArgument,
        i,
        representation: MachineRepresentation.integer,
      ),
    );
    final clauses = classLikeClauses(parent);
    if ((clauses.$4?.typeParameters.isNotEmpty ?? false) ||
        clauses.$2.isNotEmpty) {
      ctx.pushOp(SetTypeEnvironment(runtimeTypeArgument));
    }
    subclassArgument = SSA('arg_${i + 1}');
    ctx.pushOp(Parameter(subclassArgument, i + 1));
  }
  ctx.functionSignatures[ctx.topLevelDeclarationPositions[ctx.library]![n]!] =
      abi.machine;

  if (d.externalKeyword != null) {
    emitMissingExternalBody(
      ctx,
      n,
      resolvedParams,
      parameterTypes,
      abi,
      argumentOffset: isEnum ? 2 : 0,
    );
    ctx.endScope();
    return;
  }

  // Handle factory constructor
  if (d.factoryKeyword != null) {
    final b = d.body;

    if (redirectTarget != null) {
      checkDeferredImport(
        ctx,
        d.redirectedConstructor!.type.importPrefix?.name.lexeme,
      );
      // Forward already-checked locals to the target's parameter layout.
      final (targetType, targetRef, ctorName, targetCtor) = redirectTarget;
      final result = ctx.svar('instance');
      if (targetCtor != null && targetCtor.isBridge) {
        final argSsa = <SSA>[];
        final namedParams = <FormalParameter>[];
        for (final p in d.parameters.parameters) {
          if (p.isNamed) {
            namedParams.add(p);
          } else {
            argSsa.add(ctx.lookupLocal(p.name!.lexeme)!.boxIfNeeded(ctx).ssa);
          }
        }
        namedParams.sort((a, b) => a.name!.lexeme.compareTo(b.name!.lexeme));
        argSsa.addAll(
          namedParams.map(
            (p) => ctx.lookupLocal(p.name!.lexeme)!.boxIfNeeded(ctx).ssa,
          ),
        );
        final externalId =
            ctx.bridgeStaticFunctionIndices[targetRef
                .file]!['${targetRef.name}.$ctorName']!;
        ctx.pushOp(InvokeExternal(result, externalId, argSsa));
      } else {
        final ctorDecl = targetCtor?.declaration as ConstructorDeclaration?;
        final argSsa = ctorDecl == null
            ? <SSA>[]
            : ArgumentBinder(ctx)
                  .bindParameterList(
                    null,
                    targetRef.file,
                    CallSignature.forDeclaration(ctx, targetRef.file, ctorDecl),
                    ctorDecl,
                    resolveGenerics: {
                      for (
                        var i = 0;
                        i < interfaceArgumentsOf(targetType).length;
                        i++
                      )
                        nominalDeclOf(targetRef)!.typeParameters[i]:
                            interfaceArgumentsOf(targetType)[i],
                    },
                    fixedParameters: nominalDeclOf(
                      targetRef,
                    )!.typeParameters.toSet(),
                    suppliedShape: CallShape.values(
                      [
                        for (final p in d.parameters.parameters)
                          if (p.isPositional) ctx.lookupLocal(p.name!.lexeme)!,
                      ],
                      {
                        for (final p in d.parameters.parameters)
                          if (p.isNamed)
                            p.name!.lexeme: ctx.lookupLocal(p.name!.lexeme)!,
                      },
                    ),
                    inferGenerics: false,
                    source: d,
                  )
                  .vector();
        if (ctorDecl?.factoryKeyword == null) {
          argSsa.add(pushRuntimeTypeId(ctx, targetType));
          argSsa.add(BuiltinValue().push(ctx).ssa);
        }
        ctx.pushOp(
          Call(
            DeferredOrOffset.lookupStatic(
              ctx,
              targetRef.file,
              targetRef.name,
              ctorName,
            ),
            argSsa,
            result: result,
            // A factory callee has no receiver, so the class's instantiated
            // type arguments go through the callable-type-argument channel.
            typeArguments: ctorDecl?.factoryKeyword != null
                ? [
                    for (final arg in interfaceArgumentsOf(targetType))
                      ctx.runtimeTypes.idOf(arg),
                  ]
                : const [],
          ),
        );
      }
      ctx.pushOp(Return(result));
      ctx.endScope();
      return;
    }

    if (b.isAsynchronous || b.isGenerator) {
      throw CompileError(
        'Factory constructors cannot be async and/or generators',
        d,
      );
    }

    StatementInfo? stInfo;

    if (b is BlockFunctionBody) {
      stInfo = compileBlock(b.block, clsType, ctx, name: '$n()');
    } else if (b is ExpressionFunctionBody) {
      ctx.beginScope();
      final V = compileExpression(b.expression, ctx, clsType);
      stInfo = doReturn(ctx, clsType, V, isAsync: b.isAsynchronous);
      ctx.endScope();
    } else {
      throw CompileError('Unknown function body type ${b.runtimeType}', d);
    }

    if (!stInfo.willAlwaysReturnOrThrow) {
      throw CompileError(
        'Factory constructor must always return a value or throw',
        d,
      );
    }

    ctx.endScope();
    return;
  }

  // Handle redirecting constructor
  if ($redirectingInitializer != null) {
    final name = ctorNameOf($redirectingInitializer.constructorName?.name);
    final member =
        ctx.memberLookup.staticMember(clsType, name, MemberKind.method) ??
        (throw CompileError('Cannot find static method $clsType.$name'));
    final dec = (member as SourceMember).node as ConstructorDeclaration;

    final result = ArgumentBinder(ctx).bindParameterList(
      $redirectingInitializer.argumentList,
      clsType.file,
      CallSignature.forDeclaration(ctx, clsType.file, dec),
      dec,
      source: $redirectingInitializer.argumentList,
    );

    final offset = DeferredOrOffset.lookupStatic(
      ctx,
      clsType.file,
      clsType.name,
      name,
    );
    final V = Variable.ssa(
      ctx,
      Call(offset, [
        if (isEnum) ...[SSA('arg_0'), SSA('arg_1')],
        ...result.vector(),
        runtimeTypeArgument!,
        subclassArgument!,
      ], result: ctx.svar('redirected')),
      clsType,
      rep: ValueRep.boxed,
    );
    doReturn(ctx, clsType, V);
    ctx.endScope();
    return;
  }

  // Non-late declaration initializers precede initializer-list entries.
  // Evaluate before the superconstructor call and apply once it exists.
  final usedNames = {
    ...fieldFormals.keys,
    for (final init in otherInitializers)
      if (init is ConstructorFieldInitializer) init.fieldName.name,
  };
  final evaluatedFieldInits = _evalFieldInitializers(
    ctx,
    fields,
    memberLibraries,
    parent,
    constructorParametersInScope: isLoweredPrimaryConstructor(d),
  );
  final pendingFieldInits = <({int index, SSA ssa})>[];
  for (final init in otherInitializers) {
    if (init is ConstructorFieldInitializer) {
      // Initializers run inside C<T>, so retain the class's own parameters.
      final fType = ctx.memberLookup.fieldType(
        TypeRef.$this(ctx)!,
        init.fieldName.name,
        source: init,
      );
      final fieldIndex =
          fieldIndices[init.fieldName.name] ??
          (throw CompileError(
            'Undefined field ${init.fieldName.name} in initializer',
            init,
          ));
      var V = compileExpression(init.expression, ctx, fType);
      if (fType != null) {
        V = convertInitializer(ctx, V, fType, source: init.expression);
      }
      V = V.boxIfNeeded(ctx);
      pendingFieldInits.add((index: fieldIndex, ssa: V.ssa));
    } else if (init is AssertInitializer) {
      final cond = compileExpression(init.condition, ctx);
      final message = init.message;
      doAssert(
        ctx,
        cond,
        message: message == null
            ? (ctx) => BuiltinValue().push(ctx)
            : (ctx) => compileExpression(message, ctx),
      );
    } else {
      throw CompileError('${init.runtimeType} initializer is not supported');
    }
  }

  final $extends = parent is EnumDeclaration
      ? null
      : classLikeClauses(parent).$1;
  Variable $super;
  DeclarationOrBridge? extendsDecl;
  ImportPrefixReference? prefix;

  final constructorName = ctorNameOf($superInitializer?.constructorName?.name);

  TypeRef? extendsType;
  if ($extends == null) {
    $super = BuiltinValue().push(ctx);
  } else {
    (extendsDecl, prefix, extendsType) = _resolveSuperclass(ctx, $extends);
    if (extendsDecl.isBridge && _isObjectWrapper(ctx, extendsDecl.bridge!)) {
      // `extends Object` is the implicit superclass already — elide the
      // wrapper so the class is created as a plain (non-bridge) instance.
      extendsDecl = null;
    }
    $super = extendsDecl == null
        ? BuiltinValue().push(ctx)
        : extendsDecl.isBridge
        ? Variable.ssa(
            ctx,
            NewBridgeSuperShim(ctx.svar('shim')),
            CoreTypes.dynamic.ref(ctx),
          )
        : BuiltinValue().push(ctx);
  }

  final inst = Variable.ssa(
    ctx,
    CreateClass(
      ctx.svar('inst'),
      ctx.library,
      parentName,
      $super.ssa,
      runtimeTypeArgument!,
      fieldIdx,
    ),
    TypeRef.$this(ctx)!,
    facts: ValueFacts(possibleClasses: [TypeRef.$this(ctx)!]),
  );
  ctx.pushOp(LinkSuperclass(subclassArgument!, inst.ssa));

  if (parent is EnumDeclaration) {
    _setupEnum(ctx, parent, inst.ssa);
  }

  for (final fieldFormal in fieldFormals.entries) {
    ctx.pushOp(
      SetPropertyStatic(
        inst.ssa,
        fieldIndices[fieldFormal.key]!,
        fieldFormal.value,
      ),
    );
  }

  for (final init in pendingFieldInits) {
    ctx.pushOp(SetPropertyStatic(inst.ssa, init.index, init.ssa));
  }

  _compileUnusedFields(
    ctx,
    fields,
    usedNames,
    inst.ssa,
    isEnum ? 2 : 0,
    evaluatedFieldInits,
  );
  initializeBridgeMixins(
    ctx,
    fields,
    inst.ssa,
    firstFieldIndex: isEnum ? 2 : 0,
  );

  if (extendsDecl != null && !extendsDecl.isBridge) {
    $super = _invokeSuperConstructor(
      ctx,
      parent: parent,
      extendsDecl: extendsDecl,
      extendsType: extendsType,
      prefix: prefix,
      constructorName: constructorName,
      superInitializer: $superInitializer,
      superParams: superParams,
      subclass: inst.ssa,
    );
  }

  final bridgeArgs = extendsDecl != null && extendsDecl.isBridge
      ? _bridgeSuperArgs(
          ctx,
          extendsDecl,
          constructorName,
          superInitializer: $superInitializer,
          superParams: superParams,
        )
      : const <SSA>[];
  final result = _initializeBridgeSuperclass(
    ctx,
    $extends: $extends,
    extendsDecl: extendsDecl,
    constructorName: constructorName,
    inst: inst.ssa,
    $super: $super.ssa,
    args: bridgeArgs,
  );

  final body = d.body;
  if (d.factoryKeyword == null && body is! EmptyFunctionBody) {
    ctx.beginScope();
    // Initializing and super formals are only in scope in the initializer list;
    // in the body a bare field name resolves to `this.<field>` instead.
    for (final frame in ctx.locals) {
      for (final name in {
        ...fieldFormals.keys,
        ...superParams.positional,
        for (final parameter in resolvedParams)
          if (parameter is SuperFormalParameter) parameter.name.lexeme,
      }) {
        frame.remove(name);
      }
    }
    ctx.setLocal('#this', inst);
    if (body is BlockFunctionBody) {
      compileBlock(body.block, CoreTypes.voidType.ref(ctx), ctx, name: '$n()');
    } else if (body is ExpressionFunctionBody) {
      final V = compileExpression(body.expression, ctx);
      doReturn(ctx, CoreTypes.voidType.ref(ctx), V);
    }
    ctx.endScope();
  }

  ctx.pushOp(Return(result));

  ctx.endScope();
}

void compileDefaultConstructor(
  CompilerContext ctx,
  Declaration parent,
  List<FieldDeclaration> fields, {
  Map<ClassMember, int> memberLibraries = const {},
}) {
  final parentName = declarationName(parent);
  final n = '$parentName.';

  ctx.topLevelDeclarationPositions[ctx.library]![n] = ctx.beginFunction(
    '$n()',
    displayName: 'new $parentName',
  );

  final isEnum = parent is EnumDeclaration;
  ctx.functionSignatures[ctx.topLevelDeclarationPositions[ctx.library]![n]!] =
      CallableAbi.fromParameterTypes(
        const <TypeRef>[],
        TypeRef.lookupDeclaration(ctx, ctx.library, parent),
        CallableKind.constructor,
        leadingBoxed: isEnum ? 2 : 0,
        hiddenTypeId: true,
      ).machine;
  ctx.beginScope();
  if (isEnum) {
    ctx.pushOp(Parameter(SSA('arg_0'), 0));
    ctx.pushOp(Parameter(SSA('arg_1'), 1));
  }
  final runtimeTypeArgument = SSA('arg_${isEnum ? 2 : 0}');
  ctx.pushOp(
    Parameter(
      runtimeTypeArgument,
      isEnum ? 2 : 0,
      representation: MachineRepresentation.integer,
    ),
  );
  final defaultClauses = classLikeClauses(parent);
  if ((defaultClauses.$4?.typeParameters.isNotEmpty ?? false) ||
      defaultClauses.$2.isNotEmpty) {
    ctx.pushOp(SetTypeEnvironment(runtimeTypeArgument));
  }
  final subclassArgument = SSA('arg_${isEnum ? 3 : 1}');
  ctx.pushOp(Parameter(subclassArgument, isEnum ? 3 : 1));

  final fieldIdx = _getFieldIndices(fields).count;

  // Field initializers run before the superconstructor invocation — evaluate
  // them now and apply the values once the instance exists.
  final evaluatedFieldInits = _evalFieldInitializers(
    ctx,
    fields,
    memberLibraries,
    parent,
  );

  final $extends = parent is EnumDeclaration
      ? null
      : classLikeClauses(parent).$1;
  Variable $super;
  DeclarationOrBridge? extendsDecl;
  ImportPrefixReference? prefix;
  TypeRef? extendsType;

  const constructorName = '';

  if ($extends == null) {
    $super = BuiltinValue().push(ctx);
  } else {
    (extendsDecl, prefix, extendsType) = _resolveSuperclass(ctx, $extends);
    if (extendsDecl.isBridge && _isObjectWrapper(ctx, extendsDecl.bridge!)) {
      // `extends Object` is the implicit superclass already — elide the
      // wrapper so the class is created as a plain (non-bridge) instance.
      extendsDecl = null;
    }
    $super = extendsDecl == null
        ? BuiltinValue().push(ctx)
        : extendsDecl.isBridge
        ? Variable.ssa(
            ctx,
            NewBridgeSuperShim(ctx.svar('shim')),
            CoreTypes.dynamic.ref(ctx),
          )
        : BuiltinValue().push(ctx);
  }

  final inst = ctx.svar('instance');
  ctx.pushOp(
    CreateClass(
      inst,
      ctx.library,
      parentName,
      $super.ssa,
      runtimeTypeArgument,
      fieldIdx + (isEnum ? 2 : 0),
    ),
  );
  ctx.pushOp(LinkSuperclass(subclassArgument, inst));

  if (parent is EnumDeclaration) {
    _setupEnum(ctx, parent, inst);
  }

  _compileUnusedFields(
    ctx,
    fields,
    parent is EnumDeclaration ? {'index', 'name'} : {},
    inst,
    parent is EnumDeclaration ? 2 : 0,
    evaluatedFieldInits,
  );
  initializeBridgeMixins(ctx, fields, inst, firstFieldIndex: isEnum ? 2 : 0);

  if (extendsDecl != null && !extendsDecl.isBridge) {
    $super = _invokeSuperConstructor(
      ctx,
      parent: parent,
      extendsDecl: extendsDecl,
      extendsType: extendsType,
      prefix: prefix,
      constructorName: constructorName,
      subclass: inst,
    );
  }

  final bridgeArgs = extendsDecl != null && extendsDecl.isBridge
      ? _bridgeSuperArgs(ctx, extendsDecl, constructorName)
      : const <SSA>[];
  final result = _initializeBridgeSuperclass(
    ctx,
    $extends: $extends,
    extendsDecl: extendsDecl,
    constructorName: constructorName,
    inst: inst,
    $super: $super.ssa,
    args: bridgeArgs,
  );
  ctx.pushOp(Return(result));

  ctx.endScope();
}

/// Maps each field name to its storage slot. A class can own several fields
/// with the same name (e.g. `with A, B` where both mixins declare `foo`); the
/// name index resolves to the last one, but each still gets a slot, so [count]
/// (the total slot count) can exceed `indices.length`.
({Map<String, int> indices, int count}) _getFieldIndices(
  List<FieldDeclaration> fields, [
  int fieldIdx = 0,
]) {
  final fieldIndices = <String, int>{};
  var fieldIdx0 = fieldIdx;
  for (final fd in fields) {
    if (!hasInstanceFieldStorage(fd)) continue;
    for (final field in fd.fields.variables) {
      fieldIndices[field.name.lexeme] = fieldIdx0;
      fieldIdx0++;
    }
  }
  return (indices: fieldIndices, count: fieldIdx0);
}

/// Compiles a field initializer with the declared type as inference context
/// and applies initializer conversion (int → double widening, conformance
/// checks), then boxes for the object field store.
Variable compileFieldInitializer(
  CompilerContext ctx,
  FieldDeclaration fd,
  VariableDeclaration field,
) {
  final annotation = fd.fields.type;
  if (annotation == null) {
    return compileExpression(field.initializer!, ctx).boxIfNeeded(ctx);
  }
  final declared = TypeRef.fromAnnotation(ctx, ctx.library, annotation);
  final value = compileExpression(field.initializer!, ctx, declared);
  return convertInitializer(
    ctx,
    value,
    declared,
    source: field.initializer,
    description:
        "A value of type '${value.type}' can't be assigned to a "
        'field of type $declared',
  ).boxIfNeeded(ctx);
}

Variable _compileFieldDeclarationInitializer(
  CompilerContext ctx,
  FieldDeclaration fd,
  VariableDeclaration field,
  Map<ClassMember, int> memberLibraries,
  Declaration? parent, {
  bool constructorParametersInScope = false,
}) {
  final prevLibrary = ctx.library;
  final memberLibrary = memberLibraries[fd];
  final constructorLocals = ctx.locals;
  final isolateLocals = !constructorParametersInScope || memberLibrary != null;
  // Ordinary declaration initializers resolve outside constructor parameters.
  // Primary constructor parameters are visible only in their own fields.
  if (isolateLocals) {
    ctx.locals = [{}];
  }
  // Folded mixin initializers resolve in their declaring library and class.
  ctx.library = memberLibrary ?? prevLibrary;
  final memberOwner = fd.parent?.parent;
  ctx.memberDeclaringClass = memberLibrary != null && memberOwner is Declaration
      ? memberOwner
      : null;

  final Variable value;
  try {
    if (memberLibrary == null || parent == null) {
      value = compileFieldInitializer(ctx, fd, field);
    } else {
      value = ctx.withTypeParameters(memberLibrary, null, const [], () {
        ctx
            .typeParameterScope(memberLibrary)
            .addAll(
              foldedMemberTypeParams(
                    ctx,
                    parent,
                    fd,
                    memberLibrary,
                    prevLibrary,
                  ) ??
                  const {},
            );
        return compileFieldInitializer(ctx, fd, field);
      });
    }
  } finally {
    if (isolateLocals) ctx.locals = constructorLocals;
    ctx.library = prevLibrary;
    ctx.memberDeclaringClass = null;
  }
  ctx.inferredFieldTypes
      .putIfAbsent(ctx.library, () => {})
      .putIfAbsent(ctx.currentClassName!, () => {})[field.name.lexeme] = ctx
      .typeFactory
      .widenedInferredType(value.type);
  return value;
}

/// Evaluates declaration initializers before the superconstructor invocation.
/// Non-late expressions run even when a constructor supplies another value.
/// [_compileUnusedFields] stores only the values the constructor has not replaced.
Map<VariableDeclaration, Variable> _evalFieldInitializers(
  CompilerContext ctx,
  List<FieldDeclaration> fields,
  Map<ClassMember, int> memberLibraries,
  Declaration? parent, {
  bool constructorParametersInScope = false,
}) {
  final evaluated = <VariableDeclaration, Variable>{};
  // Folded fields retain their storage order, but constructor execution walks
  // from the applying class through the last mixin to the first. Keep source
  // order within each declaration's fields.
  final layers = <List<FieldDeclaration>>[];
  for (final fd in fields) {
    if (layers.isEmpty || !identical(layers.last.last.parent, fd.parent)) {
      layers.add([]);
    }
    layers.last.add(fd);
  }
  for (final fd in layers.reversed.expand((layer) => layer)) {
    if (!hasInstanceFieldStorage(fd)) continue;
    if (fd.fields.isLate) continue;
    for (final field in fd.fields.variables) {
      if (field.initializer == null) continue;
      // Non-late declaration initializers run even when the constructor
      // replaces their value. _compileUnusedFields suppresses that store.
      evaluated[field] = _compileFieldDeclarationInitializer(
        ctx,
        fd,
        field,
        memberLibraries,
        parent,
        constructorParametersInScope: constructorParametersInScope,
      );
    }
  }
  return evaluated;
}

void _compileUnusedFields(
  CompilerContext ctx,
  List<FieldDeclaration> fields,
  Set<String> usedNames,
  SSA inst,
  int fieldIdx,
  Map<VariableDeclaration, Variable> evaluated,
) {
  var fieldIdx0 = fieldIdx;
  for (final fd in fields) {
    if (!hasInstanceFieldStorage(fd)) continue;
    for (final field in fd.fields.variables) {
      if (!usedNames.contains(field.name.lexeme)) {
        if (fd.fields.isLate) {
          final marker = ctx.svar('uninitialized_field');
          ctx.pushOp(LoadUninitializedField(marker));
          ctx.pushOp(SetPropertyStatic(inst, fieldIdx0, marker));
        } else if (field.initializer != null) {
          ctx.pushOp(SetPropertyStatic(inst, fieldIdx0, evaluated[field]!.ssa));
        }
      }
      fieldIdx0++;
    }
  }
}

void _setupEnum(CompilerContext ctx, EnumDeclaration parent, SSA inst) {
  /// Add implicit index and name fields
  ctx.inferredFieldTypes
      .putIfAbsent(ctx.library, () => {})
      .putIfAbsent(ctx.currentClassName!, () => {})
    ..['index'] = CoreTypes.int.ref(ctx)
    ..['name'] = CoreTypes.string.ref(ctx);

  ctx.pushOp(SetPropertyStatic(inst, 0, SSA('arg_0')));
  ctx.pushOp(SetPropertyStatic(inst, 1, SSA('arg_1')));
}

/// Whether the class declares any constructor: constructor entries share the
/// `'$className.'` key prefix with static members, so filter by declaration
/// kind rather than the key alone.
bool _hasDeclaredConstructor(
  Map<String, DeclarationOrBridge> members,
  String className,
) => members.keys.any(
  (k) =>
      k.startsWith('$className.') &&
      members[k]!.declaration is ConstructorDeclaration,
);

/// Whether [bridge] is the `dart:core` `Object` wrapper — the one wrapper a
/// class may name in an `extends` clause, where it means the same thing as no
/// superclass at all.
bool _isObjectWrapper(CompilerContext ctx, BridgeDeclaration bridge) =>
    bridge is BridgeClassDef &&
    !bridge.bridge &&
    TypeRef.fromBridgeTypeRef(ctx, bridge.type.type).isSpec(CoreTypes.object);

/// Resolves a class's `extends` clause to the superclass's declaration and the
/// import prefix (if any) it was named through.
(DeclarationOrBridge, ImportPrefixReference?, TypeRef?) _resolveSuperclass(
  CompilerContext ctx,
  NamedType $extends,
) {
  final prefix = $extends.importPrefix;
  final clsName = $extends.name.lexeme;
  final extendsWhat =
      (prefix != null
          ? ctx.visibleDeclarations[ctx.library]![prefix.name.value()]
          : ctx.visibleDeclarations[ctx.library]![clsName]) ??
      (throw CompileError('Cannot find superclass $clsName', $extends));

  var extendsDecl =
      extendsWhat.declaration ??
      extendsWhat.children?[clsName] ??
      (throw CompileError('Cannot find superclass $clsName', $extends));

  // `class D extends PublicClass` where `PublicClass` is a typedef — resolve
  // to the alias's target class declaration; the alias's target may be private
  // to its own file, so keep the resolved [TypeRef] for the caller.
  final extendsDeclAst = extendsDecl.declaration;
  if (extendsDeclAst is TypeAlias && extendsDeclAst is! ClassTypeAlias) {
    final resolved = ctx.typeFactory.resolveTypeAlias(
      ctx.library,
      extendsDeclAst,
      typeArgs: $extends.typeArguments?.arguments,
    );
    extendsDecl =
        ctx.topLevelDeclarationsMap[resolved.file]?[resolved.name] ??
        (throw CompileError('Cannot find superclass $clsName', $extends));
    return (extendsDecl, prefix, resolved);
  }
  // Resolve the clause's type arguments (`extends A<int>`) so the
  // superclass's parameters bind inside the super-constructor call.
  TypeRef? instantiated;
  try {
    instantiated = TypeRef.fromAnnotation(ctx, ctx.library, $extends);
  } on CompileError {
    instantiated = null;
  }
  return (extendsDecl, prefix, instantiated);
}

/// Emits the call to a non-bridge superclass constructor ([constructorName]) and
/// returns the resulting `super` value. [superInitializer] is the explicit
/// `super(...)` call from the constructor's initializer list, if any; otherwise
/// [superParams] forwards this constructor's super parameters positionally.
Variable _invokeSuperConstructor(
  CompilerContext ctx, {
  required Declaration parent,
  required DeclarationOrBridge extendsDecl,
  TypeRef? extendsType,
  required ImportPrefixReference? prefix,
  required String constructorName,
  SuperConstructorInvocation? superInitializer,
  SuperParams superParams = const (positional: [], named: {}),
  required SSA subclass,
}) {
  extendsType ??= TypeRef.lookupDeclaration(
    ctx,
    ctx.library,
    extendsDecl.declaration!,
    prefix: prefix?.name.lexeme,
  );

  final superCtors = ctx.topLevelDeclarationsMap[extendsDecl.sourceLib]!;
  final constructor0 = superCtors['${extendsType.name}.$constructorName'];
  if (constructor0 == null &&
      !(constructorName.isEmpty &&
          !_hasDeclaredConstructor(superCtors, extendsType.name))) {
    // An unnamed super constructor on a class that declares none is the
    // implicit default constructor — it has no declaration entry.
    throw CompileError(
      "The superclass '${extendsType.name}' has no constructor "
      "'$constructorName'",
      superInitializer ?? parent,
      ctx.library,
      ctx,
    );
  }
  final constructor = constructor0?.declaration as ConstructorDeclaration?;
  final methodOffset = DeferredOrOffset.lookupStatic(
    ctx,
    extendsDecl.sourceLib,
    extendsType.name,
    constructorName,
  );
  final target = ConstructorCall(
    staticType: extendsType,
    instantiatedType: extendsType,
    name: constructorName,
    offset: methodOffset,
    constructor: constructor,
    implicitDefault: constructor == null,
    subclass: subclass,
    signature: constructor == null
        ? null
        : CallSignature.forDeclaration(ctx, extendsDecl.sourceLib, constructor),
  );
  BoundCall? arguments;
  if (constructor != null) {
    // `super()` and the implicit super call bind the callee's declared
    // defaults; only an implicit target takes no arguments at all.
    final seeds = _superclassGenerics(ctx, extendsDecl, extendsType);
    arguments =
        superInitializer != null &&
            superParams.positional.isEmpty &&
            superParams.named.isEmpty
        ? ArgumentBinder(ctx).bindSourceTarget(
            target,
            superInitializer.argumentList,
            seedGenerics: seeds,
            source: superInitializer,
          )
        : ArgumentBinder(ctx).bindParameterList(
            superInitializer?.argumentList,
            extendsDecl.sourceLib,
            target.signature!,
            constructor,
            superParams: superParams,
            // `extends A<int>` — the superclass's parameters bind to the
            // clause's arguments so `T z` checks against `int`.
            resolveGenerics: {
              ...target.signature!.substitutionFor(seeds).bindings,
            },
            source: superInitializer,
            fillOmitted: target.policy == BindingPolicy.callerFillsDefaults,
          );
  }
  return target.emit(
    ctx,
    BoundCall(
      positional: arguments?.positional ?? const [],
      named: arguments?.named ?? const [],
      vectorOverride: arguments?.vector(),
      returnType: extendsType,
    ),
  );
}

/// Compiles the argument list for an explicit `super(...)` call (or super
/// parameters) targeting a *bridge* superclass constructor.
List<SSA> _bridgeSuperArgs(
  CompilerContext ctx,
  DeclarationOrBridge extendsDecl,
  String constructorName, {
  SuperConstructorInvocation? superInitializer,
  SuperParams superParams = const (positional: [], named: {}),
}) {
  final bridge = extendsDecl.bridge! as BridgeClassDef;
  final constructor = bridge.constructors[constructorName]!;
  final function = constructor.functionDescriptor;
  final type = TypeRef.fromBridgeTypeRef(ctx, bridge.type.type);
  final target = ConstructorCall(
    staticType: type,
    name: constructorName,
    externalIndex:
        ctx.bridgeStaticFunctionIndices[type
            .file]!['${type.name}.$constructorName']!,
    classBridge: bridge,
    bridgeFunction: function,
    signature: CallSignature.bridge(
      ctx,
      function,
      returnFallback: CoreTypes.dynamic.ref(ctx),
    ),
  );
  return ArgumentBinder(ctx)
      .bindBridgeTarget(
        target,
        superInitializer?.argumentList,
        superParams: superParams,
      )
      .vector();
}

/// Allocates the native superclass and links its shim before the guest body.
/// Returns the constructor result, retaining the native bridge's identity.
/// Ordinary [ConstructorCall.emit] creates a standalone object; only argument
/// binding is shared with that target.
SSA _initializeBridgeSuperclass(
  CompilerContext ctx, {
  required NamedType? $extends,
  required DeclarationOrBridge? extendsDecl,
  required String constructorName,
  required SSA inst,
  required SSA $super,
  required List<SSA> args,
}) {
  if (extendsDecl == null || !extendsDecl.isBridge) {
    return inst;
  }

  final bridge = extendsDecl.bridge! as BridgeClassDef;
  if (!bridge.bridge) {
    throw CompileError(
      'Bridge class ${$extends!.name.lexeme} is a wrapper, not a bridge, so you can\'t extend it',
    );
  }

  final bridgeInst = ctx.svar('bridge_instance');
  final bridgeType = TypeRef.fromBridgeTypeRef(ctx, bridge.type.type);
  ctx.pushOp(
    BridgeInstantiate(
      bridgeInst,
      ctx.bridgeStaticFunctionIndices[bridgeType
          .file]!['${bridgeType.name}.$constructorName']!,
      inst,
      args,
      runtimeTypeId: ctx.runtimeTypes.idOf(
        TypeRef.fromAnnotation(ctx, ctx.library, $extends!),
      ),
    ),
  );
  ctx.pushOp(ParentBridgeSuperShim($super, bridgeInst));
  return bridgeInst;
}

/// Resolves `factory C.f(...) = T.g` to (instantiated target type, raw target
/// type, target ctor name, target ctor entry) — or null when [d] isn't a
/// redirecting factory or the target can't be resolved.
(TypeRef, TypeRef, String, DeclarationOrBridge?)? _redirectTarget(
  CompilerContext ctx,
  ConstructorDeclaration d,
) {
  final redirected = d.redirectedConstructor;
  if (d.factoryKeyword == null || redirected == null) return null;
  final (typeName, ctorName) = splitConstructorTypeName(
    ctx,
    ctx.library,
    redirected.type,
    redirected.name?.name,
  );
  final targetRef =
      ctx.visibleTypes[ctx.library]![typeName] ??
      (throw CompileError('Redirecting factory target $typeName not found', d));
  var targetType = targetRef;
  final typeArgs = redirected.type.typeArguments;
  if (typeArgs != null) {
    targetType = (targetRef as InterfaceTypeRef).copyWith(
      arguments: [
        for (final arg in typeArgs.arguments)
          TypeRef.fromAnnotation(ctx, ctx.library, arg),
      ],
    );
  } else {
    // An omitted redirect type is inferred from the factory's return type.
    // Match the target's interface view, so reordered and nested parameters
    // follow the declared relationship between the two classes.
    final source = d.thisOrAncestorMatching(
      (node) => node is ClassDeclaration || node is EnumDeclaration,
    );
    final sourceType = source is Declaration
        ? TypeRef.lookupDeclaration(ctx, ctx.library, source)
        : null;
    final sourceDecl = sourceType == null ? null : nominalDeclOf(sourceType);
    final targetDecl = nominalDeclOf(targetRef);
    if (sourceDecl != null && targetDecl != null) {
      final view = ctx.typeSystem.asInstanceOf(targetDecl.thisType, sourceDecl);
      if (view != null) {
        final inferred = <TypeParameterDef, TypeRef>{};
        ctx.typeSystem.unify(view, sourceDecl.thisType, inferred);
        final arguments = ctx.typeSystem.instantiateToBounds(
          targetDecl.typeParameters,
          knownTypes: inferred,
        );
        targetType = targetDecl.instantiate([
          for (final parameter in targetDecl.typeParameters)
            arguments[parameter]!,
        ]);
      }
    }
  }
  final targetCtors = ctx.topLevelDeclarationsMap[targetRef.file]!;
  final targetCtor = targetCtors['${targetRef.name}.$ctorName'];
  if (targetCtor == null &&
      !(ctorName.isEmpty &&
          !_hasDeclaredConstructor(targetCtors, targetRef.name))) {
    // An unnamed target with no declared constructors resolves to the class's
    // implicit default constructor, which has no declaration entry.
    throw CompileError(
      'Redirecting factory target ${targetRef.name}.$ctorName not found',
      d,
    );
  }
  return (targetType, targetRef, ctorName, targetCtor);
}

/// Compiles the implicit forwarding constructor `C.name` on a class type
/// alias (`class C = S with M;`) — binds the superclass constructor's
/// parameter layout and forwards each argument to `S.name`, returning the
/// created instance.
void compileAliasForwardingConstructor(
  CompilerContext ctx,
  ClassTypeAlias parent,
  String constructorName,
  DeclarationOrBridge target,
  List<FieldDeclaration> fields,
  Map<ClassMember, int> memberLibraries,
) {
  final parentName = declarationName(parent);
  final n = '$parentName.$constructorName';
  final targetDecl = target.declaration as ConstructorDeclaration;
  final targetType = TypeRef.fromAnnotation(
    ctx,
    ctx.library,
    parent.superclass,
  );
  ctx.topLevelDeclarationPositions[ctx.library]![n] = ctx.beginFunction(
    '$n()',
    displayName:
        'new $parentName${constructorName.isEmpty ? '' : '.$constructorName'}',
  );
  ctx.beginScope();
  // The alias ctor mirrors the callee's erased ABI: `B<T>`'s `T x` stays an
  // erased `T` even though this alias applies `T = int`. Resolving parameter
  // types through [calleeTypeParameters] also avoids `temporaryTypes` entries
  // seeded for a same-file mixin's identically-named parameters.
  final calleeTypeParameters = classTypeParameterRefs(
    ctx,
    target.sourceLib,
    targetType.name,
    classLikeClauses(targetDecl.parent!.parent! as Declaration).$4,
  );
  final previousLibrary = ctx.library;
  ctx.library = target.sourceLib;
  final List<FormalParameter> resolvedParams;
  try {
    resolvedParams = resolveFPLDefaults(
      ctx,
      targetDecl.parameters,
      false,
      allowUnboxed: true,
      parameterHost: targetDecl,
      decLibrary: target.sourceLib,
      typeParameters: calleeTypeParameters,
    );
  } finally {
    ctx.library = previousLibrary;
  }
  final aliasAbi = CallableAbi.fromParameterTypes(
    ctx.functionParameterTypes[ctx.currentFunctionId!]!,
    TypeRef.lookupDeclaration(ctx, ctx.library, parent),
    CallableKind.constructor,
    hiddenTypeId: targetDecl.factoryKeyword == null,
  );
  var i = 0;
  for (final p in resolvedParams) {
    final (fieldOrDeclType, _) = getFormalParameterType(
      ctx,
      p,
      target.sourceLib,
      targetDecl,
      typeParameters: calleeTypeParameters,
    );
    final type =
        fieldOrDeclType ??
        ctx.functionParameterTypes[ctx.currentFunctionId!]![i];
    ctx
        .setLocal(
          p.name!.lexeme,
          Variable.of(ctx, SSA('arg_$i'), type, rep: aliasAbi.parameters[i]),
        )
        .captureBinding(ctx, p);
    i++;
  }
  // Generative callees receive the runtime type as a trailing int argument.
  final result = ctx.svar('instance');
  final isFactory = targetDecl.factoryKeyword != null;
  if (!isFactory) {
    ctx.pushOp(
      Parameter(
        SSA('arg_$i'),
        i,
        representation: MachineRepresentation.integer,
      ),
    );
    ctx.pushOp(SetTypeEnvironment(SSA('arg_$i')));
    ctx.pushOp(Parameter(SSA('arg_${i + 1}'), i + 1));
  }
  ctx.functionSignatures[ctx.topLevelDeclarationPositions[ctx.library]![n]!] =
      aliasAbi.machine;
  final argSsa = <SSA>[];
  for (final p in resolvedParams) {
    final (paramType, _) = getFormalParameterType(
      ctx,
      p,
      target.sourceLib,
      targetDecl,
      typeParameters: calleeTypeParameters,
    );
    argSsa.add(
      coerceArgumentForParameter(
        ctx,
        ctx.lookupLocal(p.name!.lexeme)!.boxIfNeeded(ctx),
        paramType ?? CoreTypes.dynamic.ref(ctx),
        p,
        targetDecl,
        source: parent,
      ).ssa,
    );
  }
  // Field initializers run before the superconstructor invocation — evaluate
  // them now and apply the values once the instance exists.
  final evaluatedFieldInits = _evalFieldInitializers(
    ctx,
    fields,
    memberLibraries,
    parent,
  );
  // The alias is itself a class: `new C.n()` produces an instance of `C`
  // whose superclass part is the `S.n` result.
  final parentType = TypeRef.$this(ctx)!;
  final inst = Variable.ssa(
    ctx,
    CreateClass(
      result,
      ctx.library,
      parentName,
      BuiltinValue().push(ctx).ssa,
      SSA('arg_$i'),
      _getFieldIndices(fields).count,
    ),
    parentType,
  );
  if (!isFactory) ctx.pushOp(LinkSuperclass(SSA('arg_${i + 1}'), inst.ssa));
  _compileUnusedFields(ctx, fields, {}, inst.ssa, 0, evaluatedFieldInits);
  initializeBridgeMixins(ctx, fields, inst.ssa);
  if (!isFactory) {
    argSsa.add(pushRuntimeTypeId(ctx, targetType));
    argSsa.add(inst.ssa);
  }
  ctx.pushOp(
    Call(
      DeferredOrOffset.lookupStatic(
        ctx,
        target.sourceLib,
        targetType.name,
        constructorName,
      ),
      argSsa,
      result: ctx.svar('super'),
    ),
  );
  ctx.pushOp(Return(inst.ssa));
  ctx.endScope();
}

/// The superclass's type parameters bound to the instantiated `extends`
/// clause's arguments — `class B extends A<int>` binds `T: int` for the
/// super-constructor call's parameter types.
Map<String, TypeRef> _superclassGenerics(
  CompilerContext ctx,
  DeclarationOrBridge extendsDecl,
  TypeRef? extendsType,
) {
  final args = extendsType == null ? null : interfaceArgumentsOf(extendsType);
  if (args == null || args.isEmpty) return const {};
  final params =
      classLikeClauses(extendsDecl.declaration).$4?.typeParameters ??
      const <TypeParameter>[];
  return {
    for (var i = 0; i < params.length && i < args.length; i++)
      params[i].name.lexeme: args[i],
  };
}
