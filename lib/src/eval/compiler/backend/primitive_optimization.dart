import 'package:control_flow_graph/control_flow_graph.dart' as cfg;
import '../../ir/alu.dart' as alu;
import '../../ir/closures.dart' as closures;
import '../../ir/collection.dart' as collection;
import '../../ir/exception.dart' as exceptions;
import '../../ir/memory.dart' as memory;
import '../../ir/numeric.dart'
    show DoubleToInt, IntToDouble, NumericBinary, ParseNumber;
import '../../ir/objects.dart' as objects;
import '../../ir/primitives.dart' as primitives;
import '../../ir/representation.dart';
import '../../ir/string.dart';
import '../../ir/types.dart' as types_ir;
import 'loop_invariants.dart';
import 'native_list_read_reuse.dart';

/// Values proven to contain a native list before any list operation is lowered.
/// Boxing and copies preserve that property; a phi does so only when all of
/// its inputs do. Unboxing is included by the later lowering stage.
Set<cfg.SSA> inferNativeListValues(
  Iterable<cfg.Operation> operations, {
  bool throughUnbox = false,
}) {
  final code = operations.toList();
  final nativeLists = <cfg.SSA>{};
  var changed = true;
  while (changed) {
    changed = false;
    for (final op in code) {
      final target = op.writesTo;
      if (target == null || nativeLists.contains(target)) continue;
      final proven = switch (op) {
        collection.NewList() => true,
        primitives.BoxList(:final source) ||
        cfg.Assign(:final source) => nativeLists.contains(source),
        primitives.Unbox(:final source) when throughUnbox =>
          nativeLists.contains(source),
        cfg.PhiNode(:final sources) =>
          sources.isNotEmpty && sources.every(nativeLists.contains),
        _ => false,
      };
      if (proven) changed |= nativeLists.add(target);
    }
  }
  return nativeLists;
}

/// Simplifies proven primitive conversions on a private SSA graph.
void optimizePrimitives(
  cfg.ControlFlowGraph graph, {
  int? filledListConstructorId,
}) {
  Iterable<cfg.Operation> operations() sync* {
    for (final id in graph.graph.vertices) {
      yield* graph[id]!.code;
    }
  }

  final nativeLists = inferNativeListValues(operations());
  var next = 0;
  if (nativeLists.isNotEmpty) {
    for (final id in graph.graph.vertices) {
      final code = graph[id]!.code;
      List<cfg.Operation>? rewritten;
      for (var i = 0; i < code.length; i++) {
        final op = code[i];
        if (op is objects.LoadPropertyDynamic &&
            op.name == 'length' &&
            nativeLists.contains(op.object)) {
          rewritten ??= code.sublist(0, i);
          final length = cfg.SSA('optimized:listLength${next++}', version: 0);
          rewritten.add(collection.ListLength(length, op.object));
          rewritten.add(primitives.BoxInt(op.target, length));
        } else {
          rewritten?.add(op);
        }
      }
      if (rewritten != null) {
        code
          ..clear()
          ..addAll(rewritten);
      }
    }
  }
  final definitions = cfg.SSADefinitions(graph);
  cfg.Operation? definition(cfg.SSA value) => definitions.throughCopies(value);

  // Track def locations and all use sites so dynamic calls/getters/list reads
  // whose consumers are all identical Unbox ops can produce unboxed values
  // directly (even across Assign copies and versioned loops).
  final uses = <cfg.SSA, List<(int blockId, int index)>>{};
  final defLoc = <cfg.SSA, (int blockId, int index)>{};
  final writtenFields = <int>{};
  for (final id in graph.graph.vertices) {
    final code = graph[id]!.code;
    for (var i = 0; i < code.length; i++) {
      final op = code[i];
      if (op.writesTo case final dst?) {
        defLoc[dst] = (id, i);
      }
      if (op is objects.SetPropertyStatic) {
        writtenFields.add(op.index);
      }
      for (final src in op.readsFrom) {
        (uses[src] ??= []).add((id, i));
      }
    }
  }

  List<(int, int)>? collectAllUnboxUses(
    cfg.SSA root,
    MachineRepresentation rep,
  ) {
    final result = <(int, int)>[];
    final work = [root];
    final seen = <cfg.SSA>{root};
    while (work.isNotEmpty) {
      final s = work.removeLast();
      final list = uses[s];
      if (list == null) continue;
      for (final loc in list) {
        final u = graph[loc.$1]!.code[loc.$2];
        if (u is cfg.Assign) {
          if (seen.add(u.target)) work.add(u.target);
        } else if (u is primitives.Unbox && u.representation == rep) {
          result.add(loc);
        } else {
          return null;
        }
      }
    }
    return result.isEmpty ? null : result;
  }

  for (final id in graph.graph.vertices) {
    final code = graph[id]!.code;
    for (var i = 0; i < code.length; i++) {
      final op = code[i];
      if (op is primitives.Unbox) {
        final primitive = _primitiveBox(definition(op.source));
        if (primitive != null &&
            primitive.representation == op.representation) {
          code[i] = cfg.Assign(op.target, primitive.source);
        } else {
          var cur = op.source;
          (int, int)? loc;
          final visited = <cfg.SSA>{};
          while (visited.add(cur)) {
            final nextLoc = defLoc[cur];
            if (nextLoc == null) break;
            final nextOp = graph[nextLoc.$1]!.code[nextLoc.$2];
            if (nextOp is cfg.Assign) {
              cur = nextOp.source;
              continue;
            }
            loc = nextLoc;
            break;
          }
          if (loc != null) {
            final defCode = graph[loc.$1]!.code;
            final defOp = defCode[loc.$2];
            cfg.Operation? replacement;
            if (op.representation == MachineRepresentation.string &&
                defOp is objects.InvokeDynamic &&
                defOp.unboxedKind == objects.UnboxedCallKind.none &&
                defOp.name == 'toString' &&
                defOp.args.isEmpty &&
                defOp.namedNames.isEmpty &&
                defOp.typeArguments.isEmpty) {
              replacement = defOp.withUnboxedArgs(
                const [],
                objects.UnboxedCallKind.toStringStr,
              );
            } else if ((op.representation == MachineRepresentation.integer ||
                    op.representation ==
                        MachineRepresentation.doublePrecision) &&
                defOp is objects.InvokeDynamic &&
                defOp.name == '[]' &&
                defOp.args.length == 1 &&
                defOp.namedNames.isEmpty &&
                defOp.typeArguments.isEmpty &&
                defOp.positionalCount == 1) {
              final targetKind =
                  op.representation == MachineRepresentation.integer
                  ? objects.UnboxedCallKind.indexIntToInt
                  : objects.UnboxedCallKind.indexIntToDouble;
              if (defOp.unboxedKind == objects.UnboxedCallKind.indexInt) {
                replacement = defOp.withUnboxedArgs(defOp.args, targetKind);
              } else if (defOp.unboxedKind == objects.UnboxedCallKind.none) {
                final box = definition(defOp.args.single);
                if (box is primitives.BoxInt) {
                  replacement = defOp.withUnboxedArgs(
                    [box.source],
                    targetKind,
                  );
                }
              }
            } else if ((op.representation == MachineRepresentation.integer ||
                    op.representation ==
                        MachineRepresentation.doublePrecision) &&
                defOp is collection.IndexList &&
                defOp.unboxedResult == null) {
              replacement = collection.IndexList(
                defOp.target,
                defOp.list,
                defOp.index,
                unboxedResult: op.representation,
              );
            } else if (defOp is objects.LoadPropertyDynamic &&
                defOp.resultRep == MachineRepresentation.object &&
                ((op.representation == MachineRepresentation.boolean &&
                        (defOp.name == 'isEmpty' ||
                            defOp.name == 'isNotEmpty')) ||
                    (op.representation == MachineRepresentation.integer &&
                        defOp.name == 'length'))) {
              replacement = objects.LoadPropertyDynamic(
                defOp.target,
                defOp.object,
                defOp.name,
                callerLibrary: defOp.callerLibrary,
                resultRep: op.representation,
              );
            }
            if (replacement != null) {
              final unboxLocs = collectAllUnboxUses(cur, op.representation);
              if (unboxLocs != null) {
                defCode[loc.$2] = replacement;
                for (final uLoc in unboxLocs) {
                  final uCode = graph[uLoc.$1]!.code;
                  final uOp = uCode[uLoc.$2] as primitives.Unbox;
                  uCode[uLoc.$2] = cfg.Assign(uOp.target, uOp.source);
                }
              }
            }
          }
        }
      } else if (op is collection.IndexMap && !op.stringKey) {
        final box = definition(op.key);
        if (box is primitives.BoxString) {
          code[i] = collection.IndexMap(
            op.target,
            op.map,
            box.source,
            stringKey: true,
          );
        }
      } else if (op is objects.SetPropertyStatic &&
          !op.isLateFinal &&
          op.rep == MachineRepresentation.object) {
        final primitive = _primitiveBox(definition(op.value));
        if (primitive != null) {
          code[i] = objects.SetPropertyStatic(
            op.object,
            op.index,
            primitive.source,
            fieldName: op.fieldName,
            isLateInitialization: op.isLateInitialization,
            rep: primitive.representation,
          );
        }
      } else if (op is alu.IntAdd) {
        final left = definition(op.left), right = definition(op.right);
        if (right is memory.LoadInt && right.value == 1) {
          code[i] = alu.Increment(op.writesTo!, op.left);
        } else if (left is memory.LoadInt && left.value == 1) {
          code[i] = alu.Increment(op.writesTo!, op.right);
        }
      } else if (op is collection.ListSet && op.unboxedValue == null) {
        final box = definition(op.value);
        if (box is primitives.BoxInt) {
          code[i] = collection.ListSet(
            op.list,
            op.index,
            box.source,
            unboxedValue: MachineRepresentation.integer,
          );
        } else if (box is primitives.BoxDouble) {
          code[i] = collection.ListSet(
            op.list,
            op.index,
            box.source,
            unboxedValue: MachineRepresentation.doublePrecision,
          );
        }
      } else if (op is collection.ListAppend && op.unboxedValue == null) {
        final box = definition(op.value);
        if (box is primitives.BoxInt) {
          code[i] = collection.ListAppend(
            op.list,
            box.source,
            unboxedValue: MachineRepresentation.integer,
          );
        } else if (box is primitives.BoxDouble) {
          code[i] = collection.ListAppend(
            op.list,
            box.source,
            unboxedValue: MachineRepresentation.doublePrecision,
          );
        }
      } else if (op is objects.InvokeDynamic &&
          op.unboxedKind == objects.UnboxedCallKind.none &&
          op.namedNames.isEmpty &&
          op.typeArguments.isEmpty &&
          op.positionalCount == op.args.length) {
        if (op.name == '[]' && op.args.length == 1) {
          final box = definition(op.args.single);
          if (box is primitives.BoxInt) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.indexInt,
            );
          } else if (box is primitives.BoxString) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.indexStr,
            );
          }
        } else if (op.name == '[]=' && op.args.length == 2) {
          final box = definition(op.args[0]);
          if (box is primitives.BoxString) {
            code[i] = op.withUnboxedArgs(
              [box.source, op.args[1]],
              objects.UnboxedCallKind.indexSetStr,
            );
          } else if (box is primitives.BoxInt) {
            final valBox = definition(op.args[1]);
            if (valBox is primitives.BoxInt) {
              code[i] = op.withUnboxedArgs(
                [box.source, valBox.source],
                objects.UnboxedCallKind.indexSetIntInt,
              );
            } else if (valBox is primitives.BoxDouble) {
              code[i] = op.withUnboxedArgs(
                [box.source, valBox.source],
                objects.UnboxedCallKind.indexSetIntDouble,
              );
            } else {
              code[i] = op.withUnboxedArgs(
                [box.source, op.args[1]],
                objects.UnboxedCallKind.indexSetIntObj,
              );
            }
          }
        } else if (op.name == 'add' && op.args.length == 1) {
          final box = definition(op.args.single);
          if (box is primitives.BoxInt) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.appendInt,
            );
          } else if (box is primitives.BoxDouble) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.appendDouble,
            );
          }
        } else if (op.name == 'write' && op.args.length == 1) {
          final box = definition(op.args.single);
          if (box is primitives.BoxString) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.bufWriteStr,
            );
          }
        } else if (op.name == 'writeCharCode' && op.args.length == 1) {
          final box = definition(op.args.single);
          if (box is primitives.BoxInt) {
            code[i] = op.withUnboxedArgs(
              [box.source],
              objects.UnboxedCallKind.bufWriteCharCode,
            );
          }
        }
      }
    }
  }
  // Catch edges can leave before a block's last definition has executed.
  // Normal block dominance is sufficient only without these edges.
  // Run CSE before list-read reuse so duplicate index arithmetic (e.g. stencil
  // offsets like `idx - w - 1`) unifies to a single SSA before read reuse.
  if (!operations().any((op) => op is exceptions.EnterTry)) {
    Object operandKey(cfg.SSA s, cfg.SSA Function(cfg.SSA) resolve) {
      final r = resolve(s);
      final def = definitions.throughCopies(r);
      if (def is memory.LoadInt) return (#intConst, def.value);
      if (def is memory.LoadDouble && !def.value.isNaN) {
        return (
          #doubleConst,
          def.value == 0.0
              ? (def.value.isNegative ? #negZero : #posZero)
              : def.value,
        );
      }
      return r;
    }

    cfg.eliminateCommonExpressions(
      graph,
      (op, resolve) => switch (op) {
        StringOperation(:final operator, :final string, :final argument)
            when operator != StringOperator.concatenate =>
          (
            operator,
            resolve(string),
            argument == null ? null : operandKey(argument, resolve),
          ),
        primitives.Unbox(:final source, :final representation)
            when representation != MachineRepresentation.object =>
          (primitives.Unbox, resolve(source), representation),
        objects.LoadPropertyStatic(
          :final object,
          :final index,
          :final isFinal,
          :final isLate,
          :final rep,
        )
            when isFinal && !isLate && !writtenFields.contains(index) =>
          (objects.LoadPropertyStatic, resolve(object), index, rep),
        alu.IntAdd(:final left, :final right) => (
          alu.IntAdd,
          operandKey(left, resolve),
          operandKey(right, resolve),
        ),
        alu.IntSub(:final left, :final right) => (
          alu.IntSub,
          operandKey(left, resolve),
          operandKey(right, resolve),
        ),
        alu.Increment(:final source) => (
          alu.Increment,
          operandKey(source, resolve),
        ),
        NumericBinary(
          :final left,
          :final right,
          :final operandRepresentation,
          :final operator,
        )
            when op.isPure =>
          (
            NumericBinary,
            operandRepresentation,
            operator,
            operandKey(left, resolve),
            operandKey(right, resolve),
          ),
        IntToDouble(:final source) => (
          IntToDouble,
          operandKey(source, resolve),
        ),
        _ => null,
      },
      // Dead-code removal immediately rebuilds SSA metadata after this pass.
      refresh: false,
    );
  }
  reuseFreshNativeListReads(
    graph,
    filledListConstructorId: filledListConstructorId,
  );
  _reuseNativeFieldReads(graph, definitions);
  _fuseStringConcatenations(graph);
  // Keep escaped wrappers, arbitrary unboxing, and potentially effectful reads.
  graph.removeUnusedDefines(
    canRemove: (op) =>
        op is primitives.BoxInt ||
        op is primitives.BoxDouble ||
        op is primitives.BoxBool ||
        op is primitives.BoxString ||
        op is cfg.Assign ||
        op is memory.LoadInt ||
        op is memory.LoadDouble ||
        op is types_ir.LoadConstantType,
  );
  hoistLoopInvariants(graph);
  if (!operations().any((op) => op is exceptions.EnterTry)) {
    cfg.sinkToCommonDominator(
      graph,
      (op) =>
          op is closures.LoadCapture ||
          op is memory.LoadInt ||
          op is memory.LoadDouble ||
          op is memory.LoadString ||
          op is memory.LoadBool ||
          op is memory.LoadNull,
    );
  }
}

/// Combines a single-consumer concatenation pair without moving its operands'
/// evaluations or conversions. Calls and unknown operations end a candidate's
/// lifetime, and a fused triple cannot become another pair's first operation.
void _fuseStringConcatenations(cfg.ControlFlowGraph graph) {
  final hasPair = graph.graph.vertices.any((id) {
    var count = 0;
    for (final op in graph[id]!.code) {
      if (op is StringOperation &&
          op.operator == StringOperator.concatenate &&
          ++count == 2) {
        return true;
      }
    }
    return false;
  });
  if (!hasPair) return;
  final consumers = <cfg.SSA, int>{};
  for (final id in graph.graph.vertices) {
    for (final op in graph[id]!.code) {
      for (final input in op.readsFrom) {
        consumers.update(input, (count) => count + 1, ifAbsent: () => 1);
      }
    }
  }
  for (final id in graph.graph.vertices) {
    final code = graph[id]!.code;
    final candidates = <cfg.SSA, (int, StringOperation)>{};
    final removed = <int>{};
    for (var i = 0; i < code.length; i++) {
      final op = code[i];
      if (op is StringOperation &&
          op.operator == StringOperator.concatenate &&
          op.argument != null) {
        final previous = candidates.remove(op.string);
        if (previous != null &&
            consumers[op.string] == 1 &&
            op.argument != op.string) {
          final (index, first) = previous;
          code[i] = StringConcat3(
            op.target,
            first.string,
            first.argument!,
            op.argument!,
          );
          removed.add(index);
        } else {
          candidates[op.target] = (i, op);
        }
      } else if (!_preservesNativeFieldReads(op)) {
        candidates.clear();
      }
    }
    if (removed.isNotEmpty) {
      final rewritten = [
        for (var i = 0; i < code.length; i++)
          if (!removed.contains(i)) code[i],
      ];
      code
        ..clear()
        ..addAll(rewritten);
    }
  }
}

/// Reuses a numeric or bool slot read while no intervening operation can mutate
/// guest state. Reads stay at their original positions and never cross blocks.
void _reuseNativeFieldReads(
  cfg.ControlFlowGraph graph,
  cfg.SSADefinitions definitions,
) {
  cfg.SSA receiver(cfg.SSA value) =>
      definitions.throughCopies(value)?.writesTo ?? value;
  for (final id in graph.graph.vertices) {
    final code = graph[id]!.code;
    final reads = <(cfg.SSA, int, MachineRepresentation), cfg.SSA>{};
    for (var i = 0; i < code.length; i++) {
      final op = code[i];
      if (op is objects.LoadPropertyStatic &&
          !op.isLate &&
          (op.rep == MachineRepresentation.integer ||
              op.rep == MachineRepresentation.doublePrecision ||
              op.rep == MachineRepresentation.boolean)) {
        final key = (receiver(op.object), op.index, op.rep);
        final previous = reads[key];
        if (previous == null) {
          reads[key] = op.target;
        } else {
          code[i] = cfg.Assign(op.target, previous);
        }
      } else if (reads.isNotEmpty && !_preservesNativeFieldReads(op)) {
        reads.clear();
      }
    }
  }
}

bool _preservesNativeFieldReads(cfg.Operation op) => switch (op) {
  primitives.BoxInt() ||
  primitives.BoxDouble() ||
  primitives.BoxBool() ||
  primitives.BoxString() ||
  primitives.BoxNull() ||
  StringOperation() ||
  StringSubstring() ||
  StringIndexOfFrom() ||
  StringConcat3() ||
  DoubleToInt() ||
  ParseNumber() ||
  PrimitiveToString() => true,
  _ => isNonThrowingPrimitive(op),
};

({cfg.SSA source, MachineRepresentation representation})? _primitiveBox(
  cfg.Operation? operation,
) => switch (operation) {
  primitives.BoxInt(:final source) => (
    source: source,
    representation: MachineRepresentation.integer,
  ),
  primitives.BoxDouble(:final source) => (
    source: source,
    representation: MachineRepresentation.doublePrecision,
  ),
  primitives.BoxBool(:final source) => (
    source: source,
    representation: MachineRepresentation.boolean,
  ),
  primitives.BoxString(:final source) => (
    source: source,
    representation: MachineRepresentation.string,
  ),
  _ => null,
};
