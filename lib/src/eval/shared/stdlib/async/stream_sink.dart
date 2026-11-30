// ignore_for_file: unused_import, unnecessary_import
// ignore_for_file: always_specify_types, avoid_redundant_argument_values
// ignore_for_file: sort_constructors_first
// ignore_for_file: no_leading_underscores_for_local_identifiers
// ignore_for_file: prefer_is_empty
// ignore_for_file: undefined_hidden_name
// ignore_for_file: dead_code, unused_local_variable
// ignore_for_file: unnecessary_type_check, unnecessary_non_null_assertion
// ignore_for_file: unnecessary_cast
// ignore_for_file: sdk_version_since
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: argument_type_not_assignable_to_error_handler
// ignore_for_file: avoid_function_literals_in_foreach_calls

import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';

import 'dart:async';

import 'package:dart_eval/stdlib/core.dart'
    hide
        $Completer,
        $Timer,
        $TimeoutException,
        $AsyncError,
        $Zone,
        $StreamSubscription,
        $StreamSink,
        $EventSink,
        $StreamIterator,
        $StreamTransformer,
        $StreamTransformerBase,
        $StreamView,
        $StreamController;
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/stdlib/async.dart'
    hide
        $Completer,
        $Timer,
        $TimeoutException,
        $AsyncError,
        $Zone,
        $StreamSubscription,
        $StreamSink,
        $EventSink,
        $StreamIterator,
        $StreamTransformer,
        $StreamTransformerBase,
        $StreamView,
        $StreamController;
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';

/// dart_eval wrapper binding for [StreamSink]
class $StreamSink<S> implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {}

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$StreamSink]
  static const $spec = BridgeTypeSpec('dart:async', 'StreamSink');

  /// Compile-time type declaration of [$StreamSink]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$StreamSink]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $implements: [
        BridgeTypeRef(AsyncTypes.eventSink, [
          BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
        ]),
        BridgeTypeRef(CoreTypes.sink, [
          BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
        ]),
        BridgeTypeRef(CoreTypes.object, [
          BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
        ]),
      ],
      isAbstract: true,
      generics: {'S': BridgeGenericParam()},
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
    },
    methods: {
      'addStream': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'stream',
              BridgeTypeAnnotation(
                BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                ]),
              ),
              false,
            ),
          ],
        ),
        isAbstract: true,
      ),
      'close': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
        ),
        isAbstract: true,
      ),
      'add': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'event',
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
              false,
            ),
          ],
        ),
        isAbstract: true,
      ),
      'addError': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'error',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.object)),
              false,
            ),
            BridgeParameter(
              'stackTrace',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.stackTrace),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
        isAbstract: true,
      ),
    },
    getters: {
      'done': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
        ),
        isAbstract: true,
      ),
    },
    bridge: false,
    wrap: true,
  );

  final $Instance _superclass;

  @override
  final StreamSink<S> $value;

  @override
  StreamSink<S> get $reified => $value;

  /// Wrap a [StreamSink] in a [$StreamSink]
  $StreamSink.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) {
    final data = Runtime.bridgeData[this];
    return data == null
        ? runtime.lookupType($spec)
        : runtime.importRuntimeType(data.runtime, data.$runtimeType);
  }

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'done':
        final _done = $value.done;
        return $Future.wrap(
          _done.then((e) => runtime.wrapAlways(e, recursive: true)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.dynamic),
          ]),
        );
      case 'addStream':
        return $Closure(__addStream.func, this);

      case 'close':
        return $Closure(__close.func, this);

      case 'add':
        return $Closure(__add.func, this);

      case 'addError':
        return $Closure(__addError.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __addStream = $Function(_addStream);
  static $Value? _addStream(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamSink;
    final result = self.$value.addStream(
      (() {
        final streamPayloadType =
            runtime.runtimeTypeArgumentAt(self.$getRuntimeType(runtime), 0) ??
            runtime.lookupType(CoreTypes.dynamic);
        return TypedInterop.stream((r as $Value?), runtime, exportErrors: true)
            .map(
              (value) => TypedInterop.exportStreamPayload<dynamic>(
                value,
                runtime,
                streamPayloadType,
                (payload) =>
                    TypedInterop.exportExternal(payload, runtime: runtime)
                        as dynamic,
              ),
            )
            .cast<dynamic>();
      })(),
    );
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __close = $Function(_close);
  static $Value? _close(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamSink;
    final result = self.$value.close();
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __add = $Function(_add);
  static $Value? _add(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamSink;
    self.$value.add(
      TypedInterop.exportExternal((r as $Value?), runtime: runtime) as dynamic,
    );
    return null;
  }

  static const $Function __addError = $Function(_addError);
  static $Value? _addError(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamSink;
    self.$value.addError(
      TypedInterop.exportExternal((r as $Value?), runtime: runtime) as Object,
      (s is $Value ? s : null)?.$value,
    );
    return null;
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}
