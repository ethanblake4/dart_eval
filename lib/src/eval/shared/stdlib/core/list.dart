part of 'collection.dart';

/// dart_eval bimodal wrapper for [List]
class $List<E> implements List<E>, $Instance {
  /// Configure the [$List] wrapper for use in a [Runtime]
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass($declaration);
  }

  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.filled',
      _$List$filled,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.empty',
      _$List$empty,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.from',
      _$List$from,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.of',
      _$List$of,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.generate',
      _$List$generate,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.unmodifiable',
      _$List$unmodifiable,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.castFrom',
      _$static$method$castFrom,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.copyRange',
      _$static$method$copyRange,
      isBridge: false,
    );
    runtime.registerBridgeFuncRegisters(
      $type.spec!.library,
      'List.writeIterable',
      _$static$method$writeIterable,
      isBridge: false,
    );
  }

  late final $Iterable _superclass = $Iterable._listView(
    $value,
    runtimeTypeId: _runtimeTypeId,
    runtime: _runtime,
  );

  static const $type = BridgeTypeRef(CoreTypes.list);

  static const $declaration = BridgeClassDef(
    BridgeClassType(
      $type,
      $extends: BridgeTypeRef(CoreTypes.iterable, [
        BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
      ]),
      generics: {'E': BridgeGenericParam()},
    ),
    constructors: {
      'filled': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'length',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'fill',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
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
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'empty': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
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
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'from': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'elements',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
                ]),
                nullable: false,
              ),
              false,
            ),
          ],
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
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'of': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'elements',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
          ],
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
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'generate': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'length',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'generator',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(BridgeTypeRef.ref('E')),
                    params: [
                      BridgeParameter(
                        'index',
                        BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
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
          generics: {'E': BridgeGenericParam()},
        ),
        isFactory: true,
      ),
      'unmodifiable': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation($type),
          params: [
            BridgeParameter(
              'elements',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, []),
                nullable: false,
              ),
              false,
            ),
          ],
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
            BridgeTypeRef(CoreTypes.list, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'source',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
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
      'copyRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'target',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'at',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'source',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'end',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
          generics: {'T': BridgeGenericParam()},
        ),
        isStatic: true,
      ),
      'writeIterable': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'target',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('T', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'at',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'source',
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
        isStatic: true,
      ),
      'cast': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.list, [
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
      '[]': BridgeMethodDef(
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
      '[]=': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'add': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'addAll': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'iterable',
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
      'sort': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'compare',
              BridgeTypeAnnotation(
                BridgeTypeRef.genericFunction(
                  BridgeFunctionDef(
                    returns: BridgeTypeAnnotation(
                      BridgeTypeRef(CoreTypes.int, []),
                    ),
                    params: [
                      BridgeParameter(
                        'a',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                        false,
                      ),
                      BridgeParameter(
                        'b',
                        BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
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
          namedParams: [],
        ),
        isStatic: false,
      ),
      'shuffle': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'random',
              BridgeTypeAnnotation(
                BridgeTypeRef(MathTypes.random, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'indexOf': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.int, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'element',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'indexWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.int, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'lastIndexWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.int, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'test',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'lastIndexOf': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.int, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'element',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'clear': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'insert': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
            BridgeParameter(
              'element',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'insertAll': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
            BridgeParameter(
              'iterable',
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
      'setAll': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
            BridgeParameter(
              'iterable',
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
      'remove': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.bool, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'value',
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
      'removeAt': BridgeMethodDef(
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
      'removeLast': BridgeMethodDef(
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
      'removeWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
      'retainWhere': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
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
      '+': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.list, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'other',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.list, [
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
      'sublist': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.list, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'getRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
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
      'setRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'iterable',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
                ]),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'skipCount',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'removeRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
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
      'fillRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'fillValue',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: true),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'replaceRange': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'start',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'end',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.int, []),
                nullable: false,
              ),
              false,
            ),
            BridgeParameter(
              'replacements',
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
      'asMap': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.map, [
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int, [])),
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
    },
    getters: {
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
      'reversed': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.iterable, [
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', [])),
            ]),
            nullable: false,
          ),
          params: [],
          namedParams: [],
        ),
        isStatic: false,
      ),
    },
    setters: {
      'first': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'last': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'value',
              BridgeTypeAnnotation(BridgeTypeRef.ref('E', []), nullable: false),
              false,
            ),
          ],
          namedParams: [],
        ),
        isStatic: false,
      ),
      'length': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(
            BridgeTypeRef(CoreTypes.voidType, []),
            nullable: false,
          ),
          params: [
            BridgeParameter(
              'newLength',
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
    bridge: false,
    wrap: true,
  );

  /// Wrap an [List] in an [$List]
  $List.wrap(
    this.$value, {
    int? runtimeTypeId,
    Runtime? runtime,
    this.isolateGrowable = true,
    this.isolateReadOnly = false,
  }) : _runtimeTypeId = runtimeTypeId,
       _runtime = runtime;

  final int? _runtimeTypeId;
  final Runtime? _runtime;

  /// Runtime type descriptor ID preserved by typed list wrappers.
  int? get typedRuntimeTypeId => _runtimeTypeId;

  /// Owning runtime preserved by typed list wrappers.
  Runtime? get typedRuntime => _runtime;

  /// Native storage capabilities retained by guest heap snapshots.
  final bool isolateGrowable;
  final bool isolateReadOnly;

  // The translated owner descriptor id is stable per (wrapper, runtime) pair;
  // keep the last translation instead of importing on every element write.
  Runtime? _checkRuntime;
  int _checkOwnerType = -1;
  int _checkElemKind = 0;
  int _checkElemTypeId = -1;

  /// Create a lazy canonical view of a host [List] (supports writeback).
  ///
  /// The typed VM can index this view directly because every read produces a
  /// [$Value]. Writes cross the boundary through [$Value.$reified].
  /// Typed-data lists retain their concrete SDK wrapper and native dispatch.
  static $Instance view<T>(
    List<T> value,
    $Value Function(T value) mapper, {
    int? runtimeTypeId,
    Runtime? runtime,
  }) =>
      wrapNativeTypedList(value) ??
      $MappedListView<T>(
        value,
        mapper,
        runtimeTypeId: runtimeTypeId,
        runtime: runtime,
      );

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case 'length':
        return $int($value.length);
      case 'toString':
        return $Closure(__toString.func, this);
      case 'reversed':
        final elementType = runtime.runtimeTypeArgumentAt(
          $getRuntimeType(runtime),
          0,
        );
        return $Iterable.wrap(
          $value.reversed,
          runtime: runtime,
          runtimeTypeId: elementType == null
              ? null
              : runtime.internParameterizedType(CoreTypes.iterable, [
                  elementType,
                ]),
        );
      case 'cast':
        return $Closure(__$cast.func, this);
      case '[]':
        return $Closure(__$indexGet.func, this);
      case '[]=':
        return $Closure(__$indexSet.func, this);
      case 'add':
        return $Closure(__$add.func, this);
      case 'addAll':
        return $Closure(__$addAll.func, this);
      case 'sort':
        return $Closure(__$sort.func, this);
      case 'shuffle':
        return $Closure(__$shuffle.func, this);
      case 'indexOf':
        return $Closure(__$indexOf.func, this);
      case 'indexWhere':
        return $Closure(__$indexWhere.func, this);
      case 'lastIndexWhere':
        return $Closure(__$lastIndexWhere.func, this);
      case 'lastIndexOf':
        return $Closure(__$lastIndexOf.func, this);
      case 'clear':
        return $Closure(__$clear.func, this);
      case 'insert':
        return $Closure(__$insert.func, this);
      case 'insertAll':
        return $Closure(__$insertAll.func, this);
      case 'setAll':
        return $Closure(__$setAll.func, this);
      case 'remove':
        return $Closure(__$remove.func, this);
      case 'removeAt':
        return $Closure(__$removeAt.func, this);
      case 'removeLast':
        return $Closure(__$removeLast.func, this);
      case 'removeWhere':
        return $Closure(__$removeWhere.func, this);
      case 'retainWhere':
        return $Closure(__$retainWhere.func, this);
      case '+':
        return $Closure(__$combine.func, this);
      case 'sublist':
        return $Closure(__$sublist.func, this);
      case 'getRange':
        return $Closure(__$getRange.func, this);
      case 'setRange':
        return $Closure(__$setRange.func, this);
      case 'removeRange':
        return $Closure(__$removeRange.func, this);
      case 'fillRange':
        return $Closure(__$fillRange.func, this);
      case 'replaceRange':
        return $Closure(__$replaceRange.func, this);
      case 'asMap':
        return $Closure(__$asMap.func, this);
      default:
        return _superclass.$getProperty(runtime, identifier);
    }
  }

  @override
  int $getRuntimeType(Runtime runtime) {
    final typeId = _runtimeTypeId;
    return typeId == null
        ? runtime.lookupType($type.spec!)
        : runtime.importRuntimeType(_runtime ?? runtime, typeId);
  }

  @pragma('vm:prefer-inline')
  void _checkElement(Runtime runtime, Object? value) {
    final runtimeTypeId = _runtimeTypeId;
    if (runtimeTypeId != null) {
      if (!identical(_checkRuntime, runtime)) {
        _checkRuntime = runtime;
        final ownerType = $getRuntimeType(runtime);
        _checkOwnerType = ownerType;
        final desc = runtime.descriptorFor(ownerType);
        if (desc.length >= 3) {
          _checkElemTypeId = desc[2];
          _checkElemKind = runtime.fastValueCheckKind(desc[2]);
        } else {
          _checkElemTypeId = -1;
          _checkElemKind = 1;
        }
      }
      final ok = switch (_checkElemKind) {
        1 => true,
        2 => value is $int,
        3 => value is $double,
        4 => value is $String,
        5 => value is $bool,
        6 =>
          value is TypedInstance &&
              value.dispatchRoot.runtimeTypeId == _checkElemTypeId &&
              (value.dispatchRoot.runtime == null ||
                  identical(value.dispatchRoot.runtime, runtime)),
        _ => false,
      };
      if (!ok) {
        runtime.assertTypedTypeArgument(value, _checkOwnerType, 0);
      }
    }
  }

  List<E> _checkedElements(Runtime runtime, Iterable values) {
    final checked = <E>[];
    for (final value in values) {
      final boxed = TypedInterop.boxExternal(value, runtime: runtime);
      _checkElement(runtime, boxed);
      checked.add(boxed as E);
    }
    return checked;
  }

  Iterable<E> _checkedIterable(Runtime runtime, Iterable values) sync* {
    for (final value in values) {
      final boxed = TypedInterop.boxExternal(value, runtime: runtime);
      _checkElement(runtime, boxed);
      yield boxed as E;
    }
  }

  @override
  List get $reified => $value.map((e) => e is $Value ? e.$reified : e).toList();

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    switch (identifier) {
      case 'first':
        _checkElement(runtime, value);
        first = value as E;
        break;
      case 'last':
        _checkElement(runtime, value);
        last = value as E;
        break;
      case 'length':
        final newLength = value.$value as int;
        if (newLength > length) _checkElement(runtime, null);
        length = newLength;
        break;
      default:
        _superclass.$setProperty(runtime, identifier, value);
    }
  }

  @override
  final List<E> $value;

  @override
  int get length => $value.length;

  @override
  Iterable<E> get reversed => $value.reversed;

  @override
  set first(E value) {
    $value.first = value;
  }

  @override
  set last(E value) {
    $value.last = value;
  }

  @override
  set length(int newLength) {
    $value.length = newLength;
  }

  @override
  List<R> cast<R>() => $value.cast();
  static const __toString = $Function(_toString);

  static $Value? _toString(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    return collectionToString(runtime, (target as $List).$value, '[', ']');
  }

  static const __$cast = $Function(_$cast);
  static $Value? _$cast(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final $result = $this.cast();
    final typeArguments = runtime.bridgeCallTypeArguments;
    final elementType = typeArguments.isEmpty
        ? runtime.lookupType(CoreTypes.dynamic)
        : typeArguments.first;
    return $List.wrap(
      $result,
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.list, [
        elementType,
      ]),
    );
  }

  @override
  E operator [](int index) => $value[index];
  static const __$indexGet = $Function(_$indexGet);
  static $Value? _$indexGet(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final index = (r as $Value?)?.$value as int;
    final $result = $this[index];
    return $result;
  }

  @override
  void operator []=(int index, E value) => $value[index] = value;
  static void $checkedIndexSet(
    Runtime runtime,
    $List wrapper,
    int index,
    $Value? value,
  ) {
    wrapper._checkElement(runtime, value);
    wrapper.$value[index] = value;
  }

  static const __$indexSet = $Function(_$indexSet);
  static $Value? _$indexSet(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    $checkedIndexSet(
      runtime,
      target as $List,
      (r as $Value?)?.$value as int,
      s as $Value?,
    );
    return null;
  }

  @override
  void add(E value) => $value.add(value);
  static void $checkedAdd(Runtime runtime, $List wrapper, $Value? value) {
    wrapper._checkElement(runtime, value);
    wrapper.$value.add(value);
  }

  static const __$add = $Function(_$add);
  static $Value? _$add(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    $checkedAdd(runtime, target as $List, r as $Value?);
    return null;
  }

  @override
  void addAll(Iterable<E> iterable) => $value.addAll(iterable);
  static const __$addAll = $Function(_$addAll);
  static $Value? _$addAll(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final iterable = (r as $Value?)?.$value as Iterable;
    $this.addAll(wrapper._checkedElements(runtime, iterable));
    return null;
  }

  @override
  void sort([int Function(E a, E b)? compare]) => $value.sort(compare);
  static const __$sort = $Function(_$sort);
  static $Value? _$sort(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final compareArg = r as $Value?;
    if (compareArg == null &&
        ($this is TypedIntBackingList || $this is TypedDoubleBackingList)) {
      $this.sort();
      return null;
    }
    if (compareArg is TypedClosure &&
        compareArg.fastDirect &&
        compareArg.descriptor.positionalCount == 2 &&
        compareArg.function.argumentKinds.length == 3 &&
        compareArg.function.argumentKinds[0] == TypedArgumentKind.object &&
        compareArg.function.argumentKinds[1] == TypedArgumentKind.object &&
        compareArg.function.argumentKinds[2] == TypedArgumentKind.object &&
        (compareArg.runtime == null || identical(compareArg.runtime, runtime))) {
      final paramIds = compareArg.descriptor.parameterTypeIds;
      final t0 = paramIds.isNotEmpty ? paramIds[0] : -1;
      final t1 = paramIds.length > 1 ? paramIds[1] : -1;
      final k0 = t0 < 0 ? 1 : runtime.fastValueCheckKind(t0);
      final k1 = t1 < 0 ? 1 : runtime.fastValueCheckKind(t1);
      bool fastOk(Object? v, int kind, int typeId) => switch (kind) {
        1 => true,
        2 => v is $int,
        3 => v is $double,
        4 => v is $String,
        5 => v is $bool,
        6 =>
          v is TypedInstance &&
              v.dispatchRoot.runtimeTypeId == typeId &&
              (v.dispatchRoot.runtime == null ||
                  identical(v.dispatchRoot.runtime, runtime)),
        _ => false,
      };
      $this.sort((a, b) {
        if (!fastOk(a, k0, t0) || !fastOk(b, k1, t1)) {
          compareArg.checkExactArguments(2, a, b, runtime);
        }
        return TypedMachine.runClosure2Int(compareArg, a, b, runtime);
      });
      return null;
    }
    final compare =
        compareArg as EvalFunction? ??
        $Function((runtime, target, r, s, c) {
          final a = r as $Value?;
          final b = s as $Value?;
          final nativeA = TypedInterop.exportExternal(a, runtime: runtime);
          final nativeB = TypedInterop.exportExternal(b, runtime: runtime);
          if (nativeA is Comparable && nativeB is Comparable) {
            return $int(Comparable.compare(nativeA, nativeB));
          }
          final comparable = runtime.lookupType(CoreTypes.comparable);
          if (!runtime.isTypedValueType(a, comparable) ||
              !runtime.isTypedValueType(b, comparable)) {
            throw TypeError();
          }
          final compareTo =
              (a as $Instance).$getProperty(runtime, 'compareTo')
                  as EvalFunction;
          return compareTo.call(runtime, a, b, null, 1);
        });
    $this.sort((a, b) => compare.call(runtime, null, a, b, 2)?.$value as int);
    return null;
  }

  @override
  void shuffle([Random? random]) => $value.shuffle(random);
  static const __$shuffle = $Function(_$shuffle);
  static $Value? _$shuffle(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final random = (r as $Value?)?.$value as Random?;
    $this.shuffle(random);
    return null;
  }

  @override
  int indexOf(E element, [int start = 0]) => $value.indexOf(element, start);
  static const __$indexOf = $Function(_$indexOf);
  static $Value? _$indexOf(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final element = (r as $Value?);
    final start = (s as $Value?)?.$value as int? ?? 0;
    final $result = $this.indexOf(element, start);
    return $int($result);
  }

  @override
  int indexWhere(bool Function(E element) test, [int start = 0]) =>
      $value.indexWhere(test, start);
  static const __$indexWhere = $Function(_$indexWhere);
  static $Value? _$indexWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final test = (r as $Value?) as EvalCallable;
    final start = (s as $Value?)?.$value as int? ?? 0;
    final $result = $this.indexWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
      start,
    );
    return $int($result);
  }

  @override
  int lastIndexWhere(bool Function(E element) test, [int? start]) =>
      $value.lastIndexWhere(test, start);
  static const __$lastIndexWhere = $Function(_$lastIndexWhere);
  static $Value? _$lastIndexWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final test = (r as $Value?) as EvalCallable;
    final start = (s as $Value?)?.$value as int?;
    final $result = $this.lastIndexWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
      start,
    );
    return $int($result);
  }

  @override
  int lastIndexOf(E element, [int? start]) =>
      $value.lastIndexOf(element, start);
  static const __$lastIndexOf = $Function(_$lastIndexOf);
  static $Value? _$lastIndexOf(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final element = (r as $Value?);
    final start = (s as $Value?)?.$value as int?;
    final $result = $this.lastIndexOf(element, start);
    return $int($result);
  }

  @override
  void clear() => $value.clear();
  static const __$clear = $Function(_$clear);
  static $Value? _$clear(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    $this.clear();
    return null;
  }

  @override
  void insert(int index, E element) => $value.insert(index, element);
  static const __$insert = $Function(_$insert);
  static $Value? _$insert(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final index = (r as $Value?)?.$value as int;
    final element = (s as $Value?);
    wrapper._checkElement(runtime, element);
    $this.insert(index, element);
    return null;
  }

  @override
  void insertAll(int index, Iterable<E> iterable) =>
      $value.insertAll(index, iterable);
  static const __$insertAll = $Function(_$insertAll);
  static $Value? _$insertAll(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final index = (r as $Value?)?.$value as int;
    final iterable = ((s as $Value?)?.$value as Iterable);
    $this.insertAll(index, wrapper._checkedElements(runtime, iterable));
    return null;
  }

  @override
  void setAll(int index, Iterable<E> iterable) =>
      $value.setAll(index, iterable);
  static const __$setAll = $Function(_$setAll);
  static $Value? _$setAll(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final index = (r as $Value?)?.$value as int;
    final iterable = (s as $Value?)?.$value as Iterable;
    $this.setAll(index, wrapper._checkedElements(runtime, iterable));
    return null;
  }

  @override
  bool remove(Object? value) => $value.remove(value);
  static const __$remove = $Function(_$remove);
  static $Value? _$remove(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final value = (r as $Value?);
    final $result = $this.remove(value);
    return $bool($result);
  }

  @override
  E removeAt(int index) => $value.removeAt(index);
  static const __$removeAt = $Function(_$removeAt);
  static $Value? _$removeAt(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final index = (r as $Value?)?.$value as int;
    final $result = $this.removeAt(index);
    return $result;
  }

  @override
  E removeLast() => $value.removeLast();
  static const __$removeLast = $Function(_$removeLast);
  static $Value? _$removeLast(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final $result = $this.removeLast();
    return $result;
  }

  @override
  void removeWhere(bool Function(E element) test) => $value.removeWhere(test);
  static const __$removeWhere = $Function(_$removeWhere);
  static $Value? _$removeWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final test = (r as $Value?) as EvalCallable;
    $this.removeWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
    );
    return null;
  }

  @override
  void retainWhere(bool Function(E element) test) => $value.retainWhere(test);
  static const __$retainWhere = $Function(_$retainWhere);
  static $Value? _$retainWhere(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final test = (r as $Value?) as EvalCallable;
    $this.retainWhere(
      (element) => test.call(runtime, null, element, null, 1)!.$value as bool,
    );
    return null;
  }

  @override
  List<E> operator +(List<E> other) => $value + other;
  static const __$combine = $Function(_$combine);
  static $Value? _$combine(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final other = (r as $Value?)?.$value as List;
    final $result = $this + other;
    return $List.wrap(
      $result,
      runtimeTypeId: wrapper.$getRuntimeType(runtime),
      runtime: runtime,
    );
  }

  @override
  List<E> sublist(int start, [int? end]) => $value.sublist(start, end);
  static const __$sublist = $Function(_$sublist);
  static $Value? _$sublist(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int?;
    final $result = $this.sublist(start, end);
    return $List.wrap(
      $result,
      runtimeTypeId: wrapper.$getRuntimeType(runtime),
      runtime: runtime,
    );
  }

  @override
  Iterable<E> getRange(int start, int end) => $value.getRange(start, end);
  static const __$getRange = $Function(_$getRange);
  static $Value? _$getRange(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int;
    final $result = $this.getRange(start, end);
    return $Iterable._elementView(runtime, wrapper, $result);
  }

  @override
  void setRange(
    int start,
    int end,
    Iterable<E> iterable, [
    int skipCount = 0,
  ]) => $value.setRange(start, end, iterable, skipCount);
  static const __$setRange = $Function(_$setRange);
  static $Value? _$setRange(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int;
    final iterable = ((c as List<Object?>)[0] as $Value?)?.$value as Iterable;
    final skipCount = (c as List).length > 1
        ? (c[1] as $Value?)?.$value as int
        : 0;
    $this.setRange(
      start,
      end,
      identical($this, iterable)
          ? iterable
          : wrapper._checkedIterable(runtime, iterable),
      skipCount,
    );
    return null;
  }

  @override
  void removeRange(int start, int end) => $value.removeRange(start, end);
  static const __$removeRange = $Function(_$removeRange);
  static $Value? _$removeRange(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final $this = target?.$value as List;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int;
    $this.removeRange(start, end);
    return null;
  }

  @override
  void fillRange(int start, int end, [E? fillValue]) =>
      $value.fillRange(start, end, fillValue);
  static const __$fillRange = $Function(_$fillRange);
  static $Value? _$fillRange(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int;
    final fillValue = c is List && c.isNotEmpty ? c[0] as $Value? : null;
    wrapper._checkElement(runtime, fillValue);
    $this.fillRange(start, end, fillValue);
    return null;
  }

  @override
  void replaceRange(int start, int end, Iterable<E> replacements) =>
      $value.replaceRange(start, end, replacements);
  static const __$replaceRange = $Function(_$replaceRange);
  static $Value? _$replaceRange(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final start = (r as $Value?)?.$value as int;
    final end = (s as $Value?)?.$value as int;
    final replacements =
        ((c as List<Object?>)[0] as $Value?)?.$value as Iterable;
    $this.replaceRange(
      start,
      end,
      wrapper._checkedElements(runtime, replacements),
    );
    return null;
  }

  @override
  Map<int, E> asMap() => $value.asMap();
  static const __$asMap = $Function(_$asMap);
  static $Value? _$asMap(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final wrapper = target as $List;
    final $this = wrapper.$value;
    final $result = $this.asMap();
    final elementType = runtime.runtimeTypeArgumentAt(
      wrapper.$getRuntimeType(runtime),
      0,
    );
    return $Map.wrap(
      {
        for (var entry in $result.entries)
          $int(entry.key): runtime.wrap(entry.value, recursive: true),
      },
      runtime: runtime,
      runtimeTypeId: runtime.internParameterizedType(CoreTypes.map, [
        runtime.lookupType(CoreTypes.int),
        elementType ?? runtime.lookupType(CoreTypes.dynamic),
      ]),
    );
  }

  static $Value? _$static$method$castFrom(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final source = (r as $Value?)?.$value;
    final $result = List.castFrom(source);
    final returnTypeId = runtime.bridgeCallReturnTypeId;
    final typeArguments = runtime.bridgeCallTypeArguments;
    final runtimeTypeId =
        returnTypeId ??
        runtime.internParameterizedType(CoreTypes.list, [
          typeArguments.length >= 2
              ? typeArguments[1]
              : runtime.lookupType(CoreTypes.dynamic),
        ]);
    return $List.wrap($result, runtime: runtime, runtimeTypeId: runtimeTypeId);
  }

  static $Value? _$static$method$copyRange(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final rest = c as List<Object?>;
    final target = (r as $Value?)?.$value as List;
    final at = (s as $Value?)?.$value as int;
    final source = (rest[0] as $Value?)?.$value as List;
    final start = (rest[1] as $Value?)?.$value as int?;
    final end = (rest[2] as $Value?)?.$value as int?;
    List.copyRange(target, at, source, start, end);
    return null;
  }

  static $Value? _$static$method$writeIterable(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final target = (r as $Value?)?.$value as List;
    final at = (s as $Value?)?.$value as int;
    final source = (c as $Value?)?.$value as Iterable;
    List.writeIterable(target, at, source);
    return null;
  }

  static $Value? _$List$filled(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final length = (r as $Value?)?.$value as int;
    final fill = s as $Value?;
    final growable = (c as $Value?)?.$value as bool? ?? false;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    if (runtimeTypeId != null) {
      runtime.assertTypedTypeArgument(fill, runtimeTypeId, 0);
    }
    final backingKind = runtime.listElementBackingKind(runtimeTypeId);
    final List<Object?> backing;
    if (backingKind == 1 && fill is $int) {
      backing = TypedIntBackingList.filled(
        length,
        fill.$value,
        growable: growable,
      );
    } else if (backingKind == 2 && fill is $double) {
      backing = TypedDoubleBackingList.filled(
        length,
        fill.$value,
        growable: growable,
      );
    } else {
      backing = List.filled(length, fill, growable: growable);
    }
    return TypedNativeList.wrap(
      backing,
      isolateGrowable: growable,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$List$empty(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final growable = (r as $Value?)?.$value as bool? ?? false;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    final backingKind = runtime.listElementBackingKind(runtimeTypeId);
    final List<Object?> backing = switch (backingKind) {
      1 => TypedIntBackingList.empty(growable: growable),
      2 => TypedDoubleBackingList.empty(growable: growable),
      _ => List.empty(growable: growable),
    };
    return TypedNativeList.wrap(
      backing,
      isolateGrowable: growable,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$List$from(Runtime runtime, Object? r, Object? s, Object? c) {
    final elements = (r as $Value?)?.$value as Iterable;
    final growable = (s as $Value?)?.$value as bool? ?? true;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    final backingKind = runtime.listElementBackingKind(runtimeTypeId);
    final List<Object?> backing;
    if (backingKind == 1) {
      final raw = <int>[];
      for (final value in _checkedConstructorElements(
        runtime,
        elements,
        runtimeTypeId,
      )) {
        raw.add((value as $int).$value);
      }
      backing = TypedIntBackingList.fromData(
        Int64List.fromList(raw),
        raw.length,
        growable: growable,
      );
    } else if (backingKind == 2) {
      final raw = <double>[];
      for (final value in _checkedConstructorElements(
        runtime,
        elements,
        runtimeTypeId,
      )) {
        raw.add((value as $double).$value);
      }
      backing = TypedDoubleBackingList.fromData(
        Float64List.fromList(raw),
        raw.length,
        growable: growable,
      );
    } else {
      backing = List.from(
        _checkedConstructorElements(runtime, elements, runtimeTypeId),
        growable: growable,
      );
    }
    return TypedNativeList.wrap(
      backing,
      isolateGrowable: growable,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$List$of(Runtime runtime, Object? r, Object? s, Object? c) {
    final elements = (r as $Value?)?.$value as Iterable;
    final growable = (s as $Value?)?.$value as bool? ?? true;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    final backingKind = runtime.listElementBackingKind(runtimeTypeId);
    final List<Object?> backing;
    if (backingKind == 1 && elements is TypedIntBackingList) {
      backing = TypedIntBackingList.copy(elements, growable: growable);
    } else if (backingKind == 2 && elements is TypedDoubleBackingList) {
      backing = TypedDoubleBackingList.copy(elements, growable: growable);
    } else if (backingKind == 1) {
      final raw = <int>[];
      for (final value in _checkedConstructorElements(
        runtime,
        elements,
        runtimeTypeId,
      )) {
        raw.add((value as $int).$value);
      }
      backing = TypedIntBackingList.fromData(
        Int64List.fromList(raw),
        raw.length,
        growable: growable,
      );
    } else if (backingKind == 2) {
      final raw = <double>[];
      for (final value in _checkedConstructorElements(
        runtime,
        elements,
        runtimeTypeId,
      )) {
        raw.add((value as $double).$value);
      }
      backing = TypedDoubleBackingList.fromData(
        Float64List.fromList(raw),
        raw.length,
        growable: growable,
      );
    } else {
      backing = List.of(
        _checkedConstructorElements(runtime, elements, runtimeTypeId),
        growable: growable,
      );
    }
    return TypedNativeList.wrap(
      backing,
      isolateGrowable: growable,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$List$generate(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final length = (r as $Value?)?.$value as int;
    final generator = s as EvalCallable;
    final growable = (c as $Value?)?.$value as bool? ?? true;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    final backingKind = runtime.listElementBackingKind(runtimeTypeId);
    final List<Object?> backing;
    if (backingKind == 1) {
      RangeError.checkNotNegative(length, 'length');
      final data = Int64List(length);
      for (var index = 0; index < length; index++) {
        final value = generator.call(runtime, null, $int(index), null, 1);
        if (value is! $int) {
          runtime.assertTypedTypeArgument(value, runtimeTypeId!, 0);
        }
        data[index] = (value as $int).$value;
      }
      backing = TypedIntBackingList.fromData(data, length, growable: growable);
    } else if (backingKind == 2) {
      RangeError.checkNotNegative(length, 'length');
      final data = Float64List(length);
      for (var index = 0; index < length; index++) {
        final value = generator.call(runtime, null, $int(index), null, 1);
        if (value is! $double) {
          runtime.assertTypedTypeArgument(value, runtimeTypeId!, 0);
        }
        data[index] = (value as $double).$value;
      }
      backing = TypedDoubleBackingList.fromData(
        data,
        length,
        growable: growable,
      );
    } else {
      backing = List.generate(length, (index) {
        final value = generator.call(runtime, null, $int(index), null, 1);
        if (runtimeTypeId != null) {
          runtime.assertTypedTypeArgument(value, runtimeTypeId, 0);
        }
        return value;
      }, growable: growable);
    }
    return TypedNativeList.wrap(
      backing,
      isolateGrowable: growable,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static $Value? _$List$unmodifiable(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final elements = (r as $Value?)?.$value as Iterable;
    final runtimeTypeId = runtime.bridgeConstructorTypeId;
    return TypedNativeList.wrap(
      List.unmodifiable(
        _checkedConstructorElements(runtime, elements, runtimeTypeId),
      ),
      isolateReadOnly: true,
      runtimeTypeId: runtimeTypeId,
      runtime: runtime,
    );
  }

  static Iterable _checkedConstructorElements(
    Runtime runtime,
    Iterable elements,
    int? runtimeTypeId,
  ) => elements.map((value) {
    final boxed = TypedInterop.boxExternal(value, runtime: runtime);
    if (runtimeTypeId != null) {
      runtime.assertTypedTypeArgument(boxed, runtimeTypeId, 0);
    }
    return boxed;
  });

  @override
  bool any(bool Function(E element) test) => $value.any(test);

  @override
  bool contains(Object? element) => $value.contains(element);

  @override
  E elementAt(int index) => $value.elementAt(index);

  @override
  bool every(bool Function(E element) test) => $value.every(test);

  @override
  Iterable<T> expand<T>(Iterable<T> Function(E element) toElements) =>
      $value.expand(toElements);

  @override
  E get first => $value.first;

  @override
  E firstWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.firstWhere(test, orElse: orElse);

  @override
  T fold<T>(T initialValue, T Function(T previousValue, E element) combine) =>
      $value.fold(initialValue, combine);

  @override
  Iterable<E> followedBy(Iterable<E> other) => $value.followedBy(other);

  @override
  void forEach(void Function(E element) action) => $value.forEach(action);

  @override
  bool get isEmpty => $value.isEmpty;

  @override
  bool get isNotEmpty => $value.isNotEmpty;

  @override
  Iterator<E> get iterator => $value.iterator;

  @override
  String join([String separator = ""]) => $value.join(separator);

  @override
  E get last => $value.last;

  @override
  E lastWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.lastWhere(test, orElse: orElse);

  @override
  Iterable<T> map<T>(T Function(E e) toElement) => $value.map(toElement);

  @override
  E reduce(E Function(E value, E element) combine) => $value.reduce(combine);

  @override
  E get single => $value.single;

  @override
  E singleWhere(bool Function(E element) test, {E Function()? orElse}) =>
      $value.singleWhere(test, orElse: orElse);

  @override
  Iterable<E> skip(int count) => $value.skip(count);

  @override
  Iterable<E> skipWhile(bool Function(E value) test) => $value.skipWhile(test);

  @override
  Iterable<E> take(int count) => $value.take(count);

  @override
  Iterable<E> takeWhile(bool Function(E value) test) => $value.takeWhile(test);

  @override
  List<E> toList({bool growable = true}) => $value.toList(growable: growable);

  @override
  Set<E> toSet() => $value.toSet();

  @override
  Iterable<E> where(bool Function(E element) test) => $value.where(test);

  @override
  Iterable<T> whereType<T>() => $value.whereType<T>();
}

/// Canonical list storage over a native host list. Conversion stays lazy and
/// direct list bytecodes can use it without knowing which wrapper created it.
final class $MappedListView<E> extends $List<$Value?> {
  $MappedListView(
    this.hostBacking,
    $Value Function(E value) mapper, {
    super.runtimeTypeId,
    super.runtime,
  }) : super.wrap(_MappedCanonicalList<E>(hostBacking, mapper));

  final List<E> hostBacking;
}

final class _MappedCanonicalList<E> extends ListBase<$Value?> {
  _MappedCanonicalList(this.backing, this.mapper);

  final List<E> backing;
  final $Value Function(E value) mapper;

  @override
  int get length => backing.length;

  @override
  set length(int value) => backing.length = value;

  @override
  $Value? operator [](int index) {
    final value = backing[index];
    return value == null ? null : mapper(value);
  }

  @override
  void operator []=(int index, $Value? value) {
    backing[index] = _export(value);
  }

  E _export($Value? value) =>
      (value == null || value is $null ? null : value.$reified) as E;

  @override
  void add($Value? value) => backing.add(_export(value));

  @override
  void addAll(Iterable<$Value?> iterable) =>
      backing.addAll(iterable.map(_export));

  @override
  void insert(int index, $Value? value) =>
      backing.insert(index, _export(value));

  @override
  void insertAll(int index, Iterable<$Value?> iterable) =>
      backing.insertAll(index, iterable.map(_export));
}
