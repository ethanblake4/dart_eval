import 'dart:collection';

import 'package:dart_eval/src/eval/runtime/class.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_instance.dart';
import 'package:dart_eval/src/eval/shared/types.dart' show CoreTypes;
import 'package:dart_eval/stdlib/core.dart'
    show $Iterable, $Map, $String, $bool, $double, $int;

/// Backing map for string-keyed guest maps (`Map<String, V>`).
///
/// Stores keys directly as raw Dart [String]s in [raw] while presenting a
/// standard `Map<Object?, Object?>` view to `$Map` methods and interop code.
/// Fast VM ops read and write [raw] directly with zero `$String` allocations.
final class TypedStringBackingMap extends MapBase<Object?, Object?> {
  TypedStringBackingMap() : raw = <String, Object?>{};

  final Map<String, Object?> raw;

  @override
  Object? operator [](Object? key) {
    if (key is $String) return raw[key.$value];
    if (key is String) return raw[key];
    return null;
  }

  @override
  void operator []=(Object? key, Object? value) {
    final k = key is $String ? key.$value : key as String;
    raw[k] = value;
  }

  @override
  bool containsKey(Object? key) {
    if (key is $String) return raw.containsKey(key.$value);
    if (key is String) return raw.containsKey(key);
    return false;
  }

  @override
  Object? remove(Object? key) {
    if (key is $String) return raw.remove(key.$value);
    if (key is String) return raw.remove(key);
    return null;
  }

  @override
  void clear() => raw.clear();

  @override
  int get length => raw.length;

  @override
  bool get isEmpty => raw.isEmpty;

  @override
  bool get isNotEmpty => raw.isNotEmpty;

  @override
  Iterable<Object?> get keys => raw.keys.map($String.new);

  @override
  Iterable<Object?> get values => raw.values;

  @override
  void forEach(void Function(Object? key, Object? value) action) {
    raw.forEach((k, v) => action($String(k), v));
  }
}

/// Native storage whose reads already produce canonical guest values.
///
/// Internal boxing uses this final wrapper so indexed dispatch can trust its
/// inherited Map adapter without bypassing external wrapper overrides.
final class TypedNativeMap<K, V> extends $Map<K, V> {
  TypedNativeMap.wrap(super.$value, {super.runtimeTypeId, super.runtime})
    : rawStringMap = $value is TypedStringBackingMap
          ? ($value as TypedStringBackingMap).raw
          : null,
      super.wrap();

  /// Non-null when this map is backed by a [TypedStringBackingMap].
  final Map<String, Object?>? rawStringMap;

  // Cached per-runtime fast-check state for [checkedSetString].
  Runtime? _strCheckRuntime;
  int _strCheckOwnerType = -1;
  bool _strKeyValid = false;
  int _strValueCheckKind = 0;
  int _strValueTypeId = -1;
  Runtime? _valuesTypeRuntime;
  int? _valuesTypeId;

  /// Fast `map.values` iterable preserving exact reified `Iterable<V>` type.
  @pragma('vm:prefer-inline')
  $Iterable valuesIterable(Runtime runtime) {
    final raw = rawStringMap;
    final Iterable vals = raw != null ? raw.values : $value.values;
    if (!identical(_valuesTypeRuntime, runtime)) {
      _valuesTypeRuntime = runtime;
      final elementType = runtime.runtimeTypeArgumentAt(
        $getRuntimeType(runtime),
        1,
      );
      _valuesTypeId = elementType == null
          ? null
          : runtime.internParameterizedType(CoreTypes.iterable, [elementType]);
    }
    return $Iterable.wrap(vals, runtime: runtime, runtimeTypeId: _valuesTypeId);
  }

  /// Checked `map[stringKey] = value` without allocating a `$String` wrapper
  /// when backed by [TypedStringBackingMap].
  @pragma('vm:prefer-inline')
  void checkedSetString(Runtime runtime, String key, $Value? value) {
    final raw = rawStringMap;
    if (raw == null) {
      $Map.$checkedIndexSet(runtime, this, $String(key), value);
      return;
    }
    final typeId = typedRuntimeTypeId;
    if (typeId != null) {
      if (!identical(_strCheckRuntime, runtime)) {
        _strCheckRuntime = runtime;
        final ownerType = $getRuntimeType(runtime);
        _strCheckOwnerType = ownerType;
        final desc = runtime.descriptorFor(ownerType);
        if (desc.length >= 4) {
          _strKeyValid = runtime.acceptsRawStringType(desc[2]);
          _strValueTypeId = desc[3];
          _strValueCheckKind = runtime.fastValueCheckKind(desc[3]);
        } else {
          _strKeyValid = false;
          _strValueTypeId = -1;
          _strValueCheckKind = 1;
        }
      }
      if (!_strKeyValid) {
        runtime.assertTypedTypeArgument(
          $String(key),
          _strCheckOwnerType,
          0,
        );
      }
      final ok = switch (_strValueCheckKind) {
        1 => true,
        2 => value is $int,
        3 => value is $double,
        4 => value is $String,
        5 => value is $bool,
        6 =>
          value is TypedInstance &&
              value.dispatchRoot.runtimeTypeId == _strValueTypeId &&
              (value.dispatchRoot.runtime == null ||
                  identical(value.dispatchRoot.runtime, runtime)),
        _ => false,
      };
      if (!ok) {
        runtime.assertTypedTypeArgument(value, _strCheckOwnerType, 1);
      }
    }
    raw[key] = value;
  }
}
