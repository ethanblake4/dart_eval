import 'dart:io';
import 'dart:typed_data';

import 'package:dart_eval/src/eval/runtime/typed/typed.dart';
import 'package:test/test.dart';

TypedProgram program(
  List<int> code, {
  List<int> integers = const [],
  List<double> doubles = const [],
  int intLocals = 4,
  int doubleLocals = 4,
  int objectLocals = 4,
  int extraIntSpills = 0,
  int extraDoubleSpills = 0,
  int extraObjectSpills = 0,
  List<TypedArgumentKind> arguments = const [],
}) => TypedProgram(
  Int32List.fromList(code),
  integers: integers,
  doubles: doubles,
  functions: [
    TypedFunction(
      0,
      intLocals: intLocals,
      doubleLocals: doubleLocals,
      objectLocals: objectLocals,
      intFrameSize: intLocals,
      doubleFrameSize: doubleLocals,
      objectFrameSize: objectLocals,
      extraIntSpills: extraIntSpills,
      extraDoubleSpills: extraDoubleSpills,
      extraObjectSpills: extraObjectSpills,
      argumentKinds: arguments,
    ),
  ],
);

void main() {
  test('single specification regenerates both checked-in outputs exactly', () {
    final result = Process.runSync(Platform.resolvedExecutable, [
      'run',
      'tool/generate_typed_machine.dart',
      '--check',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
  for (final (opcode, b, c, expected) in [
    (TypedOp.intAdd, 0, 1, 13),
    (TypedOp.intSub, 0, 1, 5),
    (TypedOp.intSub, 1, 0, -5),
    (TypedOp.intMul, 0, 1, 36),
    (TypedOp.intDiv, 1, 0, 0),
    (TypedOp.intDiv, 0, 1, 2),
    (TypedOp.intMod, 0, 1, 1),
    (TypedOp.intXor, 0, 1, 13),
  ]) {
    test('operand order for ${TypedOp.instructions[opcode].name} ($b,$c)', () {
      expect(
        TypedMachine.run(
          program(
            [
              TypedOp.abx(TypedOp.intConst, 0, 0),
              TypedOp.abx(TypedOp.intConst, 1, 1),
              TypedOp.abc(opcode, 2, b, c),
              TypedOp.abc(TypedOp.intReturn, 2),
            ],
            integers: [9, 4],
          ),
        ),
        expected,
      );
    });
  }
  test('signed integer overflow, extra spill and reload preserve all bits', () {
    expect(
      TypedMachine.run(
        program(
          [
            TypedOp.abx(TypedOp.intConst, 0, 0),
            TypedOp.abc(TypedOp.intAddImm, 0, 0, 1),
            TypedOp.abx(TypedOp.extraStoreInt, 0, 0),
            TypedOp.abx(TypedOp.intConst, 0, 1),
            TypedOp.abx(TypedOp.extraLoadInt, 1, 0),
            TypedOp.abc(TypedOp.intReturn, 1),
          ],
          integers: [0x7fffffffffffffff, 0],
          extraIntSpills: 1,
        ),
      ),
      -0x8000000000000000,
    );
  });
  test('double values remain double across arithmetic and extra spills', () {
    expect(
      TypedMachine.run(
        program(
          [
            TypedOp.abx(TypedOp.doubleConst, 0, 0),
            TypedOp.abx(TypedOp.doubleConst, 1, 1),
            TypedOp.abc(TypedOp.doubleSub, 2, 1, 0),
            TypedOp.abx(TypedOp.extraStoreDouble, 2, 0),
            TypedOp.abx(TypedOp.extraLoadDouble, 0, 0),
            TypedOp.abc(TypedOp.doubleReturn, 0),
          ],
          doubles: [1.25, 0.5],
          extraDoubleSpills: 1,
        ),
      ),
      -0.75,
    );
  });
  test('IEEE NaN and negative zero follow Dart double semantics', () {
    expect(
      TypedMachine.run(
        program(
          [
            TypedOp.abx(TypedOp.doubleConst, 0, 0),
            TypedOp.abx(TypedOp.doubleConst, 1, 1),
            TypedOp.abc(TypedOp.doubleEq, 0, 0, 1),
            TypedOp.abc(TypedOp.boolReturn, 0),
          ],
          doubles: [double.nan, double.nan],
        ),
      ),
      false,
    );
    final result =
        TypedMachine.run(
              program(
                [
                  TypedOp.abx(TypedOp.doubleConst, 0, 0),
                  TypedOp.abx(TypedOp.extraStoreDouble, 0, 0),
                  TypedOp.abx(TypedOp.extraLoadDouble, 1, 0),
                  TypedOp.abc(TypedOp.doubleReturn, 1),
                ],
                doubles: [-0.0],
                extraDoubleSpills: 1,
              ),
            )
            as double;
    expect(result.isNegative, true);
  });
  test('boolean values survive int bank extra spill and reload', () {
    expect(
      TypedMachine.run(
        program([
          TypedOp.abx(TypedOp.intImm, 0, 1),
          TypedOp.abx(TypedOp.extraStoreInt, 0, 0),
          TypedOp.abx(TypedOp.intImm, 0, 0),
          TypedOp.abx(TypedOp.extraLoadInt, 0, 0),
          TypedOp.abc(TypedOp.boolReturn, 0),
        ], extraIntSpills: 1),
      ),
      true,
    );
  });
  test('typed argument banks do not alias', () {
    expect(
      TypedMachine.run(
        program(
          [
            TypedOp.abc(TypedOp.intSub, 2, 0, 1),
            TypedOp.abc(TypedOp.intToDouble, 1, 2),
            TypedOp.abc(TypedOp.doubleAdd, 2, 1, 0),
            TypedOp.abc(TypedOp.doubleReturn, 2),
          ],
          arguments: [
            TypedArgumentKind.integer,
            TypedArgumentKind.integer,
            TypedArgumentKind.doublePrecision,
          ],
        ),
        intArguments: [10, 2],
        doubleArguments: [0.5],
      ),
      8.5,
    );
    expect(
      TypedMachine.run(
        program(
          [TypedOp.abc(TypedOp.boolReturn, 0)],
          arguments: [TypedArgumentKind.boolean],
        ),
        boolArguments: [true],
      ),
      true,
    );
  });
  test('branches execute loop back edges without decoding objects', () {
    // i0 = count, i1 = sum = 0, i2 = 0
    expect(
      TypedMachine.run(
        program(
          [
            TypedOp.abx(TypedOp.intImm, 1, 0), // pc=0
            TypedOp.abx(TypedOp.intImm, 2, 0), // pc=1
            TypedOp.abc(TypedOp.intAdd, 1, 1, 0), // pc=2 (loop header)
            TypedOp.abc(TypedOp.intAddImm, 0, 0, -1), // pc=3
            TypedOp.abc(TypedOp.jumpIfNotIntLte, 0, 2, -3), // pc=4 -> pc=5-3=2
            TypedOp.abc(TypedOp.intReturn, 1), // pc=5
          ],
          arguments: [TypedArgumentKind.integer],
        ),
        intArguments: [100],
      ),
      5050,
    );
  });
  test('typed division retains runtime failures', () {
    expect(
      () => TypedMachine.run(
        program(
          [
            TypedOp.abx(TypedOp.intConst, 0, 0),
            TypedOp.abx(TypedOp.intConst, 1, 1),
            TypedOp.abc(TypedOp.intDiv, 2, 0, 1),
            TypedOp.abc(TypedOp.intReturn, 2),
          ],
          integers: [1, 0],
        ),
      ),
      throwsA(isA<UnsupportedError>()),
    );
  });
  test('validation rejects truncated inputs and invalid jumps/opcodes', () {
    expect(
      () => program([TypedOp.abx(TypedOp.loadFieldObjWide, 0, 0)]),
      throwsFormatException,
    );
    expect(
      () => program([
        TypedOp.abx(TypedOp.loadFieldObjWide, 0, 0),
        0,
        TypedOp.sax(TypedOp.jump, -2),
        TypedOp.abc(TypedOp.returnNull),
      ]),
      throwsFormatException,
    );
    expect(() => program([255]), throwsFormatException);
    expect(
      () => program([
        TypedOp.abx(TypedOp.extraStoreInt, 0, 0),
        TypedOp.abc(TypedOp.intReturn, 0),
      ]),
      throwsFormatException,
    );
    expect(
      () => program([TypedOp.abx(TypedOp.intImm, 0, 1)]),
      throwsFormatException,
    );
  });
  test('validated code and pools cannot be changed through caller aliases', () {
    final code = Int32List.fromList([
      TypedOp.abx(TypedOp.intConst, 0, 0),
      TypedOp.abc(TypedOp.intReturn, 0),
    ]);
    final constants = [7];
    final compiled = TypedProgram(
      code,
      integers: constants,
      functions: const [TypedFunction(0, intLocals: 1, intFrameSize: 1)],
    );
    code[0] = 255;
    constants[0] = 99;
    expect(TypedMachine.run(compiled), 7);
    expect(() => compiled.code[0] = 255, throwsUnsupportedError);
  });
}
