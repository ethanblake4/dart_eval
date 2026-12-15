import 'dart:typed_data';

import 'package:dart_eval/src/eval/runtime/typed/typed.dart';
import 'package:test/test.dart';

void main() {
  TypedProgram make({
    List<TypedExceptionRegion> regions = const [
      TypedExceptionRegion(0, catchTarget: 2, finallyTarget: 3),
    ],
    List<TypedCompletionJump> jumps = const [TypedCompletionJump(0, 3, 0)],
  }) => TypedProgram(
    Int32List.fromList([
      TypedOp.abx(TypedOp.enterTry, 0, 0),
      TypedOp.abx(TypedOp.completeJump, 0, 0),
      TypedOp.abc(TypedOp.caughtException, 0),
      TypedOp.abc(TypedOp.resumeCompletion),
      TypedOp.abc(TypedOp.objReturn, 0),
    ]),
    functions: const [TypedFunction(0, objectLocals: 1, objectFrameSize: 1)],
    exceptionRegions: regions,
    completionJumps: jumps,
  );

  test(
    'exception destinations and completion depths survive serialization',
    () {
      final restored = TypedProgram.read(make().write().buffer);
      expect(restored.exceptionRegions.single.catchTarget, 2);
      expect(restored.exceptionRegions.single.finallyTarget, 3);
      expect(restored.completionJumps.single.target, 3);
      expect(restored.completionJumps.single.targetDepth, 0);
      expect(() => restored.exceptionRegions.clear(), throwsUnsupportedError);
      expect(() => restored.completionJumps.clear(), throwsUnsupportedError);
    },
  );

  test('exception metadata rejects missing, unaligned and foreign targets', () {
    for (final region in [
      const TypedExceptionRegion(0),
      const TypedExceptionRegion(0, catchTarget: -2),
      const TypedExceptionRegion(-1, catchTarget: 2),
      const TypedExceptionRegion(1, catchTarget: 2),
      const TypedExceptionRegion(0, catchTarget: 5),
      const TypedExceptionRegion(0, finallyTarget: 6),
    ]) {
      expect(() => make(regions: [region]), throwsFormatException);
    }
    for (final jump in [
      const TypedCompletionJump(0, 5, 0),
      const TypedCompletionJump(0, 3, -1),
      const TypedCompletionJump(0, 3, 65536),
      const TypedCompletionJump(1, 3, 0),
    ]) {
      expect(() => make(jumps: [jump]), throwsFormatException);
    }
    expect(() => make(regions: []), throwsFormatException);
    expect(() => make(jumps: []), throwsFormatException);
    for (final foreign in [false, true]) {
      expect(
        () => TypedProgram(
          Int32List.fromList([
            TypedOp.abx(TypedOp.enterTry, 0, 0),
            TypedOp.abc(TypedOp.objReturn, 0),
            TypedOp.abc(TypedOp.objReturn, 0),
          ]),
          functions: const [
            TypedFunction(0, objectLocals: 1, objectFrameSize: 1),
            TypedFunction(2, objectLocals: 1, objectFrameSize: 1),
          ],
          exceptionRegions: [
            TypedExceptionRegion(foreign ? 1 : 0, catchTarget: 2),
          ],
        ),
        throwsFormatException,
      );
    }
  });

  test('codec rejects corrupt exception counts and descriptor fields', () {
    final bytes = make().write().buffer.asUint8List();
    const metadata = 76 + 53;
    for (final (offset, value) in [
      (68, 65537),
      (72, 65537),
      (metadata, 1),
      (metadata + 4, 10),
      (metadata + 8, 100),
      (metadata + 12, 1),
      (metadata + 16, 10),
      (metadata + 20, 65536),
    ]) {
      final bad = Uint8List.fromList(bytes);
      ByteData.sublistView(bad).setUint32(offset, value, Endian.little);
      expect(() => TypedProgram.read(bad.buffer), throwsFormatException);
    }
  });
}
