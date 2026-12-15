import 'dart:typed_data';

import 'typed_ops.g.dart';
import 'typed_class.dart';
import 'typed_call_site.dart';
import 'typed_function.dart';
import 'typed_export.dart';
import 'typed_external_call.dart';
import 'typed_closure_descriptor.dart';
import 'typed_codec.dart';
import 'typed_global.dart';
import 'typed_exception.dart';

/// Validated immutable 32-bit register-windowed bytecode for the typed VM.
class TypedProgram {
  TypedProgram(
    Int32List code, {
    List<int> integers = const [],
    List<double> doubles = const [],
    List<Object?> objects = const [],
    int intLocals = 0,
    int doubleLocals = 0,
    int objectLocals = 0,
    List<TypedFunction>? functions,
    List<TypedClass> classes = const [],
    this.fieldSlotCount = 0,
    List<TypedCallSite> callSites = const [],
    List<TypedExport> exports = const [],
    List<TypedExternalCall> externalCalls = const [],
    List<TypedClosureDescriptor> closures = const [],
    List<TypedClosureCall> closureCalls = const [],
    List<TypedGlobal> globals = const [],
    List<TypedExceptionRegion> exceptionRegions = const [],
    List<TypedCompletionJump> completionJumps = const [],
    this.entryFunction = 0,
  }) : code = Int32List.fromList(code).asUnmodifiableView(),
       exports = List.unmodifiable(exports),
       externalCalls = List.unmodifiable(externalCalls),
       closures = List.unmodifiable(closures),
       closureCalls = List.unmodifiable(closureCalls),
       globals = List.unmodifiable(globals),
       exceptionRegions = List.unmodifiable(exceptionRegions),
       completionJumps = List.unmodifiable(completionJumps),
       classes = List.unmodifiable(
         classes.map(
           (type) => TypedClass(
             type.name,
             library: type.library,
             valueCount: type.valueCount,
             hasBridgeCallMethod: type.hasBridgeCallMethod,
             noSuchMethodForwarders: type.noSuchMethodForwarders,
             methodRuntimeTypes: type.methodRuntimeTypes,
             methods: type.methods,
             getters: type.getters,
             setters: type.setters,
           ),
         ),
       ),
       callSites = List.unmodifiable(
         callSites.map(
           (site) => TypedCallSite(
             site.name,
             argumentCount: site.argumentCount,
             positionalCount: site.positionalCount,
             namedNames: List.unmodifiable(site.namedNames),
             callerLibrary: site.callerLibrary,
             typeArguments: List.unmodifiable(site.typeArguments),
             kind: site.kind,
             argumentTypes: List.unmodifiable(site.argumentTypes),
             returnTypeId: site.returnTypeId,
           ),
         ),
       ),
       functions = List.unmodifiable(
         (functions ??
                 [
                   TypedFunction(
                     0,
                     intLocals: intLocals,
                     doubleLocals: doubleLocals,
                     objectLocals: objectLocals,
                   ),
                 ])
             .map(_ProgramFunction.new),
       ),
       integers = Int64List.fromList(integers).asUnmodifiableView(),
       doubles = Float64List.fromList(doubles).asUnmodifiableView(),
       objects = List<Object?>.unmodifiable(objects) {
    _validate();
  }

  final Int32List code;
  final Int64List integers;
  final Float64List doubles;

  /// The pool is immutable; referenced objects retain their identity and state.
  final List<Object?> objects;

  /// Static slot operands can refer to a class whose allocation is unreachable.
  /// Its required capacity remains independent of the allocated class table.
  final int fieldSlotCount;
  final List<TypedFunction> functions;
  final List<TypedClass> classes;
  final List<TypedCallSite> callSites;
  final List<TypedExport> exports;
  final List<TypedExternalCall> externalCalls;
  final List<TypedClosureDescriptor> closures;
  final List<TypedClosureCall> closureCalls;
  final List<TypedGlobal> globals;
  final List<TypedExceptionRegion> exceptionRegions;
  final List<TypedCompletionJump> completionJumps;
  final int entryFunction;

  /// Per-call-site class-indexed inline caches (lazily populated at runtime).
  late final List<TypedCallSiteCache?> callSiteCaches =
      List<TypedCallSiteCache?>.filled(callSites.length, null);

  /// Precomputed host-method fast-path tag per call site.
  late final Uint8List callSiteHostKinds = Uint8List.fromList([
    for (final site in callSites) TypedHostFastKind.classify(site),
  ]);

  late final Map<int, TypedClosureDescriptor> _boundReceiverDescriptors =
      _indexBoundReceiverDescriptors();

  Map<int, TypedClosureDescriptor> _indexBoundReceiverDescriptors() {
    final index = <int, TypedClosureDescriptor>{};
    for (final descriptor in closures) {
      if (descriptor.boundReceiver) {
        index.putIfAbsent(descriptor.functionId, () => descriptor);
      }
    }
    return index;
  }

  /// The first bound-receiver descriptor for a function, if one exists.
  TypedClosureDescriptor? boundReceiverDescriptor(int functionId) =>
      _boundReceiverDescriptors[functionId];

  ByteData write() => TypedCodec.write(this);
  factory TypedProgram.read(ByteBuffer buffer) => TypedCodec.read(buffer);

  /// Decoded instructions paired with their word offset in [code].
  Iterable<(int, TypedInstruction)> get instructions sync* {
    for (var pc = 0; pc < code.length;) {
      final opcode = code[pc] & 0xFF;
      final instruction = TypedOp.instructions[opcode];
      yield (pc, instruction);
      pc += instruction.length;
    }
  }

  Iterable<int> get runtimeTypeReferences sync* {
    for (final declaration in exports) {
      if (declaration.generativeConstructorRuntimeTypeId >= 0) {
        yield declaration.generativeConstructorRuntimeTypeId;
      }
      for (final parameter in declaration.parameters) {
        if (parameter.runtimeTypeId >= 0) yield parameter.runtimeTypeId;
      }
    }
    for (final closure in closures) {
      yield* closure.parameterTypeIds.where((id) => id >= 0);
      yield* closure.typeParameterBounds;
      yield* closure.defaultTypeArguments;
      yield* closure.instantiationTypeArguments;
      if (closure.runtimeTypeId >= 0) yield closure.runtimeTypeId;
    }
    for (final call in closureCalls) {
      yield* call.typeArguments;
    }
    for (final type in classes) {
      yield* type.methodRuntimeTypes.values;
    }
    for (final site in callSites) {
      yield* site.typeArguments;
      yield* site.argumentTypes.where((id) => id >= 0);
    }
    for (var pc = 0; pc < code.length;) {
      final ins = code[pc];
      final instruction = TypedOp.instructions[ins & 0xFF];
      if (instruction.immediate == TypedImmediate.typeId) {
        yield (ins >> 16) & 0xFFFF;
      }
      pc += instruction.length;
    }
  }

  /// Constant-pool entries containing descriptor IDs staged for direct calls.
  Iterable<int> get callTypeArgumentConstants sync* {
    for (var pc = 0; pc < code.length;) {
      final ins = code[pc];
      final opcode = ins & 0xFF;
      final instruction = TypedOp.instructions[opcode];
      if (opcode == TypedOp.setCallTypeArgs) {
        yield (ins >> 16) & 0xFFFF;
      }
      pc += instruction.length;
    }
  }

  void _validateExports() {
    final names = <(String, String)>{};
    for (final declaration in exports) {
      if (!names.add((declaration.library, declaration.name)) ||
          declaration.functionId < 0 ||
          declaration.functionId >= functions.length) {
        throw const FormatException('Invalid or duplicate typed export');
      }
      final function = functions[declaration.functionId];
      final constructorRuntimeTypeId =
          declaration.generativeConstructorRuntimeTypeId;
      if (constructorRuntimeTypeId < -1) {
        throw const FormatException('Invalid constructor runtime type ID');
      }
      final hiddenArgumentCount = constructorRuntimeTypeId >= 0
          ? function.argumentKinds.length - declaration.parameters.length
          : 0;
      if (declaration.parameters.length + hiddenArgumentCount !=
              function.argumentKinds.length ||
          (constructorRuntimeTypeId >= 0 &&
              (hiddenArgumentCount < 1 ||
                  hiddenArgumentCount > 2 ||
                  function.argumentKinds[declaration.parameters.length] !=
                      TypedArgumentKind.integer ||
                  hiddenArgumentCount == 2 &&
                      function.argumentKinds.last !=
                          TypedArgumentKind.object))) {
        throw const FormatException('Invalid typed export parameter count');
      }
      final parameterNames = <String>{};
      for (var i = 0; i < declaration.parameters.length; i++) {
        final parameter = declaration.parameters[i];
        if (parameter.runtimeTypeId < -1) {
          throw const FormatException('Invalid export runtime type ID');
        }
        final kind = function.argumentKinds[i];
        if (kind != TypedArgumentKind.object &&
            (parameter.nullable ||
                parameter.typeLibrary != 'dart:core' ||
                parameter.typeName !=
                    switch (kind) {
                      TypedArgumentKind.integer => 'int',
                      TypedArgumentKind.doublePrecision => 'double',
                      TypedArgumentKind.boolean => 'bool',
                      TypedArgumentKind.string => 'String',
                      TypedArgumentKind.object => throw StateError(
                        'Unreachable',
                      ),
                    })) {
          throw const FormatException(
            'Incompatible typed export parameter representation',
          );
        }
        if (parameter.name.isEmpty ||
            (parameter.name != '_' && !parameterNames.add(parameter.name))) {
          throw const FormatException(
            'Invalid or duplicate typed parameter name',
          );
        }
        if (parameter.defaultThunk >= functions.length) {
          throw const FormatException('Invalid typed parameter default thunk');
        }
        if (parameter.defaultValue case final value?) {
          if (value is! int &&
              value is! double &&
              value is! bool &&
              value is! String) {
            throw const FormatException('Unsupported typed parameter default');
          }
        }
      }
    }
  }

  void _validateClasses() {
    if (classes.length > 65536 || callSites.length > 65536) {
      throw const FormatException('Too many typed classes or call sites');
    }
    for (final type in classes) {
      if (type.valueCount < 0 || type.valueCount > 65536) {
        throw const FormatException('Invalid typed class field count');
      }
      for (final (kind, members) in [
        (TypedMemberKind.method, type.methods),
        (TypedMemberKind.getter, type.getters),
        (TypedMemberKind.setter, type.setters),
      ]) {
        for (final entry in members.entries) {
          if (entry.value < 0 || entry.value >= functions.length) {
            throw const FormatException('Invalid typed member function');
          }
          final function = functions[entry.value];
          if (function.argumentKinds.isEmpty ||
              function.argumentKinds.any(
                (kind) => kind != TypedArgumentKind.object,
              ) ||
              (kind == TypedMemberKind.getter &&
                  function.argumentKinds.length != 1) ||
              (kind == TypedMemberKind.setter &&
                  function.argumentKinds.length != 2)) {
            throw const FormatException('Invalid typed member signature');
          }
        }
      }
    }
    for (final type in classes) {
      for (final entry in type.methodRuntimeTypes.entries) {
        if (entry.key < 0 || entry.key >= functions.length || entry.value < 0) {
          throw const FormatException('Invalid typed method runtime type');
        }
      }
    }
    for (final site in callSites) {
      if (site.argumentCount < 0 ||
          site.argumentCount > 65537 ||
          site.positionalCount < 0 ||
          site.positionalCount + site.namedNames.length != site.argumentCount ||
          site.namedNames.any((name) => name.isEmpty) ||
          site.namedNames.toSet().length != site.namedNames.length ||
          site.typeArguments.any((type) => type < 0 || type > 65535) ||
          (site.argumentTypes.isNotEmpty &&
              site.argumentTypes.length != site.argumentCount) ||
          site.argumentTypes.any((type) => type < -1 || type > 65535) ||
          (site.kind == TypedMemberKind.getter && site.argumentCount != 0) ||
          (site.kind == TypedMemberKind.setter && site.argumentCount != 1)) {
        throw const FormatException('Invalid typed call site signature');
      }
    }
  }

  void _validateExternalCalls() {
    if (externalCalls.length > 65536) {
      throw const FormatException('Too many typed external calls');
    }
    for (final call in externalCalls) {
      if (call.externalFunctionId < 0 ||
          call.externalFunctionId > 0xffffffff ||
          call.argumentCount < 0 ||
          call.argumentCount > 65538 ||
          call.constructorTypeId < -1 ||
          call.constructorTypeId > 0xfffffffe) {
        throw const FormatException('Invalid typed external call');
      }
    }
  }

  Map<int, int> _validateClosures() {
    if (closures.length > 65536 || closureCalls.length > 65536) {
      throw const FormatException('Too many typed closures or closure calls');
    }
    bool namesValid(List<String> names) =>
        names.every((name) => name.isNotEmpty) &&
        names.toSet().length == names.length;
    bool scalar(Object? value) =>
        value == null ||
        value is int ||
        value is double ||
        value is bool ||
        value is String;
    final captures = <int, int>{};
    for (final descriptor in closures) {
      if (descriptor.functionId < 0 ||
          descriptor.functionId >= functions.length ||
          descriptor.captureCount < 0 ||
          descriptor.captureCount > 65536 ||
          descriptor.positionalCount < 0 ||
          descriptor.argumentCount > 65537 ||
          descriptor.requiredPositional < 0 ||
          descriptor.requiredPositional > descriptor.positionalCount ||
          !namesValid(descriptor.namedNames) ||
          !namesValid(descriptor.requiredNamed) ||
          !descriptor.requiredNamed.every(descriptor.namedNames.contains) ||
          descriptor.positionalDefaults.length != descriptor.positionalCount ||
          descriptor.namedDefaults.length != descriptor.namedNames.length ||
          (descriptor.parameterTypeIds.isNotEmpty &&
              descriptor.parameterTypeIds.length != descriptor.argumentCount) ||
          descriptor.parameterNullable.length !=
              descriptor.parameterTypeIds.length ||
          descriptor.parameterTypeParameterIndices.length !=
              descriptor.parameterTypeIds.length ||
          descriptor.parameterTypeIds.any((type) => type < -1) ||
          descriptor.parameterTypeParameterIndices.any((index) => index < -1) ||
          descriptor.typeParameterBounds.any(
            (type) => type < 0 || type > 65535,
          ) ||
          (descriptor.defaultTypeArguments.isNotEmpty &&
              descriptor.defaultTypeArguments.length !=
                  descriptor.typeParameterBounds.length) ||
          descriptor.defaultTypeArguments.any(
            (type) => type < 0 || type > 65535,
          ) ||
          descriptor.instantiationTypeArguments.any(
            (type) => type < 0 || type > 65535,
          ) ||
          (descriptor.isInstantiationAdapter && descriptor.captureCount != 1) ||
          (descriptor.instantiationTypeArguments.isNotEmpty &&
              !descriptor.isInstantiationAdapter) ||
          descriptor.runtimeTypeId < -1 ||
          (descriptor.defaultThunks.isNotEmpty &&
              (descriptor.defaultThunks.length != descriptor.argumentCount ||
                  descriptor.defaultThunks.any(
                    (thunk) => thunk >= functions.length,
                  ))) ||
          !descriptor.positionalDefaults.every(scalar) ||
          !descriptor.namedDefaults.every(scalar) ||
          (descriptor.hasEnvironment && descriptor.boundReceiver) ||
          (!descriptor.hasEnvironment &&
              descriptor.captureCount != (descriptor.boundReceiver ? 1 : 0))) {
        throw const FormatException('Invalid typed closure descriptor');
      }
      for (var i = 0; i < descriptor.requiredPositional; i++) {
        if (descriptor.positionalDefaults[i] != null) {
          throw const FormatException(
            'Required closure parameter has a default',
          );
        }
      }
      for (final name in descriptor.requiredNamed) {
        if (descriptor.namedDefaults[descriptor.namedNames.indexOf(name)] !=
            null) {
          throw const FormatException(
            'Required closure parameter has a default',
          );
        }
      }
      final function = functions[descriptor.functionId];
      final hidden = descriptor.hasEnvironment || descriptor.boundReceiver
          ? 1
          : 0;
      if (function.argumentKinds.length != descriptor.argumentCount + hidden ||
          (descriptor.hasEnvironment &&
              (function.argumentKinds.any(
                    (kind) => kind != TypedArgumentKind.object,
                  ) ||
                  (function.resultKind != null &&
                      function.resultKind != TypedArgumentKind.object))) ||
          (descriptor.boundReceiver &&
              function.argumentKinds.first != TypedArgumentKind.object)) {
        throw const FormatException('Invalid typed closure function signature');
      }
      if (descriptor.hasEnvironment) {
        final previous = captures[function.entry];
        if (previous != null && previous != descriptor.captureCount) {
          throw const FormatException('Conflicting closure capture counts');
        }
        captures[function.entry] = descriptor.captureCount;
      }
    }
    for (final call in closureCalls) {
      if (call.positionalCount < 0 ||
          call.argumentCount > 65537 ||
          !namesValid(call.namedNames) ||
          call.typeArguments.any((type) => type < 0 || type > 65535)) {
        throw const FormatException('Invalid typed closure call signature');
      }
    }
    return captures;
  }

  void _validateGlobals() {
    if (globals.length > 65536) {
      throw const FormatException('Too many typed globals');
    }
    for (final global in globals) {
      final initializer = global.initializerFunction;
      if (initializer < -1 || initializer >= functions.length) {
        throw const FormatException('Invalid typed global initializer');
      }
      if (initializer == -1 &&
          !global.isLate &&
          global.kind != TypedArgumentKind.object) {
        throw const FormatException(
          'Nonnullable global requires an initializer or late storage',
        );
      }
      if (initializer >= 0) {
        final function = functions[initializer];
        if (function.argumentKinds.isNotEmpty ||
            function.resultKind != global.kind) {
          throw const FormatException(
            'Invalid typed global initializer signature',
          );
        }
      }
    }
  }

  void _validate() {
    if (fieldSlotCount < 0 || fieldSlotCount > 65536) {
      throw const FormatException('Invalid typed field slot capacity');
    }
    if (functions.isEmpty ||
        functions.length > 65536 ||
        entryFunction < 0 ||
        entryFunction >= functions.length) {
      throw const FormatException('Invalid typed function table');
    }
    for (final function in functions) {
      if (function.intLocals < 0 ||
          function.doubleLocals < 0 ||
          function.objectLocals < 0 ||
          function.intFrameSize < function.intLocals ||
          function.doubleFrameSize < function.doubleLocals ||
          function.objectFrameSize < function.objectLocals ||
          function.intFrameSize > 255 ||
          function.doubleFrameSize > 255 ||
          function.objectFrameSize > 255 ||
          function.extraIntSpills < 0 ||
          function.extraIntSpills > 65536 ||
          function.extraDoubleSpills < 0 ||
          function.extraDoubleSpills > 65536 ||
          function.extraObjectSpills < 0 ||
          function.extraObjectSpills > 65536) {
        throw const FormatException('Invalid typed function frame layout');
      }
      if (function.argumentKinds.length > 65544) {
        throw const FormatException('Too many typed function arguments');
      }
      if (function.typeParameterOwners.length > 65536 ||
          function.typeParameterOwners.any(
            (owner) =>
                owner < -2147483648 ||
                owner > 2147483647 ||
                (owner < 0 && owner > -4),
          )) {
        throw const FormatException('Invalid typed type parameter owner');
      }
    }
    _validateClasses();
    _validateExports();
    _validateExternalCalls();
    _validateGlobals();
    if (exceptionRegions.length > 65536 || completionJumps.length > 65536) {
      throw const FormatException('Too many exception regions or completions');
    }
    final captureCounts = _validateClosures();
    if (code.isEmpty) throw const FormatException('Empty typed program');
    final boundaries = <int>{};
    final branches = <(int, int)>[];
    final ordered = functions.toList()
      ..sort((a, b) => a.entry.compareTo(b.entry));
    if (ordered.first.entry != 0 ||
        ordered.map((f) => f.entry).toSet().length != ordered.length) {
      throw const FormatException(
        'Function entries must be unique and begin at zero',
      );
    }
    final functionEnds = <int, int>{
      for (var i = 0; i < ordered.length; i++)
        ordered[i].entry: i + 1 < ordered.length
            ? ordered[i + 1].entry
            : code.length,
    };
    final maxFieldCount = classes.fold<int>(
      fieldSlotCount,
      (count, type) => type.valueCount > count ? type.valueCount : count,
    );
    var pc = 0;
    var functionIndex = 0;
    late TypedInstruction last;
    while (pc < code.length) {
      boundaries.add(pc);
      while (functionIndex + 1 < ordered.length &&
          pc >= ordered[functionIndex + 1].entry) {
        if (!last.terminates) {
          throw FormatException(
            'Typed function can fall into next function: entry=${ordered[functionIndex].entry}',
          );
        }
        functionIndex++;
      }
      final function = ordered[functionIndex] as _ProgramFunction;
      final ins = code[pc];
      final opcode = ins & 0xFF;
      if (opcode >= TypedOp.instructions.length) {
        throw FormatException('Unknown typed opcode $opcode', code, pc);
      }
      last = TypedOp.instructions[opcode];
      if (!function.usesTypeEnv && _opcodeUsesTypeEnv(opcode, ins)) {
        function.usesTypeEnv = true;
      }
      final end = pc + last.length;
      if (end > code.length) {
        throw FormatException('Truncated ${last.name}', code, pc);
      }
      if (last.immediate == TypedImmediate.branch) {
        branches.add((function.entry, end + (ins >> 8)));
      } else if (last.immediate == TypedImmediate.shortBranch) {
        branches.add((function.entry, end + (ins >> 16)));
      } else if (last.immediate == TypedImmediate.tinyBranch) {
        branches.add((function.entry, end + (ins >> 24)));
      } else if (last.immediate != TypedImmediate.none &&
          last.immediate != TypedImmediate.integer) {
        final index =
            last.immediate == TypedImmediate.field &&
                last.format == TypedFormat.abc
            ? (ins >> 24) & 0xFF
            : (ins >> 16) & 0xFFFF;
        final limit = switch (last.immediate) {
          TypedImmediate.intConstant => integers.length,
          TypedImmediate.doubleConstant => doubles.length,
          TypedImmediate.objectConstant => objects.length,
          TypedImmediate.function => functions.length,
          TypedImmediate.classIndex => classes.length,
          TypedImmediate.callSite => callSites.length,
          TypedImmediate.externalCall => externalCalls.length,
          TypedImmediate.closureIndex => closures.length,
          TypedImmediate.closureCall => closureCalls.length,
          TypedImmediate.captureIndex => captureCounts[function.entry] ?? 0,
          TypedImmediate.globalIndex => globals.length,
          TypedImmediate.exceptionRegion => exceptionRegions.length,
          TypedImmediate.completionJump => completionJumps.length,
          TypedImmediate.field => maxFieldCount,
          TypedImmediate.extraIntSpill => function.extraIntSpills,
          TypedImmediate.extraDoubleSpill => function.extraDoubleSpills,
          TypedImmediate.extraObjectSpill => function.extraObjectSpills,
          _ => null,
        };
        if (limit != null && index >= limit) {
          throw FormatException(
            '${last.name} index $index exceeds $limit',
            code,
            pc,
          );
        }
        if (last.immediate == TypedImmediate.exceptionRegion ||
            last.immediate == TypedImmediate.completionJump) {
          final owner = last.immediate == TypedImmediate.exceptionRegion
              ? exceptionRegions[index].functionId
              : completionJumps[index].functionId;
          if (owner < 0 ||
              owner >= functions.length ||
              functions[owner].entry != function.entry) {
            throw const FormatException(
              'Exception metadata belongs to another function',
            );
          }
        }
        if (last.immediate == TypedImmediate.globalIndex) {
          final kind = globals[index].kind;
          final ok = switch (opcode) {
            TypedOp.loadGlobalInt ||
            TypedOp.storeGlobalInt => kind == TypedArgumentKind.integer,
            TypedOp.loadGlobalDouble || TypedOp.storeGlobalDouble =>
              kind == TypedArgumentKind.doublePrecision,
            TypedOp.loadGlobalBool ||
            TypedOp.storeGlobalBool => kind == TypedArgumentKind.boolean,
            TypedOp.loadGlobalObj || TypedOp.storeGlobalObj =>
              kind == TypedArgumentKind.object ||
                  kind == TypedArgumentKind.string,
            _ => false,
          };
          if (!ok) {
            throw const FormatException(
              'Global opcode does not match storage representation',
            );
          }
        }
        final objectOut = function.objectFrameSize - function.objectLocals;
        final intOut = function.intFrameSize - function.intLocals;
        final doubleOut = function.doubleFrameSize - function.doubleLocals;
        if (last.immediate == TypedImmediate.hostCall) {
          final need = opcode == TypedOp.callMethod ? index + 2 : index + 1;
          if (need > objectOut) {
            throw const FormatException(
              'Insufficient outgoing object storage for host call',
            );
          }
        }
        if ((last.immediate == TypedImmediate.closureIndex &&
                closures[index].captureCount > objectOut) ||
            (last.immediate == TypedImmediate.closureCall &&
                closureCalls[index].argumentCount + 1 > objectOut)) {
          throw const FormatException(
            'Insufficient outgoing storage for closure',
          );
        }
        if (last.immediate == TypedImmediate.externalCall &&
            externalCalls[index].argumentCount > objectOut) {
          throw const FormatException(
            'Insufficient outgoing storage for external call',
          );
        }
        if (last.immediate == TypedImmediate.callSite) {
          final site = callSites[index];
          if ((opcode == TypedOp.callIndex ||
                  opcode == TypedOp.callIndexInt ||
                  opcode == TypedOp.callIndexIntInt ||
                  opcode == TypedOp.callIndexIntDouble ||
                  opcode == TypedOp.callIndexStr) &&
              !site.isIndexRead) {
            throw const FormatException('Invalid indexed-read call site');
          }
          if ((opcode == TypedOp.callIndexSetIntInt ||
                  opcode == TypedOp.callIndexSetIntDouble ||
                  opcode == TypedOp.callIndexSetIntObj) &&
              !site.isIndexSet) {
            throw const FormatException('Invalid indexed-write call site');
          }
          if ((opcode == TypedOp.callAppend ||
                  opcode == TypedOp.callAppendInt ||
                  opcode == TypedOp.callAppendDouble) &&
              !site.isListAppend) {
            throw const FormatException('Invalid list-append call site');
          }
          if (opcode != TypedOp.callToStringStr &&
              opcode != TypedOp.callIsEmpty &&
              opcode != TypedOp.callIsNotEmpty &&
              opcode != TypedOp.callLengthInt &&
              opcode != TypedOp.callIndexIntInt &&
              opcode != TypedOp.callIndexIntDouble &&
              site.argumentCount + 1 > objectOut) {
            throw const FormatException(
              'Insufficient outgoing storage for member call',
            );
          }
        }
        if (last.immediate == TypedImmediate.function) {
          final calleeLayout = functions[index].callLayout;
          if (calleeLayout.intCount > intOut ||
              calleeLayout.doubleCount > doubleOut ||
              calleeLayout.objectCount > objectOut) {
            throw FormatException(
              'Insufficient outgoing argument storage for function $index',
            );
          }
        }
      }
      pc = end;
    }
    if (!last.terminates) {
      throw const FormatException('Typed program can fall off the end');
    }
    for (final function in functions) {
      if (!boundaries.contains(function.entry)) {
        throw FormatException(
          'Function entry ${function.entry} is not an instruction',
        );
      }
    }
    for (final (entry, address) in branches) {
      if (address < entry ||
          address >= functionEnds[entry]! ||
          !boundaries.contains(address)) {
        throw FormatException(
          'Branch target $address is not an instruction',
          code,
          address,
        );
      }
    }
    void target(int functionId, int address) {
      if (functionId < 0 ||
          functionId >= functions.length ||
          address < functions[functionId].entry ||
          address >= functionEnds[functions[functionId].entry]! ||
          !boundaries.contains(address)) {
        throw const FormatException('Invalid exception destination');
      }
    }

    for (final region in exceptionRegions) {
      if (region.catchTarget < -1 ||
          region.finallyTarget < -1 ||
          (region.catchTarget == -1 && region.finallyTarget == -1)) {
        throw const FormatException('Exception region has no valid handler');
      }
      if (region.catchTarget >= 0) {
        target(region.functionId, region.catchTarget);
      }
      if (region.finallyTarget >= 0) {
        target(region.functionId, region.finallyTarget);
      }
    }
    for (final completion in completionJumps) {
      target(completion.functionId, completion.target);
      if (completion.targetDepth < 0 || completion.targetDepth > 65535) {
        throw const FormatException('Invalid completion depth');
      }
    }
  }

  bool _opcodeUsesTypeEnv(int opcode, int ins) {
    switch (opcode) {
      case TypedOp.callExternal:
      case TypedOp.createClosure:
      case TypedOp.createClass:
      case TypedOp.isType:
      case TypedOp.assertType:
      case TypedOp.loadTypeParam:
      case TypedOp.resolveType:
      case TypedOp.setCallTypeArgs:
      case TypedOp.boxListTyped:
      case TypedOp.boxMap:
      case TypedOp.boxSet:
      case TypedOp.internConst:
      case TypedOp.createRecord:
      case TypedOp.beginAsync:
      case TypedOp.awaitObj:
      case TypedOp.beginSyncGen:
      case TypedOp.beginAsyncGen:
      case TypedOp.attachBridge:
        return true;
      case TypedOp.callVirtual:
      case TypedOp.callVirtualObj:
      case TypedOp.callIndex:
      case TypedOp.callIndexInt:
      case TypedOp.callIndexStr:
      case TypedOp.callIndexSetStr:
      case TypedOp.callBufWriteStr:
      case TypedOp.callBufWriteCharCode:
      case TypedOp.callToStringStr:
      case TypedOp.callIsEmpty:
      case TypedOp.callIsNotEmpty:
      case TypedOp.callLengthInt:
      case TypedOp.callAppend:
        final idx = (ins >> 16) & 0xFFFF;
        if (idx >= callSites.length) return true;
        final site = callSites[idx];
        return site.typeArguments.isNotEmpty || site.returnTypeId != -1;
      case TypedOp.callClosure:
      case TypedOp.callClosureObj:
        final idx = (ins >> 16) & 0xFFFF;
        if (idx >= closureCalls.length) return true;
        return closureCalls[idx].typeArguments.isNotEmpty;
      default:
        return false;
    }
  }
}

/// Own the signature before caching derived locations. Public TypedFunction
/// values can be const or refer to a caller-owned mutable argument list.
final class _ProgramFunction extends TypedFunction {
  _ProgramFunction(TypedFunction source)
    : usesTypeEnv = source.typeParameterOwners.isNotEmpty,
      super(
        source.entry,
        debugName: source.debugName,
        intLocals: source.intLocals,
        doubleLocals: source.doubleLocals,
        objectLocals: source.objectLocals,
        intFrameSize: source.intFrameSize,
        doubleFrameSize: source.doubleFrameSize,
        objectFrameSize: source.objectFrameSize,
        extraIntSpills: source.extraIntSpills,
        extraDoubleSpills: source.extraDoubleSpills,
        extraObjectSpills: source.extraObjectSpills,
        argumentKinds: List.unmodifiable(source.argumentKinds),
        typeParameterOwners: List.unmodifiable(source.typeParameterOwners),
        resultKind: source.resultKind,
      );

  @override
  bool usesTypeEnv;

  @override
  late final TypedCallLayout callLayout = super.callLayout;
}
