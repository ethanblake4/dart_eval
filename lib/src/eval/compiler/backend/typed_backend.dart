import 'package:collection/collection.dart';
import '../helpers/formal_parameter.dart';

import '../../ir/string.dart';
import '../../ir/collection.dart' as collection;
import 'dart:typed_data';
import 'package:control_flow_graph/control_flow_graph.dart' as cfg;
import '../../ir/alu.dart' as alu;
import '../../ir/bridge.dart' as bridge;
import '../../ir/flow.dart' as flow;
import '../../ir/function.dart' as fn;
import '../../ir/logic.dart' as logic;
import '../../ir/memory.dart' as memory;
import '../../ir/numeric.dart';
import '../../ir/objects.dart' as objects_ir;
import '../../ir/primitives.dart' as primitives;
import '../../ir/closures.dart' as closures;
import '../../ir/late.dart' as late_ir;
import '../../ir/globals.dart' as globals;
import '../../ir/exception.dart' as exceptions;
import '../../ir/async.dart' as async_ir;
import '../../ir/generators.dart' as generators;
import '../../ir/types.dart' as types_ir;
import '../../runtime/typed/typed_ops.g.dart';
import '../../runtime/typed/typed_program.dart';
import '../../runtime/typed/typed_function.dart';
import '../../runtime/typed/typed_class.dart';
import '../../runtime/typed/typed_call_site.dart';
import '../../runtime/typed/typed_external_call.dart';
import '../../runtime/typed/typed_closure_descriptor.dart';
import '../../runtime/typed/typed_export.dart';
import '../../runtime/typed/typed_global.dart';
import '../../runtime/typed/typed_exception.dart';
import 'package:analyzer/dart/ast/ast.dart';
import '../helpers/default_value.dart';
import '../helpers/fpl.dart';
import '../errors.dart';
import '../type.dart';
import 'package:dart_eval/dart_eval_bridge.dart'
    show BridgeMethodDef, CoreTypes;
import '../context.dart';
import '../optimizer/ssa.dart';
import '../invocation/deferred.dart';
import 'representation.dart';
import 'primitive_optimization.dart';
import 'weak_reachability.dart';
import '../member/member.dart';
import '../member/member_name.dart';

part 'typed_lowering.dart';

List<int> _defaultTypeArguments(CompilerContext context, int functionId) {
  final parameters = context.functionTypeParameters[functionId];
  if (parameters == null || parameters.isEmpty) return const [];
  final defaults = context.typeSystem.instantiateToBounds(parameters);
  return [
    for (final parameter in parameters)
      context.runtimeTypes.idOf(defaults[parameter]!),
  ];
}

bool _sameList<T>(List<T> left, List<T> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

/// Virtual 3-address register operation prior to register allocation and
/// 32-bit word encoding.
final class _RegOp extends cfg.Operation {
  _RegOp(
    this.opcode, {
    this.dst,
    this.src = const [],
    this.imm = 0,
    this.targetBlock,
    this.otherBlock,
    this.terminal = false,
    this.callArgsInt = const [],
    this.callArgsDouble = const [],
    this.callArgsObj = const [],
    this.outIntCount = 0,
    this.outDoubleCount = 0,
    this.outObjCount = 0,
    this.pinnedDst = -1,
    this.pinnedSrc = -1,
  });

  final int opcode;
  final cfg.SSA? dst;
  final List<cfg.SSA> src;
  final int imm;
  final int? targetBlock;
  final int? otherBlock;
  final bool terminal;
  final List<cfg.SSA> callArgsInt;
  final List<cfg.SSA> callArgsDouble;
  final List<cfg.SSA> callArgsObj;
  final int outIntCount;
  final int outDoubleCount;
  final int outObjCount;

  /// Non-negative when this op writes/reads a dedicated pinned local register
  /// (e.g., an exception slot) rather than an allocated SSA variable.
  final int pinnedDst;
  final int pinnedSrc;

  @override
  bool get isConditionalBranch =>
      terminal && targetBlock != null && otherBlock != null;

  @override
  cfg.SSA? get writesTo => dst;

  @override
  Set<cfg.SSA> get readsFrom => {
    ...src,
    ...callArgsInt,
    ...callArgsDouble,
    ...callArgsObj,
  };

  @override
  List<cfg.SSA> get operands => [
    ...src,
    ...callArgsInt,
    ...callArgsDouble,
    ...callArgsObj,
  ];

  @override
  bool get isTerminator => terminal;

  @override
  _RegOp copyWith({cfg.SSA? writesTo, Set<cfg.SSA>? readsFrom}) =>
      copyWithOperands(
        writesTo: writesTo,
        operands: cfg.renameOperands(operands, this.readsFrom, readsFrom),
      );

  @override
  _RegOp copyWithOperands({cfg.SSA? writesTo, List<cfg.SSA>? operands}) {
    final ops = operands ?? this.operands;
    final sLen = src.length;
    final iLen = callArgsInt.length;
    final dLen = callArgsDouble.length;
    return _RegOp(
      opcode,
      dst: writesTo ?? dst,
      src: ops.sublist(0, sLen),
      imm: imm,
      targetBlock: targetBlock,
      otherBlock: otherBlock,
      terminal: terminal,
      callArgsInt: ops.sublist(sLen, sLen + iLen),
      callArgsDouble: ops.sublist(sLen + iLen, sLen + iLen + dLen),
      callArgsObj: ops.sublist(sLen + iLen + dLen),
      outIntCount: outIntCount,
      outDoubleCount: outDoubleCount,
      outObjCount: outObjCount,
      pinnedDst: pinnedDst,
      pinnedSrc: pinnedSrc,
    );
  }

  _RegOp retarget(int oldBlock, int newBlock) => _RegOp(
    opcode,
    dst: dst,
    src: src,
    imm: imm,
    targetBlock: targetBlock == oldBlock ? newBlock : targetBlock,
    otherBlock: otherBlock == oldBlock ? newBlock : otherBlock,
    terminal: terminal,
    callArgsInt: callArgsInt,
    callArgsDouble: callArgsDouble,
    callArgsObj: callArgsObj,
    outIntCount: outIntCount,
    outDoubleCount: outDoubleCount,
    outObjCount: outObjCount,
    pinnedDst: pinnedDst,
    pinnedSrc: pinnedSrc,
  );
}

/// Lowers an entrypoint to 32-bit 3-address register-windowed bytecode.
/// Unsupported operations are rejected before a program can execute.
class TypedBackend {
  TypedBackend(this.context, {this.onPhase});

  final void Function(String)? onPhase;
  final CompilerContext context;
  final integers = <int>[];
  final _integerIndices = <int, int>{};
  final doubles = <double>[];
  final objects = <Object?>[];
  final _objectIndices = <Object?, int>{};
  final _lateFieldDescriptors = <(int, String, bool), int>{};
  final _classIndices = <(int, String), int>{};
  final _callSites = <TypedCallSite>[];
  final _closures = <TypedClosureDescriptor>[];
  Set<int>? _strongFunctions;
  final _closureCalls = <TypedClosureCall>[];
  final _externalCalls = <TypedExternalCall>[];
  final _exceptionRegions = <TypedExceptionRegion>[];
  final _completionJumps = <TypedCompletionJump>[];
  Map<int, int> functionIndices = {};

  TypedProgram compile(String library, String function) {
    return compileEntrypoints([(library, function)]);
  }

  int _entrypointLibraryId(int libraryId, String function) =>
      context.topLevelDeclarationPositions[libraryId]?.containsKey(function) ==
          true
      ? libraryId
      : context.exportedDeclarationLibraries[libraryId]?[function] ?? libraryId;

  TypedProgram compileEntrypoints(Iterable<(String, String)> entrypoints) {
    final roots = entrypoints.toList();
    final reachable = <int>[];
    final seen = <int>{};
    for (final (library, function) in roots) {
      final libraryId = context.libraryMap[library];
      final targetLib = libraryId == null
          ? null
          : _entrypointLibraryId(libraryId, function);
      final id = context.topLevelDeclarationPositions[targetLib]?[function];
      if (id == null) {
        throw ArgumentError('Unknown entrypoint $library::$function');
      }
      if (seen.add(id)) reachable.add(id);
    }
    if (reachable.isEmpty) {
      throw ArgumentError('No typed entrypoints were found');
    }
    final rootIds = {...seen};
    if (context.hasWeakTearOffReferences) {
      for (final graph in context.ssaFunctionGraphs.values) {
        graph.removeUnusedDefines(
          canRemove: (op) =>
              op is cfg.Assign ||
              op is objects_ir.InternConst ||
              op is closures.CreateClosure && op.captures.isEmpty,
        );
      }
    }
    final classAllocations = <objects_ir.CreateClass>[];
    final reachableGlobals = <int>{};

    var scanned = 0;
    void extendReachable() {
      for (; scanned < reachable.length; scanned++) {
        final functionId = reachable[scanned];
        final graph = prepareFunctionSSA(context, functionId);
        // Hidden default thunks are referenced by closure descriptors and
        // exports rather than call ops.
        for (final param
            in context.functionParameters[functionId] ??
                const <FormalParameter>[]) {
          final thunk = context.defaultThunkCache[param.defaultClause?.value];
          if (thunk != null && seen.add(thunk)) {
            reachable.add(thunk);
          }
        }
        for (final block in graph.graph.vertices) {
          for (final op in graph[block]!.code) {
            if (op is flow.Call || op is closures.CreateClosure) {
              if (op is closures.CreateClosure && op.weak) continue;
              final callee = _resolveFunction(switch (op) {
                flow.Call(:final target) => target,
                closures.CreateClosure(:final target) => target,
                _ => throw StateError('Unreachable callable'),
              });
              if (seen.add(callee)) reachable.add(callee);
              if (op is closures.CreateClosure) {
                for (final thunk in op.defaultThunks) {
                  if (thunk >= 0 && seen.add(thunk)) {
                    reachable.add(thunk);
                  }
                }
              }
            } else if (op is globals.LoadGlobal || op is globals.SetGlobal) {
              final index = switch (op) {
                globals.LoadGlobal(:final index) => index,
                globals.SetGlobal(:final index) => index,
                _ => throw StateError('Unreachable global operation'),
              };
              final initializer = context.runtimeGlobalInitializerMap[index];
              reachableGlobals.add(index);
              if (initializer != null && seen.add(initializer)) {
                reachable.add(initializer);
              }
            } else if (op is objects_ir.CreateClass) {
              final key = (op.library, op.name);
              if (_classIndices.containsKey(key)) continue;
              _classIndices[key] = classAllocations.length;
              classAllocations.add(op);
              final members =
                  context.instanceDeclarationPositions[op.library]![op.name]!;
              for (final group in members.values) {
                for (final target in group.values) {
                  if (target >= 0 && seen.add(target)) reachable.add(target);
                }
              }
            }
          }
        }
      }
    }

    extendReachable();
    // Member descriptors resolve parameter defaults eagerly; minting a
    // default thunk can introduce new functions (and their callees) after
    // the first pass, so resolve them here and resume the walk.
    for (final allocation in classAllocations) {
      final memberGroups = context
          .instanceDeclarationPositions[allocation.library]![allocation.name]!;
      for (final group in memberGroups.values) {
        for (final id in group.values) {
          if (id < 0) continue;
          for (final param
              in context.functionParameters[id] ?? const <FormalParameter>[]) {
            final (_, thunk) = compileParameterDefault(
              context,
              allocation.library,
              param,
              bound: !hasFormalParameterAnnotation(param)
                  ? null
                  : _tryFormalParameterType(context, allocation.library, param),
            );
            if (thunk >= 0 && seen.add(thunk)) {
              reachable.add(thunk);
            }
          }
        }
      }
    }
    extendReachable();
    if (context.hasWeakTearOffReferences) {
      _strongFunctions = strongFunctions(context, rootIds, _resolveFunction);
      for (final id in _strongFunctions!) {
        if (seen.add(id)) reachable.add(id);
      }
      extendReachable();
    }
    final indices = {
      for (var i = 0; i < reachable.length; i++) reachable[i]: i,
    };
    functionIndices = indices;
    final libraries = {
      for (final entry in context.libraryMap.entries) entry.value: entry.key,
    };
    final classes = <TypedClass>[
      for (final allocation in classAllocations)
        TypedClass(
          allocation.name,
          library: libraries[allocation.library]!,
          valueCount: allocation.valuesLength,
          hasBridgeCallMethod: _hasBridgeCallMethod(allocation),
          noSuchMethodForwarders:
              context.noSuchMethodForwarders[(
                allocation.library,
                allocation.name,
              )] ??
              const {},
          getters: _classMembers(allocation, MemberKind.getter, indices),
          setters: _classMembers(allocation, MemberKind.setter, indices),
          methods: _classMembers(allocation, MemberKind.method, indices),
        ),
    ];
    onPhase?.call('bytecode reachability, SSA and class metadata');
    final compiled = [
      for (final functionId in reachable) _compileFunction(functionId, indices),
    ];
    onPhase?.call('bytecode lowering');
    // Function indices that already own a bound-receiver descriptor — a
    // member whose entry here would duplicate it is skipped once per set
    // rather than scanning `_closures` per member.
    final boundReceiverIds = <int>{
      for (final d in _closures)
        if (d.boundReceiver) d.functionId,
    };
    for (final allocation in classAllocations) {
      final memberGroups = context
          .instanceDeclarationPositions[allocation.library]![allocation.name]!;
      final memberIds = <int>{
        for (final group in memberGroups.values) ...group.values,
      };
      final memberKinds = <int, (String, MemberKind)>{
        for (final kind in const [MemberKind.setter, MemberKind.method])
          for (final entry in memberGroups[kind]!.entries)
            entry.value: (entry.key, kind),
      };
      final declaringType =
          context.visibleTypes[allocation.library]?[allocation.name];
      for (final id in memberIds) {
        if (id < 0 || boundReceiverIds.contains(indices[id])) {
          continue;
        }
        final parameters =
            context.functionParameters[id] ?? const <FormalParameter>[];
        final positional = parameters.where((p) => p.isPositional).toList();
        final named = parameters.where((p) => p.isNamed).toList();
        final syntheticPositionalCount = parameters.isEmpty
            ? context.functionSignatures[id]!.parameters.length - 1
            : 0;
        final parameterTypes =
            context.functionParameterTypes[id] ??
            List.filled(
              positional.length + named.length + syntheticPositionalCount,
              CoreTypes.dynamic.ref(context),
            );
        (Object?, int) defaultValue(FormalParameter p) {
          final (value, thunk) = compileParameterDefault(
            context,
            allocation.library,
            p,
            // The declared type gives default expressions their context
            // type (`[C c = .zero]`); a type that references the callee's
            // own type parameters can't resolve here — leave it unbound.
            bound: !hasFormalParameterAnnotation(p)
                ? null
                : _tryFormalParameterType(context, allocation.library, p),
          );
          final annotation = p.type;
          return (
            value is int &&
                    annotation is NamedType &&
                    annotation.name.lexeme == 'double'
                ? value.toDouble()
                : value,
            thunk,
          );
        }

        final positionalDefaults = positional.map(defaultValue).toList();
        final namedDefaults = named.map(defaultValue).toList();

        boundReceiverIds.add(indices[id]!);
        _closures.add(
          TypedClosureDescriptor(
            indices[id]!,
            captureCount: 1,
            positionalCount: positional.length + syntheticPositionalCount,
            requiredPositional:
                positional.where((p) => p.isRequired).length +
                syntheticPositionalCount,
            namedNames: named.map(formalParameterName).toList(),
            requiredNamed: named
                .where((p) => p.isRequired)
                .map(formalParameterName)
                .toList(),
            positionalDefaults: [
              ...positionalDefaults.map((d) => d.$1),
              ...List<Object?>.filled(syntheticPositionalCount, null),
            ],
            namedDefaults: [for (final d in namedDefaults) d.$1],
            defaultThunks: () {
              final thunks = [
                for (final d in positionalDefaults)
                  d.$2 < 0 ? -1 : indices[d.$2]!,
                ...List<int>.filled(syntheticPositionalCount, -1),
                for (final d in namedDefaults) d.$2 < 0 ? -1 : indices[d.$2]!,
              ];
              return thunks.every((t) => t < 0) ? const <int>[] : thunks;
            }(),
            parameterTypeIds: [
              for (final type in parameterTypes)
                type.isSpec(CoreTypes.dynamic) ||
                        type.isSpec(CoreTypes.voidType)
                    ? -1
                    : context.runtimeTypes.idOf(type),
            ],
            parameterTypeParameterIndices: [
              for (final type in parameterTypes)
                type is TypeParameterTypeRef && type.parameter.owner.isClassLike
                    ? type.parameter.index
                    : -1,
            ],
            parameterNullable: [
              for (final type in parameterTypes) type.nullable,
            ],
            typeParameterBounds: [
              for (final parameter
                  in context.functionTypeParameters[id] ??
                      const <TypeParameterDef>[])
                context.runtimeTypes.idOf(
                  parameter.bound ?? CoreTypes.dynamic.ref(context),
                ),
            ],
            defaultTypeArguments: _defaultTypeArguments(context, id),
            runtimeTypeId: context.runtimeTypes.idOf(switch (memberKinds[id]) {
              (final name, final kind) =>
                context.memberLookup.tearOffRuntimeSignature(
                  declaringType,
                  name,
                  kind,
                  context.functionRuntimeTypes[id] ??
                      CoreTypes.function.ref(context),
                  parameters,
                  parameterTypes,
                ),
              _ =>
                context.functionRuntimeTypes[id] ??
                    CoreTypes.function.ref(context),
            }),
            hasEnvironment: false,
            boundReceiver: true,
          ),
        );
      }
    }
    // Inherited bodies share a function id, but an implementing subclass can
    // contribute covariance that changes its bound method's runtime signature.
    final boundSignatures = <int, Set<int>>{};
    for (final descriptor in _closures) {
      if (descriptor.boundReceiver) {
        boundSignatures
            .putIfAbsent(descriptor.functionId, () => <int>{})
            .add(descriptor.runtimeTypeId);
      }
    }
    for (
      var i = 0;
      boundSignatures.isNotEmpty && i < classAllocations.length;
      i++
    ) {
      final allocation = classAllocations[i];
      final type = classes[i];
      final overrides = <int, int>{};
      final receiverType =
          context.visibleTypes[allocation.library]?[allocation.name];
      final methods = <String, int>{};
      if (receiverType != null) {
        for (final owner in [
          receiverType,
          ...context.typeSystem.superclassChain(receiverType),
        ]) {
          final declared =
              context.instanceDeclarationPositions[owner.file]?[owner
                  .name]?[MemberKind.method];
          if (declared == null) continue;
          for (final entry in declared.entries) {
            methods.putIfAbsent(entry.key, () => entry.value);
          }
        }
      }
      for (final entry in methods.entries) {
        final id = entry.value;
        if (id < 0) continue;
        final functionId = indices[id]!;
        final signatures = boundSignatures[functionId];
        if (signatures == null) continue;
        final signature = context.memberLookup.tearOffRuntimeSignature(
          receiverType,
          entry.key,
          MemberKind.method,
          context.functionRuntimeTypes[id] ?? CoreTypes.function.ref(context),
          context.functionParameters[id] ?? const <FormalParameter>[],
          context.functionParameterTypes[id],
        );
        final runtimeTypeId = context.runtimeTypes.idOf(signature);
        if (signatures.any((id) => id != runtimeTypeId)) {
          overrides[functionId] = runtimeTypeId;
        }
      }
      if (overrides.isEmpty) continue;
      classes[i] = TypedClass(
        type.name,
        library: type.library,
        valueCount: type.valueCount,
        hasBridgeCallMethod: type.hasBridgeCallMethod,
        noSuchMethodForwarders: type.noSuchMethodForwarders,
        methods: type.methods,
        getters: type.getters,
        setters: type.setters,
        methodRuntimeTypes: overrides,
      );
    }
    var totalWords = 0;
    for (final function in compiled) {
      totalWords += function.code.length;
    }
    final allCode = Int32List(totalWords);
    final functions = <TypedFunction>[];
    var fieldSlotCount = 0;
    var cursor = 0;
    for (var index = 0; index < compiled.length; index++) {
      final function = compiled[index];
      final functionId = reachable[index];
      final base = cursor;
      final code = function.code;
      allCode.setRange(cursor, cursor + code.length, code);
      cursor += code.length;
      if (function.fieldSlotCount > fieldSlotCount) {
        fieldSlotCount = function.fieldSlotCount;
      }
      functions.add(
        TypedFunction(
          base,
          debugName: context.functionDisplayNames[functionId],
          intLocals: function.locals[0],
          doubleLocals: function.locals[1],
          objectLocals: function.locals[2],
          intFrameSize: function.frameSizes[0],
          doubleFrameSize: function.frameSizes[1],
          objectFrameSize: function.frameSizes[2],
          extraIntSpills: function.extraSpills[0],
          extraDoubleSpills: function.extraSpills[1],
          extraObjectSpills: function.extraSpills[2],
          argumentKinds: function.argumentKinds,
          typeParameterOwners: [
            for (final parameter
                in context.functionTypeParameters[functionId] ??
                    const <TypeParameterDef>[])
              context.runtimeTypes.ownerIdOf(parameter.owner),
          ],
          resultKind: function.resultKind,
        ),
      );
    }
    return TypedProgram(
      allCode,
      integers: integers,
      doubles: doubles,
      objects: objects,
      functions: functions,
      classes: classes,
      fieldSlotCount: fieldSlotCount,
      callSites: _callSites,
      externalCalls: _externalCalls,
      closures: _closures,
      closureCalls: _closureCalls,
      exceptionRegions: [
        for (final region in _exceptionRegions)
          TypedExceptionRegion(
            region.functionId,
            catchTarget: region.catchTarget < 0
                ? -1
                : region.catchTarget + functions[region.functionId].entry,
            finallyTarget: region.finallyTarget < 0
                ? -1
                : region.finallyTarget + functions[region.functionId].entry,
          ),
      ],
      completionJumps: [
        for (final jump in _completionJumps)
          TypedCompletionJump(
            jump.functionId,
            jump.target + functions[jump.functionId].entry,
            jump.targetDepth,
          ),
      ],
      globals: [
        for (var index = 0; index < context.globalIndex; index++)
          TypedGlobal(
            initializerFunction:
                indices[context.runtimeGlobalInitializerMap[index]] ?? -1,
            kind: reachableGlobals.contains(index)
                ? TypedArgumentKind.values[(context
                              .globalRepresentations[index] ??
                          MachineRepresentation.object)
                      .index]
                : TypedArgumentKind.object,
            isLate: context.globalsLate.contains(index),
            isFinal: context.globalsFinal.contains(index),
            name: context.globalNames[index] ?? '$index',
          ),
      ],
      exports: [
        for (final (library, name) in roots)
          if (!_isEnumConstructor(library, name))
            _export(library, name, indices),
      ],
    );
  }

  Declaration? _constructorOwner(String library, String name) {
    final libraryId = _entrypointLibraryId(context.libraryMap[library]!, name);
    final declarations = context.topLevelDeclarationsMap[libraryId]!;
    final declaration = declarations[name]?.declaration;
    if (declaration is ConstructorDeclaration) {
      // The export name's prefix is the owning class — for a class type
      // alias's forwarding constructor `C.n` that's the alias `C`, not the
      // class declaring the target constructor `S.n`.
      final owner =
          declarations[name.substring(0, name.lastIndexOf('.'))]?.declaration ??
          declaration.parent?.parent;
      return owner is Declaration ? owner : null;
    }
    if (!name.endsWith('.')) return null;
    final owner = declarations[name.substring(0, name.length - 1)]?.declaration;
    return owner is ClassDeclaration ||
            owner is EnumDeclaration ||
            owner is ClassTypeAlias
        ? owner
        : null;
  }

  bool _isEnumConstructor(String library, String name) =>
      _constructorOwner(library, name) is EnumDeclaration;

  TypedExport _export(String library, String name, Map<int, int> indices) {
    final libraryId = _entrypointLibraryId(context.libraryMap[library]!, name);
    final functionId = context.topLevelDeclarationPositions[libraryId]![name]!;
    final parameters =
        context.functionParameters[functionId] ?? const <FormalParameter>[];
    final declarations = context.topLevelDeclarationsMap[libraryId]!;
    final decOrBridge = declarations[name];
    var declaration = decOrBridge?.declaration;
    var parameterLibrary = libraryId;
    var parameterHost = declaration;
    final constructorOwner = _constructorOwner(library, name);
    // A synthesized forwarding constructor on a class type alias mirrors the
    // superclass constructor's parameters, whose annotations resolve in the
    // callee's library and type-parameter scope — the same scope
    // compileAliasForwardingConstructor resolved them in.
    var calleeTypeParameters = <String, TypeRef>{
      if (declaration == null)
        for (final parameter
            in context.functionTypeParameters[functionId] ??
                const <TypeParameterDef>[])
          parameter.name: TypeParameterTypeRef(parameter),
    };
    if (declaration is ConstructorDeclaration &&
        constructorOwner is ClassTypeAlias) {
      // A class type alias can't declare constructors — a constructor
      // declaration under it is a synthesized forwarder whose parameters
      // mirror the callee's signature, resolved in the callee's library and
      // type-parameter scope (compileAliasForwardingConstructor).
      final calleeDecl = declaration.parent?.parent;
      if (calleeDecl is Declaration &&
          declarationName(calleeDecl) != declarationName(constructorOwner)) {
        parameterHost = declaration;
        parameterLibrary = decOrBridge?.sourceLib ?? parameterLibrary;
        calleeTypeParameters = classTypeParameterRefs(
          context,
          parameterLibrary,
          declarationName(calleeDecl),
          classLikeClauses(calleeDecl).$4,
        );
      }
    }
    final typeParameters = switch (constructorOwner) {
      null => switch (declaration) {
        FunctionDeclaration(:final functionExpression) =>
          functionExpression.typeParameters?.typeParameters,
        MethodDeclaration(:final typeParameters) =>
          typeParameters?.typeParameters,
        _ => null,
      },
      _ => classLikeClauses(constructorOwner).$4?.typeParameters,
    };
    return context.withTypeParameters(
      libraryId,
      constructorOwner == null
          ? switch (declaration) {
              FunctionDeclaration(:final functionExpression) =>
                TypeParameterOwner(
                  TypeParameterOwnerKind.function,
                  libraryId,
                  name,
                  functionExpression.offset,
                ),
              MethodDeclaration() => TypeParameterOwner(
                TypeParameterOwnerKind.method,
                libraryId,
                name,
                declaration.offset,
              ),
              _ => null,
            }
          : TypeParameterOwner(
              TypeParameterOwnerKind.classLike,
              libraryId,
              declarationName(constructorOwner),
            ),
      typeParameters,
      () {
        final isGenerativeConstructor =
            (constructorOwner is ClassDeclaration ||
                constructorOwner is ClassTypeAlias) &&
            (declaration is! ConstructorDeclaration ||
                declaration.factoryKeyword == null);
        return TypedExport(
          library,
          name,
          indices[functionId]!,
          generativeConstructorRuntimeTypeId: isGenerativeConstructor
              ? context.runtimeTypes.idOf(
                  TypeRef.lookupDeclaration(
                    context,
                    libraryId,
                    constructorOwner!,
                  ),
                )
              : -1,
          parameters: [
            for (final parameter in parameters)
              _exportParameter(
                parameterLibrary,
                parameter,
                parameterHost,
                indices,
                typeParameters: calleeTypeParameters,
              ),
          ],
        );
      },
    );
  }

  TypedExportParameter _exportParameter(
    int library,
    FormalParameter parameter,
    Declaration? host,
    Map<int, int> indices, {
    Map<String, TypeRef> typeParameters = const {},
  }) {
    final (declared, _) = getFormalParameterType(
      context,
      parameter,
      library,
      host,
      typeParameters: typeParameters,
    );
    final type = declared ?? CoreTypes.dynamic.ref(context);
    var (defaultValue, defaultThunk) = compileParameterDefault(
      context,
      library,
      parameter,
      bound: type,
    );
    final runtimeType = type.erasedExtensionType;
    if (defaultValue is int && runtimeType.isSpec(CoreTypes.double)) {
      defaultValue = defaultValue.toDouble();
    }
    return TypedExportParameter(
      formalParameterName(parameter),
      isRequired: parameter.isRequired,
      nullable: runtimeType.hasNullableRepresentation,
      typeName: runtimeType.name,
      typeLibrary:
          context.libraryMap.entries
              .firstWhereOrNull((entry) => entry.value == runtimeType.file)
              ?.key ??
          // Structural types (records, function types) carry file: -1.
          '',
      runtimeTypeId: context.runtimeTypes.idOf(type),
      defaultValue: defaultValue,
      defaultThunk: defaultThunk < 0 ? -1 : indices[defaultThunk]!,
    );
  }

  bool _hasBridgeCallMethod(objects_ir.CreateClass allocation) {
    final type =
        context.visibleTypes[allocation.library]?[allocation.name] ??
        context.types.find(allocation.library, allocation.name)?.rawType;
    if (type == null) return false;
    const method = MemberName('call', MemberKind.method);
    const getter = MemberName('call', MemberKind.getter);
    // Interface declarations promise a member but do not implement it.
    for (final link in [type, ...context.typeSystem.superclassChain(type)]) {
      final declaration =
          nominalDeclOf(link) ?? context.types.find(link.file, link.name);
      final member =
          declaration?.declaredMember(method) ??
          declaration?.declaredMember(getter);
      if (member == null) continue;
      // Stop at the nearest declaration: a callable field/getter is not
      // an implicit call method, even if an ancestor declares a method.
      return member is BridgeMember &&
          member.name.kind == MemberKind.method &&
          member.def is BridgeMethodDef &&
          !member.isStatic;
    }
    return false;
  }

  Map<String, int> _classMembers(
    objects_ir.CreateClass allocation,
    MemberKind kind,
    Map<int, int> indices,
  ) {
    final members =
        context.instanceDeclarationPositions[allocation.library]![allocation
            .name]![kind]!;
    return {
      for (final entry in members.entries)
        if (entry.value >= 0) entry.key: indices[entry.value]!,
    };
  }

  int _resolveFunction(DeferredOrOffset target) {
    final id = target.resolveFunctionId(context);
    if (id == null || !context.functionGraphs.containsKey(id)) {
      throw UnsupportedError(
        'Typed direct-call target $target className=${target.className} kind=${target.methodType}',
      );
    }
    return id;
  }

  _FunctionCode _compileFunction(int id, Map<int, int> functionIndices) {
    final session = _LoweringSession(this, id, functionIndices);
    session.lower();
    session.fuseComparisonBranches();
    return session.emit();
  }

  int _object(Object? value) {
    final cached = _objectIndices[value];
    if (cached != null) return cached;
    final index = objects.length;
    objects.add(value);
    _objectIndices[value] = index;
    return index;
  }

  // Contiguous scalar constants work in raw and serialized typed programs.
  int _lateFieldDescriptor(
    int field,
    String name, {
    bool initializing = false,
  }) => _lateFieldDescriptors.putIfAbsent((field, name, initializing), () {
    final index = objects.length;
    objects.addAll([field, name, initializing]);
    return index;
  });

  int _integer(int value) {
    final cached = _integerIndices[value];
    if (cached != null) return cached;
    final index = integers.length;
    integers.add(value);
    _integerIndices[value] = index;
    return index;
  }

  int _numericOpcode(
    MachineRepresentation representation,
    NumericOperator operator,
  ) {
    final integer = representation == MachineRepresentation.integer;
    return switch (operator) {
      NumericOperator.lessThan => integer ? TypedOp.intLt : TypedOp.doubleLt,
      NumericOperator.lessThanOrEqual =>
        integer ? TypedOp.intLte : TypedOp.doubleLte,
      NumericOperator.greaterThan => integer ? TypedOp.intGt : TypedOp.doubleGt,
      NumericOperator.greaterThanOrEqual =>
        integer ? TypedOp.intGte : TypedOp.doubleGte,
      NumericOperator.equal => integer ? TypedOp.intEq : TypedOp.doubleEq,
      NumericOperator.notEqual => integer ? TypedOp.intNe : TypedOp.doubleNe,
      NumericOperator.add => integer ? TypedOp.intAdd : TypedOp.doubleAdd,
      NumericOperator.subtract => integer ? TypedOp.intSub : TypedOp.doubleSub,
      NumericOperator.multiply => integer ? TypedOp.intMul : TypedOp.doubleMul,
      NumericOperator.divide when !integer => TypedOp.doubleDiv,
      NumericOperator.truncatingDivide when integer => TypedOp.intDiv,
      NumericOperator.modulo when integer => TypedOp.intMod,
      NumericOperator.bitAnd when integer => TypedOp.intAnd,
      NumericOperator.bitOr when integer => TypedOp.intOr,
      NumericOperator.bitXor when integer => TypedOp.intXor,
      NumericOperator.shiftLeft when integer => TypedOp.intShl,
      NumericOperator.shiftRight when integer => TypedOp.intShr,
      NumericOperator.unsignedShiftRight when integer => TypedOp.intUshr,
      _ => throw UnsupportedError(
        'Typed numeric operation $representation $operator',
      ),
    };
  }

  int _double(double value) {
    // Keep bit-distinct constants such as -0.0 separate.
    doubles.add(value);
    return doubles.length - 1;
  }
}

/// Resolves formal annotations while tolerating references to the
/// callee's own type parameters, which aren't resolvable at emit time.
TypeRef? _tryFormalParameterType(
  CompilerContext ctx,
  int library,
  FormalParameter parameter,
) {
  try {
    return ctx.typeFactory.formalParameterAnnotationType(library, parameter);
  } on CompileError {
    return null;
  }
}
