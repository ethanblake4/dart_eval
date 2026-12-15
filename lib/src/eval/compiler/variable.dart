import 'backend/representation.dart' show MachineRepresentation, outputBankOf;
import 'package:analyzer/dart/ast/ast.dart';
import 'package:control_flow_graph/control_flow_graph.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/variable/value_facts.dart';
import 'package:dart_eval/src/eval/compiler/variable/binding.dart';
import 'package:dart_eval/src/eval/ir/primitives.dart';
import 'package:dart_eval/src/eval/ir/memory.dart' show LoadNull;

import 'errors.dart';
import 'helpers/promotion.dart' show isPromotionSubtype, promotionView;
import 'member/call_signature.dart';
import 'values/abi.dart';

/// A compiler value with an SSA identity, a language [type], a
/// representation ([rep] → [boxed]/[representation]), and flow [facts].
/// [binding] links it to the [LocalBinding]
/// holding it, when bound.
class Variable {
  Variable(this.ssa, this.type, {required this.rep, ValueFacts? facts})
    : facts = facts ?? ValueFacts.none;

  factory Variable.ssa(
    CompilerContext ctx,
    Operation op,
    TypeRef type, {
    ValueRep? rep,
    ValueFacts? facts,
  }) {
    ctx.pushOp(op);
    // The rep defaults to the bank the op actually writes — a scalar-typed
    // value in an object slot is boxed, never silently mislabelled unboxed.
    // Context-decided ops (calls, parameters, globals, assigns) have no
    // fixed bank: pass `rep:` explicitly.
    final bank = outputBankOf(op);
    assert(
      rep != null || bank != null,
      'cannot infer rep for $op — pass rep: explicitly',
    );
    return Variable(
      op.writesTo!,
      type,
      rep: rep ?? repForType(type, bank ?? MachineRepresentation.object),
      facts: facts,
    );
  }

  factory Variable.of(
    CompilerContext ctx,
    SSA ssa,
    TypeRef type, {
    required ValueRep rep,
    ValueFacts? facts,
  }) {
    return Variable(ssa, type, rep: rep, facts: facts);
  }

  /// A defined but unreachable result slot for a terminating expression.
  factory Variable.never(CompilerContext ctx) => Variable.ssa(
    ctx,
    LoadNull(ctx.svar('never')),
    CoreTypes.never.ref(ctx),
    rep: ValueRep.nativeNull,
  );

  final TypeRef type;

  /// Physical representation of this SSA value — always [rep]'s bank, so
  /// the two cannot disagree.
  MachineRepresentation get representation => rep.bank;

  /// Which value representation the SSA slot holds. Owns the boxing
  /// decision that used to live on `TypeRef.boxed`.
  final ValueRep rep;

  /// Compile-time facts known about this value: provable runtime types
  /// ([ValueFacts.exact], [ValueFacts.possibleClasses]) and constness.
  /// Mutable: reassignment replaces (not merges) the allocation proofs.
  ValueFacts facts;

  /// The possible runtime classes of the value; empty means unknown.
  List<TypeRef> get concreteTypes => facts.possibleClasses;

  /// The exact runtime type of the value, when provable — an exact type
  /// can never be a subclass instance, so it justifies devirtualization
  /// even for classes that are subclassed.
  TypeRef? get exactType => facts.exact;

  /// For a `Type`-typed value, the type it denotes.
  TypeRef? get denotedType => facts.denotedType;

  /// Whether this value is a compile-time-constant int expression —
  /// enables the `int → double` literal coercion. Dropped as soon as the
  /// value is bound or transformed.
  bool get isConstInt => facts.isConstInt;

  /// Whether this value is a compile-time-constant expression.
  bool get isConst => facts.isConst;

  /// Signature information for a runtime callable, when known.
  CallSignature? get methodSignature => facts.callableSignature;

  bool get boxed => rep.isBoxed;

  final SSA ssa;

  String get name => ssa.name;

  /// The [LocalBinding] this value is the current value of, if any —
  /// in-place boxing/unboxing of a bound local must rebind through it
  /// rather than writing back through `ctx.locals`.
  LocalBinding? binding;

  /// Assignment generation of the local value this represents — bumped by
  /// [LocalBinding.write] and [LocalBinding.clearValueFacts]. A fact
  /// recorded against a local (`bool b = x != null` records `x != null`)
  /// stores the epoch it saw so a later reassignment of `x` invalidates
  /// it. It lives on the snapshotted value rather than the binding so
  /// branch save/restore rewinds it — a write on a discarded edge must
  /// not poison records on the surviving one.
  int writeEpoch = 0;

  /// Converts this value to [target] rep.
  ///
  /// Emits the needed op into [into] (a fresh SSA leaving this slot
  /// intact) or into this SSA in place when [into] is null. A same-rep
  /// conversion is a no-op unless [into] is given, which emits an [Assign].
  Variable toRep(
    CompilerContext ctx,
    ValueRep target, {
    SSA? into,
    AstNode? source,
  }) {
    if (rep == target) {
      if (into == null) return this;
      return Variable.ssa(
        ctx,
        Assign(into, ssa),
        type,
        rep: target,
        facts: facts,
      );
    }
    // A bound local converts in place: the binding's SSA name is its
    // stable identity across edges — moving it to a conversion's temp
    // name would leave the old name with a single def and no phi. An
    // unbound temp gets a fresh slot: in-place redefinition of a temp
    // name constrains one SSA version to two representations.
    final dest =
        into ??
        (binding != null
            ? ssa
            : ctx.svar(target == ValueRep.boxed ? 'boxed' : 'unboxed'));
    if (target == ValueRep.boxed) {
      _emitBox(ctx, dest, source);
    } else if (rep == ValueRep.boxed) {
      ctx.pushOp(Unbox(dest, ssa, target.bank));
    } else {
      throw CompileError('Cannot convert $rep to $target', source);
    }
    return Variable.of(ctx, dest, type, rep: target, facts: facts);
  }

  /// Emits the op that wraps this non-boxed value into its `$Value` at
  /// [dest]. `Object`/`dynamic` in the object bank are relabels — the
  /// object bank is the uniform representation and the raw reference is
  /// already a valid boxed value; other unboxable types emit their op;
  /// the rest have no boxing path and throw (same as the old
  /// `Cannot box` CompileError).
  void _emitBox(CompilerContext ctx, SSA dest, AstNode? source) {
    switch (rep) {
      case ValueRep.int:
        ctx.pushOp(BoxInt(dest, ssa));
      case ValueRep.double:
        ctx.pushOp(BoxDouble(dest, ssa));
      case ValueRep.bool:
        ctx.pushOp(BoxBool(dest, ssa));
      case ValueRep.string:
        ctx.pushOp(BoxString(dest, ssa));
      case ValueRep.nativeNull:
        ctx.pushOp(BoxNull(dest));
      case ValueRep.nativeList:
        // Collection elements are always boxed (Abi.collectionElement), so a
        // native list's contents never need re-boxing on the way out.
        ctx.pushOp(
          BoxList(dest, ssa, runtimeTypeId: ctx.runtimeTypes.idOf(type)),
        );
      case ValueRep.nativeMap:
        ctx.pushOp(
          BoxMap(dest, ssa, runtimeTypeId: ctx.runtimeTypes.idOf(type)),
        );
      case ValueRep.nativeSet:
        ctx.pushOp(
          BoxSet(
            dest,
            ssa,
            runtimeTypeId: ctx.runtimeTypes.idOf(exactType ?? type),
          ),
        );
      case ValueRep.nativeObject:
        // The object bank is already the uniform representation, so boxing
        // is a relabel. A distinct [dest] slot still needs a definition.
        if (dest != ssa) ctx.pushOp(Assign(dest, ssa));
      case ValueRep.boxed:
        break;
    }
  }

  /// Boxes the variable, if it isn't yet. Does nothing with a dynamic
  /// type. Pushes a proper operator to box this value on the frame, and
  /// returns this instance with the type marked as boxed.
  Variable boxIfNeeded(ScopeContext ctx, [AstNode? source]) {
    // A bound local may have been boxed since this snapshot was taken (a
    // sibling operand boxed it in place); boxing through the binding's
    // current value instead of the stale slot keeps it single-boxed.
    final bound = binding;
    if (bound != null && !identical(bound.current, this)) {
      return bound.current.boxIfNeeded(ctx, source);
    }
    if (boxed) return this;
    final compilerCtx = ctx as CompilerContext;
    final isScalar =
        rep == ValueRep.int ||
        rep == ValueRep.double ||
        rep == ValueRep.bool ||
        rep == ValueRep.string;
    final preserveOuterLoop =
        isScalar &&
        bound != null &&
        compilerCtx.loopScopeFrames.isNotEmpty &&
        bound.frameIndex < compilerCtx.loopScopeFrames.last;
    final converted = toRep(
      compilerCtx,
      ValueRep.boxed,
      into: preserveOuterLoop ? ctx.svar('boxed') : null,
      source: source,
    );
    // The conversion already recomputed the value-level facts (a boxed
    // literal int is still a constant int) — keep them rather than
    // re-deriving through copyWith.
    if (binding == null || preserveOuterLoop) {
      return copyWith(
        name: converted.name,
        type: converted.type,
        rep: converted.rep,
        facts: converted.facts,
      );
    }
    final result = copyWith(
      type: converted.type,
      rep: converted.rep,
      facts: converted.facts,
    );
    binding!.rebind(result);
    return result;
  }

  /// Boxes this value into a fresh SSA slot instead of boxing the current
  /// slot in place, leaving this variable's SSA representation intact. Used
  /// when the current slot must keep its unboxed representation (e.g. a local
  /// that is read again later).
  Variable boxIntoFreshSlot(CompilerContext ctx, [AstNode? source]) {
    if (boxed) {
      return Variable.ssa(
        ctx,
        Assign(ctx.svar('box_copy'), ssa),
        type,
        rep: ValueRep.boxed,
        facts: facts.copyWith(isConst: false),
      );
    }
    if (rep == ValueRep.nativeObject &&
        (type.isSpec(CoreTypes.dynamic) || type.isSpec(CoreTypes.object))) {
      return copyWith(rep: ValueRep.boxed);
    }
    return toRep(ctx, ValueRep.boxed, into: ctx.svar('boxed'), source: source);
  }

  /// Unboxes this variable, if it isn't yet. Unlike [boxIfNeeded],
  /// pushes the [Unbox] operator also for dynamic variables.
  ///
  /// By default updates the variable in the context locals.
  /// Set [update] to false if that's not desired.
  Variable unboxIfNeeded(CompilerContext ctx, [bool update = true]) {
    // As in boxIfNeeded, a bound local's representation may have changed
    // since this snapshot was taken — go through the binding's current.
    final bound = binding;
    if (bound != null && !identical(bound.current, this)) {
      return bound.current.unboxIfNeeded(ctx, update);
    }
    // Collection instructions accept the canonical wrapper's interfaces. Keeping
    // that wrapper avoids treating a representation-preserving move as unboxing
    // and then wrapping it a second time when the value leaves this function.
    if (!boxed ||
        type.isSpec(CoreTypes.list) ||
        type.isSpec(CoreTypes.map) ||
        type.isSpec(CoreTypes.set)) {
      return this;
    }
    final preserveOuterLoop =
        bound != null &&
        ctx.loopScopeFrames.isNotEmpty &&
        bound.frameIndex < ctx.loopScopeFrames.last;
    final shouldUpdate = update && !preserveOuterLoop;
    final converted = toRep(
      ctx,
      unboxedRepOf(type),
      into: shouldUpdate && binding != null ? null : ctx.svar('unboxed'),
    );
    if (!shouldUpdate || binding == null) {
      return copyWith(
        name: converted.name,
        type: converted.type,
        rep: converted.rep,
        facts: converted.facts,
      );
    }
    final result = copyWith(
      type: converted.type,
      rep: converted.rep,
      facts: converted.facts,
    );
    binding!.rebind(result);
    return result;
  }

  /// Emits [Assign] copying this value into a fresh SSA slot, preserving its
  /// type, representation and facts. Used when evaluating a following
  /// operand may change a local's slot or representation. The copy is
  /// detached from this variable's binding — boxing/unboxing it must not
  /// rewrite the binding it was copied from.
  Variable copyIntoFreshSlot(CompilerContext ctx, String svar) {
    return Variable.ssa(
      ctx,
      Assign(ctx.svar(svar), ssa),
      type,
      rep: rep,
      facts: facts.copyWith(isConstInt: false),
    );
  }

  /// Returns a copy of this variable whose static type is [type], keeping
  /// the same physical representation. Used by promotion and `as` casts —
  /// the representation never changes when only the type view narrows.
  Variable withType(TypeRef type, {ValueRep? rep}) {
    return copyWith(type: type, rep: rep ?? this.rep);
  }

  /// Returns a copy of this variable carrying [facts] instead of its own.
  Variable withFacts(ValueFacts facts) => copyWith(facts: facts);

  /// Makes a copy of the variable with some fields updated.
  Variable copyWith({
    TypeRef? type,
    ValueRep? rep,
    bool? isConst,
    String? name,
    List<TypeRef>? possibleClasses,
    ValueFacts? facts,
  }) {
    final newFacts =
        facts ??
        this.facts.copyWith(
          possibleClasses: possibleClasses,
          isConst: isConst,
          // The literal-int marker only applies to the literal expression
          // itself; any copy drops it.
          isConstInt: false,
        );
    return Variable(
        name == null ? ssa : SSA(name),
        type ?? this.type,
        rep: rep ?? this.rep,
        facts: newFacts,
      )
      ..binding = binding
      ..writeEpoch = writeEpoch;
  }

  /// Records a promotion into the current type-inference save state —
  /// [member] names a promotable slot on this value (`c._f`) rather than
  /// this variable's own type. Applied when [inferTypes] restores it.
  void inferType(CompilerContext ctx, TypeRef type, [String? member]) {
    final b = binding;
    if (b != null && ctx.typeInferenceSaveStates.isNotEmpty) {
      final locals = ctx.typeInferenceSaveStates.last.locals;
      final saved = locals[b.frameIndex][b.name];
      if (member == null) {
        // A conjunction can record several tests before applying any of
        // them. Narrow the saved view rather than replacing an earlier,
        // more specific promotion with a superclass or unrelated type.
        if (saved != null &&
            isPromotionSubtype(ctx, type, saved.current.type)) {
          saved.promote(promotionView(saved.current.type, type));
        }
      } else {
        saved?.promoteMember(member, type);
      }
    }
  }

  static List<Variable> boxUnboxMultiple(
    CompilerContext ctx,
    List<Variable> variables,
    bool boxed,
  ) {
    final vlist = [...variables];
    final out = <Variable>[];

    for (var i = 0; i < vlist.length; i++) {
      final v = vlist[i];
      final set = boxed ? v.boxIfNeeded(ctx) : v.unboxIfNeeded(ctx);
      out.add(set);
      for (var j = i + 1; j < vlist.length; j++) {
        final v2 = vlist[j];
        // not great for large variable lists, but since most variable lists are small...
        if (v2.name == v.name) {
          vlist[j] = set;
        }
      }
    }

    return out;
  }

  @override
  String toString() {
    final varName = '"$name"';
    return 'Variable{$varName, $type, '
        '${methodSignature == null ? '' : 'signature: ${methodSignature!.returnType}, '}'
        '${boxed ? 'boxed' : 'unboxed'}, F[${binding?.frameIndex}]}';
  }
}

/// The operator call's reified results: [result], the post-coercion
/// receiver [target] for writeback, and the prepared operand [args].
typedef OperatorResult = ({
  Variable? target,
  Variable result,
  List<Variable> args,
  Map<String, Variable> namedArgs,
});
