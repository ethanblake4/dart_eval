import 'dart:typed_data';

import 'package:dart_eval/src/eval/runtime/typed/typed.dart';

// A storage/dispatch reference using the same compact bytecode. Its smaller
// switch deliberately favors the reference; it is not the legacy word VM.
@pragma('vm:never-inline')
Object genericReference(TypedProgram program, int iterations) {
  final iRegs = List<Object?>.filled(4, null);
  final dRegs = List<Object?>.filled(4, null);
  iRegs[0] = iterations;
  final code = program.code;
  var pc = 0;
  while (true) {
    final ins = code[pc++];
    switch (ins & 0xFF) {
      case TypedOp.intImm:
        iRegs[(ins >> 8) & 0xFF] = ins >> 16;
      case TypedOp.intMove:
        iRegs[(ins >> 8) & 0xFF] = iRegs[(ins >> 16) & 0xFF];
      case TypedOp.doubleConst:
        dRegs[(ins >> 8) & 0xFF] = program.doubles[(ins >> 16) & 0xFFFF];
      case TypedOp.intAdd:
        iRegs[(ins >> 8) & 0xFF] =
            (iRegs[(ins >> 16) & 0xFF] as int) +
            (iRegs[(ins >> 24) & 0xFF] as int);
      case TypedOp.intXor:
        iRegs[(ins >> 8) & 0xFF] =
            (iRegs[(ins >> 16) & 0xFF] as int) ^
            (iRegs[(ins >> 24) & 0xFF] as int);
      case TypedOp.intAddImm:
        iRegs[(ins >> 8) & 0xFF] =
            (iRegs[(ins >> 16) & 0xFF] as int) + (ins >> 24);
      case TypedOp.doubleAdd:
        dRegs[(ins >> 8) & 0xFF] =
            (dRegs[(ins >> 16) & 0xFF] as double) +
            (dRegs[(ins >> 24) & 0xFF] as double);
      case TypedOp.jumpIfNotIntLte:
        if (!((iRegs[(ins >> 8) & 0xFF] as int) <=
            (iRegs[(ins >> 16) & 0xFF] as int))) {
          pc += ins >> 24;
        }
      case TypedOp.intReturn:
        return iRegs[(ins >> 8) & 0xFF]!;
      case TypedOp.doubleReturn:
        return dRegs[(ins >> 8) & 0xFF]!;
      default:
        throw StateError('Unsupported reference opcode');
    }
  }
}

@pragma('vm:never-inline')
int nativeIntegers(int iterations) {
  var result = 0;
  var count = iterations;
  do {
    result += count;
    count--;
  } while (count > 0);
  return result;
}

@pragma('vm:never-inline')
double nativeDoubles(int iterations) {
  var result = 0.0;
  var count = iterations;
  do {
    result += 0.25;
    count--;
  } while (count > 0);
  return result;
}

@pragma('vm:never-inline')
int nativeMixed(int iterations) {
  var result = 0, count = iterations;
  var floating = 0.0;
  do {
    result ^= count;
    floating += 0.25;
    count--;
  } while (count > 0);
  // The return mirrors the bytecode's int result. Keep the double observable in
  // a guard that cannot be folded across this function boundary.
  if (floating < 0) throw StateError('negative accumulator');
  return result;
}

TypedProgram loopProgram(
  List<int> body, {
  bool floating = false,
  bool mixed = false,
}) {
  // i0 = count (incoming param), i1 = acc = 0, i2 = 0 (limit)
  // d0 = acc = 0.0, d1 = step = 0.25
  final words = <int>[
    TypedOp.abx(TypedOp.intImm, 1, 0),
    TypedOp.abx(TypedOp.intImm, 2, 0),
    if (floating || mixed) ...[
      TypedOp.abx(TypedOp.doubleConst, 0, 0),
      TypedOp.abx(TypedOp.doubleConst, 1, 1),
    ],
  ];
  final header = words.length;
  words.addAll(body);
  words.add(TypedOp.abc(TypedOp.intAddImm, 0, 0, -1));
  final branchEnd = words.length + 1;
  words.add(TypedOp.abc(TypedOp.jumpIfNotIntLte, 0, 2, header - branchEnd));
  words.add(
    floating
        ? TypedOp.abc(TypedOp.doubleReturn, 0)
        : TypedOp.abc(TypedOp.intReturn, 1),
  );
  return TypedProgram(
    Int32List.fromList(words),
    doubles: [0.0, 0.25],
    functions: const [
      TypedFunction(
        0,
        intLocals: 3,
        doubleLocals: 2,
        intFrameSize: 3,
        doubleFrameSize: 2,
        argumentKinds: [TypedArgumentKind.integer],
      ),
    ],
  );
}

int _sink = 0;
void measure(
  String name,
  Object Function() run,
  Object expected,
  int iterations,
  int instructionsPerIteration,
  int samples,
) {
  final times = <double>[];
  for (var sample = 0; sample < samples; sample++) {
    final watch = Stopwatch()..start();
    final value = run();
    watch.stop();
    if (value != expected) {
      throw StateError('$name returned $value; expected $expected');
    }
    _sink ^= value.hashCode;
    times.add(watch.elapsedMicroseconds / 1000);
  }
  final raw = List<double>.of(times);
  times.sort();
  final median = times[times.length ~/ 2];
  final nsPerIteration = median * 1000000 / iterations;
  print(
    '$name median_ms=${median.toStringAsFixed(3)} '
    'min_ms=${times.first.toStringAsFixed(3)} '
    'max_ms=${times.last.toStringAsFixed(3)} '
    'ns/iteration=${nsPerIteration.toStringAsFixed(2)} '
    'ns/bytecode=${(nsPerIteration / instructionsPerIteration).toStringAsFixed(2)} '
    'raw_ms=${raw.map((value) => value.toStringAsFixed(3)).join(',')}',
  );
}

void main(List<String> args) {
  final iterations = args.isEmpty ? 5000000 : int.parse(args[0]);
  final samples = args.length < 2 ? 7 : int.parse(args[1]);
  if (iterations <= 0 || samples < 1) {
    throw ArgumentError('Positive iterations/samples required');
  }
  print(
    'typed_dispatch instructions=${TypedOp.instructions.length} iterations=$iterations samples=$samples',
  );
  final integers = loopProgram([TypedOp.abc(TypedOp.intAdd, 1, 1, 0)]);
  final doubles = loopProgram([
    TypedOp.abc(TypedOp.doubleAdd, 0, 0, 1),
  ], floating: true);
  final mixed = loopProgram([
    TypedOp.abc(TypedOp.intXor, 1, 1, 0),
    TypedOp.abc(TypedOp.doubleAdd, 0, 0, 1),
  ], mixed: true);
  for (final (name, program, native, instructionCount) in [
    ('integer', integers, nativeIntegers, 3),
    ('double', doubles, nativeDoubles, 3),
    ('mixed', mixed, nativeMixed, 4),
  ]) {
    for (var warm = 0; warm < 12; warm++) {
      TypedMachine.run(program, intArguments: [100000]);
      genericReference(program, 100000);
      native(100000);
    }
    final expected = native(iterations);
    measure(
      '$name native',
      () => native(iterations),
      expected,
      iterations,
      1,
      samples,
    );
    measure(
      '$name typed',
      () => TypedMachine.run(program, intArguments: [iterations])!,
      expected,
      iterations,
      instructionCount,
      samples,
    );
    measure(
      '$name object-reference',
      () => genericReference(program, iterations),
      expected,
      iterations,
      instructionCount,
      samples,
    );
  }
  print('checksum=$_sink');
}
