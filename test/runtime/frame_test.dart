import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_frame.dart';
import 'package:test/test.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';

TypedProgram compile(String source) => Compiler().compileTyped({
  'frames': {'main.dart': source},
}, entrypoint: 'package:frames/main.dart');

void main() {
  const layout = TypedFunction(
    0,
    argumentKinds: [
      TypedArgumentKind.object,
      TypedArgumentKind.object,
      TypedArgumentKind.object,
      TypedArgumentKind.object,
    ],
    intLocals: 1,
    objectLocals: 4,
    intFrameSize: 1,
    objectFrameSize: 6,
  );

  test('entry arguments have independent storage for each run', () {
    final token = Object();
    final objects = <Object?>[null, null, token, null];
    final a = TypedEntry.prepare(layout, [], [], [], objects, null);
    final b = TypedEntry.prepare(layout, [], [], [], objects, null);
    objects[2] = null;
    a.objectArgs[2] = null;
    expect(TypedInterop.exportExternal(b.objectArgs[2]), same(token));
  });

  test(
    'flat machine state isolates call windows and clears inactive objects',
    () {
      final token = Object();
      final state = TypedMachineState();
      final root = state.frames[0];
      root.function = layout;
      root.iBase = 0;
      root.dBase = 0;
      root.oBase = 0;
      state.oStack[4] = token;
      final child = state.frames[1];
      child.function = layout;
      child.iBase = 1;
      child.dBase = 0;
      child.oBase = 4;
      child.returnPc = 12;
      state.oStack[child.oBase + 1] = Object();
      expect(state.oStack[child.oBase], same(token));
      child.clearMeta();
      state.oStack.fillRange(
        child.oBase,
        child.oBase + layout.objectFrameSize,
        null,
      );
      expect(child.flags, 0);
      expect(
        state.oStack.sublist(child.oBase, child.oBase + layout.objectFrameSize),
        everyElement(isNull),
      );
    },
  );

  test('suspended frame snapshots survive machine stack reuse', () {
    final first = Object();
    final state = TypedMachineState();
    final frame = state.frames[0];
    frame.function = layout;
    frame.iBase = 0;
    frame.dBase = 0;
    frame.oBase = 0;
    state.oStack[0] = TypedInterop.boxExternal(first);
    frame.snapshotFrom(state);
    state.oStack[0] = null;
    final cloned = frame.cloneSuspended();
    final identity = compile('Object main(Object value) => value;');
    expect(
      TypedMachine.run(identity, objectArguments: [cloned.savedO![0]]),
      same(first),
    );
  });

  test('recursive mixed calls preserve objects across repeated siblings', () {
    final program = compile('''
      Object choose(int depth, Object first, Object second) {
        if (depth == 0) return first;
        var saved = choose(depth - 1, second, first);
        return choose(0, saved, first);
      }
      Object main(int depth, Object first, Object second) {
        var ignored = choose(depth + 1, first, second);
        return choose(depth, first, second);
      }
    ''');
    final first = Object(), second = Object();
    for (final depth in [6, 3, 0, 9, 2]) {
      expect(
        TypedMachine.run(
          program,
          intArguments: [depth],
          objectArguments: [first, second],
        ),
        same(depth.isEven ? first : second),
      );
    }
  });
}
