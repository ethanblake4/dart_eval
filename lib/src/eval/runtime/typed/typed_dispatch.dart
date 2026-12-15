import 'package:dart_eval/src/eval/runtime/class.dart';
import 'package:dart_eval/src/eval/bridge/runtime_bridge.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';
import 'package:dart_eval/src/eval/runtime/function.dart';
import 'package:dart_eval/stdlib/core.dart'
    show
        $Iterator,
        $List,
        $Map,
        $MappedListView,
        $String,
        $StringBuffer,
        $bool,
        $double,
        $int,
        $null;

import 'typed_call_site.dart';
import 'typed_closure.dart';
import 'typed_closure_descriptor.dart';
import 'typed_frame.dart';
import 'typed_function.dart';
import 'typed_instance.dart';
import 'typed_interop.dart';
import 'typed_native_list.dart';
import 'typed_native_map.dart';
import 'typed_program.dart';

/// Resolve members outside the arithmetic loop without moving their arguments.
abstract final class TypedDispatch {
  /// Sentinel returned by [invokeHostFast] when the receiver/method pair is not
  /// handled by a host fast path.
  static const Object unhandled = Object();

  static final $bool _boxedTrue = $bool(true);
  static final $bool _boxedFalse = $bool(false);
  static final $String _boxedTrueStr = $String('true');
  static final $String _boxedFalseStr = $String('false');
  static final $String _boxedNullStr = $String('null');

  /// Outlined host SDK fast-path dispatcher so the VM's hot `_dispatch` loop
  /// stays compact while avoiding `$Closure` allocations and bridge overhead
  /// on common `StringBuffer`, `List`, `Map`, `String`, and `Iterator` calls.
  @pragma('vm:never-inline')
  static Object? invokeHostFast(
    int hostKind,
    Object? recv,
    List<Object?> oStack,
    int argBase,
    Runtime? runtime,
  ) {
    switch (hostKind) {
      case TypedHostFastKind.bufWrite:
        if (recv is $StringBuffer) {
          final a = oStack[argBase + 1];
          oStack[argBase] = null;
          oStack[argBase + 1] = null;
          if (a == null || a is $null) {
            recv.$value.write(null);
          } else if (a is $String) {
            recv.$value.write(a.$value);
          } else if (a is $int) {
            recv.$value.write(a.$value);
          } else if (a is $double) {
            recv.$value.write(a.$value);
          } else if (a is $bool) {
            recv.$value.write(a.$value);
          } else {
            recv.$value.write(
              TypedInterop.exportExternal(a, runtime: runtime),
            );
          }
          return null;
        }
      case TypedHostFastKind.bufWriteCharCode:
        if (recv is $StringBuffer) {
          final a = oStack[argBase + 1];
          if (a is $int) {
            oStack[argBase] = null;
            oStack[argBase + 1] = null;
            recv.$value.writeCharCode(a.$value);
            return null;
          }
        }
      case TypedHostFastKind.toStringMethod:
        if (recv is $String) {
          oStack[argBase] = null;
          return recv;
        } else if (recv is $StringBuffer) {
          oStack[argBase] = null;
          return $String(recv.$value.toString());
        } else if (recv is $int) {
          oStack[argBase] = null;
          return $String(recv.$value.toString());
        } else if (recv is $double) {
          oStack[argBase] = null;
          return $String(recv.$value.toString());
        } else if (recv is $bool) {
          oStack[argBase] = null;
          return recv.$value ? _boxedTrueStr : _boxedFalseStr;
        } else if (recv == null || recv is $null) {
          oStack[argBase] = null;
          return _boxedNullStr;
        }
      case TypedHostFastKind.moveNextMethod:
        if (recv is $Iterator) {
          oStack[argBase] = null;
          return recv.$value.moveNext() ? _boxedTrue : _boxedFalse;
        }
      case TypedHostFastKind.currentGetter:
        if (recv is $Iterator) {
          oStack[argBase] = null;
          final cur = recv.$value.current;
          if (cur == null || cur is $null) return null;
          if (cur is $Value) return cur;
          return (cur is List || cur is Map || cur is Set)
              ? TypedInterop.boxExternal(cur, runtime: runtime)
              : runtime!.wrapAlways(cur);
        }
      case TypedHostFastKind.isEmptyGetter:
        if (recv is TypedNativeList) {
          oStack[argBase] = null;
          return recv.$value.isEmpty ? _boxedTrue : _boxedFalse;
        } else if (recv is TypedNativeMap) {
          oStack[argBase] = null;
          final raw = recv.rawStringMap;
          return (raw != null ? raw.isEmpty : recv.$value.isEmpty)
              ? _boxedTrue
              : _boxedFalse;
        } else if (recv is $String) {
          oStack[argBase] = null;
          return recv.$value.isEmpty ? _boxedTrue : _boxedFalse;
        } else if (recv is $StringBuffer) {
          oStack[argBase] = null;
          return recv.$value.isEmpty ? _boxedTrue : _boxedFalse;
        }
      case TypedHostFastKind.isNotEmptyGetter:
        if (recv is TypedNativeList) {
          oStack[argBase] = null;
          return recv.$value.isNotEmpty ? _boxedTrue : _boxedFalse;
        } else if (recv is TypedNativeMap) {
          oStack[argBase] = null;
          final raw = recv.rawStringMap;
          return (raw != null ? raw.isNotEmpty : recv.$value.isNotEmpty)
              ? _boxedTrue
              : _boxedFalse;
        } else if (recv is $String) {
          oStack[argBase] = null;
          return recv.$value.isNotEmpty ? _boxedTrue : _boxedFalse;
        } else if (recv is $StringBuffer) {
          oStack[argBase] = null;
          return recv.$value.isNotEmpty ? _boxedTrue : _boxedFalse;
        }
      case TypedHostFastKind.lengthGetter:
        if (recv is TypedNativeList) {
          oStack[argBase] = null;
          return $int(recv.$value.length);
        } else if (recv is TypedNativeMap) {
          oStack[argBase] = null;
          final raw = recv.rawStringMap;
          return $int(raw != null ? raw.length : recv.$value.length);
        } else if (recv is $String) {
          oStack[argBase] = null;
          return $int(recv.$value.length);
        } else if (recv is $StringBuffer) {
          oStack[argBase] = null;
          return $int(recv.$value.length);
        }
      case TypedHostFastKind.toListMethod:
        if (recv is TypedNativeList) {
          oStack[argBase] = null;
          final rawI = recv.rawIntList;
          final rawD = recv.rawDoubleList;
          final List<Object?> copy = rawI != null
              ? TypedIntBackingList.copy(rawI, growable: true)
              : rawD != null
              ? TypedDoubleBackingList.copy(rawD, growable: true)
              : List<Object?>.of(recv.$value, growable: true);
          return TypedNativeList.wrap(
            copy,
            runtime: recv.typedRuntime,
            runtimeTypeId: recv.typedRuntimeTypeId,
          );
        }
      case TypedHostFastKind.containsKeyMethod:
        if (recv is TypedNativeMap) {
          final key = oStack[argBase + 1];
          oStack[argBase] = null;
          oStack[argBase + 1] = null;
          final raw = recv.rawStringMap;
          final hit = raw != null
              ? (key is $String && raw.containsKey(key.$value))
              : recv.$value.containsKey(key ?? const $null());
          return hit ? _boxedTrue : _boxedFalse;
        }
      case TypedHostFastKind.removeMethod:
        if (recv is TypedNativeList) {
          final target = oStack[argBase + 1];
          oStack[argBase] = null;
          oStack[argBase + 1] = null;
          final list = recv.$value;
          for (var k = 0; k < list.length; k++) {
            final elem = list[k];
            if (identical(elem, target) ||
                TypedInterop.equals(runtime, elem, target)) {
              list.removeAt(k);
              return _boxedTrue;
            }
          }
          return _boxedFalse;
        } else if (recv is TypedNativeMap) {
          final key = oStack[argBase + 1];
          oStack[argBase] = null;
          oStack[argBase + 1] = null;
          final raw = recv.rawStringMap;
          final removed = raw != null
              ? (key is $String ? raw.remove(key.$value) : null)
              : recv.$value.remove(key ?? const $null());
          return removed is $null ? null : removed;
        }
      case TypedHostFastKind.removeLastMethod:
        if (recv is TypedNativeList) {
          oStack[argBase] = null;
          final rawI = recv.rawIntList;
          if (rawI != null) return $int(rawI.removeLastInt());
          final rawD = recv.rawDoubleList;
          if (rawD != null) return $double(rawD.removeLastDouble());
          final removed = recv.$value.removeLast();
          return removed is $null ? null : removed;
        }
      case TypedHostFastKind.valuesGetter:
        if (recv is TypedNativeMap && runtime != null) {
          oStack[argBase] = null;
          return recv.valuesIterable(runtime);
        }
      case TypedHostFastKind.indexSetMethod:
        if (recv is TypedNativeMap && runtime != null) {
          final key = oStack[argBase + 1] as $Value?;
          final val = oStack[argBase + 2] as $Value?;
          oStack[argBase] = null;
          oStack[argBase + 1] = null;
          oStack[argBase + 2] = null;
          if (recv.rawStringMap != null && key is $String) {
            recv.checkedSetString(runtime, key.$value, val);
          } else {
            $Map.$checkedIndexSet(runtime, recv, key, val);
          }
          return null;
        } else if (recv is TypedNativeList && runtime != null) {
          final idxVal = oStack[argBase + 1];
          if (idxVal is $int) {
            final val = oStack[argBase + 2] as $Value?;
            oStack[argBase] = null;
            oStack[argBase + 1] = null;
            oStack[argBase + 2] = null;
            $List.$checkedIndexSet(runtime, recv, idxVal.$value, val);
            return null;
          }
        }
    }
    return unhandled;
  }

  /// Initialize or reset a per-call-site cache for [runtime], then resolve.
  @pragma('vm:never-inline')
  static TypedFunction? resolveAndCacheInit(
    TypedProgram program,
    TypedInstance receiver,
    List<Object?> oStack,
    int argBase,
    int siteIndex,
    Runtime? runtime,
  ) {
    final ic = TypedCallSiteCache(program.classes.length, runtime);
    program.callSiteCaches[siteIndex] = ic;
    return resolveAndCache(
      program,
      ic,
      receiver,
      oStack,
      argBase,
      siteIndex,
      runtime,
    );
  }

  /// Check exact arguments for a cached non-generic bound method against the
  /// CURRENT [receiver]'s runtime type (safe across distinct generic
  /// instantiations of the same class).
  @pragma('vm:never-inline')
  static void checkDescriptorArgs(
    TypedClosureDescriptor descriptor,
    TypedInstance receiver,
    List<Object?> oStack,
    int firstArgIndex,
    Runtime? runtime,
  ) {
    final paramTypes = descriptor.parameterTypeIds;
    if (runtime != null) {
      final ownerType = receiver.dispatchRoot.$getRuntimeType(runtime);
      for (var i = 0; i < paramTypes.length; i++) {
        final typeId = paramTypes[i];
        if (typeId < 0) continue;
        final value = oStack[firstArgIndex + i];
        if (!runtime.isTypedValueTypeInClassEnvironment(
          value,
          typeId,
          ownerType,
        )) {
          final expectedType = runtime.resolveTypedEnvironmentType(
            typeId,
            actualOwnerType: ownerType,
            callableTypeArguments: const [],
          );
          TypedInterop.throwTypeError(runtime, value, expectedType);
        }
      }
      return;
    }
    for (var i = 0; i < paramTypes.length; i++) {
      if (oStack[firstArgIndex + i] == null &&
          !descriptor.parameterNullable[i]) {
        throw TypeError();
      }
    }
  }

  /// Populate a missing entry in [ic] for `receiver.dispatchRoot.classId` and
  /// verify exact arguments if needed. Returns the resolved [TypedFunction] for
  /// direct frame entry, or `null` to fall back to [invokeSlice].
  @pragma('vm:never-inline')
  static TypedFunction? resolveAndCache(
    TypedProgram program,
    TypedCallSiteCache ic,
    TypedInstance receiver,
    List<Object?> oStack,
    int argBase,
    int siteIndex,
    Runtime? runtime,
  ) {
    if (receiver.runtime != null && !identical(receiver.runtime, runtime)) {
      return null;
    }
    final root = receiver.dispatchRoot;
    final cid = root.classId;
    final site = program.callSites[siteIndex];
    final member = root.resolve(
      site.kind,
      site.name,
      callerLibrary: site.callerLibrary,
    );
    if (member == null || !identical(member.receiver.program, program)) {
      ic.tag[cid] = -2;
      return null;
    }
    final function = member.function;
    if (site.typeArguments.isNotEmpty ||
        site.namedNames.isNotEmpty ||
        site.positionalCount != site.argumentCount ||
        function.argumentKinds.length != site.argumentCount + 1 ||
        (function.resultKind != TypedArgumentKind.object &&
            function.resultKind != null)) {
      ic.tag[cid] = -2;
      return null;
    }
    var hops = 0;
    Object? cur = root;
    while (!identical(cur, member.receiver)) {
      if (cur is! TypedInstance || hops >= 1000) {
        ic.tag[cid] = -2;
        return null;
      }
      cur = cur.superclass;
      hops++;
    }
    final descriptor = program.boundReceiverDescriptor(member.functionId);
    final isTrusted =
        site.argumentCount == 0 ||
        descriptor == null ||
        member.acceptsArgumentTypes(site.argumentTypes);
    if (!isTrusted) {
      if (descriptor.typeParameterBounds.isNotEmpty ||
          descriptor.defaultTypeArguments.isNotEmpty ||
          descriptor.instantiationTypeArguments.isNotEmpty) {
        ic.tag[cid] = -2;
        return null;
      }
      ic.descriptors[cid] = descriptor;
      checkDescriptorArgs(
        descriptor,
        member.receiver,
        oStack,
        argBase + 1,
        runtime,
      );
    }
    ic.functions[cid] = function;
    ic.tag[cid] = isTrusted ? hops : -(hops + 3);
    if (!identical(member.receiver, receiver)) {
      oStack[argBase] = member.receiver;
    }
    return function;
  }

  /// Outlined slow path for `callVirtual` PIC lookup when `ic == null`, runtime
  /// differs, `tag != 0 && tag != 1` (cache miss, deep inheritance > 1 hop, or
  /// covariant arg check).
  @pragma('vm:never-inline')
  static TypedFunction? resolveVirtualSlow(
    TypedProgram program,
    TypedCallSiteCache? ic,
    TypedInstance recv,
    TypedInstance root,
    int cid,
    List<Object?> oStack,
    int argBase,
    int siteIdx,
    Runtime? runtime,
  ) {
    if (ic == null || !identical(ic.runtime, runtime)) {
      return resolveAndCacheInit(program, recv, oStack, argBase, siteIdx, runtime);
    }
    final t = ic.tag[cid];
    if (t > 0) {
      var target = root;
      for (var k = 0; k < t; k++) {
        target = target.superclass as TypedInstance;
      }
      if (!identical(target, recv)) {
        oStack[argBase] = target;
      }
      return ic.functions[cid];
    }
    if (t == -1) {
      return resolveAndCache(program, ic, recv, oStack, argBase, siteIdx, runtime);
    }
    if (t <= -3) {
      final h = -(t + 3);
      var target = root;
      for (var k = 0; k < h; k++) {
        target = target.superclass as TypedInstance;
      }
      if (!identical(target, recv)) {
        oStack[argBase] = target;
      }
      checkDescriptorArgs(
        ic.descriptors[cid]!,
        target,
        oStack,
        argBase + 1,
        runtime,
      );
      return ic.functions[cid];
    }
    return null;
  }

  /// Outlined slow path for `callVirtual` (`$Bridge` guest override, uncached
  /// host call, generic/named virtual call). Returns the pushed child frame if
  /// entering a `$Bridge` guest method, or `null` after storing any result in
  /// `caller`.
  @pragma('vm:never-inline')
  static TypedFrame? invokeVirtualSlow(
    TypedMachineState state,
    TypedProgram program,
    TypedFrame caller,
    int pc,
    int retReg,
    int siteIdx,
    Runtime? runtime,
  ) {
    final oStack = state.oStack;
    final argBase = caller.oBase + caller.function.objectLocals;
    final recv = oStack[argBase];
    if (recv is $Bridge) {
      final member = resolveSlice(program, oStack, argBase, siteIdx, runtime);
      if (member != null) {
        oStack[argBase] = member.receiver;
        final child = state.pushFrame(caller, member.function, pc, retReg);
        if (member.function.usesTypeEnv) {
          child.typeEnvironmentReceiver = member.receiver;
          child.flags |= TypedFrame.flagHasTypeEnv;
        }
        return child;
      }
    }
    final site = program.callSites[siteIdx];
    final callTypeArguments = runtime == null || site.typeArguments.isEmpty
        ? site.typeArguments
        : runtime.resolveTypedCallTypeArguments(
            site.typeArguments,
            actualOwnerType: caller.typeEnvironmentOwnerType(runtime),
            callableTypeArguments: caller.effectiveTypeArguments,
            typeEnvironment: caller.typeEnvironment,
          );
    var res = invokeSlice(
      program,
      runtime,
      oStack,
      argBase,
      siteIdx,
      callTypeArguments,
    );
    res = TypedInterop.annotateBridgeFuture(
      runtime,
      res,
      site.returnTypeId,
      caller,
    );
    if (retReg != 255) {
      state.oStack[caller.oBase + retReg] = res;
    }
    return null;
  }

  /// Slow-path fallback for `callIndex` on custom classes or non-native
  /// receivers.
  @pragma('vm:never-inline')
  static Object? invokeIndexFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    Object? key,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, key, null, siteIndex);
    return res is $null ? null : res;
  }

  /// Slow-path fallback for `callIndexInt` on custom classes or non-native
  /// receivers.
  @pragma('vm:never-inline')
  static Object? invokeIndexIntFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, $int(index), null, siteIndex);
    return res is $null ? null : res;
  }

  /// Slow-path fallback for `callIndexStr` on custom classes or non-native
  /// receivers.
  @pragma('vm:never-inline')
  static Object? invokeIndexStrFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    String key,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, $String(key), null, siteIndex);
    return res is $null ? null : res;
  }

  /// Slow-path fallback for `callIndexSetStr`.
  @pragma('vm:never-inline')
  static Object? invokeIndexSetStrFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    String key,
    Object? value,
    int siteIndex,
  ) => invoke(program, runtime, receiver, $String(key), value, siteIndex);

  /// Slow-path fallback for `callBufWriteStr`.
  @pragma('vm:never-inline')
  static Object? invokeBufWriteStrFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    String value,
    int siteIndex,
  ) => invoke(program, runtime, receiver, $String(value), null, siteIndex);

  /// Slow-path fallback for `callBufWriteCharCode`.
  @pragma('vm:never-inline')
  static Object? invokeBufWriteCharCodeFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int codeUnit,
    int siteIndex,
  ) => invoke(program, runtime, receiver, $int(codeUnit), null, siteIndex);

  /// Slow-path fallback for `callAppend` (e.g., `Set.add` or custom `add`).
  @pragma('vm:never-inline')
  static Object? invokeAppendFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    Object? value,
    int siteIndex,
  ) => invoke(program, runtime, receiver, value, null, siteIndex);

  /// Slow-path fallback for `callToStringStr` when receiver is a custom class
  /// or bridge overriding `toString()`.
  @pragma('vm:never-inline')
  static String invokeToStringFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, null, null, siteIndex);
    return res is String ? res : (res as $String).$value;
  }

  /// Slow-path fallback for `callIndexIntInt` when receiver is not an unboxed
  /// `TypedIntBackingList`.
  @pragma('vm:never-inline')
  static int invokeIndexIntToIntFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList || receiver is $MappedListView) {
      final v = (receiver as $List).$value[index];
      return v is $int ? v.$value : v as int;
    }
    final res = invoke(program, runtime, receiver, $int(index), null, siteIndex);
    return res is $int ? res.$value : res as int;
  }

  /// Slow-path fallback for `callIndexIntDouble` when receiver is not an
  /// unboxed `TypedDoubleBackingList`.
  @pragma('vm:never-inline')
  static double invokeIndexIntToDoubleFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList || receiver is $MappedListView) {
      final v = (receiver as $List).$value[index];
      return v is $double ? v.$value : v as double;
    }
    final res = invoke(program, runtime, receiver, $int(index), null, siteIndex);
    return res is $double ? res.$value : res as double;
  }

  /// Slow-path fallback for `callIndexSetIntInt`.
  @pragma('vm:never-inline')
  static Object? invokeIndexSetIntIntFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    int value,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList && runtime != null) {
      $List.$checkedIndexSet(runtime, receiver, index, $int(value));
      return null;
    }
    return invoke(program, runtime, receiver, $int(index), $int(value), siteIndex);
  }

  /// Slow-path fallback for `callIndexSetIntDouble`.
  @pragma('vm:never-inline')
  static Object? invokeIndexSetIntDoubleFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    double value,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList && runtime != null) {
      $List.$checkedIndexSet(runtime, receiver, index, $double(value));
      return null;
    }
    return invoke(program, runtime, receiver, $int(index), $double(value), siteIndex);
  }

  /// Slow-path fallback for `callIndexSetIntObj`.
  @pragma('vm:never-inline')
  static Object? invokeIndexSetIntObjFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int index,
    Object? value,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList && runtime != null) {
      $List.$checkedIndexSet(runtime, receiver, index, value as $Value?);
      return null;
    }
    return invoke(program, runtime, receiver, $int(index), value, siteIndex);
  }

  /// Slow-path fallback for `callAppendInt`.
  @pragma('vm:never-inline')
  static Object? invokeAppendIntFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int value,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList && runtime != null) {
      $List.$checkedAdd(runtime, receiver, $int(value));
      return null;
    }
    return invoke(program, runtime, receiver, $int(value), null, siteIndex);
  }

  /// Slow-path fallback for `callAppendDouble`.
  @pragma('vm:never-inline')
  static Object? invokeAppendDoubleFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    double value,
    int siteIndex,
  ) {
    if (receiver is TypedNativeList && runtime != null) {
      $List.$checkedAdd(runtime, receiver, $double(value));
      return null;
    }
    return invoke(program, runtime, receiver, $double(value), null, siteIndex);
  }

  /// Slow-path fallback for `callIsEmpty`/`callIsNotEmpty` when receiver is a
  /// custom class or bridge.
  @pragma('vm:never-inline')
  static int invokeBoolGetterFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, null, null, siteIndex);
    return (res is bool ? res : (res as $bool).$value) ? 1 : 0;
  }

  /// Slow-path fallback for `callLengthInt` when receiver is a custom class or
  /// bridge.
  @pragma('vm:never-inline')
  static int invokeIntGetterFallback(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    int siteIndex,
  ) {
    final res = invoke(program, runtime, receiver, null, null, siteIndex);
    return res is int ? res : (res as $int).$value;
  }

  /// Resolve directly against an argument slice on [oStack] where
  /// `oStack[argBase]` is the receiver and `oStack[argBase + 1 ..]` are args.
  @pragma('vm:never-inline')
  static TypedMember? resolveSlice(
    TypedProgram program,
    List<Object?> oStack,
    int argBase,
    int siteIndex, [
    Runtime? runtime,
  ]) {
    Object? receiver = oStack[argBase];
    if (receiver is! TypedInstance) {
      if (receiver is! $Bridge) return null;
      receiver = Runtime.bridgeData[receiver]?.subclass;
    }
    if (receiver is! TypedInstance ||
        !identical(receiver.program, program) ||
        (receiver.runtime != null && !identical(receiver.runtime, runtime))) {
      return null;
    }
    final site = program.callSites[siteIndex];
    final member = receiver.resolve(
      site.kind,
      site.name,
      callerLibrary: site.callerLibrary,
    );
    if (member == null || !identical(member.receiver.program, program)) {
      return null;
    }
    final function = member.function;
    if (site.typeArguments.isNotEmpty ||
        site.namedNames.isNotEmpty ||
        site.positionalCount != site.argumentCount ||
        function.argumentKinds.length != site.argumentCount + 1) {
      return null;
    }
    if (site.argumentCount != 0 &&
        !member.acceptsArgumentTypes(site.argumentTypes)) {
      member.checkExactArgumentsSlice(
        oStack,
        argBase + 1,
        site.argumentCount,
        runtime,
      );
    }
    if (function.resultKind != TypedArgumentKind.object &&
        function.resultKind != null) {
      return null;
    }
    return member;
  }

  /// Invoke the fallback dynamic-dispatch path using a contiguous slice on
  /// [oStack] (`oStack[argBase]` = receiver, `oStack[argBase + 1 ..]` = args)
  /// and clearing the slice before returning.
  @pragma('vm:never-inline')
  static Object? invokeSlice(
    TypedProgram program,
    Runtime? runtime,
    List<Object?> oStack,
    int argBase,
    int siteIndex, [
    List<int>? resolvedTypeArguments,
  ]) {
    final site = program.callSites[siteIndex];
    final count = site.argumentCount;
    final receiver = oStack[argBase];
    final Object? first = count > 0 ? oStack[argBase + 1] : null;
    final Object? rest = count < 2
        ? null
        : count == 2
        ? oStack[argBase + 2]
        : List<Object?>.generate(
            count - 1,
            (i) => oStack[argBase + 2 + i],
            growable: false,
          );
    final end = argBase + count + 1;
    for (var i = argBase; i < end; i++) {
      oStack[i] = null;
    }
    return invoke(
      program,
      runtime,
      receiver,
      first,
      rest,
      siteIndex,
      resolvedTypeArguments,
    );
  }

  @pragma('vm:never-inline')
  static TypedMember? resolve(
    TypedProgram program,
    Object? receiver,
    int siteIndex, [
    Runtime? runtime,
    Object? argumentsFirst,
    Object? argumentsRest,
  ]) {
    if (receiver is! TypedInstance) {
      if (receiver is! $Bridge) return null;
      receiver = Runtime.bridgeData[receiver]?.subclass;
    }
    if (receiver is! TypedInstance ||
        !identical(receiver.program, program) ||
        (receiver.runtime != null && !identical(receiver.runtime, runtime))) {
      return null;
    }
    final site = program.callSites[siteIndex];
    final member = receiver.resolve(
      site.kind,
      site.name,
      callerLibrary: site.callerLibrary,
    );
    if (member == null || !identical(member.receiver.program, program)) {
      return null;
    }
    final function = member.function;
    if (site.typeArguments.isNotEmpty ||
        site.namedNames.isNotEmpty ||
        site.positionalCount != site.argumentCount ||
        function.argumentKinds.length != site.argumentCount + 1) {
      return null;
    }
    if (site.argumentCount != 0 &&
        !member.acceptsArgumentTypes(site.argumentTypes)) {
      member.checkExactArguments(
        site.argumentCount,
        argumentsFirst,
        argumentsRest,
        runtime,
      );
    }
    // Ordinary methods share the boxed result ABI. Native scalar operators
    // use the explicit signature adapter until their return adapters are linked.
    if (function.resultKind != TypedArgumentKind.object &&
        function.resultKind != null) {
      return null;
    }
    return member;
  }

  /// A bridge or a different typed program is an actual invocation boundary.
  /// Only this path materializes the positional vector required by bridge APIs.
  @pragma('vm:never-inline')
  static Object? invoke(
    TypedProgram program,
    Runtime? runtime,
    Object? receiver,
    Object? first,
    Object? rest,
    int siteIndex, [
    List<int>? resolvedTypeArguments,
  ]) {
    final site = program.callSites[siteIndex];
    final typeArguments = resolvedTypeArguments ?? site.typeArguments;
    switch (site.kind) {
      case TypedMemberKind.getter:
        if (receiver is TypedInstance) {
          return receiver.getProperty(
            site.name,
            callerLibrary: site.callerLibrary,
            runtime: runtime,
          );
        }
        return TypedInterop.getProperty(runtime, receiver, site.name);
      case TypedMemberKind.setter:
        if (receiver is TypedInstance) {
          receiver.setProperty(
            site.name,
            first as $Value?,
            callerLibrary: site.callerLibrary,
            runtime: runtime,
          );
          return null;
        }
        TypedInterop.setProperty(
          runtime,
          receiver,
          site.name,
          first as $Value?,
        );
        return null;
      case TypedMemberKind.method:
        final count = site.argumentCount;
        if (receiver is TypedInstance) {
          return receiver.invoke(
            site.name,
            site.positionalCount,
            first,
            rest,
            namedNames: site.namedNames,
            callerLibrary: site.callerLibrary,
            typeArguments: typeArguments,
            runtime: runtime,
          );
        }
        if (site.name == 'call' && receiver is TypedClosure) {
          if (!receiver.descriptor.accepts(
                site.positionalCount,
                site.namedNames,
              ) ||
              !receiver.acceptsTypeArguments(typeArguments)) {
            throw NoSuchMethodError.withInvocation(
              receiver,
              _callMethodInvocation(count, first, rest, site),
            );
          }
          return receiver.invoke(
            site.positionalCount,
            first,
            rest,
            namedNames: site.namedNames,
            typeArguments: typeArguments,
            runtime: runtime,
          );
        }
        if (site.name == 'call' && receiver is TypedMember) {
          if (!receiver.accepts(site.positionalCount, site.namedNames) ||
              !receiver.acceptsTypeArguments(typeArguments)) {
            throw NoSuchMethodError.withInvocation(
              receiver,
              _callMethodInvocation(count, first, rest, site),
            );
          }
          return receiver.invokeClosure(
            site.positionalCount,
            first,
            rest,
            namedNames: site.namedNames,
            typeArguments: typeArguments,
            runtime: runtime,
          );
        }
        if (site.name == 'call' && receiver is TypedMethodTearOff) {
          return receiver.invoke(
            site.positionalCount,
            first,
            rest,
            namedNames: site.namedNames,
            typeArguments: typeArguments,
            runtime: runtime,
          );
        }
        final bridgeSubclass = receiver is $Bridge
            ? Runtime.bridgeData[receiver]?.subclass
            : null;
        if (bridgeSubclass is TypedInstance) {
          return site.namedNames.isEmpty && typeArguments.isEmpty
              ? bridgeSubclass.invokeBridge(
                  site.name,
                  TypedInterop.argList(count, first, rest),
                  runtime: runtime,
                )
              : bridgeSubclass.invoke(
                  site.name,
                  site.positionalCount,
                  first,
                  rest,
                  namedNames: site.namedNames,
                  callerLibrary: site.callerLibrary,
                  typeArguments: typeArguments,
                  runtime: runtime,
                );
        }
        if (site.name == 'call' &&
            site.namedNames.isEmpty &&
            typeArguments.isEmpty) {
          return TypedInterop.call(runtime, receiver, count, first, rest);
        }
        if (site.namedNames.isNotEmpty) {
          final callable = TypedInterop.getProperty(
            runtime,
            receiver,
            site.name,
          );
          if (callable is $Closure &&
              callable.positionalParameterCount != null &&
              typeArguments.isEmpty) {
            return callable.callNamed(
              runtime!,
              site.positionalCount,
              first,
              rest,
              site.namedNames,
            );
          }
          // Bridge definitions lower named parameters into their fixed host
          // ABI order. A super shim must therefore receive the full flattened
          // vector, not the source-level positional prefix.
          if (receiver is BridgeSuperShim && typeArguments.isEmpty) {
            return TypedInterop.invoke(
              runtime,
              receiver,
              site.name,
              count,
              first,
              rest,
            );
          }
          throw UnsupportedError(
            'Named arguments require an evaluated method or closure',
          );
        }
        final previous = runtime?.bridgeCallTypeArguments;
        if (runtime != null) runtime.bridgeCallTypeArguments = typeArguments;
        try {
          return TypedInterop.invoke(
            runtime,
            receiver,
            site.name,
            site.positionalCount,
            first,
            rest,
          );
        } finally {
          if (runtime != null) runtime.bridgeCallTypeArguments = previous!;
        }
    }
  }

  static Invocation _callMethodInvocation(
    int count,
    Object? first,
    Object? rest,
    TypedCallSite site,
  ) {
    final values = TypedInterop.argList(count, first, rest);
    return Invocation.method(
      Symbol('call'),
      values.sublist(0, site.positionalCount),
      {
        for (var i = 0; i < site.namedNames.length; i++)
          Symbol(site.namedNames[i]): values[site.positionalCount + i],
      },
    );
  }
}
