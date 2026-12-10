import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart'
    show TypedRuntimeInterop;
import 'package:dart_eval/src/eval/runtime/typed/typed_closure.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_instance.dart';

/// Bridge plugin for `package:dart_internal/extract_type_arguments.dart`,
/// used by `tests/language/unsorted/extract_type_arguments_test.dart`.
final class SdkExtractTypeArgumentsPlugin extends EvalPlugin {
  static const libraryUri = 'package:dart_internal/extract_type_arguments.dart';

  @override
  String get identifier => 'sdk_language.extract_type_arguments';

  @override
  void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeTopLevelFunction(
      BridgeFunctionDeclaration(
        libraryUri,
        'extractIterableTypeArgument',
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.object),
            nullable: true,
          ),
          params: [
            BridgeParameter(
              'iterable',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.iterable)),
              false,
            ),
            BridgeParameter(
              'extract',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function)),
              false,
            ),
          ],
        ),
      ),
    );
    registry.defineBridgeTopLevelFunction(
      BridgeFunctionDeclaration(
        libraryUri,
        'extractMapTypeArguments',
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.object),
            nullable: true,
          ),
          params: [
            BridgeParameter(
              'map',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.map)),
              false,
            ),
            BridgeParameter(
              'extract',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function)),
              false,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      libraryUri,
      'extractIterableTypeArgument',
      (runtime, r, s, c) => _extract(runtime, r, s, CoreTypes.iterable, 1),
    );
    runtime.registerBridgeFuncRegisters(
      libraryUri,
      'extractMapTypeArguments',
      (runtime, r, s, c) => _extract(runtime, r, s, CoreTypes.map, 2),
    );
  }

  static $Value? _extract(
    Runtime runtime,
    Object? object,
    Object? extract,
    BridgeTypeSpec target,
    int arity,
  ) {
    final typeArgs = runtime.extractSupertypeArguments(object, target, arity);
    if (typeArgs == null) {
      throw ArgumentError.value(object, 'object', 'not a ${target.name}');
    }
    final callable = extract is TypedMember ? extract.boundClosure : extract;
    if (callable is TypedClosure) {
      return callable.invoke(
        0,
        null,
        null,
        typeArguments: typeArgs,
        runtime: runtime,
      );
    }
    throw ArgumentError.value(
      extract,
      'extract',
      'expected a generic function',
    );
  }
}
