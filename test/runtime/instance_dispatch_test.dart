import 'dart:typed_data';

import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/src/eval/runtime/class.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'exported typed instances expose methods and fields through a Runtime',
    () {
      final program = Compiler().compileTyped({
        'typed': {
          'main.dart': '''
          class Counter {
            int value;
            Counter(this.value);
            int add(int amount) { value = value + amount; return value; }
            Object echo(Object other) => other;
          }
          Counter main() => Counter(7);
        ''',
        },
      }, entrypoint: 'package:typed/main.dart');
      final instance = TypedMachine.run(program) as TypedInstance;
      final runtime = Runtime.ofProgram(
        Compiler().compile({
          'bridge': {'main.dart': 'int main() => 0;'},
        }),
      );
      expect(
        (runtime.invokeTypedObject(instance, 'add', 1, $int(5), null) as $int)
            .$value,
        12,
      );
      expect((instance.$getProperty(runtime, 'value') as $int).$value, 12);
      instance.$setProperty(runtime, 'value', $int(19));
      expect((instance.getProperty('value') as $int).$value, 19);
      expect(
        identical(instance.invoke('echo', 1, instance, null), instance),
        isTrue,
      );
    },
  );

  TypedProgram makeProgram() => TypedProgram(
    Int32List.fromList([
      TypedOp.abc(TypedOp.objReturn, 1),
      TypedOp.abc(TypedOp.objReturn, 0),
      TypedOp.abx(TypedOp.objConst, 0, 0),
      TypedOp.abc(TypedOp.objReturn, 0),
    ]),
    objects: [$int(73)],
    functions: [
      const TypedFunction(
        0,
        objectLocals: 2,
        objectFrameSize: 2,
        argumentKinds: [TypedArgumentKind.object, TypedArgumentKind.object],
      ),
      const TypedFunction(
        1,
        objectLocals: 1,
        objectFrameSize: 1,
        argumentKinds: [TypedArgumentKind.object],
      ),
      const TypedFunction(
        2,
        objectLocals: 1,
        objectFrameSize: 1,
        argumentKinds: [TypedArgumentKind.object],
      ),
    ],
    classes: [
      TypedClass(
        'Base',
        library: 'package:example/main.dart',
        valueCount: 1,
        methods: {'echo': 0, 'self': 1},
        getters: {'value': 2},
      ),
      TypedClass(
        'Derived',
        library: 'package:example/main.dart',
        valueCount: 0,
        methods: {'self': 2},
      ),
    ],
  );

  test('host member calls preserve boxed scalar and instance identity', () {
    final program = makeProgram();
    final receiver = TypedInstance(program, 0);
    final boxed = $int(42);
    expect(receiver, isA<$Instance>());
    expect(identical(receiver.invoke('echo', 1, boxed, null), boxed), isTrue);
    expect(
      identical(receiver.invoke('echo', 1, receiver, null), receiver),
      isTrue,
    );
    expect(identical(TypedInterop.boxExternal(receiver), receiver), isTrue);
    expect(identical(TypedInterop.exportExternal(receiver), receiver), isTrue);
    expect(() => receiver.invoke('echo', 0, null, null), throwsArgumentError);
  });

  test('host adapters box native operator results from signature metadata', () {
    final program = TypedProgram(
      Int32List.fromList([
        TypedOp.abx(TypedOp.intImm, 0, 1),
        TypedOp.abc(TypedOp.boolReturn, 0),
      ]),
      functions: [
        const TypedFunction(
          0,
          intLocals: 1,
          objectLocals: 2,
          intFrameSize: 1,
          objectFrameSize: 2,
          argumentKinds: [TypedArgumentKind.object, TypedArgumentKind.object],
          resultKind: TypedArgumentKind.boolean,
        ),
      ],
      classes: [
        TypedClass(
          'Equal',
          library: 'package:example/main.dart',
          valueCount: 0,
          methods: {'==': 0},
        ),
      ],
    );
    final receiver = TypedInstance(program, 0);
    expect(TypedInterop.equals(null, receiver, $String('anything')), isTrue);
    expect(receiver.invoke('==', 1, null, null), isA<$bool>());
  });

  test('typed getters and bound methods work without a reference Runtime', () {
    final receiver = TypedInstance(makeProgram(), 0);
    expect(
      (TypedInterop.getProperty(null, receiver, 'value') as $int).$value,
      73,
    );
    final method = TypedInterop.getProperty(null, receiver, 'echo');
    final value = $String('kept boxed');
    expect(
      identical(TypedInterop.call(null, method, 1, value, null), value),
      isTrue,
    );
    expect(TypedInterop.equals(null, receiver, receiver), isTrue);
    expect(
      TypedInterop.equals(null, receiver, TypedInstance(receiver.program, 0)),
      isFalse,
    );
  });

  test('base field views resolve virtual members from the derived object', () {
    final program = makeProgram();
    final base = TypedInstance(program, 0);
    final root = TypedInstance(program, 1, base);
    expect(identical(base.dispatchRoot, root), isTrue);
    final target = base.resolve(TypedMemberKind.method, 'self');
    expect(target!.functionId, 2);
    expect(identical(target.receiver, root), isTrue);
    expect(
      identical(target, root.resolve(TypedMemberKind.method, 'self')),
      isTrue,
    );
    final inherited = root.resolve(TypedMemberKind.method, 'echo');
    expect(identical(inherited!.receiver, base), isTrue);
    expect(root.resolve(TypedMemberKind.getter, 'value'), isNotNull);
    expect(
      identical(root.resolve(TypedMemberKind.method, 'self'), target),
      isTrue,
    );
    expect(
      identical(root.resolve(TypedMemberKind.method, 'echo'), inherited),
      isTrue,
    );
    expect((base.invoke('self', 0, null, null) as $int).$value, 73);
    expect(TypedInterop.equals(null, root, base), isTrue);
  });
}
