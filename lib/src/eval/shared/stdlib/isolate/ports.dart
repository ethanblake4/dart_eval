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

import 'dart:isolate';

import 'package:dart_eval/stdlib/core.dart'
    hide
        $Isolate,
        $RawReceivePort,
        $SendPort,
        $ReceivePort,
        $Capability,
        $RemoteError,
        $TransferableTypedData;

import './isolate.dart';

import 'dart:async';

import 'package:dart_eval/stdlib/async.dart'
    hide
        $Isolate,
        $RawReceivePort,
        $SendPort,
        $ReceivePort,
        $Capability,
        $RemoteError,
        $TransferableTypedData;
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';

import '../async/stream_subscription.dart';
import '../async/event_sink.dart';
import 'isolate_hooks.dart' as hooks;

/// dart_eval wrapper binding for [RawReceivePort]
class $RawReceivePort implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'dart:isolate',
      'RawReceivePort.',
      $RawReceivePort.$new,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$RawReceivePort]
  static const $spec = BridgeTypeSpec('dart:isolate', 'RawReceivePort');

  /// Compile-time type declaration of [$RawReceivePort]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$RawReceivePort]
  static const $declaration = BridgeClassDef(
    BridgeClassType($type, isAbstract: true),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'handler',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'debugName',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
              true,
              defaultValueSource: "''",
            ),
          ],
        ),
        isFactory: true,
      ),
    },
    methods: {
      'close': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
        ),
        isAbstract: true,
      ),
    },
    getters: {
      'sendPort': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(IsolateTypes.sendPort)),
        ),
        isAbstract: true,
      ),
    },
    setters: {
      'handler': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'newHandler',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              false,
            ),
          ],
        ),
        isAbstract: true,
      ),
    },
    fields: {
      'keepIsolateAlive': BridgeFieldDef(
        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [RawReceivePort.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return hooks.guestRawReceivePort(runtime, null, [
      r as $Value?,
      s as $Value?,
    ]);
  }

  final $Instance _superclass;

  @override
  final RawReceivePort $value;

  @override
  RawReceivePort get $reified => $value;

  /// Wrap a [RawReceivePort] in a [$RawReceivePort]
  $RawReceivePort.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'sendPort':
        final _sendPort = $value.sendPort;
        return $SendPort.wrap(_sendPort);
      case 'keepIsolateAlive':
        final _keepIsolateAlive = $value.keepIsolateAlive;
        return $bool(_keepIsolateAlive);
      case 'close':
        return $Closure(__close.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __close = $Function(_close);
  static $Value? _close(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $RawReceivePort;
    self.$value.close();
    return null;
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    switch (identifier) {
      case 'handler':
        hooks.guestRawReceivePortHandler(runtime, this, value);
        return;
      case 'keepIsolateAlive':
        $value.keepIsolateAlive = value.$reified;
        return;
    }
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [SendPort]
class $SendPort implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {}

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$SendPort]
  static const $spec = BridgeTypeSpec('dart:isolate', 'SendPort');

  /// Compile-time type declaration of [$SendPort]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$SendPort]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $implements: [BridgeTypeRef(IsolateTypes.capability)],
      isAbstract: true,
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(returns: BridgeTypeAnnotation($type)),
      ),
    },
    methods: {
      'send': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter(
              'message',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              false,
            ),
          ],
        ),
        isAbstract: true,
      ),
    },
    bridge: false,
    wrap: true,
  );

  final $Instance _superclass;

  @override
  final SendPort $value;

  @override
  SendPort get $reified => $value;

  /// Wrap a [SendPort] in a [$SendPort]
  $SendPort.wrap(this.$value) : _superclass = $Capability.wrap($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'send':
        return $Closure(__send.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __send = $Function(_send);
  static $Value? _send(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return hooks.guestSendPortSend(runtime, target, r, s, c);
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}

/// dart_eval wrapper binding for [ReceivePort]
class $ReceivePort implements $Instance {
  /// Configure this class for use in a [Runtime]
  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      'dart:isolate',
      'ReceivePort.',
      $ReceivePort.$new,
    );

    runtime.registerBridgeFuncRegisters(
      'dart:isolate',
      'ReceivePort.fromRawReceivePort',
      $ReceivePort.$fromRawReceivePort,
    );
  }

  /// Configure this class for use during compilation
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  /// Compile-time type specification of [$ReceivePort]
  static const $spec = BridgeTypeSpec('dart:isolate', 'ReceivePort');

  /// Compile-time type declaration of [$ReceivePort]
  static const $type = BridgeTypeRef($spec);

  /// Compile-time class declaration of [$ReceivePort]
  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $implements: [
        BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
          BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
        ]),
      ],
      isAbstract: true,
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'debugName',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
              true,
              defaultValueSource: "''",
            ),
          ],
        ),
        isFactory: true,
      ),
      'fromRawReceivePort': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'rawPort',
              BridgeTypeAnnotation(BridgeTypeRef(IsolateTypes.rawReceivePort)),
              false,
            ),
          ],
        ),
        isFactory: true,
      ),
    },
    methods: {
      'asBroadcastStream': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          namedParams: [
            BridgeParameter(
              'onListen',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'subscription',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(AsyncTypes.streamSubscription, [
                            BridgeTypeAnnotation(
                              BridgeTypeRef(CoreTypes.dynamic),
                            ),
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
              'onCancel',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'subscription',
                        BridgeTypeAnnotation(
                          BridgeTypeRef(AsyncTypes.streamSubscription, [
                            BridgeTypeAnnotation(
                              BridgeTypeRef(CoreTypes.dynamic),
                            ),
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
      ),
      'listen': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(AsyncTypes.streamSubscription, [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'onData',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'message',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: true,
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'onError',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'onDone',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'cancelOnError',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
        isAbstract: true,
      ),
      'where': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'event',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'map': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
            ]),
          ),
          generics: {'S': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'convert',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                    params: [
                      BridgeParameter(
                        'event',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'asyncMap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
            ]),
          ),
          generics: {'E': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'convert',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(AsyncTypes.futureOr, [
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
                      ]),
                    ),
                    params: [
                      BridgeParameter(
                        'event',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'asyncExpand': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
            ]),
          ),
          generics: {'E': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'convert',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
                      ]),
                      nullable: true,
                    ),
                    params: [
                      BridgeParameter(
                        'event',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'handleError': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'onError',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.object)),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'error',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'expand': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
            ]),
          ),
          generics: {'S': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'convert',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.iterable, [
                        BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                      ]),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'pipe': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'streamConsumer',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object, [
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                ]),
              ),
              false,
            ),
          ],
        ),
      ),
      'transform': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
            ]),
          ),
          generics: {'S': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'streamTransformer',
              BridgeTypeAnnotation(
                BridgeTypeRef(AsyncTypes.streamTransformer, [
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                  BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                ]),
              ),
              false,
            ),
          ],
        ),
      ),
      'reduce': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'combine',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.dynamic),
                    ),
                    params: [
                      BridgeParameter(
                        'previous',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'fold': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
            ]),
          ),
          generics: {'S': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'initialValue',
              BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
              false,
            ),
            BridgeParameter(
              'combine',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                    params: [
                      BridgeParameter(
                        'previous',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('S')),
                        false,
                      ),
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'join': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
            ]),
          ),
          params: [
            BridgeParameter(
              'separator',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
              true,
              defaultValueSource: "\"\"",
            ),
          ],
        ),
      ),
      'contains': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
            ]),
          ),
          params: [
            BridgeParameter(
              'needle',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              false,
            ),
          ],
        ),
      ),
      'forEach': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
            ]),
          ),
          params: [
            BridgeParameter(
              'action',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.voidType),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'every': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'any': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'cast': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('R')),
            ]),
          ),
          generics: {'R': BridgeGenericParam()},
        ),
      ),
      'toList': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                ]),
              ),
            ]),
          ),
        ),
      ),
      'toSet': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.set, [
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                ]),
              ),
            ]),
          ),
        ),
      ),
      'drain': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
            ]),
          ),
          generics: {'E': BridgeGenericParam()},
          params: [
            BridgeParameter(
              'futureValue',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E'), nullable: true),
              true,
            ),
          ],
        ),
      ),
      'take': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'count',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
              false,
            ),
          ],
        ),
      ),
      'takeWhile': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'skip': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'count',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
              false,
            ),
          ],
        ),
      ),
      'skipWhile': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'distinct': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'equals',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'previous',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                      BridgeParameter(
                        'next',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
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
      ),
      'firstWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.dynamic),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'lastWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.dynamic),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'singleWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
                        false,
                      ),
                    ],
                  ),
                ),
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.dynamic),
                    ),
                  ),
                ),
                nullable: true,
              ),
              true,
            ),
          ],
        ),
      ),
      'elementAt': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'index',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
              false,
            ),
          ],
        ),
      ),
      'timeout': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Stream'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
          params: [
            BridgeParameter(
              'timeLimit',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.duration)),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'onTimeout',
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
                            BridgeTypeAnnotation(
                              BridgeTypeRef(CoreTypes.dynamic),
                            ),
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
      ),
      'close': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
        ),
        isAbstract: true,
      ),
    },
    getters: {
      'isBroadcast': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
        ),
      ),
      'length': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
            ]),
          ),
        ),
      ),
      'isEmpty': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
            ]),
          ),
        ),
      ),
      'first': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
        ),
      ),
      'last': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
        ),
      ),
      'single': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(BridgeTypeSpec('dart:core', 'Future'), [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
            ]),
          ),
        ),
      ),
      'sendPort': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(IsolateTypes.sendPort)),
        ),
        isAbstract: true,
      ),
    },
    bridge: false,
    wrap: true,
  );

  /// Wrapper for the [ReceivePort.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return hooks.guestReceivePort(runtime, null, [r as $Value?]);
  }

  /// Wrapper for the [ReceivePort.fromRawReceivePort] constructor
  static $Value? $fromRawReceivePort(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return hooks.guestReceivePortFromRaw(runtime, null, [r as $Value?]);
  }

  final $Instance _superclass;

  @override
  final ReceivePort $value;

  @override
  ReceivePort get $reified => $value;

  /// Wrap a [ReceivePort] in a [$ReceivePort]
  $ReceivePort.wrap(this.$value) : _superclass = $Object($value);

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($spec);

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'isBroadcast':
        final _isBroadcast = $value.isBroadcast;
        return $bool(_isBroadcast);
      case 'length':
        final _length = $value.length;
        return $Future.wrap(
          _length.then((e) => $int(e)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.int),
          ]),
        );
      case 'isEmpty':
        final _isEmpty = $value.isEmpty;
        return $Future.wrap(
          _isEmpty.then((e) => $bool(e)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.bool),
          ]),
        );
      case 'first':
        final _first = $value.first;
        return $Future.wrap(
          _first.then((e) => runtime.wrapAlways(e, recursive: true)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.dynamic),
          ]),
        );
      case 'last':
        final _last = $value.last;
        return $Future.wrap(
          _last.then((e) => runtime.wrapAlways(e, recursive: true)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.dynamic),
          ]),
        );
      case 'single':
        final _single = $value.single;
        return $Future.wrap(
          _single.then((e) => runtime.wrapAlways(e, recursive: true)),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
            runtime.lookupType(CoreTypes.dynamic),
          ]),
        );
      case 'sendPort':
        final _sendPort = $value.sendPort;
        return $SendPort.wrap(_sendPort);
      case 'asBroadcastStream':
        return $Closure(__asBroadcastStream.func, this);

      case 'listen':
        return $Closure(__listen.func, this);

      case 'where':
        return $Closure(__where.func, this);

      case 'map':
        return $Closure(__map.func, this);

      case 'asyncMap':
        return $Closure(__asyncMap.func, this);

      case 'asyncExpand':
        return $Closure(__asyncExpand.func, this);

      case 'handleError':
        return $Closure(__handleError.func, this);

      case 'expand':
        return $Closure(__expand.func, this);

      case 'pipe':
        return $Closure(__pipe.func, this);

      case 'transform':
        return $Closure(__transform.func, this);

      case 'reduce':
        return $Closure(__reduce.func, this);

      case 'fold':
        return $Closure(__fold.func, this);

      case 'join':
        return $Closure(__join.func, this);

      case 'contains':
        return $Closure(__contains.func, this);

      case 'forEach':
        return $Closure(__forEach.func, this);

      case 'every':
        return $Closure(__every.func, this);

      case 'any':
        return $Closure(__any.func, this);

      case 'cast':
        return $Closure(__cast.func, this);

      case 'toList':
        return $Closure(__toList.func, this);

      case 'toSet':
        return $Closure(__toSet.func, this);

      case 'drain':
        return $Closure(__drain.func, this);

      case 'take':
        return $Closure(__take.func, this);

      case 'takeWhile':
        return $Closure(__takeWhile.func, this);

      case 'skip':
        return $Closure(__skip.func, this);

      case 'skipWhile':
        return $Closure(__skipWhile.func, this);

      case 'distinct':
        return $Closure(__distinct.func, this);

      case 'firstWhere':
        return $Closure(__firstWhere.func, this);

      case 'lastWhere':
        return $Closure(__lastWhere.func, this);

      case 'singleWhere':
        return $Closure(__singleWhere.func, this);

      case 'elementAt':
        return $Closure(__elementAt.func, this);

      case 'timeout':
        return $Closure(__timeout.func, this);

      case 'close':
        return $Closure(__close.func, this);
    }
    return _superclass.$getProperty(runtime, identifier);
  }

  static const $Function __asBroadcastStream = $Function(_asBroadcastStream);
  static $Value? _asBroadcastStream(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.asBroadcastStream(
      onListen:
          (r is $Value ? r : null) == null || (r is $Value ? r : null) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.internParameterizedType(
                AsyncTypes.streamSubscription,
                [runtime.lookupType(CoreTypes.dynamic)],
              );
              return runtime.cachedCallback(
                (r is $Value ? r : null)! as EvalCallable,
                "void Function(StreamSubscription<dynamic>);export=false"
                ";types=$_callbackType0",
                (_callable) => (StreamSubscription<dynamic> subscription) {
                  _callable.call(
                    runtime,
                    null,
                    TypedInterop.annotateBridgeType(
                      $StreamSubscription.wrap(subscription),
                      runtime,
                      _callbackType0,
                    ),
                    null,
                    1,
                  );
                },
              );
            })(),
      onCancel:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.internParameterizedType(
                AsyncTypes.streamSubscription,
                [runtime.lookupType(CoreTypes.dynamic)],
              );
              return runtime.cachedCallback(
                (s is $Value ? s : null)! as EvalCallable,
                "void Function(StreamSubscription<dynamic>);export=false"
                ";types=$_callbackType0",
                (_callable) => (StreamSubscription<dynamic> subscription) {
                  _callable.call(
                    runtime,
                    null,
                    TypedInterop.annotateBridgeType(
                      $StreamSubscription.wrap(subscription),
                      runtime,
                      _callbackType0,
                    ),
                    null,
                    1,
                  );
                },
              );
            })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __listen = $Function(_listen);
  static $Value? _listen(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.listen(
      (r as $Value?) == null || (r as $Value?) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
              return runtime.cachedCallback(
                (r as $Value?)! as EvalCallable,
                "void Function(dynamic);export=false"
                ";types=$_callbackType0",
                (_callable) => (dynamic message) {
                  _callable.call(
                    runtime,
                    null,
                    TypedInterop.boxExternal(
                      message,
                      runtime: runtime,
                      runtimeTypeId: _callbackType0,
                    ),
                    null,
                    1,
                  );
                },
              );
            })(),
      onError:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : runtime.cachedCallback(
              (s is $Value ? s : null)! as EvalCallable,
              "Function;export=false",
              (_callable) => (a0, [a1, a2]) {
                final _a0 = runtime.wrapAlways(a0);
                _callable.call(
                  runtime,
                  null,
                  _a0,
                  a1 != null ? runtime.wrapAlways(a1) : null,
                  a2 != null
                      ? [runtime.wrapAlways(a2)]
                      : a1 != null
                      ? 2
                      : 1,
                );
              },
            ),
      onDone:
          (c is List && (c as List).length > 0
                      ? (c as List)[0] as $Value?
                      : null) ==
                  null ||
              (c is List && (c as List).length > 0
                      ? (c as List)[0] as $Value?
                      : null)
                  is $null
          ? null
          : runtime.cachedCallback(
              (c is List && (c as List).length > 0
                      ? (c as List)[0] as $Value?
                      : null)!
                  as EvalCallable,
              "void Function();export=false",
              (_callable) => () {
                _callable.call(runtime, null, null, null, 0);
              },
            ),
      cancelOnError:
          (c is List && (c as List).length > 1
                  ? (c as List)[1] as $Value?
                  : null)
              ?.$value,
    );
    return $StreamSubscription.wrap(result);
  }

  static const $Function __where = $Function(_where);
  static $Value? _where(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.where(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic event) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        event,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __map = $Function(_map);
  static $Value? _map(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.map(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "S Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic event) {
            return TypedInterop.exportExternal(
                  _callable.call(
                    runtime,
                    null,
                    TypedInterop.boxExternal(
                      event,
                      runtime: runtime,
                      runtimeTypeId: _callbackType0,
                    ),
                    null,
                    1,
                  ),
                  runtime: runtime,
                )
                as dynamic;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __asyncMap = $Function(_asyncMap);
  static $Value? _asyncMap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.asyncMap(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "FutureOr<E> Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic event) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        event,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as FutureOr<dynamic>;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __asyncExpand = $Function(_asyncExpand);
  static $Value? _asyncExpand(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.asyncExpand(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "Stream<E>? Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic event) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        event,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as Stream<dynamic>?;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __handleError = $Function(_handleError);
  static $Value? _handleError(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.handleError(
      runtime.cachedCallback(
        (r as $Value?)! as EvalCallable,
        "Function;export=false",
        (_callable) => (a0, [a1, a2]) {
          final _a0 = runtime.wrapAlways(a0);
          _callable.call(
            runtime,
            null,
            _a0,
            a1 != null ? runtime.wrapAlways(a1) : null,
            a2 != null
                ? [runtime.wrapAlways(a2)]
                : a1 != null
                ? 2
                : 1,
          );
        },
      ),
      test:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
              return runtime.cachedCallback(
                (s is $Value ? s : null)! as EvalCallable,
                "bool Function(dynamic);export=false"
                ";types=$_callbackType0",
                (_callable) => (dynamic error) {
                  return _callable
                          .call(
                            runtime,
                            null,
                            TypedInterop.boxExternal(
                              error,
                              runtime: runtime,
                              runtimeTypeId: _callbackType0,
                            ),
                            null,
                            1,
                          )
                          ?.$value
                      as bool;
                },
              );
            })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __expand = $Function(_expand);
  static $Value? _expand(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.expand(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "Iterable<S> Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as Iterable<dynamic>;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __pipe = $Function(_pipe);
  static $Value? _pipe(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.pipe((r as $Value?)!.$value);
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __transform = $Function(_transform);
  static $Value? _transform(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.transform((r as $Value?)!.$value);
    return $Stream.wrap(
      result.map(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __reduce = $Function(_reduce);
  static $Value? _reduce(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.reduce(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        final _callbackType1 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "dynamic Function(dynamic, dynamic);export=false"
          ";types=$_callbackType0,$_callbackType1",
          (_callable) => (dynamic previous, dynamic element) {
            return TypedInterop.exportExternal(
                  _callable.call(
                    runtime,
                    null,
                    TypedInterop.boxExternal(
                      previous,
                      runtime: runtime,
                      runtimeTypeId: _callbackType0,
                    ),
                    TypedInterop.boxExternal(
                      element,
                      runtime: runtime,
                      runtimeTypeId: _callbackType1,
                    ),
                    2,
                  ),
                  runtime: runtime,
                )
                as dynamic;
          },
        );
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

  static const $Function __fold = $Function(_fold);
  static $Value? _fold(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.fold(
      TypedInterop.exportExternal((r as $Value?), runtime: runtime) as dynamic,
      (() {
        final _callbackType1 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (s as $Value?)! as EvalCallable,
          "S Function(S, dynamic);export=false"
          ";types=$_callbackType1",
          (_callable) => (dynamic previous, dynamic element) {
            return TypedInterop.exportExternal(
                  _callable.call(
                    runtime,
                    null,
                    runtime.wrapAlways(previous, recursive: true),
                    TypedInterop.boxExternal(
                      element,
                      runtime: runtime,
                      runtimeTypeId: _callbackType1,
                    ),
                    2,
                  ),
                  runtime: runtime,
                )
                as dynamic;
          },
        );
      })(),
    );
    return $Future.wrap(
      result.then(
        (e) => (e is List || e is Map || e is Set
            ? TypedInterop.boxExternal(e, runtime: runtime)!
            : runtime.wrapAlways(e)),
      ),
    );
  }

  static const $Function __join = $Function(_join);
  static $Value? _join(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.join(
      (r is $Value ? r : null) == null ? "" : (r as $String).$value,
    );
    return $Future.wrap(
      result.then((e) => $String(e)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.string),
      ]),
    );
  }

  static const $Function __contains = $Function(_contains);
  static $Value? _contains(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.contains(
      TypedInterop.exportExternal((r as $Value?), runtime: runtime) as Object?,
    );
    return $Future.wrap(
      result.then((e) => $bool(e)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.bool),
      ]),
    );
  }

  static const $Function __forEach = $Function(_forEach);
  static $Value? _forEach(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.forEach(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "void Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            _callable.call(
              runtime,
              null,
              TypedInterop.boxExternal(
                element,
                runtime: runtime,
                runtimeTypeId: _callbackType0,
              ),
              null,
              1,
            );
          },
        );
      })(),
    );
    return $Future.wrap(
      (result as Future<dynamic>).then(
        (e) => runtime.wrapAlways(e, recursive: true),
      ),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.voidType),
      ]),
    );
  }

  static const $Function __every = $Function(_every);
  static $Value? _every(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.every(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
    );
    return $Future.wrap(
      result.then((e) => $bool(e)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.bool),
      ]),
    );
  }

  static const $Function __any = $Function(_any);
  static $Value? _any(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.any(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
    );
    return $Future.wrap(
      result.then((e) => $bool(e)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.bool),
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
    final self = target! as $ReceivePort;
    final result = self.$value.cast();
    return (() {
      final bridgeTypeArguments = runtime.bridgeCallTypeArguments;
      return $Stream.wrap(
        result.map(
          (e) => (e is List || e is Map || e is Set
              ? TypedInterop.boxExternal(e, runtime: runtime)!
              : runtime.wrapAlways(e)),
        ),
        runtime: runtime,
        runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
          (bridgeTypeArguments.length > 0
              ? bridgeTypeArguments[0]
              : runtime.lookupType(CoreTypes.dynamic)),
        ]),
      );
    })();
  }

  static const $Function __toList = $Function(_toList);
  static $Value? _toList(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.toList();
    return $Future.wrap(
      result.then(
        (e) => $List.view(
          e,
          (e) => runtime.wrapAlways(e, recursive: true),
          runtime: runtime,
          runtimeTypeId: runtime.internParameterizedType(CoreTypes.list, [
            runtime.lookupType(CoreTypes.dynamic),
          ]),
        ),
      ),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.internParameterizedType(CoreTypes.list, [
          runtime.lookupType(CoreTypes.dynamic),
        ]),
      ]),
    );
  }

  static const $Function __toSet = $Function(_toSet);
  static $Value? _toSet(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.toSet();
    return $Future.wrap(
      result.then(
        (e) => $Set.wrap(
          (e).map((e) => runtime.wrapAlways(e, recursive: true)).toSet(),
        ),
      ),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.internParameterizedType(CoreTypes.set, [
          runtime.lookupType(CoreTypes.dynamic),
        ]),
      ]),
    );
  }

  static const $Function __drain = $Function(_drain);
  static $Value? _drain(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.drain(
      TypedInterop.exportExternal((r is $Value ? r : null), runtime: runtime)
          as dynamic,
    );
    return (() {
      final bridgeTypeArguments = runtime.bridgeCallTypeArguments;
      return $Future.wrap(
        result.then(
          (e) => (e is List || e is Map || e is Set
              ? TypedInterop.boxExternal(e, runtime: runtime)!
              : runtime.wrapAlways(e)),
        ),
        runtime: runtime,
        runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
          (bridgeTypeArguments.length > 0
              ? bridgeTypeArguments[0]
              : runtime.lookupType(CoreTypes.dynamic)),
        ]),
      );
    })();
  }

  static const $Function __take = $Function(_take);
  static $Value? _take(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.take((r as $int).$value);
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __takeWhile = $Function(_takeWhile);
  static $Value? _takeWhile(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.takeWhile(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __skip = $Function(_skip);
  static $Value? _skip(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.skip((r as $int).$value);
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __skipWhile = $Function(_skipWhile);
  static $Value? _skipWhile(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.skipWhile(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __distinct = $Function(_distinct);
  static $Value? _distinct(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.distinct(
      (r is $Value ? r : null) == null || (r is $Value ? r : null) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
              final _callbackType1 = runtime.lookupType(CoreTypes.dynamic);
              return runtime.cachedCallback(
                (r is $Value ? r : null)! as EvalCallable,
                "bool Function(dynamic, dynamic);export=false"
                ";types=$_callbackType0,$_callbackType1",
                (_callable) => (dynamic previous, dynamic next) {
                  return _callable
                          .call(
                            runtime,
                            null,
                            TypedInterop.boxExternal(
                              previous,
                              runtime: runtime,
                              runtimeTypeId: _callbackType0,
                            ),
                            TypedInterop.boxExternal(
                              next,
                              runtime: runtime,
                              runtimeTypeId: _callbackType1,
                            ),
                            2,
                          )
                          ?.$value
                      as bool;
                },
              );
            })(),
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __firstWhere = $Function(_firstWhere);
  static $Value? _firstWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.firstWhere(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
      orElse:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : runtime.cachedCallback(
              (s is $Value ? s : null)! as EvalCallable,
              "dynamic Function();export=false",
              (_callable) => () {
                return TypedInterop.exportExternal(
                      _callable.call(runtime, null, null, null, 0),
                      runtime: runtime,
                    )
                    as dynamic;
              },
            ),
    );
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __lastWhere = $Function(_lastWhere);
  static $Value? _lastWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.lastWhere(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
      orElse:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : runtime.cachedCallback(
              (s is $Value ? s : null)! as EvalCallable,
              "dynamic Function();export=false",
              (_callable) => () {
                return TypedInterop.exportExternal(
                      _callable.call(runtime, null, null, null, 0),
                      runtime: runtime,
                    )
                    as dynamic;
              },
            ),
    );
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __singleWhere = $Function(_singleWhere);
  static $Value? _singleWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.singleWhere(
      (() {
        final _callbackType0 = runtime.lookupType(CoreTypes.dynamic);
        return runtime.cachedCallback(
          (r as $Value?)! as EvalCallable,
          "bool Function(dynamic);export=false"
          ";types=$_callbackType0",
          (_callable) => (dynamic element) {
            return _callable
                    .call(
                      runtime,
                      null,
                      TypedInterop.boxExternal(
                        element,
                        runtime: runtime,
                        runtimeTypeId: _callbackType0,
                      ),
                      null,
                      1,
                    )
                    ?.$value
                as bool;
          },
        );
      })(),
      orElse:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : runtime.cachedCallback(
              (s is $Value ? s : null)! as EvalCallable,
              "dynamic Function();export=false",
              (_callable) => () {
                return TypedInterop.exportExternal(
                      _callable.call(runtime, null, null, null, 0),
                      runtime: runtime,
                    )
                    as dynamic;
              },
            ),
    );
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __elementAt = $Function(_elementAt);
  static $Value? _elementAt(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.elementAt((r as $int).$value);
    return $Future.wrap(
      result.then((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.future, [
        runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static const $Function __timeout = $Function(_timeout);
  static $Value? _timeout(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final self = target! as $ReceivePort;
    final result = self.$value.timeout(
      (r as $Value?)!.$value,
      onTimeout:
          (s is $Value ? s : null) == null || (s is $Value ? s : null) is $null
          ? null
          : (() {
              final _callbackType0 = runtime.internParameterizedType(
                AsyncTypes.eventSink,
                [runtime.lookupType(CoreTypes.dynamic)],
              );
              return runtime.cachedCallback(
                (s is $Value ? s : null)! as EvalCallable,
                "void Function(EventSink<dynamic>);export=false"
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
    );
    return $Stream.wrap(
      result.map((e) => runtime.wrapAlways(e, recursive: true)),
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.stream, [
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
    final self = target! as $ReceivePort;
    self.$value.close();
    return null;
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    return _superclass.$setProperty(runtime, identifier, value);
  }
}
