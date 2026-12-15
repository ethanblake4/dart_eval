import 'dart:typed_data';

import 'package:dart_eval/src/eval/compiler/program.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed.dart';
import 'package:test/test.dart';

TypedProgram _recursive() {
  // fn 0: main(i0 = n): call factorial(i0), return result
  //   i0 = n (local 0), i1 = outgoing arg 0
  // fn 1: factorial(i0 = n):
  //   i0 = n (local 0), i1 = 1 (local 1), i2 = outgoing arg 0
  final words = <int>[
    // fn 0 (entry 0):
    TypedOp.abc(TypedOp.intMove, 1, 0), // 0: out0 = n
    TypedOp.abx(TypedOp.callPlain, 0, 1), // 1: i0 = factorial(n)
    TypedOp.abc(TypedOp.intReturn, 0), // 2: return i0
    // fn 1 (entry 3):
    TypedOp.abx(TypedOp.intConst, 1, 0), // 3: i1 = 1
    TypedOp.abc(TypedOp.jumpIfNotIntGt, 0, 1, 4), // 4: if !(n > 1) -> 5+4=9
    TypedOp.abc(TypedOp.intAddImm, 2, 0, -1), // 5: out0 = n - 1
    TypedOp.abx(TypedOp.callPlain, 1, 1), // 6: i1 = factorial(n - 1)
    TypedOp.abc(TypedOp.intMul, 0, 0, 1), // 7: i0 = n * i1
    TypedOp.abc(TypedOp.intReturn, 0), // 8: return i0
    TypedOp.abc(TypedOp.intReturn, 1), // 9: return 1
  ];
  return TypedProgram(
    Int32List.fromList(words),
    integers: [1],
    functions: const [
      TypedFunction(
        0,
        intLocals: 1,
        intFrameSize: 2,
        argumentKinds: [TypedArgumentKind.integer],
      ),
      TypedFunction(
        3,
        intLocals: 2,
        intFrameSize: 3,
        argumentKinds: [TypedArgumentKind.integer],
      ),
    ],
  );
}

void main() {
  test(
    'function display names survive serialization and reject truncation',
    () {
      final program = TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
        functions: const [
          TypedFunction(
            0,
            objectLocals: 1,
            objectFrameSize: 1,
            debugName: 'Example.\u03bb',
          ),
        ],
      );
      expect(program.functions.single.debugName, 'Example.\u03bb');
      final bytes = program.write().buffer.asUint8List();
      expect(
        TypedProgram.read(bytes.buffer).functions.single.debugName,
        'Example.\u03bb',
      );
      final corrupted = Uint8List.fromList(bytes);
      // Display-name length follows the fixed 49-byte function signature.
      ByteData.sublistView(
        corrupted,
      ).setUint32(76 + 49, 0xffffffff, Endian.little);
      expect(() => TypedProgram.read(corrupted.buffer), throwsFormatException);
    },
  );

  test('function type-parameter owners round trip in parameter order', () {
    final owners = [-4, -4, -5, 7];
    final program = TypedProgram(
      Int32List.fromList([
        TypedOp.abc(TypedOp.objReturn, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
      ]),
      functions: [
        TypedFunction(0, typeParameterOwners: owners),
        const TypedFunction(1),
      ],
    );
    owners.clear();
    expect(program.functions.first.typeParameterOwners, [-4, -4, -5, 7]);
    final restored = TypedProgram.read(program.write().buffer);
    expect(restored.functions.first.typeParameterOwners, [-4, -4, -5, 7]);
    expect(restored.functions.last.typeParameterOwners, isEmpty);
    expect(
      () => restored.functions.first.typeParameterOwners.clear(),
      throwsUnsupportedError,
    );
    final bytes = program.write().buffer.asUint8List();
    // typeParameterOwners.length is at 76 + 40 = 116.
    final badCount = Uint8List.fromList(bytes);
    ByteData.sublistView(badCount).setUint32(116, 65537, Endian.little);
    expect(() => TypedProgram.read(badCount.buffer), throwsFormatException);
    final badOwner = Uint8List.fromList(bytes);
    ByteData.sublistView(badOwner).setInt32(120, -2, Endian.little);
    expect(() => TypedProgram.read(badOwner.buffer), throwsFormatException);
    for (final owner in [-3, -1, 2147483648]) {
      expect(
        () => TypedProgram(
          Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
          functions: [
            TypedFunction(0, typeParameterOwners: [owner]),
          ],
        ),
        throwsFormatException,
      );
    }
  });

  test('target validation uses entry order independently of function IDs', () {
    TypedProgram make(int displacement, int catchTarget) => TypedProgram(
      Int32List.fromList([
        TypedOp.abc(TypedOp.intReturn, 0),
        TypedOp.sax(TypedOp.jump, displacement),
      ]),
      functions: const [TypedFunction(1), TypedFunction(0)],
      exceptionRegions: [TypedExceptionRegion(0, catchTarget: catchTarget)],
    );
    final restored = TypedProgram.read(make(-1, 1).write().buffer);
    expect(restored.functions.first.entry, 1);
    expect(() => make(-2, 1), throwsFormatException);
    expect(() => make(-1, 0), throwsFormatException);
    expect(() => make(-1, 2), throwsFormatException);
  });

  test(
    'closure signatures and ordered calls round trip with immutable defaults',
    () {
      final names = ['z', 'a'];
      final defaults = <Object?>[null, -0.0];
      final instantiationArguments = [7, 8];
      final descriptor = TypedClosureDescriptor(
        1,
        captureCount: 1,
        positionalCount: 2,
        requiredPositional: 1,
        positionalDefaults: defaults,
        namedNames: names,
        requiredNamed: ['z'],
        namedDefaults: [null, 'value'],
        isInstantiationAdapter: true,
        instantiationTypeArguments: instantiationArguments,
      );
      names.clear();
      defaults.clear();
      instantiationArguments.clear();
      final p = TypedProgram(
        Int32List.fromList([
          TypedOp.abc(TypedOp.objReturn, 0),
          TypedOp.abc(TypedOp.objReturn, 0),
        ]),
        functions: [
          const TypedFunction(0),
          TypedFunction(
            1,
            objectLocals: 5,
            objectFrameSize: 5,
            argumentKinds: List.filled(5, TypedArgumentKind.object),
            resultKind: TypedArgumentKind.object,
          ),
        ],
        closures: [descriptor],
        closureCalls: [
          TypedClosureCall(1, namedNames: ['a', 'z']),
        ],
      );
      final restored = TypedProgram.read(p.write().buffer);
      final closure = restored.closures.single;
      expect(closure.namedNames, ['z', 'a']);
      expect(closure.requiredNamed, ['z']);
      expect((closure.positionalDefaults[1] as double).isNegative, isTrue);
      expect(closure.namedDefaults, [null, 'value']);
      expect(closure.instantiationTypeArguments, [7, 8]);
      expect(restored.closureCalls.single.namedNames, ['a', 'z']);
      expect(restored.closureCalls.single.overflowCount, 2);
      expect(() => closure.namedNames.clear(), throwsUnsupportedError);
      expect(() => closure.positionalDefaults.clear(), throwsUnsupportedError);
      expect(
        () => closure.instantiationTypeArguments.clear(),
        throwsUnsupportedError,
      );
      expect(() => restored.closures.clear(), throwsUnsupportedError);
    },
  );
  test(
    'closure descriptors validate signatures, flags, names and defaults',
    () {
      final function = const TypedFunction(
        0,
        objectLocals: 1,
        objectFrameSize: 1,
        argumentKinds: [TypedArgumentKind.object],
      );
      for (final descriptor in [
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
          isInstantiationAdapter: true,
        ),
        TypedClosureDescriptor(
          1,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
        ),
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
          boundReceiver: true,
        ),
        TypedClosureDescriptor(
          0,
          captureCount: -1,
          positionalCount: 0,
          requiredPositional: 0,
        ),
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 1,
          requiredPositional: 0,
        ),
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
          requiredNamed: ['missing'],
        ),
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
          namedNames: ['x', 'x'],
          namedDefaults: [null, null],
        ),
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
          namedNames: ['x'],
          namedDefaults: [<int>[]],
        ),
      ]) {
        expect(
          () => TypedProgram(
            Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
            functions: [function],
            closures: [descriptor],
          ),
          throwsFormatException,
        );
      }
      expect(
        () => TypedProgram(
          Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
          closureCalls: [
            TypedClosureCall(0, namedNames: ['x', 'x']),
          ],
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'closure instructions check capture ownership and outgoing capacity',
    () {
      final descriptor = TypedClosureDescriptor(
        1,
        captureCount: 1,
        positionalCount: 0,
        requiredPositional: 0,
      );
      final code = Int32List.fromList([
        TypedOp.abx(TypedOp.createClosure, 0, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
        TypedOp.abx(TypedOp.loadCapture, 0, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
      ]);
      const target = TypedFunction(
        2,
        objectLocals: 1,
        objectFrameSize: 1,
        argumentKinds: [TypedArgumentKind.object],
      );
      final p = TypedProgram(
        code,
        functions: const [
          TypedFunction(0, objectLocals: 1, objectFrameSize: 2),
          target,
        ],
        closures: [descriptor],
      );
      expect(TypedProgram.read(p.write().buffer).code, code);
      expect(
        () => TypedProgram(
          code,
          functions: const [
            TypedFunction(0, objectLocals: 1, objectFrameSize: 1),
            target,
          ],
          closures: [descriptor],
        ),
        throwsFormatException,
      );
      final badCapture = Int32List.fromList(code)
        ..[2] = TypedOp.abx(TypedOp.loadCapture, 0, 1);
      expect(
        () => TypedProgram(
          badCapture,
          functions: p.functions,
          closures: [descriptor],
        ),
        throwsFormatException,
      );
      expect(
        () => TypedProgram(
          code,
          functions: p.functions,
          closures: [
            descriptor,
            TypedClosureDescriptor(
              1,
              captureCount: 2,
              positionalCount: 0,
              requiredPositional: 0,
            ),
          ],
        ),
        throwsFormatException,
      );
      expect(
        () => TypedProgram(
          Int32List.fromList([
            TypedOp.abx(TypedOp.loadCapture, 0, 0),
            TypedOp.abc(TypedOp.objReturn, 0),
          ]),
        ),
        throwsFormatException,
      );
      final callCode = Int32List.fromList([
        TypedOp.abx(TypedOp.callClosure, 0, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
      ]);
      expect(() => TypedProgram(callCode), throwsFormatException);
      expect(
        () => TypedProgram(callCode, closureCalls: [TypedClosureCall(3)]),
        throwsFormatException,
      );
      expect(
        TypedProgram(
          callCode,
          functions: const [
            TypedFunction(0, objectLocals: 1, objectFrameSize: 5),
          ],
          closureCalls: [TypedClosureCall(3)],
        ).closureCalls.single.argumentCount,
        3,
      );
    },
  );
  test('closure codec bounds counts, flags and default payloads', () {
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
      functions: const [
        TypedFunction(
          0,
          objectLocals: 1,
          objectFrameSize: 1,
          argumentKinds: [TypedArgumentKind.object],
        ),
      ],
      closures: [
        TypedClosureDescriptor(
          0,
          captureCount: 0,
          positionalCount: 0,
          requiredPositional: 0,
        ),
      ],
    );
    final bytes = p.write().buffer.asUint8List();
    // One argument puts descriptor metadata at 76 + 53 + 1 = 130.
    for (final (offset, value) in [
      (56, 65537),
      (60, 65537),
      (130, 1),
      (146, 3),
      (150, 0xffffffff),
      (158, 0xffffffff),
    ]) {
      final bad = Uint8List.fromList(bytes);
      ByteData.sublistView(bad).setUint32(offset, value, Endian.little);
      expect(() => TypedProgram.read(bad.buffer), throwsFormatException);
    }
  });

  test('external call descriptors round trip and keep the table immutable', () {
    final calls = [
      const TypedExternalCall(0xffffffff, 4, constructorTypeId: 0xfffffffe),
    ];
    final p = TypedProgram(
      Int32List.fromList([
        TypedOp.abx(TypedOp.callExternal, 0, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
      ]),
      functions: const [TypedFunction(0, objectLocals: 1, objectFrameSize: 5)],
      externalCalls: calls,
    );
    calls.clear();
    expect(p.externalCalls.single.externalFunctionId, 0xffffffff);
    expect(() => p.externalCalls.clear(), throwsUnsupportedError);
    final restored = TypedProgram.read(p.write().buffer);
    expect(restored.externalCalls.single.externalFunctionId, 0xffffffff);
    expect(restored.externalCalls.single.argumentCount, 4);
    expect(restored.externalCalls.single.overflowCount, 2);
    expect(restored.externalCalls.single.constructorTypeId, 0xfffffffe);
    expect(restored.code, p.code);
  });
  test(
    'external calls validate IDs, counts, table references and outgoing slots',
    () {
      final code = Int32List.fromList([
        TypedOp.abx(TypedOp.callExternal, 0, 0),
        TypedOp.abc(TypedOp.objReturn, 0),
      ]);
      for (final count in [0, 1, 2, 3]) {
        expect(
          TypedProgram(
            code,
            functions: [
              TypedFunction(0, objectLocals: 1, objectFrameSize: 1 + count),
            ],
            externalCalls: [TypedExternalCall(0, count)],
          ).externalCalls.single.overflowCount,
          0,
        );
      }
      expect(() => TypedProgram(code), throwsFormatException);
      expect(
        () => TypedProgram(
          code,
          functions: const [
            TypedFunction(0, objectLocals: 1, objectFrameSize: 4),
          ],
          externalCalls: [const TypedExternalCall(0, 4)],
        ),
        throwsFormatException,
      );
      for (final call in [
        const TypedExternalCall(-1, 0),
        const TypedExternalCall(0x100000000, 0),
        const TypedExternalCall(0, -1),
        const TypedExternalCall(0, 65539),
        const TypedExternalCall(0, 0, constructorTypeId: -2),
        const TypedExternalCall(0, 0, constructorTypeId: 0xffffffff),
      ]) {
        expect(
          () => TypedProgram(code, externalCalls: [call]),
          throwsFormatException,
        );
      }
      final bytes = TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
        externalCalls: const [TypedExternalCall(0, 4)],
      ).write().buffer.asUint8List();
      // Metadata follows the 76-byte header and 53-byte function layout.
      final badArguments = Uint8List.fromList(bytes);
      ByteData.sublistView(badArguments).setUint32(133, 65539, Endian.little);
      expect(
        () => TypedProgram.read(badArguments.buffer),
        throwsFormatException,
      );
      final badCount = Uint8List.fromList(bytes);
      ByteData.sublistView(badCount).setUint32(52, 65537, Endian.little);
      expect(() => TypedProgram.read(badCount.buffer), throwsFormatException);
      final missingDescriptor = Uint8List.fromList(bytes);
      ByteData.sublistView(missingDescriptor).setUint32(52, 2, Endian.little);
      expect(
        () => TypedProgram.read(missingDescriptor.buffer),
        throwsFormatException,
      );
    },
  );
  test('export signatures preserve defaults and freeze named parameters', () {
    final parameters = [
      const TypedExportParameter(
        'count',
        isRequired: true,
        nullable: false,
        typeName: 'int',
        typeLibrary: 'dart:core',
      ),
      const TypedExportParameter(
        'label',
        isRequired: false,
        nullable: false,
        typeName: 'String',
        typeLibrary: 'dart:core',
        defaultValue: 'hello \ud800',
      ),
      const TypedExportParameter(
        'ratio',
        isRequired: false,
        nullable: false,
        typeName: 'double',
        typeLibrary: 'dart:core',
        defaultValue: -0.0,
      ),
      const TypedExportParameter(
        'enabled',
        isRequired: false,
        nullable: false,
        typeName: 'bool',
        typeLibrary: 'dart:core',
        defaultValue: true,
      ),
      const TypedExportParameter(
        'other',
        isRequired: false,
        nullable: true,
        typeName: 'Counter',
        typeLibrary: 'package:test/main.dart',
        runtimeTypeId: 17,
      ),
    ];
    final exports = [
      TypedExport(
        'package:test/main.dart',
        'main',
        0,
        generativeConstructorRuntimeTypeId: 18,
        parameters: parameters,
      ),
    ];
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
      exports: exports,
      functions: const [
        TypedFunction(
          0,
          resultKind: null,
          argumentKinds: [
            TypedArgumentKind.integer,
            TypedArgumentKind.string,
            TypedArgumentKind.doublePrecision,
            TypedArgumentKind.boolean,
            TypedArgumentKind.object,
            TypedArgumentKind.integer,
          ],
        ),
      ],
    );
    parameters.clear();
    exports.clear();
    final restored = TypedProgram.read(p.write().buffer);
    final declaration = restored.exports.single;
    expect(declaration.library, 'package:test/main.dart');
    expect(declaration.name, 'main');
    expect(declaration.functionId, 0);
    expect(declaration.generativeConstructorRuntimeTypeId, 18);
    expect(
      declaration.parameters.map(
        (p) => (
          p.name,
          p.isRequired,
          p.nullable,
          p.typeName,
          p.typeLibrary,
          p.runtimeTypeId,
        ),
      ),
      p.exports.single.parameters.map(
        (p) => (
          p.name,
          p.isRequired,
          p.nullable,
          p.typeName,
          p.typeLibrary,
          p.runtimeTypeId,
        ),
      ),
    );
    expect(declaration.parameters[1].defaultValue, 'hello \ud800');
    expect(
      (declaration.parameters[2].defaultValue as double).isNegative,
      isTrue,
    );
    expect(declaration.parameters[3].defaultValue, isTrue);
    expect(declaration.parameters[4].defaultValue, isNull);
    expect(() => declaration.parameters.clear(), throwsUnsupportedError);
    expect(() => restored.exports.clear(), throwsUnsupportedError);
  });

  test(
    'export validation rejects ambiguous names and malformed signatures',
    () {
      const parameter = TypedExportParameter(
        'value',
        isRequired: true,
        nullable: false,
        typeName: 'int',
        typeLibrary: 'dart:core',
      );
      TypedProgram program(List<TypedExport> exports) => TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
        exports: exports,
        functions: const [
          TypedFunction(0, argumentKinds: [TypedArgumentKind.integer]),
        ],
      );
      final valid = TypedExport('test', 'main', 0, parameters: [parameter]);
      for (final exports in [
        [valid, valid],
        [
          TypedExport('test', 'main', 1, parameters: [parameter]),
        ],
        [TypedExport('test', 'main', 0, parameters: [])],
      ]) {
        expect(() => program(exports), throwsFormatException);
      }
      expect(
        () => TypedProgram(
          Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
          functions: const [
            TypedFunction(
              0,
              argumentKinds: [
                TypedArgumentKind.integer,
                TypedArgumentKind.integer,
              ],
            ),
          ],
          exports: [
            TypedExport('test', 'main', 0, parameters: [parameter, parameter]),
          ],
        ),
        throwsFormatException,
      );
      expect(
        () => program([
          TypedExport(
            'test',
            'main',
            0,
            parameters: [
              TypedExportParameter(
                'value',
                isRequired: false,
                nullable: false,
                typeName: 'int',
                typeLibrary: 'dart:core',
                defaultValue: [],
              ),
            ],
          ),
        ]),
        throwsFormatException,
      );
      expect(
        () => program([
          TypedExport(
            'test',
            'main',
            0,
            generativeConstructorRuntimeTypeId: -2,
            parameters: [parameter],
          ),
        ]),
        throwsFormatException,
      );
      expect(
        () => TypedProgram(
          Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
          functions: const [
            TypedFunction(
              0,
              argumentKinds: [
                TypedArgumentKind.integer,
                TypedArgumentKind.object,
              ],
            ),
          ],
          exports: [
            TypedExport(
              'test',
              'Value.',
              0,
              generativeConstructorRuntimeTypeId: 0,
              parameters: [parameter],
            ),
          ],
        ),
        throwsFormatException,
      );
      expect(
        () => program([
          TypedExport(
            'test',
            'main',
            0,
            generativeConstructorRuntimeTypeId: 0,
            parameters: [parameter],
          ),
        ]),
        throwsFormatException,
      );
      expect(
        () => program([
          TypedExport(
            'test',
            'main',
            0,
            parameters: [
              const TypedExportParameter(
                'value',
                isRequired: true,
                nullable: false,
                typeName: 'int',
                typeLibrary: 'dart:core',
                runtimeTypeId: -2,
              ),
            ],
          ),
        ]),
        throwsFormatException,
      );
    },
  );

  test('export metadata rejects incompatible scalar and nullable banks', () {
    for (final kind in TypedArgumentKind.values.where(
      (k) => k != TypedArgumentKind.object,
    )) {
      final name = switch (kind) {
        TypedArgumentKind.integer => 'int',
        TypedArgumentKind.doublePrecision => 'double',
        TypedArgumentKind.boolean => 'bool',
        TypedArgumentKind.string => 'String',
        TypedArgumentKind.object => 'Object',
      };
      for (final parameter in [
        TypedExportParameter(
          'p',
          isRequired: true,
          nullable: true,
          typeName: name,
          typeLibrary: 'dart:core',
        ),
        TypedExportParameter(
          'p',
          isRequired: true,
          nullable: false,
          typeName: 'Object',
          typeLibrary: 'dart:core',
        ),
        TypedExportParameter(
          'p',
          isRequired: true,
          nullable: false,
          typeName: name,
          typeLibrary: 'package:other/main.dart',
        ),
      ]) {
        expect(
          () => TypedProgram(
            Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
            functions: [
              TypedFunction(0, argumentKinds: [kind]),
            ],
            exports: [
              TypedExport('test', 'f', 0, parameters: [parameter]),
            ],
          ),
          throwsFormatException,
        );
      }
    }
  });

  test('export codec bounds counts, strings, flags and default payloads', () {
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.returnNull)]),
      functions: const [
        TypedFunction(0, argumentKinds: [TypedArgumentKind.integer]),
      ],
      exports: [
        TypedExport(
          'l',
          'f',
          0,
          parameters: [
            const TypedExportParameter(
              'p',
              isRequired: false,
              nullable: false,
              typeName: 'int',
              typeLibrary: 'dart:core',
              defaultValue: 42,
            ),
          ],
        ),
      ],
    );
    final bytes = p.write().buffer.asUint8List();
    // Metadata begins after the 76-byte header, 53-byte layout and one argument.
    const metadata = 130;
    for (final offset in [
      48,
      metadata,
      metadata + 12,
      metadata + 16,
      metadata + 20,
      metadata + 30,
      metadata + 70,
    ]) {
      final bad = Uint8List.fromList(bytes);
      ByteData.sublistView(bad).setUint32(offset, 0xffffffff, Endian.little);
      expect(
        () => TypedProgram.read(bad.buffer),
        throwsFormatException,
        reason: 'export corruption offset $offset',
      );
    }
    final oldVersion = Uint8List.fromList(bytes);
    ByteData.sublistView(oldVersion).setUint32(4, 120, Endian.little);
    expect(() => TypedProgram.read(oldVersion.buffer), throwsFormatException);
    for (var length = metadata; length < bytes.length; length++) {
      expect(
        () => TypedProgram.read(
          Uint8List.fromList(bytes.take(length).toList()).buffer,
        ),
        throwsFormatException,
      );
    }
  });

  test('codec preserves immutable classes, call sites and result kinds', () {
    final methods = <String, int>{'read': 0};
    final methodRuntimeTypes = <int, int>{0: 17};
    final classes = [
      TypedClass(
        'Counter',
        library: 'package:test/counter.dart',
        valueCount: 2,
        methods: methods,
        methodRuntimeTypes: methodRuntimeTypes,
      ),
    ];
    final sites = [const TypedCallSite('read', argumentCount: 0)];
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
      classes: classes,
      callSites: sites,
      functions: const [
        TypedFunction(0, argumentKinds: [TypedArgumentKind.object]),
      ],
    );
    methods.clear();
    methodRuntimeTypes.clear();
    classes.clear();
    sites.clear();
    final restored = TypedProgram.read(p.write().buffer);
    expect(restored.classes.single.name, 'Counter');
    expect(restored.classes.single.library, 'package:test/counter.dart');
    expect(restored.classes.single.valueCount, 2);
    expect(restored.classes.single.methods, {'read': 0});
    expect(restored.classes.single.methodRuntimeTypes, {0: 17});
    expect(
      () => restored.classes.single.methodRuntimeTypes.clear(),
      throwsUnsupportedError,
    );
    expect(restored.callSites.single.name, 'read');
    expect(restored.callSites.single.argumentCount, 0);
    expect(restored.callSites.single.kind, TypedMemberKind.method);
    expect(restored.functions.single.resultKind, TypedArgumentKind.object);
    expect(
      () => restored.classes.single.methods.clear(),
      throwsUnsupportedError,
    );
    expect(() => restored.callSites.clear(), throwsUnsupportedError);
    final voidProgram = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
      functions: const [TypedFunction(0, resultKind: null)],
    );
    expect(
      TypedProgram.read(voidProgram.write().buffer).functions.single.resultKind,
      isNull,
    );
  });

  test('codec preserves virtual argument type proofs', () {
    final program = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
      callSites: const [
        TypedCallSite('accept', argumentCount: 2, argumentTypes: [7, -1]),
      ],
    );
    final restored = TypedProgram.read(program.write().buffer);
    expect(restored.callSites.single.argumentTypes, [7, -1]);
    expect(
      () => restored.callSites.single.argumentTypes[0] = 8,
      throwsUnsupportedError,
    );
  });

  test('argument type proofs must reference the program type table', () {
    Program make(int proof) => Program(
      {},
      [<int>{}],
      TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
        callSites: [
          TypedCallSite('accept', argumentCount: 1, argumentTypes: [proof]),
        ],
      ),
      {},
      {},
      [],
      {},
      {},
    );
    expect(() => make(1), throwsFormatException);
    expect(make(0).typedProgram.callSites.single.argumentTypes, [0]);
    expect(make(-1).typedProgram.callSites.single.argumentTypes, [-1]);
  });

  test('validator rejects malformed class and call site signatures', () {
    TypedProgram program({
      List<TypedClass> classes = const [],
      List<TypedCallSite> sites = const [],
      List<TypedArgumentKind> args = const [TypedArgumentKind.object],
      TypedArgumentKind? result = TypedArgumentKind.object,
    }) => TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
      classes: classes,
      callSites: sites,
      functions: [TypedFunction(0, argumentKinds: args, resultKind: result)],
    );
    for (final type in [
      TypedClass('C', library: 'test', valueCount: -1),
      TypedClass('C', library: 'test', valueCount: 65537),
      TypedClass('C', library: 'test', valueCount: 0, methods: {'m': 1}),
      TypedClass('C', library: 'test', valueCount: 0, setters: {'m': 0}),
      TypedClass(
        'C',
        library: 'test',
        valueCount: 0,
        methodRuntimeTypes: {1: 0},
      ),
      TypedClass(
        'C',
        library: 'test',
        valueCount: 0,
        methodRuntimeTypes: {0: -1},
      ),
    ]) {
      expect(() => program(classes: [type]), throwsFormatException);
    }
    final type = TypedClass(
      'C',
      library: 'test',
      valueCount: 0,
      methods: {'m': 0},
    );
    expect(
      () => program(classes: [type], args: [TypedArgumentKind.integer]),
      throwsFormatException,
    );
    expect(
      () => program(
        sites: [
          const TypedCallSite(
            'm',
            argumentCount: 1,
            kind: TypedMemberKind.getter,
          ),
        ],
      ),
      throwsFormatException,
    );
    for (final proof in [
      const [1],
      const [-2, 1],
      const [65536, 1],
    ]) {
      expect(
        () => program(
          sites: [TypedCallSite('m', argumentCount: 2, argumentTypes: proof)],
        ),
        throwsFormatException,
      );
    }
  });

  test(
    'unrelated classes may use the same member name with different arity',
    () {
      final p = TypedProgram(
        Int32List.fromList([
          TypedOp.abc(TypedOp.objReturn, 0),
          TypedOp.abc(TypedOp.objReturn, 0),
        ]),
        classes: [
          TypedClass(
            'One',
            library: 'test',
            valueCount: 0,
            methods: {'foo': 0},
          ),
          TypedClass(
            'Two',
            library: 'test',
            valueCount: 0,
            methods: {'foo': 1},
          ),
        ],
        callSites: const [
          TypedCallSite('foo', argumentCount: 0),
          TypedCallSite('foo', argumentCount: 1),
        ],
        functions: const [
          TypedFunction(0, argumentKinds: [TypedArgumentKind.object]),
          TypedFunction(
            1,
            argumentKinds: [TypedArgumentKind.object, TypedArgumentKind.object],
          ),
        ],
      );
      expect(TypedProgram.read(p.write().buffer).callSites.length, 2);
    },
  );

  test('indexed-read instructions require an ordinary index call site', () {
    TypedProgram program(TypedCallSite site, int opcode) => TypedProgram(
      Int32List.fromList([
        TypedOp.abx(opcode, 0, 0),
        0,
        TypedOp.abc(TypedOp.objReturn, 0),
      ]),
      functions: const [
        TypedFunction(
          0,
          intLocals: 1,
          objectLocals: 1,
          intFrameSize: 2,
          objectFrameSize: 3,
        ),
      ],
      callSites: [site],
    );
    const valid = TypedCallSite('[]', argumentCount: 1);
    for (final opcode in [TypedOp.callIndex, TypedOp.callIndexInt]) {
      expect(
        TypedProgram.read(
          program(valid, opcode).write().buffer,
        ).callSites.length,
        1,
      );
      for (final site in const [
        TypedCallSite('foo', argumentCount: 1),
        TypedCallSite('[]', argumentCount: 0),
        TypedCallSite('[]', argumentCount: 2),
        TypedCallSite('[]', argumentCount: 1, kind: TypedMemberKind.getter),
        TypedCallSite('[]', argumentCount: 1, typeArguments: [0]),
        TypedCallSite(
          '[]',
          argumentCount: 1,
          positionalCount: 0,
          namedNames: ['index'],
        ),
      ]) {
        expect(() => program(site, opcode), throwsFormatException);
      }
    }
  });

  test('class instructions validate indices and member outgoing storage', () {
    TypedProgram program(List<int> code, {int outgoing = 0}) => TypedProgram(
      Int32List.fromList([...code, TypedOp.abc(TypedOp.objReturn, 0)]),
      classes: [TypedClass('C', library: 'test', valueCount: 1)],
      callSites: const [TypedCallSite('foo', argumentCount: 3)],
      functions: [
        TypedFunction(0, objectLocals: 1, objectFrameSize: 1 + outgoing),
      ],
    );
    for (final code in [
      [TypedOp.abx(TypedOp.createClass, 0, 1), 0],
      [TypedOp.abc(TypedOp.loadFieldObj, 0, 0, 1)],
      [TypedOp.abc(TypedOp.storeFieldObj, 0, 0, 1)],
      [TypedOp.abx(TypedOp.callVirtual, 0, 1)],
    ]) {
      expect(() => program(code), throwsFormatException);
    }
    expect(
      () => program([TypedOp.abx(TypedOp.callVirtual, 0, 0)], outgoing: 3),
      throwsFormatException,
    );
    expect(
      program([
        TypedOp.abx(TypedOp.callVirtual, 0, 0),
      ], outgoing: 4).callSites.length,
      1,
    );
  });

  test(
    'codec bounds class metadata before allocation and validates result tags',
    () {
      final bytes = TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.objReturn, 0)]),
        classes: [TypedClass('C', library: 'test', valueCount: 0)],
      ).write().buffer.asUint8List();
      for (final offset in [36, 40, 44, 48, 52, 56, 60, 64, 68, 72, 125]) {
        final bad = Uint8List.fromList(bytes);
        ByteData.sublistView(bad).setUint32(offset, 0xffffffff, Endian.little);
        expect(() => TypedProgram.read(bad.buffer), throwsFormatException);
      }
      // resultKind byte is at 76 + 48 = 124.
      final badResult = Uint8List.fromList(bytes)..[124] = 254;
      expect(() => TypedProgram.read(badResult.buffer), throwsFormatException);
      for (var length = 76; length < bytes.length; length++) {
        expect(
          () => TypedProgram.read(
            Uint8List.fromList(bytes.take(length).toList()).buffer,
          ),
          throwsFormatException,
        );
      }
    },
  );

  test('program freezes argument signatures before validation', () {
    final kinds = [TypedArgumentKind.integer];
    final function = TypedFunction(
      0,
      intLocals: 1,
      intFrameSize: 1,
      argumentKinds: kinds,
    );
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 0)]),
      functions: [function],
    );
    kinds[0] = TypedArgumentKind.object;
    kinds.add(TypedArgumentKind.string);
    expect(p.functions.single.argumentKinds, [TypedArgumentKind.integer]);
    expect(
      p.functions.single.callLayout.arguments.single.bank,
      TypedRegisterBank.integer,
    );
    expect(TypedMachine.run(p, intArguments: [42]), 42);
    expect(
      () => p.functions.single.argumentKinds.add(TypedArgumentKind.object),
      throwsUnsupportedError,
    );
  });
  test(
    'argument layout assigns consecutive indices in three register banks',
    () {
      const kinds = [
        TypedArgumentKind.object,
        TypedArgumentKind.integer,
        TypedArgumentKind.string,
        TypedArgumentKind.integer,
        TypedArgumentKind.integer,
        TypedArgumentKind.doublePrecision,
        TypedArgumentKind.boolean,
        TypedArgumentKind.object,
      ];
      final layout = TypedCallLayout(kinds);
      expect(layout.arguments.map((a) => (a.bank, a.index)), [
        (TypedRegisterBank.object, 0),
        (TypedRegisterBank.integer, 0),
        (TypedRegisterBank.object, 1),
        (TypedRegisterBank.integer, 1),
        (TypedRegisterBank.integer, 2),
        (TypedRegisterBank.doublePrecision, 0),
        (TypedRegisterBank.integer, 3),
        (TypedRegisterBank.object, 2),
      ]);
      expect(layout.intCount, 4);
      expect(layout.doubleCount, 1);
      expect(layout.objectCount, 3);
    },
  );
  test('codec retains source order for mixed typed parameter banks', () {
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 2)]),
      functions: const [
        TypedFunction(
          0,
          intLocals: 4,
          objectLocals: 2,
          intFrameSize: 4,
          objectFrameSize: 2,
          argumentKinds: [
            TypedArgumentKind.string,
            TypedArgumentKind.integer,
            TypedArgumentKind.object,
            TypedArgumentKind.integer,
            TypedArgumentKind.integer,
            TypedArgumentKind.integer,
          ],
        ),
      ],
    );
    expect(
      TypedMachine.run(
        TypedProgram.read(p.write().buffer),
        intArguments: [11, 22, 33, 44],
        objectArguments: ['hello', null],
      ),
      33,
    );
  });
  for (final encoded in [false, true]) {
    test(
      'recursive calls preserve isolated frame windows, encoded=$encoded',
      () {
        var p = _recursive();
        if (encoded) p = TypedProgram.read(p.write().buffer);
        expect(TypedMachine.run(p, intArguments: [10]), 3628800);
        expect(TypedMachine.run(p, intArguments: [1]), 1);
      },
    );
  }
  test(
    'double and bool returns restore callers with separate argument banks',
    () {
      // fn 0 (entry 0):
      //   d0 = 1.25; d1 = d0; d0 = call fn1(d1); i0 = 1; i1 = i0; i0 = call fn2(i1);
      //   if (!i0) return -1.0; return d0;
      // fn 1 (entry 9): d0 = d0 + d0; return d0;
      // fn 2 (entry 11): return bool i0;
      final words = <int>[
        TypedOp.abx(TypedOp.doubleConst, 0, 0), // 0: d0 = 1.25
        TypedOp.abc(TypedOp.doubleMove, 1, 0), // 1: out_d0 = d0
        TypedOp.abx(TypedOp.callPlain, 0, 1), // 2: d0 = fn1(out_d0)
        TypedOp.abx(TypedOp.intImm, 0, 1), // 3: i0 = true
        TypedOp.abc(TypedOp.intMove, 1, 0), // 4: out_i0 = i0
        TypedOp.abx(TypedOp.callPlain, 0, 2), // 5: i0 = fn2(out_i0)
        TypedOp.abx(
          TypedOp.jumpIfTrue,
          0,
          2,
        ), // 6: if i0 -> 7+2=9 (wait: 9 is return d0!)
        TypedOp.abx(TypedOp.doubleConst, 0, 1), // 7: d0 = -1.0
        TypedOp.abc(TypedOp.doubleReturn, 0), // 8: return d0
        TypedOp.abc(TypedOp.doubleReturn, 0), // 9: return d0
        // fn 1 (entry 10):
        TypedOp.abc(TypedOp.doubleAdd, 0, 0, 0), // 10
        TypedOp.abc(TypedOp.doubleReturn, 0), // 11
        // fn 2 (entry 12):
        TypedOp.abc(TypedOp.boolReturn, 0), // 12
      ];
      final p = TypedProgram(
        Int32List.fromList(words),
        doubles: [1.25, -1.0],
        functions: const [
          TypedFunction(
            0,
            intLocals: 1,
            doubleLocals: 1,
            intFrameSize: 2,
            doubleFrameSize: 2,
          ),
          TypedFunction(
            10,
            doubleLocals: 1,
            doubleFrameSize: 1,
            argumentKinds: [TypedArgumentKind.doublePrecision],
            resultKind: TypedArgumentKind.doublePrecision,
          ),
          TypedFunction(
            12,
            intLocals: 1,
            intFrameSize: 1,
            argumentKinds: [TypedArgumentKind.boolean],
            resultKind: TypedArgumentKind.boolean,
          ),
        ],
      );
      expect(TypedMachine.run(TypedProgram.read(p.write().buffer)), 2.5);
    },
  );
  test(
    'codec preserves signed limits, IEEE values and explicit entry arguments',
    () {
      final p = TypedProgram(
        Int32List.fromList([TypedOp.abc(TypedOp.doubleReturn, 0)]),
        integers: [-9223372036854775808, 9223372036854775807],
        doubles: [double.nan, -0.0, double.infinity],
        functions: const [
          TypedFunction(
            0,
            doubleLocals: 1,
            doubleFrameSize: 1,
            argumentKinds: [TypedArgumentKind.doublePrecision],
          ),
        ],
      );
      final restored = TypedProgram.read(p.write().buffer);
      expect(restored.integers, p.integers);
      expect(restored.doubles[0].isNaN, isTrue);
      expect(restored.doubles[1].isNegative, isTrue);
      expect(restored.doubles[2], double.infinity);
      expect(TypedMachine.run(restored, doubleArguments: [3.5]), 3.5);
    },
  );
  test('codec preserves object layout and scalar object constants', () {
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 0)]),
      objects: [
        null,
        false,
        true,
        -9223372036854775808,
        1.5,
        double.nan,
        -0.0,
        double.infinity,
        'hello \u{1f600}',
        '\ud800',
      ],
      functions: const [
        TypedFunction(
          0,
          objectLocals: 3,
          objectFrameSize: 7,
          extraObjectSpills: 2,
          argumentKinds: [TypedArgumentKind.object, TypedArgumentKind.string],
        ),
      ],
    );
    final restored = TypedProgram.read(p.write().buffer);
    expect(restored.functions.single.layout, p.functions.single.layout);
    expect(
      restored.functions.single.argumentKinds,
      p.functions.single.argumentKinds,
    );
    expect(restored.functions.single.extraObjectSpills, 2);
    expect(restored.objects.take(5), p.objects.take(5));
    expect((restored.objects[5] as double).isNaN, isTrue);
    expect((restored.objects[6] as double).isNegative, isTrue);
    expect(restored.objects.skip(7), p.objects.skip(7));
  });
  test('object pools retain live identity but reject live serialization', () {
    final live = <int>[1];
    final source = <Object?>[live];
    final p = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 0)]),
      objects: source,
    );
    source.clear();
    live.add(2);
    expect(identical(p.objects.single, live), isTrue);
    expect(() => p.objects.add(null), throwsUnsupportedError);
    expect(
      () => p.write(),
      throwsA(
        isA<UnsupportedError>().having(
          (error) => error.message,
          'message',
          contains('objectArguments'),
        ),
      ),
    );
  });
  test('codec rejects malformed argument representation metadata', () {
    final bytes = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 0)]),
      functions: const [
        TypedFunction(0, argumentKinds: [TypedArgumentKind.string]),
      ],
    ).write().buffer.asUint8List();
    // argumentKinds[0] is at 76 + 49 = 125; argumentKinds.length is at 76 + 44 = 120.
    final badKind = Uint8List.fromList(bytes)..[125] = 255;
    expect(() => TypedProgram.read(badKind.buffer), throwsFormatException);
    final badCount = Uint8List.fromList(bytes);
    ByteData.sublistView(badCount).setUint32(120, 2, Endian.little);
    expect(() => TypedProgram.read(badCount.buffer), throwsFormatException);
  });
  test(
    'direct calls validate caller frame capacity against callee arguments',
    () {
      final code = Int32List.fromList([
        TypedOp.abx(TypedOp.callPlain, 0, 1),
        TypedOp.abc(TypedOp.intReturn, 0),
        TypedOp.abc(TypedOp.intReturn, 0),
      ]);
      final p = TypedProgram(
        code,
        functions: const [
          TypedFunction(
            0,
            intLocals: 1,
            doubleLocals: 0,
            objectLocals: 0,
            intFrameSize: 4,
            doubleFrameSize: 2,
            objectFrameSize: 3,
          ),
          TypedFunction(
            2,
            intLocals: 3,
            doubleLocals: 2,
            objectLocals: 3,
            intFrameSize: 3,
            doubleFrameSize: 2,
            objectFrameSize: 3,
            argumentKinds: [
              TypedArgumentKind.integer,
              TypedArgumentKind.integer,
              TypedArgumentKind.doublePrecision,
              TypedArgumentKind.doublePrecision,
              TypedArgumentKind.boolean,
              TypedArgumentKind.object,
              TypedArgumentKind.object,
              TypedArgumentKind.string,
            ],
          ),
        ],
      );
      expect(TypedProgram.read(p.write().buffer).functions.length, 2);
    },
  );
  test('codec rejects malformed object sections', () {
    final bytes = TypedProgram(
      Int32List.fromList([TypedOp.abc(TypedOp.intReturn, 0)]),
      objects: ['abc'],
    ).write().buffer.asUint8List();
    // The object pool follows the 76-byte header, 53-byte function layout and 4-byte slot capacity.
    final badTag = Uint8List.fromList(bytes)..[133] = 255;
    expect(() => TypedProgram.read(badTag.buffer), throwsFormatException);
    final badString = Uint8List.fromList(bytes);
    ByteData.sublistView(badString).setUint32(134, 0xffffffff, Endian.little);
    expect(() => TypedProgram.read(badString.buffer), throwsFormatException);
    final badCount = Uint8List.fromList(bytes);
    ByteData.sublistView(badCount).setUint32(28, 0, Endian.little);
    expect(() => TypedProgram.read(badCount.buffer), throwsFormatException);
  });
  test('short branches preserve signed16 displacement endpoints', () {
    final forward = Int32List(32769)
      ..fillRange(0, 32769, TypedOp.abx(TypedOp.intImm, 0, 1));
    forward[0] = TypedOp.abx(TypedOp.intImm, 0, 0);
    forward[1] = TypedOp.abx(TypedOp.jumpIfFalse, 0, 32766);
    forward[32768] = TypedOp.abc(TypedOp.intReturn, 0);
    final p = TypedProgram(
      forward,
      functions: const [TypedFunction(0, intLocals: 1, intFrameSize: 1)],
    );
    expect(TypedProgram.read(p.write().buffer).code, forward);
    expect(TypedMachine.run(p), 0);

    final backward = Int32List(32769)
      ..fillRange(0, 32769, TypedOp.abx(TypedOp.intImm, 0, 0));
    backward[32767] = TypedOp.abx(TypedOp.jumpIfTrue, 0, -32768);
    backward[32768] = TypedOp.abc(TypedOp.intReturn, 0);
    expect(TypedProgram(backward).code, backward);
  });
  test('short branches reject invalid targets and out-of-function jumps', () {
    for (final code in [
      [TypedOp.abx(TypedOp.jumpIfFalse, 0, 32767)],
      [TypedOp.abx(TypedOp.jumpIfFalse, 0, -32768)],
      [
        TypedOp.abx(TypedOp.loadFieldObjWide, 0, 0),
        0,
        TypedOp.abx(TypedOp.jumpIfFalse, 0, -2),
        TypedOp.abc(TypedOp.intReturn, 0),
      ],
    ]) {
      expect(
        () => TypedProgram(Int32List.fromList(code)),
        throwsFormatException,
      );
    }
    expect(
      () => TypedProgram(
        Int32List.fromList([
          TypedOp.abx(TypedOp.jumpIfFalse, 0, 0),
          TypedOp.abc(TypedOp.intReturn, 0),
        ]),
        functions: const [TypedFunction(0), TypedFunction(1)],
      ),
      throwsFormatException,
    );
    expect(
      () => TypedProgram(
        Int32List.fromList([
          TypedOp.abc(TypedOp.intReturn, 0),
          TypedOp.abx(TypedOp.jumpIfFalse, 0, -2),
        ]),
        functions: const [TypedFunction(0), TypedFunction(1)],
      ),
      throwsFormatException,
    );
  });
  test('codec rejects corruption before allocating section arrays', () {
    final bytes = _recursive().write().buffer.asUint8List();
    for (final size in [0, 12, bytes.length - 1]) {
      expect(
        () => TypedProgram.read(
          Uint8List.fromList(bytes.take(size).toList()).buffer,
        ),
        throwsFormatException,
      );
    }
    final bad = Uint8List.fromList(bytes);
    bad[4] = 255;
    expect(() => TypedProgram.read(bad.buffer), throwsFormatException);
    final length = Uint8List.fromList(bytes);
    ByteData.sublistView(length).setUint32(12, 0xffffffff, Endian.little);
    expect(() => TypedProgram.read(length.buffer), throwsFormatException);
  });
  test(
    'validator rejects crossing function boundaries and missing outgoing slots',
    () {
      expect(
        () => TypedProgram(
          Int32List.fromList([
            TypedOp.sax(TypedOp.jump, 0),
            TypedOp.abc(TypedOp.intReturn, 0),
          ]),
          functions: const [TypedFunction(0), TypedFunction(1)],
        ),
        throwsFormatException,
      );
      expect(
        () => TypedProgram(
          Int32List.fromList([
            TypedOp.abx(TypedOp.callPlain, 0, 1),
            TypedOp.abc(TypedOp.intReturn, 0),
            TypedOp.abc(TypedOp.intReturn, 0),
          ]),
          functions: const [
            TypedFunction(0),
            TypedFunction(
              2,
              argumentKinds: [
                TypedArgumentKind.object,
                TypedArgumentKind.object,
                TypedArgumentKind.object,
                TypedArgumentKind.object,
              ],
            ),
          ],
        ),
        throwsFormatException,
      );
    },
  );
}
