part of 'collection.dart';

/// SDK type filtering uses guest runtime types rather than erased host types.
$Value iterableWhereType(
  Runtime runtime,
  $Value? target,
  Object? r,
  Object? s,
  Object? c,
) {
  final arguments = runtime.bridgeCallTypeArguments;
  final elementType = arguments.isEmpty
      ? runtime.lookupType(CoreTypes.dynamic)
      : arguments[0];
  final resultType = runtime.internParameterizedType(CoreTypes.iterable, [
    elementType,
  ]);
  final source = target!.$value as Iterable;
  Iterable<$Value?> filtered() sync* {
    for (final element in source) {
      final value = TypedInterop.boxExternal(element, runtime: runtime);
      if (runtime.isTypedValueType(value, elementType)) yield value;
    }
  }

  return $Iterable.wrap(
    filtered(),
    runtime: runtime,
    runtimeTypeId: resultType,
  );
}

/// dart_eval bimodal wrapper for [Iterable]
class $Iterable<E> implements Iterable<E>, $Instance {
  /// Configure the [$Iterable] wrapper for use in a [Runtime]
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'Iterable.generate',
      _$Iterable$generate,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'Iterable.empty',
      _$Iterable$empty,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'Iterable.castFrom',
      _$static$method$castFrom,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'Iterable.iterableToShortString',
      _$static$method$iterableToShortString,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'Iterable.iterableToFullString',
      _$static$method$iterableToFullString,
      isBridge: false,
    );
  }

  late final $Instance _superclass = $Object($value);

  static const $type = BridgeTypeRef(CoreTypes.iterable);

  static const $declaration = BridgeClassDef(
    BridgeClassType($type, generics: {'E': BridgeGenericParam()}),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [],
          namedParams: [],
        ),
        isFactory: false,
      ),
      'generate': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
            ]),
          ),
          params: [
            BridgeParameter(
              'count',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'generator',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'empty': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
            ]),
          ),
          params: [],
          namedParams: [],
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
    },
    fields: {},
    methods: {
      'toString': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
          params: [],
        ),
        isStatic: false,
      ),
      'castFrom': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'source',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('S', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
          generics: {'S': BridgeGenericParam(), 'T': BridgeGenericParam()},
        ),
        isStatic: true,
      ),
      'iterableToShortString': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.string, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'iterable',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'leftDelimiter',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string, []),
                nullable: false,
              ),
              true,
            ),
            BridgeParameter(
              'rightDelimiter',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: true,
      ),
      'iterableToFullString': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.string, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'iterable',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'leftDelimiter',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string, []),
                nullable: false,
              ),
              true,
            ),
            BridgeParameter(
              'rightDelimiter',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: true,
      ),
      'cast': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('R', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
          generics: {'R': BridgeGenericParam()},
        ),
        isStatic: false,
      ),
      'followedBy': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'other',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'map': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'toElement',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
          generics: {'T': BridgeGenericParam()},
        ),
        isStatic: false,
      ),
      'where': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.bool, []),
                    ),
                    params: [
                      BridgeParameter(
                        'element',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                        false,
                      ),
                    ],
                  ),
                ),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'whereType': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
          generics: {'T': BridgeGenericParam()},
        ),
        isStatic: false,
      ),
      'expand': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'toElements',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
          generics: {'T': BridgeGenericParam()},
        ),
        isStatic: false,
      ),
      'contains': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'element',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object, []),
                nullable: true,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'forEach': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'action',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'reduce': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'combine',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'fold': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('T', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'initialValue',
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', []), nullable: false),
              false,
            ),
            BridgeParameter(
              'combine',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
          generics: {'T': BridgeGenericParam()},
        ),
        isStatic: false,
      ),
      'every': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'join': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.string, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'separator',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'any': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'toList': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.list, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [
            BridgeParameter(
              'growable',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool, []),
                nullable: false,
              ),
              true,
            ),
          ],
        ),
        isStatic: false,
      ),
      'toSet': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.list, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'take': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'count',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'takeWhile': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'skip': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'count',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'skipWhile': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'firstWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              true,
            ),
          ],
        ),
        isStatic: false,
      ),
      'lastWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function),
                nullable: false,
              ),
              true,
            ),
          ],
        ),
        isStatic: false,
      ),
      'singleWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [
            BridgeParameter(
              'orElse',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.function, []),
                nullable: false,
              ),
              true,
            ),
          ],
        ),
        isStatic: false,
      ),
      'elementAt': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'index',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
    },
    getters: {
      'iterator': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterator, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'length': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.int, []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'isEmpty': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'isNotEmpty': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'first': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'last': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'single': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef.ref('E', []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
    },
    setters: {},
    bridge: false,
    wrap: true,
  );

  /// Wrap an [Iterable] in an [$Iterable]
  $Iterable.wrap(this.$value, {int? runtimeTypeId, Runtime? runtime})
    : _runtimeTypeId = runtimeTypeId,
      _runtime = runtime,
      _hasListType = false;

  $Iterable._listView(this.$value, {int? runtimeTypeId, Runtime? runtime})
    : _runtimeTypeId = runtimeTypeId,
      _runtime = runtime,
      _hasListType = true;

  final int? _runtimeTypeId;
  final Runtime? _runtime;
  final bool _hasListType;

  static $Value? _boxElement(Runtime runtime, $Value target, Object? value) {
    final ownerType = target.$getRuntimeType(runtime);
    final elementType = runtime.runtimeTypeArgumentAt(ownerType, 0);
    final boxed = TypedInterop.boxExternal(
      value,
      runtime: runtime,
      runtimeTypeId: elementType,
    );
    if (elementType != null) {
      runtime.assertTypedTypeArgument(boxed, ownerType, 0);
    }
    return boxed;
  }

  static Iterable<$Value?> _boxedValues(Runtime runtime, $Value target) =>
      (target.$value as Iterable).map(
        (value) => _boxElement(runtime, target, value),
      );

  static $Iterable _elementView(
    Runtime runtime,
    $Value target,
    Iterable values,
  ) {
    final elementType = runtime.runtimeTypeArgumentAt(
      target.$getRuntimeType(runtime),
      0,
    );
    return $Iterable.wrap(
      values,
      runtime: runtime,
      runtimeTypeId: elementType == null
          ? null
          : runtime.internParameterizedType(CoreTypes.iterable, [elementType]),
    );
  }

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'iterator':
        final iterator = $Iterator.wrap(_boxedValues(runtime, this).iterator);
        final elementType = runtime.runtimeTypeArgumentAt(
          $getRuntimeType(runtime),
          0,
        );
        return elementType == null
            ? iterator
            : TypedInterop.annotateBridgeType(
                iterator,
                runtime,
                runtime.internParameterizedType(CoreTypes.iterator, [
                  elementType,
                ]),
              );
      case 'toString':
        return $Closure(__toString.func, this);
      case 'length':
        return $int($value.length);
      case 'isEmpty':
        return $bool($value.isEmpty);
      case 'isNotEmpty':
        return $bool($value.isNotEmpty);
      case 'first':
        return _boxElement(runtime, this, $value.first);
      case 'last':
        return _boxElement(runtime, this, $value.last);
      case 'single':
        return _boxElement(runtime, this, $value.single);
      case 'cast':
        return $Closure(__$cast.func, this);
      case 'followedBy':
        return $Closure(__$followedBy.func, this);
      case 'map':
        return $Closure(__$map.func, this);
      case 'where':
        return $Closure(__$where.func, this);
      case 'whereType':
        return $Closure(__$whereType.func, this);
      case 'expand':
        return $Closure(__$expand.func, this);
      case 'contains':
        return $Closure(__$contains.func, this);
      case 'forEach':
        return $Closure(__$forEach.func, this);
      case 'reduce':
        return $Closure(__$reduce.func, this);
      case 'fold':
        return $Closure(__$fold.func, this);
      case 'every':
        return $Closure(__$every.func, this);
      case 'join':
        return $Closure(__$join.func, this);
      case 'any':
        return $Closure(__$any.func, this);
      case 'toList':
        return $Closure(__$toList.func, this);
      case 'toSet':
        return $Closure(__$toSet.func, this);
      case 'take':
        return $Closure(__$take.func, this);
      case 'takeWhile':
        return $Closure(__$takeWhile.func, this);
      case 'skip':
        return $Closure(__$skip.func, this);
      case 'skipWhile':
        return $Closure(__$skipWhile.func, this);
      case 'firstWhere':
        return $Closure(__$firstWhere.func, this);
      case 'lastWhere':
        return $Closure(__$lastWhere.func, this);
      case 'singleWhere':
        return $Closure(__$singleWhere.func, this);
      case 'elementAt':
        return $Closure(__$elementAt.func, this);
      default:
        return _superclass.$getProperty(runtime, identifier);
    }
  }

  @override
  int $getRuntimeType(Runtime runtime) => _runtimeTypeId == null
      ? runtime.lookupType($type.spec!)
      : runtime.importRuntimeType(_runtime ?? runtime, _runtimeTypeId);

  @override
  Iterable<E> get $reified => $value;

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    switch (identifier) {
      default:
        _superclass.$setProperty(runtime, identifier, value);
    }
  }

  @override
  final Iterable<E> $value;

  @override
  Iterator<E> get iterator => $value.iterator;

  @override
  int get length => $value.length;

  @override
  bool get isEmpty => $value.isEmpty;

  @override
  bool get isNotEmpty => $value.isNotEmpty;

  @override
  E get first => $value.first;

  @override
  E get last => $value.last;

  @override
  E get single => $value.single;

  @override
  Iterable<R> cast<R>() => $value.cast();
  static const __toString = $Function(_toString);

  static $Value? _toString(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return collectionToString(runtime, (target as $Iterable).$value, '(', ')');
  }

  static const __$cast = $Function(_$cast);
  static $Value? _$cast(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final $result = $this.cast();
    final typeArguments = runtime.bridgeCallTypeArguments;
    final elementType = typeArguments.isEmpty
        ? runtime.lookupType(CoreTypes.dynamic)
        : typeArguments.first;
    return $Iterable.wrap(
      $result,
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.iterable, [
        elementType,
      ]),
    );
  }

  @override
  Iterable<E> followedBy(Iterable<E> other) => $value.followedBy(other);
  static const __$followedBy = $Function(_$followedBy);
  static $Value? _$followedBy(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final other = _boxedValues(runtime, r as $Value);
    final $result = $this.followedBy(other);
    return _elementView(runtime, target, $result);
  }

  @override
  Iterable<T> map<T>(T Function(E e) toElement) => $value.map(toElement);
  static const __$map = $Function(_$map);
  static $Value? _$map(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final toElement = TypedInterop.nonGenericCallable(r);
    final typeArguments = runtime.bridgeCallTypeArguments;
    // Inferred calls can omit bridge type arguments. The callback still
    // carries its return type, including captured generic substitutions.
    final elementType = typeArguments.isEmpty
        ? runtime.typedCallbackReturnType(toElement)
        : typeArguments[0];
    final resultType = elementType == null
        ? null
        : runtime.internParameterizedType(CoreTypes.iterable, [elementType]);
    final $result = $this.map((e) {
      final value = toElement.call(runtime, null, e, null, 1);
      if (resultType != null) {
        runtime.assertTypedTypeArgument(value, resultType, 0);
      }
      return value;
    });
    return $Iterable.wrap($result, runtime: runtime, runtimeTypeId: resultType);
  }

  @override
  Iterable<E> where(bool Function(E element) test) => $value.where(test);
  static const __$where = $Function(_$where);
  static $Value? _$where(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final $result = $this.where(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
    );
    return _elementView(runtime, target, $result);
  }

  @override
  Iterable<T> whereType<T>() => $value.whereType();
  static const __$whereType = $Function(_$whereType);
  static $Value? _$whereType(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return iterableWhereType(runtime, target, r, s, c);
  }

  @override
  Iterable<T> expand<T>(Iterable<T> Function(E element) toElements) =>
      $value.expand(toElements);
  static const __$expand = $Function(_$expand);
  static $Value? _$expand(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final toElements = TypedInterop.nonGenericCallable(r);
    final typeArguments = runtime.bridgeCallTypeArguments;
    final elementType = typeArguments.isEmpty
        ? (() {
            final returnType = runtime.typedCallbackReturnType(toElements);
            return returnType == null
                ? null
                : runtime.runtimeTypeArgumentAt(returnType, 0);
          })()
        : typeArguments[0];
    final resultType = elementType == null
        ? null
        : runtime.internParameterizedType(CoreTypes.iterable, [elementType]);
    final $result = $this.expand((element) {
      final expanded = toElements.call(runtime, null, element, null, 1)!;
      final values = _boxedValues(runtime, expanded);
      if (resultType == null) return values;
      return values.map((value) {
        runtime.assertTypedTypeArgument(value, resultType, 0);
        return value;
      });
    });
    return $Iterable.wrap($result, runtime: runtime, runtimeTypeId: resultType);
  }

  @override
  bool contains(Object? element) => $value.contains(element);
  static const __$contains = $Function(_$contains);
  static $Value? _$contains(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final element = (r as $Value?);
    final $result = $this.contains(element);
    return $bool($result);
  }

  @override
  void forEach(void Function(E element) action) => $value.forEach(action);
  static const __$forEach = $Function(_$forEach);
  static $Value? _$forEach(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final action = (r as $Value?) as EvalCallable;
    for (var element in $this) {
      action.call(runtime, null, element, null, 1);
    }
    return null;
  }

  @override
  E reduce(E Function(E value, E element) combine) => $value.reduce(combine);
  static const __$reduce = $Function(_$reduce);
  static $Value? _$reduce(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final combine = (r as $Value?) as EvalCallable;
    final $result = $this.reduce(
      (value, element) => combine.call(runtime, null, value, element, 2),
    );
    return $result;
  }

  @override
  T fold<T>(T initialValue, T Function(T previousValue, E element) combine) =>
      $value.fold(initialValue, combine);
  static const __$fold = $Function(_$fold);
  static $Value? _$fold(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final initialValue = (r as $Value?);
    final combine = (s as $Value?) as EvalCallable;
    final $result = $this.fold(
      initialValue,
      (previousValue, element) =>
          combine.call(runtime, null, previousValue, element, 2),
    );
    return $result;
  }

  @override
  bool every(bool Function(E element) test) => $value.every(test);
  static const __$every = $Function(_$every);
  static $Value? _$every(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final $result = $this.every(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
    );
    return $bool($result);
  }

  @override
  String join([String separator = ""]) => $value.join(separator);
  static const __$join = $Function(_$join);
  static $Value? _$join(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final separator = (r as $Value?)?.$value as String? ?? "";
    final $result = $this
        .map((v) => v is $Value ? runtime.valueToString(v) : v)
        .join(separator);
    return $String($result);
  }

  @override
  bool any(bool Function(E element) test) => $value.any(test);
  static const __$any = $Function(_$any);
  static $Value? _$any(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final $result = $this.any(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
    );
    return $bool($result);
  }

  @override
  List<E> toList({bool growable = true}) => $value.toList(growable: growable);
  static const __$toList = $Function(_$toList);
  static $Value? _$toList(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final growable = (r as $Value?)?.$value as bool? ?? true;
    final $result = $this.toList(growable: growable);
    if (target is $Iterable && target._hasListType) {
      return $List.wrap(
        $result,
        isolateGrowable: growable,
        runtime: target._runtime,
        runtimeTypeId: target._runtimeTypeId,
      );
    }
    final elementType = runtime.runtimeTypeArgumentAt(
      target.$getRuntimeType(runtime),
      0,
    );
    return $List.wrap(
      $result,
      runtime: runtime,
      runtimeTypeId: elementType == null
          ? null
          : runtime.internParameterizedType(CoreTypes.list, [elementType]),
      isolateGrowable: growable,
    );
  }

  @override
  Set<E> toSet() => $value.toSet();
  static const __$toSet = $Function(_$toSet);
  static $Value? _$toSet(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final elementType = runtime.runtimeTypeArgumentAt(
      target.$getRuntimeType(runtime),
      0,
    );
    final $result = TypedCollections.newSet(runtime)..addAll($this);
    return $Set.wrap(
      $result,
      runtime: runtime,
      runtimeTypeId: elementType == null
          ? null
          : runtime.internParameterizedType(CoreTypes.set, [elementType]),
    );
  }

  @override
  Iterable<E> take(int count) => $value.take(count);
  static const __$take = $Function(_$take);
  static $Value? _$take(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final count = (r as $Value?)?.$value as int;
    final $result = $this.take(count);
    return _elementView(runtime, target, $result);
  }

  @override
  Iterable<E> takeWhile(bool Function(E value) test) => $value.takeWhile(test);
  static const __$takeWhile = $Function(_$takeWhile);
  static $Value? _$takeWhile(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final $result = $this.takeWhile(
      (value) => test.call(runtime, null, value, null, 1)!.$value as bool,
    );
    return _elementView(runtime, target, $result);
  }

  @override
  Iterable<E> skip(int count) => $value.skip(count);
  static const __$skip = $Function(_$skip);
  static $Value? _$skip(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final count = (r as $Value?)?.$value as int;
    final $result = $this.skip(count);
    return _elementView(runtime, target, $result);
  }

  @override
  Iterable<E> skipWhile(bool Function(E value) test) => $value.skipWhile(test);
  static const __$skipWhile = $Function(_$skipWhile);
  static $Value? _$skipWhile(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final $result = $this.skipWhile(
      (value) => test.call(runtime, null, value, null, 1)!.$value as bool,
    );
    return _elementView(runtime, target, $result);
  }

  @override
  E firstWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.firstWhere(test, orElse: orElse);
  static const __$firstWhere = $Function(_$firstWhere);
  static $Value? _$firstWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final orElse = (s as $Value?) as EvalCallable?;
    final $result = $this.firstWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
      orElse: orElse == null
          ? null
          : () => orElse.call(runtime, null, null, null, 0)!,
    );
    return $result;
  }

  @override
  E lastWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.lastWhere(test, orElse: orElse);
  static const __$lastWhere = $Function(_$lastWhere);
  static $Value? _$lastWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final orElse = (s as $Value?) as EvalCallable?;
    final $result = $this.lastWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
      orElse: orElse == null
          ? null
          : () => orElse.call(runtime, null, null, null, 0)!,
    );
    return $result;
  }

  @override
  E singleWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.singleWhere(test, orElse: orElse);
  static const __$singleWhere = $Function(_$singleWhere);
  static $Value? _$singleWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final test = (r as $Value?) as EvalCallable;
    final orElse = (s as $Value?) as EvalCallable?;
    final $result = $this.singleWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
      orElse: orElse == null
          ? null
          : () => orElse.call(runtime, null, null, null, 0)!,
    );
    return $result;
  }

  @override
  E elementAt(int index) => $value.elementAt(index);
  static const __$elementAt = $Function(_$elementAt);
  static $Value? _$elementAt(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = _boxedValues(runtime, target!);
    final index = (r as $Value?)?.$value as int;
    final $result = $this.elementAt(index);
    return $result;
  }

  static $Value? _$static$method$castFrom(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final source = ((r as $Value?)?.$reified as Iterable).cast();
    final $result = Iterable.castFrom(source);
    final returnTypeId = runtime.bridgeCallReturnTypeId;
    final typeArguments = runtime.bridgeCallTypeArguments;
    final runtimeTypeId =
        returnTypeId ??
        runtime.internParameterizedType(CoreTypes.iterable, [
          typeArguments.length >= 2
              ? typeArguments[1]
              : runtime.lookupType(CoreTypes.dynamic),
        ]);
    return $Iterable.wrap(
      $result,
      runtime: runtime,
      runtimeTypeId: runtimeTypeId,
    );
  }

  static $Value? _$static$method$iterableToShortString(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final iterable = ((r as $Value?)?.$reified as Iterable).cast();
    final leftDelimiter = (s as $Value?)?.$value as String? ?? '(';
    final rightDelimiter = (c as $Value?)?.$value as String? ?? ')';
    final $result = Iterable.iterableToShortString(
      iterable,
      leftDelimiter,
      rightDelimiter,
    );
    return $String($result);
  }

  static $Value? _$static$method$iterableToFullString(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final iterable = ((r as $Value?)?.$reified as Iterable).cast();
    final leftDelimiter = (s as $Value?)?.$value as String? ?? '(';
    final rightDelimiter = (c as $Value?)?.$value as String? ?? ')';
    final $result = Iterable.iterableToFullString(
      iterable,
      leftDelimiter,
      rightDelimiter,
    );
    return $String($result);
  }

  static $Value? _$Iterable$generate(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final count = (r as $Value?)?.$value as int;
    final generator =
        s as EvalFunction? ??
        $Function((runtime, target, r, s, c) => (r as $Value?));
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    return $Iterable.wrap(
      Iterable.generate(count, (index) {
        final value = generator.call(runtime, null, $int(index), null, 1);
        if (runtimeTypeId != null) {
          runtime.assertTypedTypeArgument(value, runtimeTypeId, 0);
        }
        return value;
      }),
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$Iterable$empty(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return $Iterable.wrap(
      Iterable.empty(),
      runtimeTypeId: runtime.bridgeConstructorTypeId,
      runtime: runtime,
    );
  }
}
