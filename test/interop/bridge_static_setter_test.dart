import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:test/test.dart';

const host = 'package:static_setter/host.dart';
const guest = 'package:static_setter/main.dart';
const intType = BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int));

Program compile(String source) =>
    (Compiler()..defineBridgeClasses([
          const BridgeClassDef(
            BridgeClassType(BridgeTypeRef(BridgeTypeSpec(host, 'Settings'))),
            constructors: {},
            getters: {
              'value': BridgeMethodDef(
                BridgeFunctionDef(returns: intType),
                isStatic: true,
              ),
            },
            setters: {
              'value': BridgeMethodDef(
                BridgeFunctionDef(
                  returns: BridgeTypeAnnotation(
                    BridgeTypeRef(CoreTypes.voidType),
                  ),
                  params: [BridgeParameter('value', intType, false)],
                ),
                isStatic: true,
              ),
            },
            fields: {'count': BridgeFieldDef(intType, isStatic: true)},
            wrap: true,
          ),
        ]))
        .compile({
          'static_setter': {'main.dart': "import 'host.dart';\n$source"},
        });

int _unwrap(Object? value) =>
    value is $Value ? value.$reified as int : value as int;

void main() {
  for (final encoded in [false, true]) {
    test(
      '#207 assigning a bridged static setter and field encoded=$encoded',
      () {
        final program = compile('''
void assign() {
  Settings.value = 123;
  Settings.count = 7;
}
int chained() => Settings.value = 42;
int compound() {
  Settings.count += 5;
  return Settings.count;
}
''');
        final runtime = encoded
            ? Runtime(program.write().buffer)
            : Runtime.ofProgram(program);
        var value = 0;
        var count = 0;
        runtime
          ..registerBridgeFuncRegisters(
            host,
            'Settings.value*g',
            (_, r, s, c) => $int(value),
          )
          ..registerBridgeFuncRegisters(host, 'Settings.value*s', (_, r, s, c) {
            value = _unwrap(r);
            return null;
          })
          ..registerBridgeFuncRegisters(
            host,
            'Settings.count*g',
            (_, r, s, c) => $int(count),
          )
          ..registerBridgeFuncRegisters(host, 'Settings.count*s', (_, r, s, c) {
            count = _unwrap(r);
            return null;
          });

        runtime.executeLib(guest, 'assign');
        expect(value, 123);
        expect(count, 7);

        expect(runtime.executeLib(guest, 'chained'), 42);
        expect(value, 42);

        expect(runtime.executeLib(guest, 'compound'), 12);
        expect(count, 12);
      },
    );
  }
}
