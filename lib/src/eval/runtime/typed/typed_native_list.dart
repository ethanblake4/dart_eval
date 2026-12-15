import 'dart:collection';
import 'dart:typed_data';

import 'package:dart_eval/dart_eval_bridge.dart' show $Instance;
import 'package:dart_eval/stdlib/core.dart' show $List, $double, $int;
import 'package:dart_eval/stdlib/typed_data.dart';

final Int64List _emptyInt64 = Int64List(0);
final Float64List _emptyFloat64 = Float64List(0);

/// Unboxed `Int64List`-backed storage for guest `List<int>` values.
///
/// Presents a standard `List<Object?>` view returning `$int` wrappers to bridge
/// and fallback callers while exposing zero-allocation raw `int` accessors for
/// specialized VM instructions.
final class TypedIntBackingList extends ListBase<Object?> {
  TypedIntBackingList.empty({this.growable = true, this.readOnly = false})
    : _data = _emptyInt64,
      _length = 0;

  TypedIntBackingList.filled(
    int length,
    int fill, {
    this.growable = false,
    this.readOnly = false,
  }) : _length = _checkLength(length),
       _data = length == 0 ? _emptyInt64 : Int64List(length) {
    if (fill != 0 && length > 0) {
      _data.fillRange(0, length, fill);
    }
  }

  TypedIntBackingList.fromData(
    this._data,
    this._length, {
    this.growable = true,
    this.readOnly = false,
  });

  TypedIntBackingList.copy(
    TypedIntBackingList other, {
    this.growable = true,
    this.readOnly = false,
  }) : _length = other._length,
       _data = other._length == 0 ? _emptyInt64 : Int64List(other._length) {
    if (_length > 0) {
      _data.setRange(0, _length, other._data);
    }
  }

  static int _checkLength(int length) {
    RangeError.checkNotNegative(length, 'length');
    return length;
  }

  Int64List _data;
  int _length;
  final bool growable;
  final bool readOnly;

  @pragma('vm:never-inline')
  Never _throwRange(int index) =>
      throw RangeError.index(index, this, 'index', null, _length);

  @pragma('vm:never-inline')
  Never _throwUnmodifiable() =>
      throw UnsupportedError('Cannot modify an unmodifiable list');

  @pragma('vm:never-inline')
  Never _throwFixedOrUnmodifiable() => throw UnsupportedError(
    readOnly
        ? 'Cannot modify an unmodifiable list'
        : 'Cannot change the length of a fixed-length list',
  );

  @pragma('vm:never-inline')
  Int64List _grow(int minCapacity) {
    var cap = _data.isEmpty ? 8 : _data.length * 2;
    if (cap < minCapacity) cap = minCapacity;
    final next = Int64List(cap);
    if (_length > 0) {
      next.setRange(0, _length, _data);
    }
    return _data = next;
  }

  @pragma('vm:prefer-inline')
  int getInt(int index) {
    if (index < 0 || index >= _length) _throwRange(index);
    return _data[index];
  }

  @pragma('vm:prefer-inline')
  void setInt(int index, int value) {
    if (readOnly) _throwUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    _data[index] = value;
  }

  @pragma('vm:prefer-inline')
  void addInt(int value) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    final len = _length;
    var data = _data;
    if (len == data.length) {
      data = _grow(len + 1);
    }
    data[len] = value;
    _length = len + 1;
  }

  @pragma('vm:prefer-inline')
  int removeLastInt() {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    final len = _length;
    if (len == 0) {
      throw RangeError('Invalid value: Valid value range is empty: -1');
    }
    final next = len - 1;
    _length = next;
    return _data[next];
  }

  @override
  int get length => _length;

  @override
  set length(int newLength) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkNotNegative(newLength, 'newLength');
    if (newLength > _length) {
      throw TypeError();
    }
    _length = newLength;
  }

  @override
  Object? operator [](int index) => $int(getInt(index));

  @override
  void operator []=(int index, Object? value) {
    if (readOnly) _throwUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    if (value is $int) {
      _data[index] = value.$value;
    } else if (value is int) {
      _data[index] = value;
    } else {
      throw TypeError();
    }
  }

  @override
  void add(Object? element) {
    if (element is $int) {
      addInt(element.$value);
    } else if (element is int) {
      addInt(element);
    } else {
      if (readOnly || !growable) _throwFixedOrUnmodifiable();
      throw TypeError();
    }
  }

  @override
  void addAll(Iterable<Object?> iterable) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    if (iterable is TypedIntBackingList) {
      final addLen = iterable._length;
      if (addLen == 0) return;
      final needed = _length + addLen;
      var data = _data;
      if (needed > data.length) data = _grow(needed);
      data.setRange(_length, needed, iterable._data);
      _length = needed;
      return;
    }
    for (final e in iterable) {
      add(e);
    }
  }

  @override
  void insert(int index, Object? element) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValueInInterval(index, 0, _length, 'index');
    final int val;
    if (element is $int) {
      val = element.$value;
    } else if (element is int) {
      val = element;
    } else {
      throw TypeError();
    }
    final len = _length;
    var data = _data;
    if (len == data.length) data = _grow(len + 1);
    if (index < len) {
      data.setRange(index + 1, len + 1, data, index);
    }
    data[index] = val;
    _length = len + 1;
  }

  @override
  void insertAll(int index, Iterable<Object?> iterable) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValueInInterval(index, 0, _length, 'index');
    final items = <int>[];
    for (final e in iterable) {
      if (e is $int) {
        items.add(e.$value);
      } else if (e is int) {
        items.add(e);
      } else {
        throw TypeError();
      }
    }
    final addLen = items.length;
    if (addLen == 0) return;
    final len = _length;
    final needed = len + addLen;
    var data = _data;
    if (needed > data.length) data = _grow(needed);
    if (index < len) {
      data.setRange(index + addLen, needed, data, index);
    }
    for (var i = 0; i < addLen; i++) {
      data[index + i] = items[i];
    }
    _length = needed;
  }

  @override
  Object? removeAt(int index) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    final removed = _data[index];
    final nextLen = _length - 1;
    if (index < nextLen) {
      _data.setRange(index, nextLen, _data, index + 1);
    }
    _length = nextLen;
    return $int(removed);
  }

  @override
  Object? removeLast() => $int(removeLastInt());

  @override
  void removeRange(int start, int end) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValidRange(start, end, _length);
    final count = end - start;
    if (count == 0) return;
    final nextLen = _length - count;
    if (end < _length) {
      _data.setRange(start, nextLen, _data, end);
    }
    _length = nextLen;
  }

  @override
  void replaceRange(int start, int end, Iterable<Object?> newContents) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValidRange(start, end, _length);
    final items = <int>[];
    for (final e in newContents) {
      if (e is $int) {
        items.add(e.$value);
      } else if (e is int) {
        items.add(e);
      } else {
        throw TypeError();
      }
    }
    final removeCount = end - start;
    final addCount = items.length;
    final delta = addCount - removeCount;
    final nextLen = _length + delta;
    var data = _data;
    if (nextLen > data.length) data = _grow(nextLen);
    if (delta != 0 && end < _length) {
      data.setRange(start + addCount, nextLen, data, end);
    }
    for (var i = 0; i < addCount; i++) {
      data[start + i] = items[i];
    }
    _length = nextLen;
  }

  @override
  void clear() {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    _length = 0;
  }

  @override
  void sort([int Function(Object? a, Object? b)? compare]) {
    if (readOnly) _throwUnmodifiable();
    if (compare == null) {
      if (_length > 1) {
        Int64List.sublistView(_data, 0, _length).sort();
      }
      return;
    }
    super.sort(compare);
  }
}

/// Unboxed `Float64List`-backed storage for guest `List<double>` values.
///
/// Presents a standard `List<Object?>` view returning `$double` wrappers to
/// bridge and fallback callers while exposing zero-allocation raw `double`
/// accessors for specialized VM instructions.
final class TypedDoubleBackingList extends ListBase<Object?> {
  TypedDoubleBackingList.empty({this.growable = true, this.readOnly = false})
    : _data = _emptyFloat64,
      _length = 0;

  TypedDoubleBackingList.filled(
    int length,
    double fill, {
    this.growable = false,
    this.readOnly = false,
  }) : _length = _checkLength(length),
       _data = length == 0 ? _emptyFloat64 : Float64List(length) {
    if (fill != 0.0 && length > 0) {
      _data.fillRange(0, length, fill);
    } else if (fill.isNegative && length > 0) {
      // Preserve -0.0 sign bit.
      _data.fillRange(0, length, fill);
    }
  }

  TypedDoubleBackingList.fromData(
    this._data,
    this._length, {
    this.growable = true,
    this.readOnly = false,
  });

  TypedDoubleBackingList.copy(
    TypedDoubleBackingList other, {
    this.growable = true,
    this.readOnly = false,
  }) : _length = other._length,
       _data = other._length == 0 ? _emptyFloat64 : Float64List(other._length) {
    if (_length > 0) {
      _data.setRange(0, _length, other._data);
    }
  }

  static int _checkLength(int length) {
    RangeError.checkNotNegative(length, 'length');
    return length;
  }

  Float64List _data;
  int _length;
  final bool growable;
  final bool readOnly;

  @pragma('vm:never-inline')
  Never _throwRange(int index) =>
      throw RangeError.index(index, this, 'index', null, _length);

  @pragma('vm:never-inline')
  Never _throwUnmodifiable() =>
      throw UnsupportedError('Cannot modify an unmodifiable list');

  @pragma('vm:never-inline')
  Never _throwFixedOrUnmodifiable() => throw UnsupportedError(
    readOnly
        ? 'Cannot modify an unmodifiable list'
        : 'Cannot change the length of a fixed-length list',
  );

  @pragma('vm:never-inline')
  Float64List _grow(int minCapacity) {
    var cap = _data.isEmpty ? 8 : _data.length * 2;
    if (cap < minCapacity) cap = minCapacity;
    final next = Float64List(cap);
    if (_length > 0) {
      next.setRange(0, _length, _data);
    }
    return _data = next;
  }

  @pragma('vm:prefer-inline')
  double getDouble(int index) {
    if (index < 0 || index >= _length) _throwRange(index);
    return _data[index];
  }

  @pragma('vm:prefer-inline')
  void setDouble(int index, double value) {
    if (readOnly) _throwUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    _data[index] = value;
  }

  @pragma('vm:prefer-inline')
  void addDouble(double value) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    final len = _length;
    var data = _data;
    if (len == data.length) {
      data = _grow(len + 1);
    }
    data[len] = value;
    _length = len + 1;
  }

  @pragma('vm:prefer-inline')
  double removeLastDouble() {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    final len = _length;
    if (len == 0) {
      throw RangeError('Invalid value: Valid value range is empty: -1');
    }
    final next = len - 1;
    _length = next;
    return _data[next];
  }

  @override
  int get length => _length;

  @override
  set length(int newLength) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkNotNegative(newLength, 'newLength');
    if (newLength > _length) {
      throw TypeError();
    }
    _length = newLength;
  }

  @override
  Object? operator [](int index) => $double(getDouble(index));

  @override
  void operator []=(int index, Object? value) {
    if (readOnly) _throwUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    if (value is $double) {
      _data[index] = value.$value;
    } else if (value is double) {
      _data[index] = value;
    } else {
      throw TypeError();
    }
  }

  @override
  void add(Object? element) {
    if (element is $double) {
      addDouble(element.$value);
    } else if (element is double) {
      addDouble(element);
    } else {
      if (readOnly || !growable) _throwFixedOrUnmodifiable();
      throw TypeError();
    }
  }

  @override
  void addAll(Iterable<Object?> iterable) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    if (iterable is TypedDoubleBackingList) {
      final addLen = iterable._length;
      if (addLen == 0) return;
      final needed = _length + addLen;
      var data = _data;
      if (needed > data.length) data = _grow(needed);
      data.setRange(_length, needed, iterable._data);
      _length = needed;
      return;
    }
    for (final e in iterable) {
      add(e);
    }
  }

  @override
  void insert(int index, Object? element) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValueInInterval(index, 0, _length, 'index');
    final double val;
    if (element is $double) {
      val = element.$value;
    } else if (element is double) {
      val = element;
    } else {
      throw TypeError();
    }
    final len = _length;
    var data = _data;
    if (len == data.length) data = _grow(len + 1);
    if (index < len) {
      data.setRange(index + 1, len + 1, data, index);
    }
    data[index] = val;
    _length = len + 1;
  }

  @override
  void insertAll(int index, Iterable<Object?> iterable) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValueInInterval(index, 0, _length, 'index');
    final items = <double>[];
    for (final e in iterable) {
      if (e is $double) {
        items.add(e.$value);
      } else if (e is double) {
        items.add(e);
      } else {
        throw TypeError();
      }
    }
    final addLen = items.length;
    if (addLen == 0) return;
    final len = _length;
    final needed = len + addLen;
    var data = _data;
    if (needed > data.length) data = _grow(needed);
    if (index < len) {
      data.setRange(index + addLen, needed, data, index);
    }
    for (var i = 0; i < addLen; i++) {
      data[index + i] = items[i];
    }
    _length = needed;
  }

  @override
  Object? removeAt(int index) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    if (index < 0 || index >= _length) _throwRange(index);
    final removed = _data[index];
    final nextLen = _length - 1;
    if (index < nextLen) {
      _data.setRange(index, nextLen, _data, index + 1);
    }
    _length = nextLen;
    return $double(removed);
  }

  @override
  Object? removeLast() => $double(removeLastDouble());

  @override
  void removeRange(int start, int end) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValidRange(start, end, _length);
    final count = end - start;
    if (count == 0) return;
    final nextLen = _length - count;
    if (end < _length) {
      _data.setRange(start, nextLen, _data, end);
    }
    _length = nextLen;
  }

  @override
  void replaceRange(int start, int end, Iterable<Object?> newContents) {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    RangeError.checkValidRange(start, end, _length);
    final items = <double>[];
    for (final e in newContents) {
      if (e is $double) {
        items.add(e.$value);
      } else if (e is double) {
        items.add(e);
      } else {
        throw TypeError();
      }
    }
    final removeCount = end - start;
    final addCount = items.length;
    final delta = addCount - removeCount;
    final nextLen = _length + delta;
    var data = _data;
    if (nextLen > data.length) data = _grow(nextLen);
    if (delta != 0 && end < _length) {
      data.setRange(start + addCount, nextLen, data, end);
    }
    for (var i = 0; i < addCount; i++) {
      data[start + i] = items[i];
    }
    _length = nextLen;
  }

  @override
  void clear() {
    if (readOnly || !growable) _throwFixedOrUnmodifiable();
    _length = 0;
  }

  @override
  void sort([int Function(Object? a, Object? b)? compare]) {
    if (readOnly) _throwUnmodifiable();
    if (compare == null) {
      if (_length > 1) {
        Float64List.sublistView(_data, 0, _length).sort();
      }
      return;
    }
    super.sort(compare);
  }
}

/// Native typed lists have concrete SDK classes even when an API declares List.
/// Keep their original backing and dispatch instead of erasing that class in a
/// canonical List view.
$Instance? wrapNativeTypedList(Object? value) => switch (value) {
  Uint8List() => $Uint8List.wrap(value),
  Uint8ClampedList() => $Uint8ClampedList.wrap(value),
  Int8List() => $Int8List.wrap(value),
  Uint16List() => $Uint16List.wrap(value),
  Int16List() => $Int16List.wrap(value),
  Uint32List() => $Uint32List.wrap(value),
  Int32List() => $Int32List.wrap(value),
  Uint64List() => $Uint64List.wrap(value),
  Int64List() => $Int64List.wrap(value),
  Float32List() => $Float32List.wrap(value),
  Float64List() => $Float64List.wrap(value),
  _ => null,
};

/// Native storage whose reads already produce canonical guest values.
///
/// Internal boxing uses this final wrapper so indexed dispatch can trust its
/// inherited List adapter without bypassing external wrapper overrides.
final class TypedNativeList<E> extends $List<E> {
  TypedNativeList.wrap(
    super.$value, {
    super.runtimeTypeId,
    super.runtime,
    super.isolateGrowable,
    super.isolateReadOnly,
  }) : rawIntList = $value is TypedIntBackingList
           ? $value as TypedIntBackingList
           : null,
       rawDoubleList = $value is TypedDoubleBackingList
           ? $value as TypedDoubleBackingList
           : null,
       super.wrap();

  /// Non-null when this list is backed by unboxed 64-bit integer storage.
  final TypedIntBackingList? rawIntList;

  /// Non-null when this list is backed by unboxed 64-bit double storage.
  final TypedDoubleBackingList? rawDoubleList;
}
