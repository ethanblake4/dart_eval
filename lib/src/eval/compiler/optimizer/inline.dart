import 'package:control_flow_graph/control_flow_graph.dart' as cfg;

import '../../ir/alu.dart' as alu;
import '../../ir/collection.dart' as collection;
import '../../ir/exception.dart' as exceptions;
import '../../ir/flow.dart' as flow;
import '../../ir/function.dart' as functions;
import '../../ir/logic.dart' as logic;
import '../../ir/memory.dart' as memory;
import '../../ir/numeric.dart';
import '../../ir/objects.dart' as objects;
import '../../ir/primitives.dart' as primitives;
import '../../ir/representation.dart';
import '../../ir/string.dart';
import '../../ir/types.dart' as types;
import '../context.dart';
import '../type.dart';

/// Frozen snapshot of an acyclic multi-block callee eligible for pre-SSA inlining.
final class _MultiBlockCandidate {
  _MultiBlockCandidate(this.entryId, this.blocks, this.edges);

  final int entryId;
  final Map<int, ({String? label, List<cfg.Operation> code})> blocks;
  final Map<int, List<int>> edges;
}

/// Expands short leaf bodies (including void leaves and small acyclic
/// multi-block bodies) before SSA construction. Argument binding and
/// representation conversions have already happened at the original call site.
void inlineLeafCalls(CompilerContext context) {
  const maxBodyOperations = 12;
  const maxMultiBlockBlocks = 8;
  const maxMultiBlockOperations = 64;
  const maxAllocationCallerOperations = 512;
  final singleCandidates = <int, List<cfg.Operation>>{};
  final multiCandidates = <int, _MultiBlockCandidate>{};

  for (final entry in context.functionGraphs.entries) {
    final graph = entry.value;
    final signature = context.functionSignatures[entry.key];
    if (signature == null ||
        (context.functionTypeParameters[entry.key]?.isNotEmpty ?? false)) {
      continue;
    }
    // The frontend can put an empty entry block before the executable body.
    final blocks = [
      for (final id in graph.graph.vertices)
        if (graph[id]!.code.isNotEmpty) graph[id]!,
    ];
    if (blocks.length == 1 &&
        !graph.graph.vertices.any(
          (id) => graph.graph.successorsOf(id).length > 1,
        ) &&
        graph.graph.successorsOf(blocks.single.id!).isEmpty) {
      final original = blocks.single.code;
      final allocation = _leafAllocation(context, original);
      final code = allocation == null
          ? original
          : [
              for (final op in original)
                if (op is! types.SetTypeEnvironment &&
                    !(op is objects.LinkSuperclass &&
                        op.superclass == allocation.target))
                  op,
            ];
      if (code.isEmpty || code.last is! flow.Return) continue;
      final returned = code.last as flow.Return;
      if (signature.result != null &&
          signature.result != MachineRepresentation.object &&
          returned.value == null) {
        continue;
      }
      final defined = <cfg.SSA>{};
      var parameters = 0;
      var bodyOperations = 0;
      var valid = true;
      for (final op in code.take(code.length - 1)) {
        if (op is functions.Parameter) {
          if ((bodyOperations != 0 && allocation == null) ||
              op.index != parameters ||
              parameters >= signature.parameters.length ||
              op.representation != signature.parameters[parameters]) {
            valid = false;
            break;
          }
          parameters++;
        } else if ((!_canInline(op) && !identical(op, allocation)) ||
            ++bodyOperations > maxBodyOperations ||
            !op.readsFrom.every(defined.contains)) {
          valid = false;
          break;
        }
        final target = op.writesTo;
        if (target != null) defined.add(target);
      }
      if (valid &&
          parameters == signature.parameters.length &&
          (returned.value == null || defined.contains(returned.value))) {
        // Freeze the original leaf body so rewriting another function cannot
        // expand our candidates or make the result depend on traversal order.
        singleCandidates[entry.key] = List.of(code);
      }
      continue;
    }

    // Small acyclic multi-block candidate (e.g. Particle.tick with bounce ifs).
    final multi = _extractMultiBlockCandidate(
      graph,
      signature,
      maxBlocks: maxMultiBlockBlocks,
      maxOps: maxMultiBlockOperations,
    );
    if (multi != null) {
      multiCandidates[entry.key] = multi;
    }
  }

  var nextCall = 0;
  for (final entry in context.functionGraphs.entries) {
    final graph = entry.value;
    // Catch edges can leave a block before all its definitions have executed.
    if (graph.graph.vertices.any(
      (id) => graph[id]!.code.any((op) => op is exceptions.EnterTry),
    )) {
      continue;
    }
    var callerOpCount = graph.graph.vertices.fold<int>(
      0,
      (count, id) => count + graph[id]!.code.length,
    );
    // Expanding thousands of constant constructors inflates already large
    // initializer graphs and slows subsequent SSA optimizations.
    final inlineAllocations = callerOpCount <= maxAllocationCallerOperations;
    final names = <String>{
      for (final id in graph.graph.vertices)
        for (final op in graph[id]!.code) ...[
          if (op.writesTo != null) op.writesTo!.name,
          for (final input in op.readsFrom) input.name,
        ],
    };

    var changed = false;
    final worklist = graph.graph.vertices.toList();
    var workIndex = 0;
    while (workIndex < worklist.length) {
      final id = worklist[workIndex++];
      final block = graph[id];
      if (block == null) continue;
      final code = block.code;
      final rewritten = <cfg.Operation>[];
      var splitBlock = false;
      for (var opIdx = 0; opIdx < code.length; opIdx++) {
        final op = code[opIdx];
        if (op is! flow.Call || op.typeArguments.isNotEmpty) {
          rewritten.add(op);
          continue;
        }
        final callee = op.target.resolveFunctionId(context);
        if (callee == null ||
            callee == entry.key ||
            op.arguments.length !=
                context.functionSignatures[callee]!.parameters.length) {
          rewritten.add(op);
          continue;
        }

        final singleBody = singleCandidates[callee];
        if (singleBody != null) {
          if (!inlineAllocations &&
              singleBody.any((op) => op is objects.CreateClass)) {
            rewritten.add(op);
            continue;
          }
          final prefix = 'inline${nextCall++}';
          if (context.hasWeakTearOffReferences) {
            context.inlinedCallees
                .putIfAbsent(entry.key, () => <int>{})
                .add(callee);
          }
          final locals = <cfg.SSA, cfg.SSA>{};
          cfg.SSA local(cfg.SSA value) => locals.putIfAbsent(value, () {
            var name = '$prefix:${value.name}';
            while (!names.add(name)) {
              name = '$name:';
            }
            return cfg.SSA(name, type: value.type);
          });
          for (final instruction in singleBody) {
            if (instruction is functions.Parameter) {
              // Parameters are writable locals. Copying them prevents callee
              // assignments from changing a caller local passed as an argument.
              rewritten.add(
                cfg.Assign(
                  local(instruction.target),
                  op.arguments[instruction.index],
                ),
              );
            } else if (instruction is flow.Return) {
              if (op.result != null) {
                if (instruction.value != null) {
                  rewritten.add(
                    cfg.Assign(op.result!, local(instruction.value!)),
                  );
                } else {
                  rewritten.add(memory.LoadNull(op.result!));
                }
              }
            } else {
              rewritten.add(
                instruction.copyWith(
                  writesTo: instruction.writesTo == null
                      ? null
                      : local(instruction.writesTo!),
                  readsFrom: {
                    for (final input in instruction.readsFrom) local(input),
                  },
                ),
              );
            }
          }
          changed = true;
          continue;
        }

        final multiBody = multiCandidates[callee];
        if (multiBody != null &&
            callerOpCount <= maxAllocationCallerOperations) {
          final prefix = 'inline${nextCall++}';
          if (context.hasWeakTearOffReferences) {
            context.inlinedCallees
                .putIfAbsent(entry.key, () => <int>{})
                .add(callee);
          }
          final locals = <cfg.SSA, cfg.SSA>{};
          cfg.SSA local(cfg.SSA value) => locals.putIfAbsent(value, () {
            var name = '$prefix:${value.name}';
            while (!names.add(name)) {
              name = '$name:';
            }
            return cfg.SSA(name, type: value.type);
          });

          // Split current block at the call: `rewritten` stays in `block`,
          // remaining ops move to `afterBlock` inheriting `block`'s outgoing edges.
          final afterOps = code.sublist(opIdx + 1);
          final afterBlock = cfg.BasicBlock<cfg.Operation>(
            afterOps,
            label: '${prefix}_after',
          );
          graph.append(afterBlock);
          final oldSuccs = graph.graph.successorsOf(id).toList();
          for (final succ in oldSuccs) {
            graph.graph.removeEdge(id, succ);
            graph.link(afterBlock, graph[succ]!);
          }

          // Clone callee blocks with unique labels and renamed SSAs.
          final copies = <int, cfg.BasicBlock<cfg.Operation>>{};
          final labelMap = <String, String>{};
          for (final cbEntry in multiBody.blocks.entries) {
            final fresh = cfg.BasicBlock<cfg.Operation>(
              [],
              label: '${prefix}_b${cbEntry.key}',
            );
            graph.append(fresh);
            copies[cbEntry.key] = fresh;
            if (cbEntry.value.label case final lbl?) {
              labelMap[lbl] = fresh.label!;
            }
          }

          for (final cbEntry in multiBody.blocks.entries) {
            final fresh = copies[cbEntry.key]!;
            for (final ins in cbEntry.value.code) {
              if (ins is functions.Parameter) {
                fresh.code.add(
                  cfg.Assign(local(ins.target), op.arguments[ins.index]),
                );
              } else if (ins is flow.Return) {
                if (op.result != null) {
                  if (ins.value != null) {
                    fresh.code.add(cfg.Assign(op.result!, local(ins.value!)));
                  } else {
                    fresh.code.add(memory.LoadNull(op.result!));
                  }
                }
                fresh.code.add(flow.Jump(afterBlock.label!));
                graph.link(fresh, afterBlock);
              } else if (ins is flow.Jump) {
                fresh.code.add(flow.Jump(labelMap[ins.target] ?? ins.target));
              } else if (ins is flow.JumpIfFalse) {
                fresh.code.add(
                  flow.JumpIfFalse(
                    local(ins.condition),
                    labelMap[ins.target] ?? ins.target,
                  ),
                );
              } else if (ins is flow.JumpIfNull) {
                fresh.code.add(
                  flow.JumpIfNull(
                    local(ins.condition),
                    labelMap[ins.target] ?? ins.target,
                  ),
                );
              } else if (ins is flow.JumpIfNonNull) {
                fresh.code.add(
                  flow.JumpIfNonNull(
                    local(ins.condition),
                    labelMap[ins.target] ?? ins.target,
                  ),
                );
              } else {
                fresh.code.add(
                  ins.copyWith(
                    writesTo: ins.writesTo == null
                        ? null
                        : local(ins.writesTo!),
                    readsFrom: {
                      for (final input in ins.readsFrom) local(input),
                    },
                  ),
                );
              }
            }
            callerOpCount += fresh.code.length;
          }

          for (final edgeEntry in multiBody.edges.entries) {
            final fromBlock = copies[edgeEntry.key]!;
            for (final toId in edgeEntry.value) {
              graph.link(fromBlock, copies[toId]!);
            }
          }

          final entryCopy = copies[multiBody.entryId]!;
          rewritten.add(flow.Jump(entryCopy.label!));
          code
            ..clear()
            ..addAll(rewritten);
          graph.link(block, entryCopy);
          worklist.add(afterBlock.id!);
          splitBlock = true;
          changed = true;
          break;
        }

        rewritten.add(op);
      }
      if (!splitBlock) {
        code
          ..clear()
          ..addAll(rewritten);
      }
    }
    if (changed) {
      graph.invalidate();
    }
  }
}

_MultiBlockCandidate? _extractMultiBlockCandidate(
  cfg.ControlFlowGraph graph,
  MachineFunctionSignature signature, {
  required int maxBlocks,
  required int maxOps,
}) {
  final rootId = graph.root.id;
  if (rootId == null) return null;

  // DFS from root to collect reachable blocks and reject any cycle (loop).
  final state = <int, int>{}; // 1 = visiting, 2 = done
  final order = <int>[];
  bool dfs(int id) {
    state[id] = 1;
    for (final next in graph.graph.successorsOf(id)) {
      final s = state[next] ?? 0;
      if (s == 1) return false; // cycle
      if (s == 0 && !dfs(next)) return false;
    }
    state[id] = 2;
    order.add(id);
    return true;
  }

  if (!dfs(rootId)) return null;
  final nonEmptyCount = order.where((id) => graph[id]!.code.isNotEmpty).length;
  if (order.length < 2 || nonEmptyCount > maxBlocks || order.length > 16) {
    return null;
  }

  final reachable = order.toSet();
  final validLabels = <String>{
    for (final id in reachable) ?graph[id]!.label,
  };

  // The frontend may put an empty entry block before the first block with ops.
  var paramBlockId = rootId;
  while (graph[paramBlockId]!.code.isEmpty) {
    final succs = graph.graph.successorsOf(paramBlockId);
    if (succs.length != 1) break;
    paramBlockId = succs.single;
  }

  var parameters = 0;
  var totalOps = 0;
  for (final id in order.reversed) {
    final code = graph[id]!.code;
    for (var i = 0; i < code.length; i++) {
      final op = code[i];
      if (op is functions.Parameter) {
        if (id != paramBlockId ||
            op.index != parameters ||
            parameters >= signature.parameters.length ||
            op.representation != signature.parameters[parameters]) {
          return null;
        }
        parameters++;
        continue;
      }
      if (++totalOps > maxOps) return null;
      if (op is flow.Return) {
        if (i != code.length - 1 ||
            graph.graph.successorsOf(id).isNotEmpty ||
            (signature.result != null &&
                signature.result != MachineRepresentation.object &&
                op.value == null)) {
          return null;
        }
        continue;
      }
      if (op is flow.Jump) {
        if (i != code.length - 1 || !validLabels.contains(op.target)) {
          return null;
        }
        continue;
      }
      if (op is flow.JumpIfFalse) {
        if (i != code.length - 1 || !validLabels.contains(op.target)) {
          return null;
        }
        continue;
      }
      if (op is flow.JumpIfNull) {
        if (i != code.length - 1 || !validLabels.contains(op.target)) {
          return null;
        }
        continue;
      }
      if (op is flow.JumpIfNonNull) {
        if (i != code.length - 1 || !validLabels.contains(op.target)) {
          return null;
        }
        continue;
      }
      if (!_canInline(op)) return null;
    }
  }
  if (parameters != signature.parameters.length) return null;

  return _MultiBlockCandidate(
    rootId,
    {
      for (final id in reachable)
        id: (label: graph[id]!.label, code: List<cfg.Operation>.of(graph[id]!.code)),
    },
    {
      for (final id in reachable)
        id: graph.graph.successorsOf(id).toList(),
    },
  );
}

// A nongeneric leaf constructor has no type environment to install and can
// never receive an existing subclass. Its allocation is independent of a frame.
objects.CreateClass? _leafAllocation(
  CompilerContext context,
  List<cfg.Operation> code,
) {
  final allocations = code.whereType<objects.CreateClass>().toList();
  if (allocations.length != 1 || code.last is! flow.Return) return null;
  final allocation = allocations.single;
  if ((code.last as flow.Return).value != allocation.target ||
      context.hasSubclasses(allocation.library, allocation.name)) {
    return null;
  }
  final declaration = context
      .topLevelDeclarationsMap[allocation.library]?[allocation.name]
      ?.declaration;
  if (declaration == null ||
      (classLikeClauses(declaration).$4?.typeParameters.isNotEmpty ?? false)) {
    return null;
  }
  return allocation;
}

// An explicit allowlist keeps frame-dependent operations, calls, allocations,
// and runtime type environments out of this deliberately small transformation.
bool _canInline(cfg.Operation op) => switch (op) {
  cfg.Assign() ||
  memory.LoadInt() ||
  memory.LoadDouble() ||
  memory.LoadString() ||
  memory.LoadBool() ||
  memory.LoadNull() ||
  memory.IsNull() ||
  alu.IntAdd() ||
  alu.IntSub() ||
  alu.Increment() ||
  alu.IntLessThan() ||
  alu.IntLessThanOrEqual() ||
  alu.IntGreaterThan() ||
  alu.IntGreaterThanOrEqual() ||
  alu.IntEqual() ||
  alu.IntNotEqual() ||
  alu.Negate() ||
  NumericBinary() ||
  IntToDouble() ||
  DoubleToInt() ||
  logic.LogicalNot() ||
  logic.LogicalAnd() ||
  logic.LogicalOr() ||
  primitives.BoxInt() ||
  primitives.BoxDouble() ||
  primitives.BoxBool() ||
  primitives.BoxString() ||
  primitives.BoxNull() ||
  primitives.Unbox() ||
  objects.LoadPropertyStatic() ||
  objects.SetPropertyStatic() ||
  objects.LoadPropertyDynamic() ||
  collection.ListLength() ||
  collection.IndexList() ||
  collection.ListSet() ||
  collection.ListAppend() ||
  StringOperation() ||
  StringSubstring() ||
  StringIndexOfFrom() => true,
  objects.InvokeDynamic(:final typeArguments, :final returnTypeId) =>
    typeArguments.isEmpty && returnTypeId == -1,
  _ => false,
};
