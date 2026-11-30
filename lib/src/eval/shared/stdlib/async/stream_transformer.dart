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

import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';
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

import './event_sink.dart';
import '../core/stack_trace.dart';

/// dart_eval wrapper binding for [StreamTransformer]
class $StreamTransformer<S, T> implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'dart:async',
      'StreamTransformer.',
      $StreamTransformer.$new,
    );

    runtime.registerBridgeFuncRegisters(
      'dart:async',
      'StreamTransformer.fromHandlers',
      $StreamTransformer.$fromHandlers,
    );

    runtime.registerBridgeFuncRegisters(
      'dart:async',
      'StreamTransformer.fromBind',
      $StreamTransformer.$fromBind,
    );

    runtime.registerBridgeFuncRegisters(
      'dart:async',
      'StreamTransformer.castFrom',
      $StreamTransformer.$castFrom,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$StreamTransformer]
  static const $spec = BridgeTypeSpec('dart:async', 'StreamTransformer');

  /// Compile-time type declaration of [$StreamTransformer]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$StreamTransformer]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      isAbstract: true,
      generics: {'S': BridgeGenericParam(), 'T': BridgeGenericParam()},
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'onListen',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(AsyncTypes.streamSubscription, [
                        BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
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
                      BridgeParameter(
                        'cancelOnError',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
        isFactory: true,
      ),
      'fromHandlers': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          namedParams: [
            BridgeParameter(
              'handleData',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'data',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                        false,
                      ),
                      BridgeParameter(
                        'sink',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(AsyncTypes.eventSink, [
                            BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                          ]),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'handleError',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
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
                        ),
                        false,
                      ),
                      BridgeParameter(
                        'sink',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(AsyncTypes.eventSink, [
                            BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                          ]),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'handleDone',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'sink',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(AsyncTypes.eventSink, [
                            BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                          ]),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
        isFactory: true,
      ),
      'fromBind': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'bind',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
                        BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
                      ]),
                    ),
                    params: [
                      BridgeParameter(
                        '',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
                            BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                          ]),
                        ),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
        ),
        isFactory: true,
      ),
    },
    methods: {
      'castFrom': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(AsyncTypes.streamTransformer, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('TS')),
              BridgeTypeAnnotation(BridgeTypeRef.ref('TT')),
            ]),
          ),
          generics: {
            'SS': BridgeGenericParam(),
            'ST': BridgeGenericParam(),
            'TS': BridgeGenericParam(),
            'TT': BridgeGenericParam(),
          },
          params: [
            BridgeParameter(
              'source',
              BridgeTypeAnnotation(
                BridgeTypeRef(AsyncTypes.streamTransformer, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('SS')),
                  BridgeTypeAnnotation(BridgeTypeRef.ref('ST')),
                ]),
              ),
              false,
            ),
          ],
        ),
        isStatic: true,
      ),
      'bind': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T')),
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
      'cast': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(AsyncTypes.streamTransformer, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('RS')),
              BridgeTypeAnnotation(BridgeTypeRef.ref('RT')),
            ]),
          ),
          generics: {'RS': BridgeGenericParam(), 'RT': BridgeGenericParam()},
        ),
        isAbstract: true,
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [StreamTransformer.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return $StreamTransformer.wrap(
      StreamTransformer(
        (() {
          final _callbackType0 = runtime.internParameterizedType(
            BridgeTypeSpec('dart:core', 'Stream'),
            [
              runtime.runtimeTypeArgumentAt(
                    (runtime.bridgeConstructorTypeId ??
                        runtime.lookupType(AsyncTypes.streamTransformer)),
                    0,
                  ) ??
                  runtime.lookupType(CoreTypes.dynamic),
            ],
          );
          final _callbackType1 = runtime.lookupType(CoreTypes.bool);
          return runtime.cachedCallback(
            (r as $Value?)! as EvalCallable,
            "StreamSubscription<T> Function(Stream<S>, bool);export=false"
            ";types=$_callbackType0,$_callbackType1",
            (_callable) => (Stream<dynamic> stream, bool cancelOnError) {
              return _callable
                      .call(
                        runtime,
                        null,
                        TypedInterop.annotateBridgeType(
                          $Stream.wrap(
                            stream.map(
                              (e) => runtime.wrapAlways(e, recursive: true),
                            ),
                          ),
                          runtime,
                          _callbackType0,
                        ),
                        $bool(cancelOnError),
                        2,
                      )
                      ?.$value
                  as StreamSubscription<dynamic>;
            },
          );
        })(),
      ),
    );
  }

  /// Wrapper for the [StreamTransformer.fromHandlers] constructor
  static $Value? $fromHandlers(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return $StreamTransformer.wrap(
      StreamTransformer.fromHandlers(
        handleData:
            (r is $Value ? r : null) == null ||
                (r is $Value ? r : null) is $null
            ? null
            : (() {
                final _callbackType0 =
                    runtime.runtimeTypeArgumentAt(
                      (runtime.bridgeConstructorTypeId ??
                          runtime.lookupType(AsyncTypes.streamTransformer)),
                      0,
                    ) ??
                    runtime.lookupType(CoreTypes.dynamic);
                final _callbackType1 = runtime.internParameterizedType(
                  AsyncTypes.eventSink,
                  [
                    runtime.runtimeTypeArgumentAt(
                          (runtime.bridgeConstructorTypeId ??
                              runtime.lookupType(AsyncTypes.streamTransformer)),
                          1,
                        ) ??
                        runtime.lookupType(CoreTypes.dynamic),
                  ],
                );
                return runtime.cachedCallback(
                  (r is $Value ? r : null)! as EvalCallable,
                  "void Function(S, EventSink<T>);export=false"
                  ";types=$_callbackType0,$_callbackType1",
                  (_callable) => (dynamic data, EventSink<dynamic> sink) {
                    _callable.call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        data,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      TypedInterop.annotateBridgeType(
                        $EventSink.wrap(sink),
                        runtime,
                        _callbackType1,
                      ),
                      2,
                    );
                  },
                );
              })(),
        handleError:
            (s is $Value ? s : null) == null ||
                (s is $Value ? s : null) is $null
            ? null
            : (() {
                final _callbackType0 = runtime.lookupType(CoreTypes.object);
                final _callbackType1 = runtime.lookupType(CoreTypes.stackTrace);
                final _callbackType2 = runtime.internParameterizedType(
                  AsyncTypes.eventSink,
                  [
                    runtime.runtimeTypeArgumentAt(
                          (runtime.bridgeConstructorTypeId ??
                              runtime.lookupType(AsyncTypes.streamTransformer)),
                          1,
                        ) ??
                        runtime.lookupType(CoreTypes.dynamic),
                  ],
                );
                return runtime.cachedCallback(
                  (s is $Value ? s : null)! as EvalCallable,
                  "void Function(Object, StackTrace, EventSink<T>);export=false"
                  ";types=$_callbackType0,$_callbackType1,$_callbackType2",
                  (_callable) =>
                      (
                        Object error,
                        StackTrace stackTrace,
                        EventSink<dynamic> sink,
                      ) {
                        _callable.call(
                          runtime,
                          null,
                          TypedInterop.annotateBridgeType(
                            $Object(error),
                            runtime,
                            _callbackType0,
                          ),
                          TypedInterop.annotateBridgeType(
                            $StackTrace.wrap(stackTrace),
                            runtime,
                            _callbackType1,
                          ),
                          [
                            TypedInterop.annotateBridgeType(
                              $EventSink.wrap(sink),
                              runtime,
                              _callbackType2,
                            ),
                          ],
                        );
                      },
                );
              })(),
        handleDone:
            (c is $Value ? c : null) == null ||
                (c is $Value ? c : null) is $null
            ? null
            : (() {
                final _callbackType0 = runtime.internParameterizedType(
                  AsyncTypes.eventSink,
                  [
                    runtime.runtimeTypeArgumentAt(
                          (runtime.bridgeConstructorTypeId ??
                              runtime.lookupType(AsyncTypes.streamTransformer)),
                          1,
                        ) ??
                        runtime.lookupType(CoreTypes.dynamic),
                  ],
                );
                return runtime.cachedCallback(
                  (c is $Value ? c : null)! as EvalCallable,
                  "void Function(EventSink<T>);export=false"
                  ";types=$_callbackType0",
                  (_callable) => (EventSink<dynamic> sink) {
                    _callable.call(
                      runtime,
                      null,
                      TypedInterop.annotateBridgeType(
                        $EventSink.wrap(sink),
                        runtime,
                        _callbackType0,
                      ),
                      null,
                      1,
                    );
                  },
                );
              })(),
      ),
    );
  }

  /// Wrapper for the [StreamTransformer.fromBind] constructor
  static $Value? $fromBind(Runtime runtime, Object? r, Object? s, Object? c) {
    return $StreamTransformer.wrap(
      StreamTransformer.fromBind(
        (() {
          final _callbackType0 = runtime.internParameterizedType(
            BridgeTypeSpec('dart:core', 'Stream'),
            [
              runtime.runtimeTypeArgumentAt(
                    (runtime.bridgeConstructorTypeId ??
                        runtime.lookupType(AsyncTypes.streamTransformer)),
                    0,
                  ) ??
                  runtime.lookupType(CoreTypes.dynamic),
            ],
          );
          return runtime.cachedCallback(
            (r as $Value?)! as EvalCallable,
            "Stream<T> Function(Stream<S>);export=false"
            ";types=$_callbackType0",
            (_callable) => (Stream<dynamic> arg0) {
              return _callable
                      .call(
                        runtime,
                        null,
                        TypedInterop.annotateBridgeType(
                          $Stream.wrap(
                            arg0.map(
                              (e) => runtime.wrapAlways(e, recursive: true),
                            ),
                          ),
                          runtime,
                          _callbackType0,
                        ),
                        null,
                        1,
                      )
                      ?.$value
                  as Stream<dynamic>;
            },
          );
        })(),
      ),
    );
  }

  /// Wrapper for the [StreamTransformer.castFrom] method
  static $Value? $castFrom(Runtime runtime, Object? r, Object? s, Object? c) {
    final value = StreamTransformer.castFrom((r as $Value?)!.$value);
    return $StreamTransformer.wrap(value);
  }

  final $Instance _superclass;

  @override
  final StreamTransformer<S, T> $value;

  @override
  StreamTransformer<S, T> get $reified => $value;

  /// Wrap a [StreamTransformer] in a [$StreamTransformer]
  $StreamTransformer.wrap(this.$value) : _superclass = $Object($value);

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
      case 'bind':
        return $Closure(__bind.func, this);

      case 'cast':
        return $Closure(__cast.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __bind = $Function(_bind);
  static $Value? _bind(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamTransformer;
    final result = self.$value.bind(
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
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.runtimeTypeArgumentAt(self.$getRuntimeType(runtime), 1) ??
            runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __cast = $Function(_cast);
  static $Value? _cast(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $StreamTransformer;
    final result = self.$value.cast();
    return $StreamTransformer.wrap(result);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}
