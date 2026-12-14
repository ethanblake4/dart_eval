import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_frame.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:test/test.dart';

const _library = 'package:frame_reuse/main.dart';

Iterable<(String, Runtime)> _runtimes(String source) sync* {
  final program = Compiler().compile({
    'frame_reuse': {'main.dart': source},
  });
  yield ('fresh', Runtime.ofProgram(program));
  yield ('serialized', Runtime(program.write().buffer));
}

void main() {
  test('storage-free leaf calls reuse spill-heavy sibling frames', () {
    const source = '''
      int large(int a, int b, int c, int d, int e, int f) =>
          (a * b + c * d) * (e + f) + (a - c) * (b - d);
      int small(int value) => value + 1;
      int main() {
        final first = small(large(1, 2, 3, 4, 5, 6));
        final second = small(large(6, 5, 4, 3, 2, 1));
        return first + second;
      }
    ''';
    for (final (kind, runtime) in _runtimes(source)) {
      expect(runtime.executeLib(_library, 'main'), 290, reason: kind);
    }
  });
  test('depth-pooled frames clear metadata and detach cleanly for async', () {
    const small = TypedFunction(
      0,
      intLocals: 1,
      objectLocals: 1,
      intFrameSize: 2,
      objectFrameSize: 2,
    );
    const large = TypedFunction(
      1,
      intLocals: 6,
      doubleLocals: 3,
      objectLocals: 5,
      intFrameSize: 10,
      doubleFrameSize: 5,
      objectFrameSize: 11,
      extraIntSpills: 2,
      extraObjectSpills: 1,
    );
    final state = TypedMachineState();
    final frame = state.frames[0];
    frame.attach(state, 0);
    frame.function = small;
    frame.returnPc = 10;
    frame.flags = TypedFrame.flagHasTypeEnv;
    frame.clearMeta();
    expect(frame.asyncState, isNull);
    expect(frame.exceptions, isNull);
    expect(frame.flags, 0);

    frame.function = large;
    frame.ensureExtraSpills(large);
    expect(frame.extraIntSpills!.length, greaterThanOrEqualTo(2));
    expect(frame.extraObjectSpills!.length, greaterThanOrEqualTo(1));
    final retained = Object();
    frame.extraObjectSpills![0] = retained;
    frame.clearMeta();
    expect(frame.extraObjectSpills, everyElement(isNull));

    frame.detachAsync();
    expect(state.frames[0], isNot(same(frame)));
    expect(frame.returnPc, -1);
    expect(frame.savedI, isNotNull);
    expect(frame.savedD, isNotNull);
    expect(frame.savedO, isNotNull);
  });

  test('alternating callees preserve large spills and outgoing overflow', () {
    const source = r'''
      int small(int value) => value + 1;

      int sum6(int a, int b, int c, int d, int e, int f) =>
          a + b + c + d + e + f;

      String join6(
        String a,
        String b,
        String c,
        String d,
        String e,
        String f,
      ) => a + b + c + d + e + f;

      int large(int seed) {
        var a = seed + 1;
        var b = seed + 2;
        var c = seed + 3;
        var d = seed + 4;
        var e = seed + 5;
        var f = seed + 6;
        var oa = 'a';
        var ob = 'b';
        var oc = 'c';
        var od = 'd';
        var oe = 'e';
        var of = 'f';
        final number = sum6(a, b, c, d, e, f);
        final text = join6(oa, ob, oc, od, oe, of);
        return number + text.length + a + f;
      }

      int main() {
        var checksum = 0;
        for (var i = 0; i < 40; i = i + 1) {
          checksum = checksum + small(i);
          final expanded = large(i);
          checksum = checksum + expanded;
          checksum = checksum + small(expanded);
        }
        return checksum;
      }
    ''';
    for (final (kind, runtime) in _runtimes(source)) {
      expect(runtime.executeLib(_library, 'main'), 16060, reason: kind);
    }
  });

  test('exception unwinds do not leak state into a different callee', () {
    const source = r'''
      int marker = 0;

      int small(int value) => value * 2;
      void fail(int value) { throw 'failure'; }

      int protectedLarge(int seed, bool shouldFail) {
        var a = seed + 1;
        var b = seed + 2;
        var c = seed + 3;
        var d = seed + 4;
        try {
          if (shouldFail) fail(seed);
          return a + b + c + d;
        } finally {
          marker = marker + a;
        }
      }

      int main() {
        var checksum = 0;
        for (var i = 0; i < 12; i = i + 1) {
          try {
            checksum = checksum + protectedLarge(i, true);
          } catch (error) {
            checksum = checksum + small(i);
          }
          checksum = checksum + protectedLarge(i, false);
          checksum = checksum + small(i + 1);
        }
        return checksum * 1000 + marker;
      }
    ''';
    for (final (kind, runtime) in _runtimes(source)) {
      expect(runtime.executeLib(_library, 'main'), 672156, reason: kind);
    }
  });

  test(
    'suspended children detach before the parent enters another callee',
    () async {
      const source = r'''
      int immediate(int value) => value + 5;

      Future<int> suspended(int seed) async {
        var a = seed + 1;
        var b = seed + 2;
        var c = seed + 3;
        var d = seed + 4;
        await 0;
        return a + b + c + d;
      }

      Future<int> main() async {
        final first = suspended(3);
        final between = immediate(4);
        final second = suspended(7);
        final after = immediate(8);
        return between + after + await first + await second;
      }
    ''';
      for (final (kind, runtime) in _runtimes(source)) {
        expect(
          await runtime.executeLib(_library, 'main'),
          $int(82),
          reason: kind,
        );
      }
    },
  );

  test('recursive sibling calls alternate frame shapes at every depth', () {
    const source = r'''
      int sum6(int a, int b, int c, int d, int e, int f) =>
          a + b + c + d + e + f;

      int walk(int depth) {
        if (depth == 0) return 1;
        return left(depth - 1) + right(depth - 1);
      }

      int left(int depth) => walk(depth) + 1;

      int right(int depth) {
        var a = depth;
        var b = depth + 1;
        var c = depth + 2;
        var d = depth + 3;
        var e = depth + 4;
        var f = depth + 5;
        final nested = walk(depth);
        return nested + 2 + sum6(a, b, c, d, e, f);
      }

      int main() => walk(5);
    ''';
    for (final (kind, runtime) in _runtimes(source)) {
      expect(runtime.executeLib(_library, 'main'), 746, reason: kind);
    }
  });
}
