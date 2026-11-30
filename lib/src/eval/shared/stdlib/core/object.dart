// ignore_for_file: non_constant_identifier_names, constant_identifier_names

import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_interop.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_instance.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'error_hooks.dart' show formatLanguageNoSuchMethodError;

/// dart_eval [$Instance] representation of an [Object]
class $Object implements $Instance {
  $Object(this.$value);

  static const $declaration = BridgeClassDef(
    BridgeClassType(
      BridgeTypeRef(CoreTypes.object),
      $extends: BridgeTypeRef(CoreTypes.dynamic),
      isAbstract: true,
    ),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.object)),
          params: [],
        ),
        isFactory: false,
      ),
    },
    methods: {
      'noSuchMethod': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.dynamic)),
          params: [
            BridgeParameter(
              'invocation',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.invocation)),
              false,
            ),
          ],
        ),
      ),
      '!=': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
          params: [
            BridgeParameter(
              'other',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.dynamic),
                nullable: true,
              ),
              false,
            ),
          ],
        ),
      ),
      '==': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
          params: [
            BridgeParameter(
              'other',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.dynamic),
                nullable: true,
              ),
              false,
            ),
          ],
        ),
      ),
      'toString': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
          params: [],
        ),
      ),
      'hash': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
          params: [
            BridgeParameter(
              'object1',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              false,
            ),
            BridgeParameter(
              'object2',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              false,
            ),
            BridgeParameter(
              'object3',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object4',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object5',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object6',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object7',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object8',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object9',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object10',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object11',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object12',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'object13',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.object),
                nullable: true,
              ),
              true,
            ),
          ],
          namedParams: [],
        ),
        isStatic: true,
      ),
      'hashAll': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
          params: [
            BridgeParameter(
              'objects',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(CoreTypes.object),
                    nullable: true,
                  ),
                ]),
              ),
              false,
            ),
          ],
        ),
        isStatic: true,
      ),
      'hashAllUnordered': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
          params: [
            BridgeParameter(
              'objects',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.iterable, [
                  BridgeTypeAnnotation(
                    BridgeTypeRef(CoreTypes.object),
                    nullable: true,
                  ),
                ]),
              ),
              false,
            ),
          ],
        ),
        isStatic: true,
      ),
    },
    getters: {
      'hashCode': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int)),
          params: [],
        ),
      ),
      'runtimeType': BridgeMethodDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.type)),
          params: [],
        ),
      ),
    },
    wrap: true,
  );

  @override
  final Object $value;

  @override
  dynamic get $reified => $value;

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    switch (identifier) {
      case '==':
        return $Closure(__equals.func, this);
      case '!=':
        return $Closure(__not_equals.func, this);
      case 'toString':
        return $Closure.withNamed(
          __toString.func,
          this,
          positionalParameterCount: 0,
          namedParameters: const [],
        );
      case 'noSuchMethod':
        return noSuchMethodTearOff(this);
      case 'hashCode':
        return $int($value.hashCode);
    }

    throw NoSuchMethodError.withInvocation(
      $value,
      Invocation.method(Symbol(identifier), null),
    );
  }

  /// Wrapper for the [Object.new] constructor
  static $Value? $new(Runtime runtime, Object? r, Object? s, Object? c) {
    return $Object(Object());
  }

  /// dart_eval implementation of [Object.hash]
  ///
  /// Strange implementation is due to the use of internal-only APIs in the
  /// original method
  static $int $hash(Runtime runtime, Object? r, Object? s, Object? c) {
    final object1 = (r as $Value?)?.$value;
    final object2 = (s as $Value?)?.$value;
    final rest = c as List<Object?>;
    final object3 = rest[0] as $Value?;
    final object4 = rest[1] as $Value?;
    final object5 = rest[2] as $Value?;
    final object6 = rest[3] as $Value?;
    final object7 = rest[4] as $Value?;
    final object8 = rest[5] as $Value?;
    final object9 = rest[6] as $Value?;
    final object10 = rest[7] as $Value?;
    final object11 = rest[8] as $Value?;
    final object12 = rest[9] as $Value?;
    final object13 = rest[10] as $Value?;

    if (null == object3) {
      return $int(Object.hash(object1, object2));
    }
    if (null == object4) {
      return $int(Object.hash(object1, object2, object3.$value));
    }
    if (null == object5) {
      return $int(
        Object.hash(object1, object2, object3.$value, object4.$value),
      );
    }
    if (null == object6) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
        ),
      );
    }
    if (null == object7) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
        ),
      );
    }
    if (null == object8) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
        ),
      );
    }
    if (null == object9) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
          object8.$value,
        ),
      );
    }
    if (null == object10) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
          object8.$value,
          object9.$value,
        ),
      );
    }
    if (null == object11) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
          object8.$value,
          object9.$value,
          object10.$value,
        ),
      );
    }
    if (null == object12) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
          object8.$value,
          object9.$value,
          object10.$value,
          object11.$value,
        ),
      );
    }
    if (null == object13) {
      return $int(
        Object.hash(
          object1,
          object2,
          object3.$value,
          object4.$value,
          object5.$value,
          object6.$value,
          object7.$value,
          object8.$value,
          object9.$value,
          object10.$value,
          object11.$value,
          object12.$value,
        ),
      );
    }
    return $int(
      Object.hash(
        object1,
        object2,
        object3.$value,
        object4.$value,
        object5.$value,
        object6.$value,
        object7.$value,
        object8.$value,
        object9.$value,
        object10.$value,
        object11.$value,
        object12.$value,
        object13.$value,
      ),
    );
  }

  static $int $hashAll(Runtime runtime, Object? r, Object? s, Object? c) =>
      $int(Object.hashAll(_hashableObjects(r, runtime)));

  static $int $hashAllUnordered(
    Runtime runtime,
    Object? r,
    Object? s,
    Object? c,
  ) => $int(Object.hashAllUnordered(_hashableObjects(r, runtime)));

  static Iterable<Object?> _hashableObjects(Object? value, Runtime runtime) =>
      TypedInterop.exportIterable<Object?>(value, runtime).map((object) {
        if (object is! TypedInstance) return object;
        final hashCode = TypedInterop.getProperty(runtime, object, 'hashCode');
        return _HashCodeValue((hashCode as $int).$value);
      });

  static const $Function __equals = $Function(_equals);

  // Guest objects, functions and type descriptors have no native value.
  static Object? _equalityValue($Value? value) => value is TypedInstance
      ? value.dispatchRoot
      : value is EvalFunction || value is $TypeImpl
      ? value
      : value?.$value;

  static $Value? _equals(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final other = (r as $Value?);
    return $bool(_equalityValue(target) == _equalityValue(other));
  }

  static const $Function __not_equals = $Function(_not_equals);

  static $Value? _not_equals(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final other = (r as $Value?);
    return $bool(_equalityValue(target) != _equalityValue(other));
  }

  static const $Function __toString = $Function(_toString);

  /// Object is hand-maintained in bindgen.yaml because of its runtime ABI.
  /// Null shares Object's method tear-off, with a null bound receiver.
  static $Closure noSuchMethodTearOff($Instance? receiver) =>
      $Closure.withNamed(
        _noSuchMethod,
        receiver,
        positionalParameterCount: 1,
        namedParameters: const [],
      );

  static $Value? _noSuchMethod(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    final Object? receiver = target?.$reified;
    if (c != 1) {
      final count = c is int ? c : (c as List<Object?>).length + 2;
      throw NoSuchMethodError.withInvocation(
        receiver,
        Invocation.method(#noSuchMethod, [
          if (count > 0) r is $Value ? r.$reified : r,
          if (count > 1) s is $Value ? s.$reified : s,
          if (c is List<Object?>)
            for (final argument in c)
              argument is $Value ? argument.$reified : argument,
        ]),
      );
    }
    final invocation = (r as $Value).$reified as Invocation;
    try {
      return runtime.wrap(receiver.noSuchMethod(invocation));
    } on NoSuchMethodError catch (error) {
      throw formatLanguageNoSuchMethodError(error, invocation);
    }
  }

  static $Value? _toString(
    Runtime runtime,
    $Value? target,
    Object? r,
    Object? s,
    Object? c,
  ) {
    if (c != 0) {
      final count = c is int ? c : (c as List<Object?>).length + 2;
      final arguments = [
        if (count > 0) r,
        if (count > 1) s,
        if (c is List<Object?>) ...c,
      ];
      throw NoSuchMethodError.withInvocation(
        target!.$reified,
        Invocation.method(#toString, [
          for (final argument in arguments)
            argument is $Value ? argument.$reified : argument,
        ]),
      );
    }
    return $String(target!.$reified.toString());
  }

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    throw NoSuchMethodError.withInvocation(
      $value,
      Invocation.setter(Symbol(identifier), value),
    );
  }

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType(CoreTypes.object);
}

final class _HashCodeValue {
  const _HashCodeValue(this.hashCode);

  @override
  final int hashCode;

  @override
  bool operator ==(Object other) => identical(this, other);
}
