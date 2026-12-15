part of 'typed_backend.dart';

/// Per-function lowering, register allocation, and 32-bit word emission.
class _LoweringSession {
  _LoweringSession(this.b, this.id, this.functionIndices) {
    firstRegion = b._exceptionRegions.length;
    firstCompletion = b._completionJumps.length;

    sourceGraph = b.context.ssaFunctionGraphs[id]!.clone(refresh: false);
    optimizePrimitives(
      sourceGraph,
      filledListConstructorId:
          b.context.bridgeStaticFunctionIndices[b
              .context
              .libraryMap['dart:core']]?['List.filled'],
    );
    representations = analyzeRepresentations(
      sourceGraph,
      functions: b.context.functionSignatures,
      globalRepresentations: b.context.globalRepresentations,
      functionId: id,
      resolveFunction: b._resolveFunction,
    );

    final sourceOperations = [
      for (final blockId in sourceGraph.graph.vertices)
        ...sourceGraph[blockId]!.code,
    ];

    signature = b.context.functionSignatures[id]!;
    argumentKinds = [
      for (final representation in signature.parameters)
        TypedArgumentKind.values[representation.index],
    ];
    layout = TypedCallLayout(argumentKinds);

    // Collect exception slots per bank. When a bank has <= 64 params + slots,
    // keep them in dedicated pinned local registers for zero-overhead moves;
    // for giant functions with hundreds of try/await-for regions, place them
    // in the 16-bit extra*Spills bank so they never crowd the 254-reg window.
    final paramCounts = [
      layout.intCount,
      layout.doubleCount,
      layout.objectCount,
    ];
    for (final operation in sourceOperations) {
      final slot = switch (operation) {
        exceptions.StoreExceptionSlot(:final slot) ||
        exceptions.LoadExceptionSlot(:final slot) => slot,
        _ => null,
      };
      if (slot == null || exceptionSlots.containsKey(slot)) continue;
      final bank = _bankOf(slot.representation);
      exceptionSlots[slot] = exceptionSlotCounts[bank]++;
    }
    for (var bank = 0; bank < 3; bank++) {
      excInExtra[bank] = paramCounts[bank] + exceptionSlotCounts[bank] > 64;
    }

    nativeLists.addAll(
      inferNativeListValues(sourceOperations, throughUnbox: true),
    );
    graph = sourceGraph;

    for (final blockId in graph.graph.vertices) {
      for (final op in graph[blockId]!.code.whereType<exceptions.EnterTry>()) {
        final index = b._exceptionRegions.length;
        regionIndices[op] = index;
        if (op.catchTarget != null) catchRegionIndices[op.catchTarget!] = index;
        b._exceptionRegions.add(
          TypedExceptionRegion(
            functionIndices[id]!,
            catchTarget: op.catchTarget == null
                ? -1
                : graph[op.catchTarget!]!.id!,
            finallyTarget: op.finallyTarget == null
                ? -1
                : graph[op.finallyTarget!]!.id!,
          ),
        );
      }
    }
  }

  final TypedBackend b;
  final int id;
  final Map<int, int> functionIndices;

  late final cfg.ControlFlowGraph sourceGraph;
  late final cfg.ControlFlowGraph graph;
  late final Map<cfg.SSA, MachineRepresentation> representations;
  late final TypedCallLayout layout;
  late final List<TypedArgumentKind> argumentKinds;
  late final MachineFunctionSignature signature;

  final exceptionSlotCounts = [0, 0, 0];
  final excInExtra = [false, false, false];
  final exceptionSlots = <exceptions.ExceptionSlot, int>{};
  final nativeLists = <cfg.SSA>{};
  final regionIndices = <exceptions.EnterTry, int>{};
  final catchRegionIndices = <String, int>{};
  final parameterPins = <cfg.SSA, int>{};
  late var firstRegion = 0;
  late var firstCompletion = 0;
  var temporaryCounter = 0;
  var maxFieldSlot = 0;

  static int _bankOf(MachineRepresentation rep) => switch (rep) {
    MachineRepresentation.integer || MachineRepresentation.boolean => 0,
    MachineRepresentation.doublePrecision => 1,
    MachineRepresentation.string || MachineRepresentation.object => 2,
  };

  cfg.SSA value(cfg.SSA input) {
    final representation = representations[input];
    if (representation == null) {
      throw UnsupportedError(
        'Typed register representation for $input: $representation',
      );
    }
    return cfg.SSA(
      input.name,
      version: input.version,
      type: _bankOf(representation),
    );
  }

  cfg.SSA temp(String name, int bank) =>
      cfg.SSA('typed:$name${temporaryCounter++}', version: 0, type: bank);

  void _recordField(int index) {
    if (index + 1 > maxFieldSlot) maxFieldSlot = index + 1;
  }

  /// Widens a native int/double/bool value into an object-bank temporary for
  /// raw capture cell storage.
  cfg.SSA _rawScalarToObj(
    cfg.SSA source,
    MachineRepresentation rep,
    List<cfg.Operation> out,
  ) {
    final dst = temp('rawObj', 2);
    final op = switch (rep) {
      MachineRepresentation.integer => TypedOp.objFromIntRaw,
      MachineRepresentation.doublePrecision => TypedOp.objFromDoubleRaw,
      MachineRepresentation.boolean => TypedOp.objFromBoolRaw,
      _ => throw StateError('Unexpected scalar rep $rep'),
    };
    out.add(_RegOp(op, dst: dst, src: [value(source)]));
    return dst;
  }

  void _lowerCreateClosure(closures.CreateClosure op, List<cfg.Operation> out) {
    final sourceFunctionId = b._resolveFunction(op.target);
    if (op.weak && !b._strongFunctions!.contains(sourceFunctionId)) {
      out.add(_RegOp(TypedOp.objNull, dst: value(op.result)));
      return;
    }
    final index = b._closures.length;
    b._closures.add(
      TypedClosureDescriptor(
        functionIndices[sourceFunctionId]!,
        captureCount: op.captures.length,
        positionalCount: op.positionalCount,
        requiredPositional: op.requiredPositional,
        namedNames: op.namedNames,
        requiredNamed: op.requiredNamed,
        hasEnvironment: op.hasEnvironment,
        boundReceiver: op.boundReceiver,
        isInstantiationAdapter: op.isInstantiationAdapter,
        instantiationTypeArguments: op.instantiationTypeArguments,
        positionalDefaults: op.positionalDefaults.isEmpty
            ? List.filled(op.positionalCount, null)
            : op.positionalDefaults,
        namedDefaults: op.namedDefaults.isEmpty
            ? List.filled(op.namedNames.length, null)
            : op.namedDefaults,
        defaultThunks: op.defaultThunks.every((t) => t < 0)
            ? const []
            : [
                for (final t in op.defaultThunks)
                  t < 0 ? -1 : functionIndices[t]!,
              ],
        parameterTypeIds: [
          for (final type
              in b.context.functionParameterTypes[sourceFunctionId] ??
                  const <TypeRef>[])
            type.isSpec(CoreTypes.dynamic) || type.isSpec(CoreTypes.voidType)
                ? -1
                : b.context.runtimeTypes.idOf(type),
        ],
        parameterTypeParameterIndices: [
          for (final type
              in b.context.functionParameterTypes[sourceFunctionId] ??
                  const <TypeRef>[])
            type is TypeParameterTypeRef && type.parameter.owner.isClassLike
                ? type.parameter.index
                : -1,
        ],
        parameterNullable: [
          for (final type
              in b.context.functionParameterTypes[sourceFunctionId] ??
                  const <TypeRef>[])
            type.nullable,
        ],
        typeParameterBounds: [
          for (final parameter
              in b.context.functionTypeParameters[sourceFunctionId] ??
                  const <TypeParameterDef>[])
            b.context.runtimeTypes.idOf(
              parameter.bound ?? CoreTypes.dynamic.ref(b.context),
            ),
        ],
        defaultTypeArguments: _defaultTypeArguments(
          b.context,
          sourceFunctionId,
        ),
        runtimeTypeId: op.runtimeTypeId < 0
            ? b.context.runtimeTypes.idOf(CoreTypes.function.ref(b.context))
            : op.runtimeTypeId,
      ),
    );
    out.add(
      _RegOp(
        TypedOp.createClosure,
        dst: value(op.result),
        imm: index,
        callArgsObj: [for (final cap in op.captures) value(cap)],
        outObjCount: op.captures.length,
      ),
    );
  }

  void _lowerDynamicMember(cfg.Operation op, List<cfg.Operation> out) {
    final (
      receiver,
      name,
      arguments,
      positionalCount,
      namedNames,
      callerLibrary,
      typeArguments,
      kind,
    ) = switch (op) {
      objects_ir.InvokeDynamic(
        :final object,
        :final name,
        :final args,
        :final positionalCount,
        :final namedNames,
        :final callerLibrary,
        :final typeArguments,
      ) =>
        (
          object,
          name,
          args,
          positionalCount,
          namedNames,
          b.context.libraryMap.entries
              .singleWhere((entry) => entry.value == callerLibrary)
              .key,
          typeArguments,
          TypedMemberKind.method,
        ),
      objects_ir.LoadPropertyDynamic(
        :final object,
        :final name,
        :final callerLibrary,
      ) =>
        (
          object,
          name,
          <cfg.SSA>[],
          0,
          const <String>[],
          callerLibrary < 0
              ? ''
              : b.context.libraryMap.entries
                    .singleWhere((entry) => entry.value == callerLibrary)
                    .key,
          const <int>[],
          TypedMemberKind.getter,
        ),
      objects_ir.SetPropertyDynamic(
        :final object,
        :final name,
        :final variable,
        :final callerLibrary,
      ) =>
        (
          object,
          name,
          [variable],
          1,
          const <String>[],
          callerLibrary < 0
              ? ''
              : b.context.libraryMap.entries
                    .singleWhere((entry) => entry.value == callerLibrary)
                    .key,
          const <int>[],
          TypedMemberKind.setter,
        ),
      _ => throw StateError('Unreachable member operation'),
    };
    final unboxedKind = op is objects_ir.InvokeDynamic
        ? op.unboxedKind
        : objects_ir.UnboxedCallKind.none;
    final argumentTypes = op is objects_ir.InvokeDynamic
        ? op.argumentTypes
        : const <int>[];
    var siteIndex = b._callSites.indexWhere(
      (site) =>
          site.name == name &&
          site.argumentCount == arguments.length &&
          site.positionalCount == positionalCount &&
          _sameList(site.namedNames, namedNames) &&
          site.callerLibrary == callerLibrary &&
          _sameList(site.typeArguments, typeArguments) &&
          site.kind == kind &&
          _sameList(site.argumentTypes, argumentTypes) &&
          site.returnTypeId ==
              (op is objects_ir.InvokeDynamic ? op.returnTypeId : -1),
    );
    if (siteIndex < 0) {
      siteIndex = b._callSites.length;
      b._callSites.add(
        TypedCallSite(
          name,
          argumentCount: arguments.length,
          positionalCount: positionalCount,
          namedNames: namedNames,
          callerLibrary: callerLibrary,
          typeArguments: typeArguments,
          kind: kind,
          argumentTypes: argumentTypes,
          returnTypeId: op is objects_ir.InvokeDynamic ? op.returnTypeId : -1,
        ),
      );
    }
    final opcode = switch (unboxedKind) {
      objects_ir.UnboxedCallKind.indexInt => TypedOp.callIndexInt,
      objects_ir.UnboxedCallKind.indexIntToInt => TypedOp.callIndexIntInt,
      objects_ir.UnboxedCallKind.indexIntToDouble => TypedOp.callIndexIntDouble,
      objects_ir.UnboxedCallKind.indexStr => TypedOp.callIndexStr,
      objects_ir.UnboxedCallKind.indexSetStr => TypedOp.callIndexSetStr,
      objects_ir.UnboxedCallKind.indexSetIntInt => TypedOp.callIndexSetIntInt,
      objects_ir.UnboxedCallKind.indexSetIntDouble =>
        TypedOp.callIndexSetIntDouble,
      objects_ir.UnboxedCallKind.indexSetIntObj => TypedOp.callIndexSetIntObj,
      objects_ir.UnboxedCallKind.appendInt => TypedOp.callAppendInt,
      objects_ir.UnboxedCallKind.appendDouble => TypedOp.callAppendDouble,
      objects_ir.UnboxedCallKind.bufWriteStr => TypedOp.callBufWriteStr,
      objects_ir.UnboxedCallKind.bufWriteCharCode =>
        TypedOp.callBufWriteCharCode,
      objects_ir.UnboxedCallKind.toStringStr => TypedOp.callToStringStr,
      objects_ir.UnboxedCallKind.none =>
        op is objects_ir.LoadPropertyDynamic &&
                op.resultRep != MachineRepresentation.object
            ? (op.name == 'isEmpty'
                  ? TypedOp.callIsEmpty
                  : op.name == 'isNotEmpty'
                  ? TypedOp.callIsNotEmpty
                  : TypedOp.callLengthInt)
            : b._callSites[siteIndex].isIndexRead
            ? TypedOp.callIndex
            : b._callSites[siteIndex].isListAppend
            ? TypedOp.callAppend
            : TypedOp.callVirtual,
    };
    if (opcode == TypedOp.callToStringStr ||
        opcode == TypedOp.callIsEmpty ||
        opcode == TypedOp.callIsNotEmpty ||
        opcode == TypedOp.callLengthInt) {
      out.add(
        _RegOp(
          opcode,
          dst: op.writesTo == null ? null : value(op.writesTo!),
          imm: siteIndex,
          src: [value(receiver)],
        ),
      );
    } else if (opcode == TypedOp.callIndexIntInt ||
        opcode == TypedOp.callIndexIntDouble) {
      out.add(
        _RegOp(
          opcode,
          dst: op.writesTo == null ? null : value(op.writesTo!),
          imm: siteIndex,
          src: [value(receiver), value(arguments.single)],
        ),
      );
    } else if (opcode == TypedOp.callIndex ||
        opcode == TypedOp.callIndexInt ||
        opcode == TypedOp.callIndexStr ||
        opcode == TypedOp.callBufWriteStr ||
        opcode == TypedOp.callBufWriteCharCode ||
        opcode == TypedOp.callAppend ||
        opcode == TypedOp.callAppendInt ||
        opcode == TypedOp.callAppendDouble) {
      out.add(
        _RegOp(
          opcode,
          dst: op.writesTo == null ? null : value(op.writesTo!),
          imm: siteIndex,
          src: [value(receiver), value(arguments.single)],
          outObjCount: 2,
        ),
      );
    } else if (opcode == TypedOp.callIndexSetStr ||
        opcode == TypedOp.callIndexSetIntInt ||
        opcode == TypedOp.callIndexSetIntDouble ||
        opcode == TypedOp.callIndexSetIntObj) {
      out.add(
        _RegOp(
          opcode,
          dst: op.writesTo == null ? null : value(op.writesTo!),
          imm: siteIndex,
          src: [value(receiver), value(arguments[0]), value(arguments[1])],
          outObjCount: 3,
        ),
      );
    } else {
      final objArgs = [
        value(receiver),
        for (final arg in arguments) value(arg),
      ];
      if (opcode == TypedOp.callVirtual &&
          objArgs.isNotEmpty &&
          objArgs.length <= 3) {
        out.add(
          _RegOp(
            TypedOp.callVirtualObj,
            dst: op.writesTo == null ? null : value(op.writesTo!),
            imm: siteIndex,
            src: objArgs,
            outObjCount: objArgs.length,
          ),
        );
      } else {
        out.add(
          _RegOp(
            opcode,
            dst: op.writesTo == null ? null : value(op.writesTo!),
            imm: siteIndex,
            callArgsObj: objArgs,
            outObjCount: objArgs.length,
          ),
        );
      }
    }
  }

  /// Lowers every block from SSA IR into 3-address [_RegOp]s with immediate
  /// folding for common integer operations.
  void lower() {
    // Collect constant integers (following Assign copies) for immediate folding.
    final intConsts = <cfg.SSA, int>{};
    final nullSSAs = <cfg.SSA>{};
    for (final blockId in graph.graph.vertices) {
      for (final op in graph[blockId]!.code) {
        if (op is memory.LoadInt) {
          intConsts[op.target] = op.value;
        } else if (op is memory.LoadNull || op is primitives.BoxNull) {
          nullSSAs.add(op.writesTo!);
        }
      }
    }
    var changed = true;
    while (changed) {
      changed = false;
      for (final blockId in graph.graph.vertices) {
        for (final op in graph[blockId]!.code) {
          if (op is cfg.Assign) {
            final k = intConsts[op.source];
            if (k != null && !intConsts.containsKey(op.target)) {
              intConsts[op.target] = k;
              changed = true;
            }
            if (nullSSAs.contains(op.source) && nullSSAs.add(op.target)) {
              changed = true;
            }
          }
        }
      }
    }

    for (final blockId in graph.graph.vertices.toList()) {
      final block = graph[blockId]!;
      final lowered = <cfg.Operation>[];
      for (final op in block.code) {
        if (op is fn.Parameter) {
          final target = value(op.target);
          final location = layout.arguments[op.index];
          parameterPins[target] = location.index;
          continue;
        }
        if (op is cfg.PhiNode) {
          lowered.add(
            cfg.PhiNode(
              value(op.target),
              op.sources.map(value).toSet(),
              incoming: op.incoming.map(
                (edge, source) => MapEntry(edge, value(source)),
              ),
            ),
          );
          continue;
        }
        if (op is cfg.Assign) {
          lowered.add(cfg.Assign(value(op.target), value(op.source)));
          continue;
        }
        if (op is generators.BeginGenerator) {
          lowered.add(
            _RegOp(
              op.asynchronous ? TypedOp.beginAsyncGen : TypedOp.beginSyncGen,
              dst: value(op.result),
              imm: op.runtimeTypeId,
            ),
          );
          continue;
        }
        if (op is generators.YieldGenerator) {
          lowered.add(
            _RegOp(
              op.asynchronous
                  ? (op.delegate ? TypedOp.yieldAsyncStar : TypedOp.yieldAsync)
                  : (op.delegate ? TypedOp.yieldSyncStar : TypedOp.yieldSync),
              src: [value(op.value)],
            ),
          );
          continue;
        }
        if (op is async_ir.Await) {
          lowered.add(
            _RegOp(
              TypedOp.awaitObj,
              dst: value(op.result),
              src: [value(op.subject)],
              imm: op.awaitTypeId,
            ),
          );
          continue;
        }
        if (op is exceptions.EnterTry) {
          lowered.add(_RegOp(TypedOp.enterTry, imm: regionIndices[op]!));
          continue;
        }
        if (op is exceptions.CompleteJump) {
          final index = b._completionJumps.length;
          b._completionJumps.add(
            TypedCompletionJump(
              functionIndices[id]!,
              graph[op.target]!.id!,
              op.targetDepth,
            ),
          );
          lowered.add(_RegOp(TypedOp.completeJump, imm: index, terminal: true));
          continue;
        }
        if (op is exceptions.StoreExceptionSlot) {
          final bank = _bankOf(op.slot.representation);
          final slotIdx = exceptionSlots[op.slot]!;
          if (excInExtra[bank]) {
            final storeOp = bank == 0
                ? TypedOp.extraStoreInt
                : bank == 1
                ? TypedOp.extraStoreDouble
                : TypedOp.extraStoreObj;
            lowered.add(_RegOp(storeOp, src: [value(op.value)], imm: slotIdx));
          } else {
            final base = bank == 0
                ? layout.intCount
                : bank == 1
                ? layout.doubleCount
                : layout.objectCount;
            final moveOp = bank == 0
                ? TypedOp.intMove
                : bank == 1
                ? TypedOp.doubleMove
                : TypedOp.objMove;
            lowered.add(
              _RegOp(moveOp, src: [value(op.value)], pinnedDst: base + slotIdx),
            );
          }
          continue;
        }
        if (op is exceptions.LoadExceptionSlot) {
          final bank = _bankOf(op.slot.representation);
          final slotIdx = exceptionSlots[op.slot]!;
          if (excInExtra[bank]) {
            final loadOp = bank == 0
                ? TypedOp.extraLoadInt
                : bank == 1
                ? TypedOp.extraLoadDouble
                : TypedOp.extraLoadObj;
            lowered.add(_RegOp(loadOp, dst: value(op.result), imm: slotIdx));
          } else {
            final base = bank == 0
                ? layout.intCount
                : bank == 1
                ? layout.doubleCount
                : layout.objectCount;
            final moveOp = bank == 0
                ? TypedOp.intMove
                : bank == 1
                ? TypedOp.doubleMove
                : TypedOp.objMove;
            lowered.add(
              _RegOp(moveOp, dst: value(op.result), pinnedSrc: base + slotIdx),
            );
          }
          continue;
        }
        if (op is types_ir.IsType) {
          final target = value(op.result);
          final test = op.not ? temp('isType', 0) : target;
          final opcode =
              b.context.runtimeTypes.list[op.typeId].requiresTypeEnvironment
              ? TypedOp.isType
              : TypedOp.isGroundType;
          lowered.add(
            _RegOp(opcode, dst: test, src: [value(op.object)], imm: op.typeId),
          );
          if (op.not) {
            lowered.add(_RegOp(TypedOp.boolNot, dst: target, src: [test]));
          }
          continue;
        }
        if (op is objects_ir.LoadPropertyDynamic &&
            op.name == 'length' &&
            nativeLists.contains(op.object)) {
          final target = value(op.target);
          final isObj =
              representations[op.target] == MachineRepresentation.object;
          final length = isObj ? temp('listLen', 0) : target;
          lowered.add(
            _RegOp(TypedOp.listLen, dst: length, src: [value(op.object)]),
          );
          if (isObj) {
            lowered.add(_RegOp(TypedOp.boxInt, dst: target, src: [length]));
          }
          continue;
        }
        if (op is objects_ir.InvokeDynamic ||
            op is objects_ir.LoadPropertyDynamic ||
            op is objects_ir.SetPropertyDynamic) {
          _lowerDynamicMember(op, lowered);
          continue;
        }
        if (op is bridge.InvokeExternal || op is bridge.BridgeInstantiate) {
          final creation = op is bridge.BridgeInstantiate ? op : null;
          final external = op is bridge.InvokeExternal
              ? op
              : bridge.InvokeExternal(
                  creation!.target,
                  creation.externalFunctionId,
                  creation.args,
                );
          for (final arg in external.args) {
            if (representations[arg] != MachineRepresentation.object) {
              throw StateError(
                'External call argument requires explicit boxing',
              );
            }
          }
          var callIndex = b._externalCalls.indexWhere(
            (call) =>
                call.externalFunctionId == external.externalFunctionId &&
                call.argumentCount == external.args.length &&
                call.constructorTypeId == (creation?.runtimeTypeId ?? -1) &&
                call.returnTypeId == external.returnTypeId,
          );
          if (callIndex < 0) {
            callIndex = b._externalCalls.length;
            b._externalCalls.add(
              TypedExternalCall(
                external.externalFunctionId,
                external.args.length,
                constructorTypeId: creation?.runtimeTypeId ?? -1,
                returnTypeId: external.returnTypeId,
              ),
            );
          }
          final callDst = creation == null
              ? value(external.target)
              : temp('bridgeHost', 2);
          final args = [for (final a in external.args) value(a)];
          lowered.add(
            _RegOp(
              TypedOp.callExternal,
              dst: callDst,
              imm: callIndex,
              callArgsObj: args,
              outObjCount: args.length,
            ),
          );
          if (creation != null) {
            lowered.add(
              _RegOp(
                TypedOp.attachBridge,
                dst: value(creation.target),
                src: [callDst, value(creation.subclass)],
                imm: creation.runtimeTypeId,
              ),
            );
          }
          continue;
        }
        if (op is closures.CreateClosure) {
          _lowerCreateClosure(op, lowered);
          continue;
        }
        if (op is objects_ir.LoadPropertyStatic) {
          _recordField(op.index);
          if (op.isLate && op.fieldName != null) {
            lowered.add(
              _RegOp(
                TypedOp.readNamedLateField,
                dst: value(op.target),
                src: [value(op.object)],
                imm: b._lateFieldDescriptor(op.index, op.fieldName!),
              ),
            );
          } else if (op.isLate) {
            lowered.add(
              _RegOp(
                TypedOp.loadLateField,
                dst: value(op.target),
                src: [value(op.object)],
                imm: op.index,
              ),
            );
          } else {
            final wide = op.index > 255;
            final opcode = switch (op.rep) {
              MachineRepresentation.integer =>
                wide ? TypedOp.loadFieldIntWide : TypedOp.loadFieldInt,
              MachineRepresentation.doublePrecision =>
                wide ? TypedOp.loadFieldDoubleWide : TypedOp.loadFieldDouble,
              MachineRepresentation.boolean =>
                wide ? TypedOp.loadFieldBoolWide : TypedOp.loadFieldBool,
              MachineRepresentation.string =>
                wide ? TypedOp.loadFieldStrWide : TypedOp.loadFieldStr,
              MachineRepresentation.object =>
                wide ? TypedOp.loadFieldObjWide : TypedOp.loadFieldObj,
            };
            lowered.add(
              _RegOp(
                opcode,
                dst: value(op.target),
                src: [value(op.object)],
                imm: op.index,
              ),
            );
          }
          continue;
        }
        if (op is objects_ir.SetPropertyStatic) {
          _recordField(op.index);
          if (op.isLateFinal && op.fieldName != null) {
            lowered.add(
              _RegOp(
                TypedOp.writeNamedLateFinalField,
                src: [value(op.object), value(op.value)],
                imm: b._lateFieldDescriptor(
                  op.index,
                  op.fieldName!,
                  initializing: op.isLateInitialization,
                ),
              ),
            );
          } else if (op.isLateFinal) {
            lowered.add(
              _RegOp(
                TypedOp.storeLateFinalField,
                src: [value(op.object), value(op.value)],
                imm: op.index,
              ),
            );
          } else {
            final wide = op.index > 255;
            final opcode = switch (op.rep) {
              MachineRepresentation.integer =>
                wide ? TypedOp.storeFieldIntWide : TypedOp.storeFieldInt,
              MachineRepresentation.doublePrecision =>
                wide ? TypedOp.storeFieldDoubleWide : TypedOp.storeFieldDouble,
              MachineRepresentation.boolean =>
                wide ? TypedOp.storeFieldBoolWide : TypedOp.storeFieldBool,
              MachineRepresentation.string =>
                wide ? TypedOp.storeFieldStrWide : TypedOp.storeFieldStr,
              MachineRepresentation.object =>
                wide ? TypedOp.storeFieldObjWide : TypedOp.storeFieldObj,
            };
            lowered.add(
              _RegOp(
                opcode,
                src: [value(op.object), value(op.value)],
                imm: op.index,
              ),
            );
          }
          continue;
        }
        if (op is closures.NewCaptureCell || op is closures.WriteCaptureCell) {
          final rawVal = switch (op) {
            closures.NewCaptureCell(:final value) => value,
            closures.WriteCaptureCell(:final value) => value,
            _ => throw StateError('Unreachable'),
          };
          final rep = representations[rawVal]!;
          final objVal = _bankOf(rep) < 2
              ? _rawScalarToObj(rawVal, rep, lowered)
              : value(rawVal);
          lowered.add(switch (op) {
            closures.NewCaptureCell(:final result) => _RegOp(
              TypedOp.newCaptureCell,
              dst: value(result),
              src: [objVal],
            ),
            closures.WriteCaptureCell(:final cell) => _RegOp(
              TypedOp.writeCaptureCell,
              src: [value(cell), objVal],
            ),
            _ => throw StateError('Unreachable'),
          });
          continue;
        }
        if (op is closures.ReadCaptureCell) {
          final rep = representations[op.result]!;
          final dst = value(op.result);
          if (_bankOf(rep) < 2) {
            final raw = temp('cellRead', 2);
            lowered.add(
              _RegOp(TypedOp.readCaptureCell, dst: raw, src: [value(op.cell)]),
            );
            final convOp = switch (rep) {
              MachineRepresentation.integer => TypedOp.intFromObjRaw,
              MachineRepresentation.doublePrecision => TypedOp.doubleFromObjRaw,
              MachineRepresentation.boolean => TypedOp.boolFromObjRaw,
              _ => throw StateError('Unreachable'),
            };
            lowered.add(_RegOp(convOp, dst: dst, src: [raw]));
          } else {
            lowered.add(
              _RegOp(TypedOp.readCaptureCell, dst: dst, src: [value(op.cell)]),
            );
          }
          continue;
        }
        if (op is globals.LoadGlobal) {
          final rep = representations[op.target]!;
          final opcode = switch (rep) {
            MachineRepresentation.integer => TypedOp.loadGlobalInt,
            MachineRepresentation.doublePrecision => TypedOp.loadGlobalDouble,
            MachineRepresentation.boolean => TypedOp.loadGlobalBool,
            MachineRepresentation.string ||
            MachineRepresentation.object => TypedOp.loadGlobalObj,
          };
          lowered.add(_RegOp(opcode, dst: value(op.target), imm: op.index));
          continue;
        }
        if (op is globals.SetGlobal) {
          final rep = representations[op.source]!;
          final opcode = switch (rep) {
            MachineRepresentation.integer => TypedOp.storeGlobalInt,
            MachineRepresentation.doublePrecision => TypedOp.storeGlobalDouble,
            MachineRepresentation.boolean => TypedOp.storeGlobalBool,
            MachineRepresentation.string ||
            MachineRepresentation.object => TypedOp.storeGlobalObj,
          };
          lowered.add(_RegOp(opcode, src: [value(op.source)], imm: op.index));
          continue;
        }
        if (op is closures.InvokeClosure) {
          final names = op.named.keys.toList()..sort();
          final objArgs = [
            value(op.closure),
            for (final arg in op.positional) value(arg),
            for (final name in names) value(op.named[name]!),
          ];
          final site = b._closureCalls.length;
          b._closureCalls.add(
            TypedClosureCall(
              op.positional.length,
              namedNames: names,
              typeArguments: op.typeArguments,
              trusted: op.trusted,
            ),
          );
          // Reserve 3 outgoing slots for single-arg trusted closure calls so
          // resolveSingleNamedDefault can materialize the omitted default in
          // slot 2 without growing the stack.
          final outCount =
              op.trusted && op.positional.length == 1 && names.isEmpty
              ? 3
              : objArgs.length;
          if (objArgs.isNotEmpty && objArgs.length <= 3) {
            lowered.add(
              _RegOp(
                TypedOp.callClosureObj,
                dst: value(op.result),
                imm: site,
                src: objArgs,
                outObjCount: outCount,
              ),
            );
          } else {
            lowered.add(
              _RegOp(
                TypedOp.callClosure,
                dst: value(op.result),
                imm: site,
                callArgsObj: objArgs,
                outObjCount: outCount,
              ),
            );
          }
          continue;
        }
        if (op is flow.Call) {
          final callee = b._resolveFunction(op.target);
          if (op.typeEnvironmentReceiver != null) {
            lowered.add(
              _RegOp(
                TypedOp.setCallTypeRecv,
                src: [value(op.typeEnvironmentReceiver!)],
              ),
            );
          }
          if (op.typeArguments.isNotEmpty) {
            lowered.add(
              _RegOp(
                TypedOp.setCallTypeArgs,
                imm: b.context.constantPool.addOrGet(op.typeArguments),
              ),
            );
          }
          final calleeParams = b.context.functionSignatures[callee]!.parameters;
          final iArgs = <cfg.SSA>[];
          final dArgs = <cfg.SSA>[];
          final oArgs = <cfg.SSA>[];
          for (var i = 0; i < op.arguments.length; i++) {
            final v = value(op.arguments[i]);
            switch (_bankOf(calleeParams[i])) {
              case 0:
                iArgs.add(v);
              case 1:
                dArgs.add(v);
              default:
                oArgs.add(v);
            }
          }
          final callOp =
              op.typeEnvironmentReceiver == null && op.typeArguments.isEmpty
              ? TypedOp.callPlain
              : TypedOp.call;
          if (callOp == TypedOp.callPlain &&
              iArgs.isEmpty &&
              dArgs.isEmpty &&
              oArgs.isNotEmpty &&
              oArgs.length <= 3) {
            lowered.add(
              _RegOp(
                TypedOp.callPlainObj,
                dst: op.writesTo == null ? null : value(op.writesTo!),
                imm: functionIndices[callee]!,
                src: oArgs,
                outObjCount: oArgs.length,
              ),
            );
          } else {
            lowered.add(
              _RegOp(
                callOp,
                dst: op.writesTo == null ? null : value(op.writesTo!),
                imm: functionIndices[callee]!,
                callArgsInt: iArgs,
                callArgsDouble: dArgs,
                callArgsObj: oArgs,
                outIntCount: iArgs.length,
                outDoubleCount: dArgs.length,
                outObjCount: oArgs.length,
              ),
            );
          }
          continue;
        }
        if (op is objects_ir.CreateClass) {
          final superNull = nullSSAs.contains(op.$super);
          lowered.add(
            _RegOp(
              TypedOp.createClass,
              dst: value(op.target),
              src: superNull
                  ? [value(op.runtimeTypeDescriptor)]
                  : [value(op.$super), value(op.runtimeTypeDescriptor)],
              imm: b._classIndices[(op.library, op.name)]!,
            ),
          );
          continue;
        }
        if (op is flow.Return) {
          if (op.value == null) {
            lowered.add(_RegOp(TypedOp.returnNull, terminal: true));
          } else {
            final rep = signature.result ?? representations[op.value!]!;
            final retOp = switch (rep) {
              MachineRepresentation.integer => TypedOp.intReturn,
              MachineRepresentation.boolean => TypedOp.boolReturn,
              MachineRepresentation.doublePrecision => TypedOp.doubleReturn,
              MachineRepresentation.string ||
              MachineRepresentation.object => TypedOp.objReturn,
            };
            lowered.add(_RegOp(retOp, src: [value(op.value!)], terminal: true));
          }
          continue;
        }
        if (op is alu.IntAdd) {
          final dst = value(op.writesTo!);
          final rk = intConsts[op.right];
          final lk = intConsts[op.left];
          if (rk != null && rk >= -128 && rk <= 127) {
            lowered.add(
              _RegOp(
                TypedOp.intAddImm,
                dst: dst,
                src: [value(op.left)],
                imm: rk & 0xFF,
              ),
            );
          } else if (lk != null && lk >= -128 && lk <= 127) {
            lowered.add(
              _RegOp(
                TypedOp.intAddImm,
                dst: dst,
                src: [value(op.right)],
                imm: lk & 0xFF,
              ),
            );
          } else {
            lowered.add(
              _RegOp(
                TypedOp.intAdd,
                dst: dst,
                src: [value(op.left), value(op.right)],
              ),
            );
          }
          continue;
        }
        if (op is alu.IntSub) {
          final dst = value(op.writesTo!);
          final rk = intConsts[op.right];
          if (rk != null && rk >= -127 && rk <= 128) {
            lowered.add(
              _RegOp(
                TypedOp.intAddImm,
                dst: dst,
                src: [value(op.left)],
                imm: (-rk) & 0xFF,
              ),
            );
          } else {
            lowered.add(
              _RegOp(
                TypedOp.intSub,
                dst: dst,
                src: [value(op.left), value(op.right)],
              ),
            );
          }
          continue;
        }
        if (op is NumericBinary &&
            op.operandRepresentation == MachineRepresentation.integer) {
          final dst = value(op.writesTo);
          final lk = intConsts[op.left];
          final rk = intConsts[op.right];
          _RegOp? folded;
          switch (op.operator) {
            case NumericOperator.add:
              if (rk != null && rk >= -128 && rk <= 127) {
                folded = _RegOp(
                  TypedOp.intAddImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk & 0xFF,
                );
              } else if (lk != null && lk >= -128 && lk <= 127) {
                folded = _RegOp(
                  TypedOp.intAddImm,
                  dst: dst,
                  src: [value(op.right)],
                  imm: lk & 0xFF,
                );
              }
            case NumericOperator.subtract:
              if (rk != null && rk >= -127 && rk <= 128) {
                folded = _RegOp(
                  TypedOp.intAddImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: (-rk) & 0xFF,
                );
              }
            case NumericOperator.multiply:
              if (rk != null && rk >= -128 && rk <= 127) {
                folded = _RegOp(
                  TypedOp.intMulImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk & 0xFF,
                );
              } else if (lk != null && lk >= -128 && lk <= 127) {
                folded = _RegOp(
                  TypedOp.intMulImm,
                  dst: dst,
                  src: [value(op.right)],
                  imm: lk & 0xFF,
                );
              }
            case NumericOperator.bitAnd:
              if (rk != null && rk >= 0 && rk <= 255) {
                folded = _RegOp(
                  TypedOp.intAndImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk,
                );
              } else if (lk != null && lk >= 0 && lk <= 255) {
                folded = _RegOp(
                  TypedOp.intAndImm,
                  dst: dst,
                  src: [value(op.right)],
                  imm: lk,
                );
              }
            case NumericOperator.shiftRight:
              if (rk != null && rk >= 0 && rk <= 63) {
                folded = _RegOp(
                  TypedOp.intShrImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk,
                );
              }
            case NumericOperator.shiftLeft:
              if (rk != null && rk >= 0 && rk <= 63) {
                folded = _RegOp(
                  TypedOp.intShlImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk,
                );
              }
            case NumericOperator.modulo:
              if (rk != null && rk >= 1 && rk <= 255) {
                folded = _RegOp(
                  TypedOp.intModImm,
                  dst: dst,
                  src: [value(op.left)],
                  imm: rk,
                );
              }
            default:
              break;
          }
          lowered.add(
            folded ??
                _RegOp(
                  b._numericOpcode(op.operandRepresentation, op.operator),
                  dst: dst,
                  src: [value(op.left), value(op.right)],
                ),
          );
          continue;
        }
        if (op is primitives.BoxInt ||
            op is primitives.BoxDouble ||
            op is primitives.BoxBool ||
            op is primitives.BoxString ||
            op is primitives.BoxNum) {
          final source = switch (op) {
            primitives.BoxInt(:final source) ||
            primitives.BoxDouble(:final source) ||
            primitives.BoxBool(:final source) ||
            primitives.BoxString(:final source) ||
            primitives.BoxNum(:final source) => source,
            _ => throw StateError('Unreachable'),
          };
          final target = value(op.writesTo!);
          final rep = representations[source]!;
          if (rep == MachineRepresentation.object) {
            lowered.add(cfg.Assign(target, value(source)));
          } else {
            final opcode = switch (rep) {
              MachineRepresentation.integer => TypedOp.boxInt,
              MachineRepresentation.doublePrecision => TypedOp.boxDouble,
              MachineRepresentation.boolean => TypedOp.boxBool,
              MachineRepresentation.string => TypedOp.boxString,
              MachineRepresentation.object => throw StateError('Unreachable'),
            };
            lowered.add(_RegOp(opcode, dst: target, src: [value(source)]));
          }
          continue;
        }
        if (op is primitives.Unbox) {
          final rep = representations[op.target]!;
          final target = value(op.target);
          final src = value(op.source);
          if (rep == MachineRepresentation.object) {
            if (nativeLists.contains(op.source)) {
              lowered.add(cfg.Assign(target, src));
            } else {
              lowered.add(
                _RegOp(TypedOp.unboxCollection, dst: target, src: [src]),
              );
            }
          } else {
            final opcode = switch (rep) {
              MachineRepresentation.integer => TypedOp.unboxInt,
              MachineRepresentation.doublePrecision => TypedOp.unboxDouble,
              MachineRepresentation.boolean => TypedOp.unboxBool,
              MachineRepresentation.string => TypedOp.unboxString,
              MachineRepresentation.object => throw StateError('Unreachable'),
            };
            lowered.add(_RegOp(opcode, dst: target, src: [src]));
          }
          continue;
        }

        cfg.SSA? dst() => op.writesTo == null || op.writesTo!.name == '@branch'
            ? null
            : value(op.writesTo!);

        lowered.add(switch (op) {
          async_ir.BeginAsync(:final runtimeTypeId) => _RegOp(
            TypedOp.beginAsync,
            dst: dst(),
            imm: runtimeTypeId,
          ),
          flow.ReturnAsync(:final value) when value != null => _RegOp(
            TypedOp.returnAsync,
            src: [this.value(value)],
            terminal: true,
          ),
          flow.ReturnAsync(value: null) => _RegOp(
            TypedOp.returnAsyncNull,
            terminal: true,
          ),
          exceptions.LeaveTry() => _RegOp(TypedOp.leaveTry),
          exceptions.ResumeCompletion(:final terminal) => _RegOp(
            TypedOp.resumeCompletion,
            terminal: terminal,
          ),
          exceptions.CaughtException() => _RegOp(
            TypedOp.caughtException,
            dst: dst(),
          ),
          exceptions.CaughtStackTrace() => _RegOp(
            TypedOp.caughtStackTrace,
            dst: dst(),
          ),
          flow.Throw(:final value) => _RegOp(
            TypedOp.throwObj,
            src: [this.value(value)],
            terminal: true,
          ),
          flow.Rethrow(:final catchTarget) => _RegOp(
            TypedOp.rethrowCaught,
            imm: catchRegionIndices[catchTarget]!,
            terminal: true,
          ),
          flow.Assert(:final condition, :final errorMessage) => _RegOp(
            TypedOp.assertBool,
            src: [value(condition), value(errorMessage)],
          ),
          NumericBinary(
            :final left,
            :final right,
            :final operandRepresentation,
            :final operator,
          ) =>
            _RegOp(
              b._numericOpcode(operandRepresentation, operator),
              dst: dst(),
              src: [value(left), value(right)],
            ),
          IntToDouble(:final source) => _RegOp(
            TypedOp.intToDouble,
            dst: dst(),
            src: [value(source)],
          ),
          DoubleToInt(:final source, :final mode) => _RegOp(
            TypedOp.doubleToInt,
            dst: dst(),
            src: [value(source)],
            imm: mode,
          ),
          ParseNumber(:final source, :final representation) => _RegOp(
            representation == MachineRepresentation.integer
                ? TypedOp.intParse
                : TypedOp.doubleParse,
            dst: dst(),
            src: [value(source)],
          ),
          memory.LoadInt(:final value) when value >= -32768 && value <= 32767 =>
            _RegOp(TypedOp.intImm, dst: dst(), imm: value & 0xFFFF),
          memory.LoadInt(:final value) => _RegOp(
            TypedOp.intConst,
            dst: dst(),
            imm: b._integer(value),
          ),
          memory.LoadDouble(:final value) => _RegOp(
            TypedOp.doubleConst,
            dst: dst(),
            imm: b._double(value),
          ),
          memory.LoadBool(:final value) => _RegOp(
            TypedOp.intImm,
            dst: dst(),
            imm: value ? 1 : 0,
          ),
          memory.LoadString(:final value) => _RegOp(
            TypedOp.objConst,
            dst: dst(),
            imm: b._object(value),
          ),
          closures.LoadCapture(:final index) => _RegOp(
            TypedOp.loadCapture,
            dst: dst(),
            imm: index,
          ),
          bridge.PrepareBridgeArgument(:final source) => _RegOp(
            TypedOp.bridgeArg,
            dst: dst(),
            src: [value(source)],
          ),
          memory.LoadNull() ||
          primitives.BoxNull() => _RegOp(TypedOp.objNull, dst: dst()),
          primitives.MaybeBoxNull(:final target, :final source) => cfg.Assign(
            value(target),
            value(source),
          ),
          StringOperation(:final string, :final argument, :final operator) =>
            _RegOp(
              switch (operator) {
                StringOperator.length => TypedOp.strLen,
                StringOperator.concatenate => TypedOp.strConcat,
                StringOperator.codeUnitAt => TypedOp.strCodeUnit,
                StringOperator.indexOf => TypedOp.strIndexOf,
                StringOperator.substringFrom => TypedOp.strSubFrom,
                StringOperator.indexAt => TypedOp.strIndex,
                StringOperator.equal => TypedOp.strEq,
                StringOperator.notEqual => TypedOp.strNe,
                StringOperator.isEmpty => TypedOp.strIsEmpty,
                StringOperator.isNotEmpty => TypedOp.strIsNotEmpty,
                StringOperator.startsWith => TypedOp.strStartsWith,
                StringOperator.compareTo => TypedOp.strCompareTo,
              },
              dst: dst(),
              src: [value(string), if (argument != null) value(argument)],
            ),
          PrimitiveToString(:final input, :final representation) => _RegOp(
            switch (representation) {
              MachineRepresentation.integer => TypedOp.intToStr,
              MachineRepresentation.doublePrecision => TypedOp.doubleToStr,
              MachineRepresentation.boolean => TypedOp.boolToStr,
              _ => throw StateError('Invalid primitive string conversion'),
            },
            dst: dst(),
            src: [value(input)],
          ),
          StringConcat3(:final first, :final second, :final third) => _RegOp(
            TypedOp.strConcat3,
            dst: dst(),
            src: [value(first), value(second), value(third)],
          ),
          StringSubstring(:final string, :final start, :final end) => _RegOp(
            TypedOp.strSub,
            dst: dst(),
            src: [value(string), value(start), value(end)],
          ),
          StringIndexOfFrom(:final string, :final pattern, :final start) =>
            _RegOp(
              TypedOp.strIndexOfFrom,
              dst: dst(),
              src: [value(string), value(pattern), value(start)],
            ),
          collection.NewList(:final elementKind) => _RegOp(
            TypedOp.newList,
            dst: dst(),
            imm: elementKind,
          ),
          collection.NewRecord(
            :final fields,
            :final fieldIndices,
            :final typeId,
            :final reify,
          ) =>
            _RegOp(
              TypedOp.createRecord,
              dst: dst(),
              src: [value(fields)],
              imm: b.context.constantPool.addOrGet([
                fieldIndices,
                typeId,
                if (reify) 1 else 0,
              ]),
            ),
          types_ir.LoadConstantType(:final typeId) => _RegOp(
            TypedOp.loadType,
            dst: dst(),
            imm: typeId,
          ),
          types_ir.LoadTypeParameter(:final typeId) => _RegOp(
            TypedOp.loadTypeParam,
            dst: dst(),
            imm: typeId,
          ),
          types_ir.ResolveTypeId(:final typeId) => _RegOp(
            TypedOp.resolveType,
            dst: dst(),
            imm: typeId,
          ),
          types_ir.SetTypeEnvironment(:final typeId) => _RegOp(
            TypedOp.setTypeEnv,
            src: [value(typeId)],
          ),
          types_ir.LoadRuntimeType(:final object) => _RegOp(
            TypedOp.runtimeTypeOf,
            dst: dst(),
            src: [value(object)],
          ),
          types_ir.AssertType(:final object, :final typeId) => _RegOp(
            TypedOp.assertType,
            src: [value(object)],
            imm: typeId,
          ),
          collection.NewMap(:final constBacking, :final stringKeys) => _RegOp(
            TypedOp.newMap,
            dst: dst(),
            imm: constBacking
                ? 2
                : stringKeys
                ? 1
                : 0,
          ),
          collection.NewSet(:final constBacking) => _RegOp(
            TypedOp.newSet,
            dst: dst(),
            imm: constBacking ? 1 : 0,
          ),
          collection.IndexMap(:final map, :final key, :final stringKey) =>
            _RegOp(
              stringKey ? TypedOp.mapGetStr : TypedOp.mapGet,
              dst: dst(),
              src: [value(map), value(key)],
            ),
          collection.MapSet(:final map, :final key, :final value) => _RegOp(
            TypedOp.mapSet,
            src: [this.value(map), this.value(key), this.value(value)],
          ),
          collection.SetAdd(:final set, :final value) => _RegOp(
            TypedOp.setAdd,
            dst: dst(),
            src: [this.value(set), this.value(value)],
          ),
          collection.IndexList(
            :final list,
            :final index,
            :final unboxedResult,
          ) =>
            _RegOp(
              switch (unboxedResult) {
                MachineRepresentation.integer => TypedOp.listGetInt,
                MachineRepresentation.doublePrecision => TypedOp.listGetDouble,
                _ => TypedOp.listGet,
              },
              dst: dst(),
              src: [value(list), value(index)],
            ),
          collection.ListSet(
            :final list,
            :final index,
            :final value,
            :final unboxedValue,
          ) =>
            _RegOp(
              switch (unboxedValue) {
                MachineRepresentation.integer => TypedOp.listSetInt,
                MachineRepresentation.doublePrecision => TypedOp.listSetDouble,
                _ => TypedOp.listSet,
              },
              src: [this.value(list), this.value(index), this.value(value)],
            ),
          collection.ListAppend(
            :final list,
            :final value,
            :final unboxedValue,
          ) =>
            _RegOp(
              switch (unboxedValue) {
                MachineRepresentation.integer => TypedOp.listAppendInt,
                MachineRepresentation.doublePrecision =>
                  TypedOp.listAppendDouble,
                _ => TypedOp.listAppend,
              },
              src: [this.value(list), this.value(value)],
            ),
          collection.IsCanonicalList(:final value) => _RegOp(
            TypedOp.isNativeCollection,
            dst: dst(),
            src: [this.value(value)],
            imm: 3,
          ),
          collection.IsNativeList(:final value) => _RegOp(
            TypedOp.isNativeCollection,
            dst: dst(),
            src: [this.value(value)],
            imm: 0,
          ),
          collection.IsNativeSet(:final value) => _RegOp(
            TypedOp.isNativeCollection,
            dst: dst(),
            src: [this.value(value)],
            imm: 1,
          ),
          collection.IsNativeMap(:final value) => _RegOp(
            TypedOp.isNativeCollection,
            dst: dst(),
            src: [this.value(value)],
            imm: 2,
          ),
          collection.ListLength(:final list) => _RegOp(
            TypedOp.listLen,
            dst: dst(),
            src: [value(list)],
          ),
          collection.IterableLength(:final iterable) => _RegOp(
            TypedOp.listLen,
            dst: dst(),
            src: [value(iterable)],
          ),
          collection.SetToList(:final set) => _RegOp(
            TypedOp.nativeElements,
            dst: dst(),
            src: [value(set)],
            imm: 0,
          ),
          collection.MapKeys(:final map) => _RegOp(
            TypedOp.nativeElements,
            dst: dst(),
            src: [value(map)],
            imm: 1,
          ),
          primitives.BoxList(:final source, :final runtimeTypeId) =>
            runtimeTypeId == null
                ? _RegOp(TypedOp.boxList, dst: dst(), src: [value(source)])
                : _RegOp(
                    TypedOp.boxListTyped,
                    dst: dst(),
                    src: [value(source)],
                    imm: runtimeTypeId,
                  ),
          primitives.BoxMap(:final source, :final runtimeTypeId) => _RegOp(
            TypedOp.boxMap,
            dst: dst(),
            src: [value(source)],
            imm: runtimeTypeId,
          ),
          primitives.BoxSet(:final source, :final runtimeTypeId) => _RegOp(
            TypedOp.boxSet,
            dst: dst(),
            src: [value(source)],
            imm: runtimeTypeId,
          ),
          objects_ir.LoadUninitializedField() => _RegOp(
            TypedOp.uninitField,
            dst: dst(),
          ),
          objects_ir.BufferNew() => _RegOp(TypedOp.bufNew, dst: dst()),
          objects_ir.BufferWrite(
            :final buffer,
            :final value,
            :final isString,
          ) =>
            _RegOp(
              isString ? TypedOp.bufWriteStr : TypedOp.bufWrite,
              src: [this.value(buffer), this.value(value)],
            ),
          objects_ir.LoadSuper(:final object) => _RegOp(
            TypedOp.loadSuper,
            dst: dst(),
            src: [value(object)],
          ),
          objects_ir.LoadThis(:final object) => _RegOp(
            TypedOp.loadThis,
            dst: dst(),
            src: [value(object)],
          ),
          objects_ir.LinkSuperclass(:final subclass, :final superclass) =>
            _RegOp(
              TypedOp.linkSuper,
              src: [value(subclass), value(superclass)],
            ),
          objects_ir.DynamicEquals(:final left, :final right) => _RegOp(
            TypedOp.dynamicEq,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          objects_ir.IsUninitializedField(:final object, :final index) => () {
            _recordField(index);
            return _RegOp(
              TypedOp.isUninitField,
              dst: dst(),
              src: [value(object)],
              imm: index,
            );
          }(),
          memory.IsNull(:final object) => _RegOp(
            TypedOp.isNull,
            dst: dst(),
            src: [value(object)],
          ),
          objects_ir.InternConst(:final value, :final typeId) => _RegOp(
            TypedOp.internConst,
            dst: dst(),
            src: [this.value(value)],
            imm: typeId,
          ),
          bridge.NewBridgeSuperShim() => _RegOp(
            TypedOp.newBridgeSuperShim,
            dst: dst(),
          ),
          bridge.ParentBridgeSuperShim(:final shim, :final parent) => _RegOp(
            TypedOp.parentBridgeSuperShim,
            src: [value(shim), value(parent)],
          ),
          bridge.CreateInvocation(
            :final name,
            :final library,
            :final payload,
            :final kind,
          ) =>
            _RegOp(
              TypedOp.createInvocation,
              dst: dst(),
              src: [value(name), value(library), value(payload)],
              imm: kind.index,
            ),
          late_ir.CreateLateLocal(:final name, :final isFinal) => _RegOp(
            TypedOp.createLateLocal,
            dst: dst(),
            imm: b.context.constantPool.addOrGet([name, isFinal]),
          ),
          late_ir.SetLateLocalInitializer(:final cell, :final initializer) =>
            _RegOp(
              TypedOp.setLateLocalInit,
              src: [value(cell), value(initializer)],
            ),
          late_ir.ReadLateLocal(:final cell) => _RegOp(
            TypedOp.readLateLocal,
            dst: dst(),
            src: [value(cell)],
          ),
          late_ir.WriteLateLocal(:final cell, :final value) => _RegOp(
            TypedOp.writeLateLocal,
            src: [this.value(cell), this.value(value)],
          ),
          alu.IntLessThan(:final left, :final right) => _RegOp(
            TypedOp.intLt,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.IntLessThanOrEqual(:final left, :final right) => _RegOp(
            TypedOp.intLte,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.IntGreaterThan(:final left, :final right) => _RegOp(
            TypedOp.intGt,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.IntGreaterThanOrEqual(:final left, :final right) => _RegOp(
            TypedOp.intGte,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.IntEqual(:final left, :final right) => _RegOp(
            TypedOp.intEq,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.IntNotEqual(:final left, :final right) => _RegOp(
            TypedOp.intNe,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.LessThan(:final left, :final right) => _RegOp(
            representations[left] == MachineRepresentation.doublePrecision
                ? TypedOp.doubleLt
                : TypedOp.intLt,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          alu.Increment(:final source) => _RegOp(
            TypedOp.intAddImm,
            dst: dst(),
            src: [value(source)],
            imm: 1,
          ),
          alu.Negate(:final source) => _RegOp(
            representations[source] == MachineRepresentation.doublePrecision
                ? TypedOp.doubleNeg
                : TypedOp.intNeg,
            dst: dst(),
            src: [value(source)],
          ),
          logic.LogicalNot(:final source) => _RegOp(
            TypedOp.boolNot,
            dst: dst(),
            src: [value(source)],
          ),
          logic.LogicalAnd(:final left, :final right) => _RegOp(
            TypedOp.intAnd,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          logic.LogicalOr(:final left, :final right) => _RegOp(
            TypedOp.intOr,
            dst: dst(),
            src: [value(left), value(right)],
          ),
          flow.Jump(:final target) => _RegOp(
            TypedOp.jump,
            targetBlock: graph[target]!.id!,
            terminal: true,
          ),
          flow.JumpIfFalse(:final condition, :final target) => _RegOp(
            TypedOp.jumpIfFalse,
            src: [value(condition)],
            targetBlock: graph[target]!.id!,
            otherBlock: graph.graph
                .successorsOf(blockId)
                .singleWhere((s) => s != graph[target]!.id),
            terminal: true,
          ),
          _ => throw UnsupportedError(
            'Typed backend does not yet lower ${op.runtimeType}: $op',
          ),
        });
      }

      // Ensure every non-terminal block with a CFG successor ends with an
      // explicit jump so edge-splitting during phi removal always retargets it.
      final succs = graph.graph.successorsOf(blockId).toList();
      if (succs.length == 1 &&
          (lowered.isEmpty ||
              lowered.last is! _RegOp ||
              !(lowered.last as _RegOp).terminal)) {
        lowered.add(
          _RegOp(TypedOp.jump, targetBlock: succs.single, terminal: true),
        );
      }

      block.code
        ..clear()
        ..addAll(lowered);
    }

    // Remove dead intImm / intConst / objNull made unused by immediate folding.
    _removeDeadPureLoads();
  }

  void _removeDeadPureLoads() {
    final uses = <cfg.SSA, int>{};
    for (final blockId in graph.graph.vertices) {
      for (final op in graph[blockId]!.code) {
        for (final r in op.readsFrom) {
          uses[r] = (uses[r] ?? 0) + 1;
        }
        if (op is cfg.PhiNode) {
          for (final v in op.incoming.values) {
            uses[v] = (uses[v] ?? 0) + 1;
          }
        }
      }
    }
    for (final blockId in graph.graph.vertices) {
      final code = graph[blockId]!.code;
      code.removeWhere(
        (op) =>
            op is _RegOp &&
            (op.opcode == TypedOp.intImm ||
                op.opcode == TypedOp.intConst ||
                op.opcode == TypedOp.objNull) &&
            op.dst != null &&
            (uses[op.dst!] ?? 0) == 0,
      );
    }
  }

  /// Fuses comparison/null/not + conditional branch pairs into single
  /// compare-and-branch instructions.
  void fuseComparisonBranches() {
    final uses = <cfg.SSA, int>{};
    final defs = <cfg.SSA, int>{};
    for (final blockId in graph.graph.vertices) {
      for (final op in graph[blockId]!.code) {
        final reads = {
          ...op.readsFrom,
          if (op is cfg.PhiNode) ...op.incoming.values,
        };
        for (final input in reads) {
          uses[input] = (uses[input] ?? 0) + 1;
        }
        final out = op.writesTo;
        if (out != null) defs[out] = (defs[out] ?? 0) + 1;
      }
    }

    for (final blockId in graph.graph.vertices) {
      final code = graph[blockId]!.code;
      if (code.length < 2) continue;
      final branch = code.last;
      if (branch is! _RegOp ||
          branch.opcode != TypedOp.jumpIfFalse ||
          !branch.isConditionalBranch ||
          branch.src.length != 1) {
        continue;
      }
      final successors = graph.graph.successorsOf(blockId).toSet();
      if (successors.length != 2 ||
          branch.targetBlock == branch.otherBlock ||
          !successors.contains(branch.targetBlock) ||
          !successors.contains(branch.otherBlock)) {
        continue;
      }
      var condition = branch.src.single;
      var cmpIdx = code.length - 2;
      var cmp = code[cmpIdx];
      var negated = false;
      if (cmp is _RegOp &&
          cmp.opcode == TypedOp.boolNot &&
          cmp.dst == condition &&
          cmp.src.length == 1 &&
          uses[condition] == 1 &&
          defs[condition] == 1) {
        condition = cmp.src.single;
        negated = true;
        if (cmpIdx > 0) {
          cmp = code[--cmpIdx];
        } else {
          // Fuse standalone boolNot + jumpIfFalse -> jumpIfTrue!
          code.removeRange(cmpIdx, code.length);
          code.add(
            _RegOp(
              TypedOp.jumpIfTrue,
              src: [condition],
              targetBlock: branch.targetBlock,
              otherBlock: branch.otherBlock,
              terminal: true,
            ),
          );
          continue;
        }
      }
      if (cmp is! _RegOp ||
          cmp.dst != condition ||
          uses[condition] != 1 ||
          defs[condition] != 1) {
        if (negated) {
          // Only boolNot matched: fuse boolNot + jumpIfFalse -> jumpIfTrue.
          code.removeRange(code.length - 2, code.length);
          code.add(
            _RegOp(
              TypedOp.jumpIfTrue,
              src: [condition],
              targetBlock: branch.targetBlock,
              otherBlock: branch.otherBlock,
              terminal: true,
            ),
          );
        }
        continue;
      }

      if (cmp.opcode == TypedOp.isNull && cmp.src.length == 1) {
        code.removeRange(cmpIdx, code.length);
        code.add(
          _RegOp(
            negated ? TypedOp.jumpIfNull : TypedOp.jumpIfNotNull,
            src: cmp.src,
            targetBlock: branch.targetBlock,
            otherBlock: branch.otherBlock,
            terminal: true,
          ),
        );
        continue;
      }

      final fusedOp = switch (cmp.opcode) {
        TypedOp.intEq => TypedOp.jumpIfNotIntEq,
        TypedOp.intNe => TypedOp.jumpIfNotIntNe,
        TypedOp.intLt => TypedOp.jumpIfNotIntLt,
        TypedOp.intLte => TypedOp.jumpIfNotIntLte,
        TypedOp.intGt => TypedOp.jumpIfNotIntGt,
        TypedOp.intGte => TypedOp.jumpIfNotIntGte,
        TypedOp.doubleEq => TypedOp.jumpIfNotDoubleEq,
        TypedOp.doubleNe => TypedOp.jumpIfNotDoubleNe,
        TypedOp.doubleLt => TypedOp.jumpIfNotDoubleLt,
        TypedOp.doubleLte => TypedOp.jumpIfNotDoubleLte,
        TypedOp.doubleGt => TypedOp.jumpIfNotDoubleGt,
        TypedOp.doubleGte => TypedOp.jumpIfNotDoubleGte,
        _ => -1,
      };
      if (fusedOp < 0) {
        if (negated) {
          code.removeRange(code.length - 2, code.length);
          code.add(
            _RegOp(
              TypedOp.jumpIfTrue,
              src: [condition],
              targetBlock: branch.targetBlock,
              otherBlock: branch.otherBlock,
              terminal: true,
            ),
          );
        }
        continue;
      }
      code.removeRange(cmpIdx, code.length);
      code.add(
        _RegOp(
          fusedOp,
          src: cmp.src,
          targetBlock: negated ? branch.otherBlock : branch.targetBlock,
          otherBlock: negated ? branch.targetBlock : branch.otherBlock,
          terminal: true,
        ),
      );
    }
  }

  /// Runs phi removal, per-bank coalescing graph-coloring register allocation
  /// (via `control_flow_graph`), block layout + branch relaxation (via
  /// `control_flow_graph`), and 32-bit PC-relative word emission.
  _FunctionCode emit() {
    graph.removePhiNodes(
      cfg.Assign.new,
      onSplitEdge: (pred, old, replacement) {
        final code = graph[pred]!.code;
        for (var i = 0; i < code.length; i++) {
          final op = code[i];
          if (op is _RegOp && op.terminal) {
            if (op.opcode == TypedOp.completeJump) {
              final jump = b._completionJumps[op.imm];
              if (jump.target == old) {
                b._completionJumps[op.imm] = TypedCompletionJump(
                  jump.functionId,
                  replacement,
                  jump.targetDepth,
                );
              }
              continue;
            }
            if (op.targetBlock == old || op.otherBlock == old) {
              code[i] = op.retarget(old, replacement);
            }
          }
        }
        // The newly inserted split block must also terminate with a jump to
        // `old` so block layout can reorder freely.
        final replCode = graph[replacement]!.code;
        if (replCode.isEmpty ||
            replCode.last is! _RegOp ||
            !(replCode.last as _RegOp).terminal) {
          replCode.add(_RegOp(TypedOp.jump, targetBlock: old, terminal: true));
        }
      },
    );

    // Collect reachable block IDs starting with root, plus any exception or
    // completion targets that may not have explicit CFG edges.
    final blockOrder = <int>[];
    final visited = <int>{};
    void visit(int start) {
      final stack = <int>[start];
      while (stack.isNotEmpty) {
        final bid = stack.removeLast();
        if (!visited.add(bid)) continue;
        blockOrder.add(bid);
        final nexts = <int>[];
        for (final s in graph.graph.successorsOf(bid)) {
          nexts.add(s);
        }
        final code = graph[bid]!.code;
        if (code.isNotEmpty && code.last is _RegOp) {
          final last = code.last as _RegOp;
          if (last.targetBlock != null && !nexts.contains(last.targetBlock!)) {
            nexts.add(last.targetBlock!);
          }
          if (last.otherBlock != null && !nexts.contains(last.otherBlock!)) {
            nexts.add(last.otherBlock!);
          }
        }
        for (var i = nexts.length - 1; i >= 0; i--) {
          if (!visited.contains(nexts[i])) stack.add(nexts[i]);
        }
      }
    }

    visit(graph.root.id!);
    for (var i = firstRegion; i < b._exceptionRegions.length; i++) {
      final r = b._exceptionRegions[i];
      if (r.catchTarget >= 0) visit(r.catchTarget);
      if (r.finallyTarget >= 0) visit(r.finallyTarget);
    }
    for (var i = firstCompletion; i < b._completionJumps.length; i++) {
      visit(b._completionJumps[i].target);
    }

    // Compute maximum outgoing call argument count per bank and check for
    // tiny branches in large functions.
    final maxOut = [0, 0, 0];
    var totalOps = 0;
    var hasTinyBranch = false;
    for (final blockId in blockOrder) {
      final code = graph[blockId]!.code;
      totalOps += code.length;
      for (final op in code) {
        if (op is _RegOp) {
          if (op.outIntCount > maxOut[0]) maxOut[0] = op.outIntCount;
          if (op.outDoubleCount > maxOut[1]) maxOut[1] = op.outDoubleCount;
          if (op.outObjCount > maxOut[2]) maxOut[2] = op.outObjCount;
          if (!hasTinyBranch &&
              TypedOp.instructions[op.opcode].immediate ==
                  TypedImmediate.tinyBranch) {
            hasTinyBranch = true;
          }
        }
      }
    }

    // Compute active enclosing exception regions per block so liveness keeps
    // values live across every potentially-throwing instruction inside a try.
    final activeTryRegions = <int, Set<int>>{};
    if (firstRegion < b._exceptionRegions.length) {
      final entryStacks = <int, List<int>>{graph.root.id!: const []};
      final work = <int>[graph.root.id!];
      void propagate(int target, List<int> stack) {
        final existing = entryStacks[target];
        if (existing == null) {
          entryStacks[target] = List<int>.of(stack);
          work.add(target);
        } else {
          final targetActive = activeTryRegions.putIfAbsent(
            target,
            () => <int>{},
          );
          var grew = false;
          for (final r in stack) {
            if (targetActive.add(r)) grew = true;
          }
          if (grew) work.add(target);
        }
      }

      while (work.isNotEmpty) {
        final bid = work.removeLast();
        final cur = List<int>.of(entryStacks[bid]!);
        final active = activeTryRegions.putIfAbsent(bid, () => <int>{});
        active.addAll(cur);
        for (final op in graph[bid]!.code) {
          if (op is _RegOp) {
            if (op.opcode == TypedOp.enterTry) {
              // Catch/finally handlers run with the outer enclosing try stack.
              final r = b._exceptionRegions[op.imm];
              if (r.catchTarget >= 0) propagate(r.catchTarget, cur);
              if (r.finallyTarget >= 0) propagate(r.finallyTarget, cur);
              cur.add(op.imm);
              active.add(op.imm);
            } else if (op.opcode == TypedOp.leaveTry && cur.isNotEmpty) {
              cur.removeLast();
            }
          }
        }
        final nexts = <int>[...graph.graph.successorsOf(bid)];
        final code = graph[bid]!.code;
        if (code.isNotEmpty && code.last is _RegOp) {
          final last = code.last as _RegOp;
          if (last.targetBlock != null && !nexts.contains(last.targetBlock!)) {
            nexts.add(last.targetBlock!);
          }
          if (last.otherBlock != null && !nexts.contains(last.otherBlock!)) {
            nexts.add(last.otherBlock!);
          }
        }
        for (final next in nexts) {
          propagate(next, cur);
        }
      }
    }

    // Allocate registers per bank using control_flow_graph's graph-coloring
    // register allocator.
    final paramCounts = [
      layout.intCount,
      layout.doubleCount,
      layout.objectCount,
    ];
    final needWideScratchReserve = hasTinyBranch && totalOps > 50;
    final allocations = graph.allocateRegistersGraphColoring(
      typeIds: const [0, 1, 2],
      bankConfigs: {
        for (var bank = 0; bank < 3; bank++)
          bank: cfg.BankConfig(
            reservedStart: paramCounts[bank],
            reservedCount: excInExtra[bank] ? 0 : exceptionSlotCounts[bank],
            minRegisters:
                paramCounts[bank] +
                (excInExtra[bank] ? 0 : exceptionSlotCounts[bank]),
            registerLimit:
                (bank == 0 && needWideScratchReserve ? 253 : 254) -
                maxOut[bank],
            scratchRegisters: 3,
          ),
      },
      pinnedRegisters: parameterPins,
      blockOrder: blockOrder,
      extraSuccessors: (bid) {
        final extra = <int>[];
        final code = graph[bid]!.code;
        if (code.isNotEmpty && code.last is _RegOp) {
          final last = code.last as _RegOp;
          if (last.targetBlock != null) extra.add(last.targetBlock!);
          if (last.otherBlock != null) extra.add(last.otherBlock!);
        }
        final regions = activeTryRegions[bid];
        if (regions != null) {
          for (final ri in regions) {
            final r = b._exceptionRegions[ri];
            if (r.catchTarget >= 0) extra.add(r.catchTarget);
            if (r.finallyTarget >= 0) extra.add(r.finallyTarget);
          }
        }
        return extra;
      },
    );

    final colors = <cfg.SSA, int>{};
    final locals = [0, 0, 0];
    final extraSpills = [0, 0, 0];
    final extraExcBase = [0, 0, 0];
    final scratchBase = [-1, -1, -1];
    for (var bank = 0; bank < 3; bank++) {
      final alloc = allocations[bank]!;
      colors.addAll(alloc.colors);
      locals[bank] = alloc.registerCount;
      extraExcBase[bank] = alloc.spillCount;
      extraSpills[bank] =
          alloc.spillCount + (excInExtra[bank] ? exceptionSlotCounts[bank] : 0);
      scratchBase[bank] = alloc.scratchBase;
    }

    var wideBranchScratch = -1;
    if (needWideScratchReserve) {
      wideBranchScratch = scratchBase[0] >= 0 ? scratchBase[0] : locals[0]++;
    }

    // Build per-block abstract word sequences with explicit jumps for all
    // edges, then hand off to control_flow_graph's layoutBlocks & relaxBranches.
    final rawBlocks = <int, List<_WordOp>>{};
    for (final blockId in blockOrder) {
      final out = <_WordOp>[];
      for (final op in graph[blockId]!.code) {
        _emitOp(op, out, colors, locals, scratchBase, extraExcBase);
      }
      rawBlocks[blockId] = out;
    }

    final laidOut = cfg.layoutBlocks<_WordOp>(
      rawBlocks,
      jumpTarget: (w) => w.isUnconditionalJump ? w.branchTarget : null,
      branchTarget: (w) => w.isConditionalBranch ? w.branchTarget : null,
      retargetBranch: (w, target) => w.retarget(target),
      invertBranch: (w, target) => w.tryInvert(target),
    );

    final blockOffset = cfg.relaxBranches<_WordOp>(
      laidOut,
      length: (w) => w.words,
      branchTarget: (w) => w.branchTarget,
      widen: (w, distance) {
        if (w.branchKind == _BranchKind.tiny &&
            (distance < -128 || distance > 127)) {
          if (wideBranchScratch < 0) {
            wideBranchScratch = scratchBase[0] >= 0
                ? scratchBase[0]
                : locals[0]++;
          }
          final cmpOp = _unfusedCompareOp(w.opcode);
          return _WordOp.widened2(
            TypedOp.abc(cmpOp, wideBranchScratch, w.a, w.b),
            TypedOp.jumpIfFalse,
            wideBranchScratch,
            w.branchTarget!,
            _BranchKind.short,
          );
        }
        if (w.branchKind == _BranchKind.short &&
            (distance < -32768 || distance > 32767)) {
          final invOp = _invertShortBranch(w.opcode);
          if (w.words == 1) {
            return _WordOp.widened2(
              TypedOp.abx(invOp, w.a, 1),
              TypedOp.jump,
              0,
              w.branchTarget!,
              _BranchKind.long,
            );
          } else {
            return _WordOp.widened3(
              w.word1,
              TypedOp.abx(invOp, w.a, 1),
              w.branchTarget!,
            );
          }
        }
        return null;
      },
    );

    // Patch exception regions and completion jumps with final word offsets.
    for (var index = firstRegion; index < b._exceptionRegions.length; index++) {
      final region = b._exceptionRegions[index];
      b._exceptionRegions[index] = TypedExceptionRegion(
        region.functionId,
        catchTarget: region.catchTarget < 0
            ? -1
            : blockOffset[region.catchTarget]!,
        finallyTarget: region.finallyTarget < 0
            ? -1
            : blockOffset[region.finallyTarget]!,
      );
    }
    for (
      var index = firstCompletion;
      index < b._completionJumps.length;
      index++
    ) {
      final jump = b._completionJumps[index];
      b._completionJumps[index] = TypedCompletionJump(
        jump.functionId,
        blockOffset[jump.target]!,
        jump.targetDepth,
      );
    }

    // Encode final Int32List.
    var totalWords = 0;
    for (final list in laidOut.values) {
      for (final w in list) {
        totalWords += w.words;
      }
    }
    final words = Int32List(totalWords);
    var pc = 0;
    for (final list in laidOut.values) {
      for (final w in list) {
        final end = pc + w.words;
        if (w.branchTarget != null) {
          final disp = blockOffset[w.branchTarget!]! - end;
          if (w.words == 1) {
            words[pc] = switch (w.branchKind!) {
              _BranchKind.long => TypedOp.sax(w.opcode, disp),
              _BranchKind.short => TypedOp.abx(w.opcode, w.a, disp),
              _BranchKind.tiny => TypedOp.abc(w.opcode, w.a, w.b, disp),
            };
          } else if (w.words == 2) {
            words[pc] = w.word1;
            words[pc + 1] = switch (w.branchKind!) {
              _BranchKind.long => TypedOp.sax(w.opcode, disp),
              _BranchKind.short => TypedOp.abx(w.opcode, w.a, disp),
              _BranchKind.tiny => throw StateError('Unexpected widened tiny'),
            };
          } else {
            words[pc] = w.word1;
            words[pc + 1] = w.word2;
            words[pc + 2] = TypedOp.sax(TypedOp.jump, disp);
          }
        } else {
          words[pc] = w.word1;
          if (w.words == 2) {
            words[pc + 1] = w.word2;
          }
        }
        pc = end;
      }
    }

    return _FunctionCode(
      words,
      locals,
      [locals[0] + maxOut[0], locals[1] + maxOut[1], locals[2] + maxOut[2]],
      extraSpills,
      argumentKinds,
      signature.result == null
          ? null
          : TypedArgumentKind.values[signature.result!.index],
      maxFieldSlot,
    );
  }

  /// Emits abstract [_WordOp]s for one lowered operation, handling spilled
  /// operands transparently when `scratchBase[bank] >= 0`.
  void _emitOp(
    cfg.Operation op,
    List<_WordOp> out,
    Map<cfg.SSA, int> colors,
    List<int> locals,
    List<int> scratchBase,
    List<int> extraExcBase,
  ) {
    int rawColor(cfg.SSA v) => colors[v]!;
    bool isSpilled(cfg.SSA v) {
      final sb = scratchBase[v.type];
      return sb >= 0 && rawColor(v) >= sb;
    }

    int loadInput(cfg.SSA v, int scratchSlot) {
      final c = rawColor(v);
      final sb = scratchBase[v.type];
      if (sb >= 0 && c >= sb) {
        final reg = sb + scratchSlot;
        final loadOp = v.type == 0
            ? TypedOp.extraLoadInt
            : v.type == 1
            ? TypedOp.extraLoadDouble
            : TypedOp.extraLoadObj;
        out.add(_WordOp.plain(TypedOp.abx(loadOp, reg, c - sb)));
        return reg;
      }
      return c;
    }

    (int reg, int spillSlot, int bank) prepareDst(cfg.SSA? v) {
      if (v == null) return (255, -1, -1);
      final c = rawColor(v);
      final sb = scratchBase[v.type];
      if (sb >= 0 && c >= sb) {
        return (sb, c - sb, v.type);
      }
      return (c, -1, v.type);
    }

    void finishDst(int reg, int spillSlot, int bank) {
      if (spillSlot < 0) return;
      final storeOp = bank == 0
          ? TypedOp.extraStoreInt
          : bank == 1
          ? TypedOp.extraStoreDouble
          : TypedOp.extraStoreObj;
      out.add(_WordOp.plain(TypedOp.abx(storeOp, reg, spillSlot)));
    }

    if (op is cfg.Assign) {
      final bank = op.target.type;
      final srcSpilled = isSpilled(op.source);
      final dstSpilled = isSpilled(op.target);
      final sc = rawColor(op.source);
      final dc = rawColor(op.target);
      if (sc == dc) return;
      if (!srcSpilled && !dstSpilled) {
        final moveOp = bank == 0
            ? TypedOp.intMove
            : bank == 1
            ? TypedOp.doubleMove
            : TypedOp.objMove;
        out.add(_WordOp.plain(TypedOp.abc(moveOp, dc, sc)));
      } else if (!srcSpilled && dstSpilled) {
        final storeOp = bank == 0
            ? TypedOp.extraStoreInt
            : bank == 1
            ? TypedOp.extraStoreDouble
            : TypedOp.extraStoreObj;
        out.add(
          _WordOp.plain(TypedOp.abx(storeOp, sc, dc - scratchBase[bank])),
        );
      } else if (srcSpilled && !dstSpilled) {
        final loadOp = bank == 0
            ? TypedOp.extraLoadInt
            : bank == 1
            ? TypedOp.extraLoadDouble
            : TypedOp.extraLoadObj;
        out.add(_WordOp.plain(TypedOp.abx(loadOp, dc, sc - scratchBase[bank])));
      } else {
        final sb = scratchBase[bank];
        final loadOp = bank == 0
            ? TypedOp.extraLoadInt
            : bank == 1
            ? TypedOp.extraLoadDouble
            : TypedOp.extraLoadObj;
        final storeOp = bank == 0
            ? TypedOp.extraStoreInt
            : bank == 1
            ? TypedOp.extraStoreDouble
            : TypedOp.extraStoreObj;
        out.add(_WordOp.plain(TypedOp.abx(loadOp, sb, sc - sb)));
        out.add(_WordOp.plain(TypedOp.abx(storeOp, sb, dc - sb)));
      }
      return;
    }

    final regOp = op as _RegOp;
    final code = regOp.opcode;
    final spec = TypedOp.instructions[code];

    // Stage outgoing call arguments into `locals[bank] + k`.
    void stageArgs(List<cfg.SSA> args, int bank) {
      final base = locals[bank];
      final moveOp = bank == 0
          ? TypedOp.intMove
          : bank == 1
          ? TypedOp.doubleMove
          : TypedOp.objMove;
      final loadOp = bank == 0
          ? TypedOp.extraLoadInt
          : bank == 1
          ? TypedOp.extraLoadDouble
          : TypedOp.extraLoadObj;
      final sb = scratchBase[bank];
      for (var i = 0; i < args.length; i++) {
        final c = rawColor(args[i]);
        if (sb >= 0 && c >= sb) {
          out.add(_WordOp.plain(TypedOp.abx(loadOp, base + i, c - sb)));
        } else {
          out.add(_WordOp.plain(TypedOp.abc(moveOp, base + i, c)));
        }
      }
    }

    if (regOp.callArgsInt.isNotEmpty) stageArgs(regOp.callArgsInt, 0);
    if (regOp.callArgsDouble.isNotEmpty) stageArgs(regOp.callArgsDouble, 1);
    if (regOp.callArgsObj.isNotEmpty) stageArgs(regOp.callArgsObj, 2);

    // Pinned exception-slot moves
    if (regOp.pinnedDst >= 0) {
      final s0 = loadInput(regOp.src.single, 0);
      out.add(_WordOp.plain(TypedOp.abc(code, regOp.pinnedDst, s0)));
      return;
    }
    if (regOp.pinnedSrc >= 0) {
      final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
      out.add(_WordOp.plain(TypedOp.abc(code, dReg, regOp.pinnedSrc)));
      finishDst(dReg, dSpill, dBank);
      return;
    }

    // Branches — always emit explicit fallthrough jumps; layoutBlocks traces
    // fallthrough edges, removes redundant jumps, and inverts branches.
    if (code == TypedOp.jump) {
      out.add(
        _WordOp.branch(
          TypedOp.jump,
          0,
          0,
          regOp.targetBlock!,
          _BranchKind.long,
        ),
      );
      return;
    }
    if (spec.immediate == TypedImmediate.shortBranch) {
      final s0 = loadInput(regOp.src.single, 0);
      out.add(
        _WordOp.branch(code, s0, 0, regOp.targetBlock!, _BranchKind.short),
      );
      if (regOp.otherBlock != null) {
        out.add(
          _WordOp.branch(
            TypedOp.jump,
            0,
            0,
            regOp.otherBlock!,
            _BranchKind.long,
          ),
        );
      }
      return;
    }
    if (spec.immediate == TypedImmediate.tinyBranch) {
      final s0 = loadInput(regOp.src[0], 0);
      final s1 = loadInput(regOp.src[1], 1);
      out.add(
        _WordOp.branch(code, s0, s1, regOp.targetBlock!, _BranchKind.tiny),
      );
      if (regOp.otherBlock != null) {
        out.add(
          _WordOp.branch(
            TypedOp.jump,
            0,
            0,
            regOp.otherBlock!,
            _BranchKind.long,
          ),
        );
      }
      return;
    }

    // 2-word instructions (Format.abxW2)
    if (spec.format == TypedFormat.abxW2) {
      switch (code) {
        case TypedOp.strConcat3:
        case TypedOp.strSub:
        case TypedOp.strIndexOfFrom:
          final s0 = loadInput(regOp.src[0], 0);
          final s1 = loadInput(regOp.src[1], 1);
          final s2 = loadInput(regOp.src[2], 2);
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(_WordOp.plain2(TypedOp.abx(code, dReg, s0 | (s1 << 8)), s2));
          finishDst(dReg, dSpill, dBank);
        case TypedOp.createClass:
          final int superReg;
          final int typeDescReg;
          if (regOp.src.length == 1) {
            superReg = 255;
            typeDescReg = loadInput(regOp.src[0], 0);
          } else {
            superReg = loadInput(regOp.src[0], 0);
            typeDescReg = loadInput(regOp.src[1], 1);
          }
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(
            _WordOp.plain2(
              TypedOp.abx(code, dReg, regOp.imm),
              superReg | (typeDescReg << 8),
            ),
          );
          finishDst(dReg, dSpill, dBank);
        case TypedOp.attachBridge:
        case TypedOp.callIndex:
        case TypedOp.callIndexInt:
        case TypedOp.callIndexIntInt:
        case TypedOp.callIndexIntDouble:
        case TypedOp.callIndexStr:
        case TypedOp.callBufWriteStr:
        case TypedOp.callBufWriteCharCode:
        case TypedOp.callAppend:
        case TypedOp.callAppendInt:
        case TypedOp.callAppendDouble:
          final s0 = loadInput(regOp.src[0], 0);
          final s1 = loadInput(regOp.src[1], 1);
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(
            _WordOp.plain2(TypedOp.abx(code, dReg, regOp.imm), s0 | (s1 << 8)),
          );
          finishDst(dReg, dSpill, dBank);
        case TypedOp.callPlainObj:
        case TypedOp.callVirtualObj:
        case TypedOp.callClosureObj:
          final n = regOp.src.length;
          final s0 = loadInput(regOp.src[0], 0);
          final s1 = n >= 2 ? loadInput(regOp.src[1], 1) : 0;
          final s2 = n >= 3 ? loadInput(regOp.src[2], 2) : 0;
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(
            _WordOp.plain2(
              TypedOp.abx(code, dReg, regOp.imm),
              s0 | (s1 << 8) | (s2 << 16) | (n << 24),
            ),
          );
          finishDst(dReg, dSpill, dBank);
        case TypedOp.createInvocation:
        case TypedOp.callIndexSetStr:
        case TypedOp.callIndexSetIntInt:
        case TypedOp.callIndexSetIntDouble:
        case TypedOp.callIndexSetIntObj:
          final s0 = loadInput(regOp.src[0], 0);
          final s1 = loadInput(regOp.src[1], 1);
          final s2 = loadInput(regOp.src[2], 2);
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(
            _WordOp.plain2(
              TypedOp.abx(code, dReg, regOp.imm),
              s0 | (s1 << 8) | (s2 << 16),
            ),
          );
          finishDst(dReg, dSpill, dBank);
        case TypedOp.storeFieldObjWide:
        case TypedOp.storeFieldIntWide:
        case TypedOp.storeFieldDoubleWide:
        case TypedOp.storeFieldBoolWide:
        case TypedOp.storeFieldStrWide:
        case TypedOp.storeLateFinalField:
        case TypedOp.writeNamedLateFinalField:
          final s0 = loadInput(regOp.src[0], 0);
          final s1 = loadInput(regOp.src[1], 1);
          out.add(_WordOp.plain2(TypedOp.abx(code, s0, regOp.imm), s1));
        default:
          // dst in A, imm in Bx, single src in w2
          final s0 = loadInput(regOp.src.single, 0);
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(_WordOp.plain2(TypedOp.abx(code, dReg, regOp.imm), s0));
          finishDst(dReg, dSpill, dBank);
      }
      return;
    }

    // 1-word ABx instructions
    if (spec.format == TypedFormat.abx) {
      final imm = switch (code) {
        TypedOp.extraLoadInt ||
        TypedOp.extraStoreInt => regOp.imm + extraExcBase[0],
        TypedOp.extraLoadDouble ||
        TypedOp.extraStoreDouble => regOp.imm + extraExcBase[1],
        TypedOp.extraLoadObj ||
        TypedOp.extraStoreObj => regOp.imm + extraExcBase[2],
        _ => regOp.imm,
      };
      if (regOp.dst != null) {
        final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
        out.add(_WordOp.plain(TypedOp.abx(code, dReg, imm)));
        finishDst(dReg, dSpill, dBank);
      } else if (regOp.src.isNotEmpty) {
        final s0 = loadInput(regOp.src.single, 0);
        out.add(_WordOp.plain(TypedOp.abx(code, s0, imm)));
      } else {
        out.add(_WordOp.plain(TypedOp.abx(code, 255, imm)));
      }
      return;
    }

    // 1-word ABC instructions
    switch (code) {
      case TypedOp.storeFieldObj:
      case TypedOp.storeFieldInt:
      case TypedOp.storeFieldDouble:
      case TypedOp.storeFieldBool:
      case TypedOp.storeFieldStr:
        final s0 = loadInput(regOp.src[0], 0);
        final s1 = loadInput(regOp.src[1], 1);
        out.add(_WordOp.plain(TypedOp.abc(code, s0, s1, regOp.imm)));
      case TypedOp.loadFieldObj:
      case TypedOp.loadFieldInt:
      case TypedOp.loadFieldDouble:
      case TypedOp.loadFieldBool:
      case TypedOp.loadFieldStr:
      case TypedOp.intAddImm:
      case TypedOp.intMulImm:
      case TypedOp.intAndImm:
      case TypedOp.intShrImm:
      case TypedOp.intShlImm:
      case TypedOp.intModImm:
      case TypedOp.nativeElements:
      case TypedOp.isNativeCollection:
      case TypedOp.doubleToInt:
        final s0 = loadInput(regOp.src.single, 0);
        final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
        out.add(_WordOp.plain(TypedOp.abc(code, dReg, s0, regOp.imm)));
        finishDst(dReg, dSpill, dBank);
      case TypedOp.newList:
      case TypedOp.newMap:
      case TypedOp.newSet:
        final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
        out.add(_WordOp.plain(TypedOp.abc(code, dReg, regOp.imm)));
        finishDst(dReg, dSpill, dBank);
      case TypedOp.setAdd:
        final s0 = loadInput(regOp.src[0], 0);
        final s1 = loadInput(regOp.src[1], 1);
        final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
        out.add(_WordOp.plain(TypedOp.abc(code, dReg, s0, s1)));
        finishDst(dReg, dSpill, dBank);
      default:
        if (regOp.dst != null) {
          final s0 = regOp.src.isNotEmpty ? loadInput(regOp.src[0], 0) : 0;
          final s1 = regOp.src.length > 1 ? loadInput(regOp.src[1], 1) : 0;
          final (dReg, dSpill, dBank) = prepareDst(regOp.dst);
          out.add(_WordOp.plain(TypedOp.abc(code, dReg, s0, s1)));
          finishDst(dReg, dSpill, dBank);
        } else {
          final s0 = regOp.src.isNotEmpty ? loadInput(regOp.src[0], 0) : 0;
          final s1 = regOp.src.length > 1 ? loadInput(regOp.src[1], 1) : 0;
          final s2 = regOp.src.length > 2 ? loadInput(regOp.src[2], 2) : 0;
          out.add(_WordOp.plain(TypedOp.abc(code, s0, s1, s2)));
        }
    }
  }

  static int _invertShortBranch(int opcode) => switch (opcode) {
    TypedOp.jumpIfFalse => TypedOp.jumpIfTrue,
    TypedOp.jumpIfTrue => TypedOp.jumpIfFalse,
    TypedOp.jumpIfNull => TypedOp.jumpIfNotNull,
    TypedOp.jumpIfNotNull => TypedOp.jumpIfNull,
    _ => throw StateError('Not a short branch opcode: $opcode'),
  };

  static int? _tryInvertBranchOp(int opcode) => switch (opcode) {
    TypedOp.jumpIfFalse => TypedOp.jumpIfTrue,
    TypedOp.jumpIfTrue => TypedOp.jumpIfFalse,
    TypedOp.jumpIfNull => TypedOp.jumpIfNotNull,
    TypedOp.jumpIfNotNull => TypedOp.jumpIfNull,
    TypedOp.jumpIfNotIntEq => TypedOp.jumpIfNotIntNe,
    TypedOp.jumpIfNotIntNe => TypedOp.jumpIfNotIntEq,
    TypedOp.jumpIfNotIntLt => TypedOp.jumpIfNotIntGte,
    TypedOp.jumpIfNotIntGte => TypedOp.jumpIfNotIntLt,
    TypedOp.jumpIfNotIntLte => TypedOp.jumpIfNotIntGt,
    TypedOp.jumpIfNotIntGt => TypedOp.jumpIfNotIntLte,
    TypedOp.jumpIfNotDoubleEq => TypedOp.jumpIfNotDoubleNe,
    TypedOp.jumpIfNotDoubleNe => TypedOp.jumpIfNotDoubleEq,
    _ => null,
  };

  static int _unfusedCompareOp(int opcode) => switch (opcode) {
    TypedOp.jumpIfNotIntEq => TypedOp.intEq,
    TypedOp.jumpIfNotIntNe => TypedOp.intNe,
    TypedOp.jumpIfNotIntLt => TypedOp.intLt,
    TypedOp.jumpIfNotIntLte => TypedOp.intLte,
    TypedOp.jumpIfNotIntGt => TypedOp.intGt,
    TypedOp.jumpIfNotIntGte => TypedOp.intGte,
    TypedOp.jumpIfNotDoubleEq => TypedOp.doubleEq,
    TypedOp.jumpIfNotDoubleNe => TypedOp.doubleNe,
    TypedOp.jumpIfNotDoubleLt => TypedOp.doubleLt,
    TypedOp.jumpIfNotDoubleLte => TypedOp.doubleLte,
    TypedOp.jumpIfNotDoubleGt => TypedOp.doubleGt,
    TypedOp.jumpIfNotDoubleGte => TypedOp.doubleGte,
    _ => throw StateError('Not a tiny branch opcode: $opcode'),
  };
}

enum _BranchKind { tiny, short, long }

final class _WordOp extends cfg.Instruction {
  _WordOp.plain(this.word1)
    : words = 1,
      word2 = 0,
      opcode = 0,
      a = 0,
      b = 0,
      branchTarget = null,
      branchKind = null;

  _WordOp.plain2(this.word1, this.word2)
    : words = 2,
      opcode = 0,
      a = 0,
      b = 0,
      branchTarget = null,
      branchKind = null;

  _WordOp.branch(
    this.opcode,
    this.a,
    this.b,
    this.branchTarget,
    this.branchKind,
  ) : words = 1,
      word1 = 0,
      word2 = 0;

  _WordOp.widened2(
    this.word1,
    this.opcode,
    this.a,
    this.branchTarget,
    this.branchKind,
  ) : words = 2,
      word2 = 0,
      b = 0;

  _WordOp.widened3(this.word1, this.word2, this.branchTarget)
    : words = 3,
      opcode = TypedOp.jump,
      a = 0,
      b = 0,
      branchKind = _BranchKind.long;

  final int words;
  final int word1;
  final int word2;
  final int opcode;
  final int a;
  final int b;
  final int? branchTarget;
  final _BranchKind? branchKind;

  bool get isUnconditionalJump =>
      branchTarget != null && branchKind == _BranchKind.long && words == 1;

  bool get isConditionalBranch =>
      branchTarget != null && branchKind != _BranchKind.long && words == 1;

  _WordOp retarget(int target) =>
      _WordOp.branch(opcode, a, b, target, branchKind);

  _WordOp? tryInvert(int target) {
    final inv = _LoweringSession._tryInvertBranchOp(opcode);
    if (inv == null) return null;
    return _WordOp.branch(inv, a, b, target, branchKind);
  }
}

class _FunctionCode {
  _FunctionCode(
    this.code,
    this.locals,
    this.frameSizes,
    this.extraSpills,
    this.argumentKinds,
    this.resultKind,
    this.fieldSlotCount,
  );
  final Int32List code;
  final List<int> locals;
  final List<int> frameSizes;
  final List<int> extraSpills;
  final List<TypedArgumentKind> argumentKinds;
  final TypedArgumentKind? resultKind;
  final int fieldSlotCount;
}
