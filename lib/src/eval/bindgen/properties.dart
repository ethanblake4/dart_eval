import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:dart_eval/src/eval/bindgen/bridge_declaration.dart';
import 'package:dart_eval/src/eval/bindgen/context.dart';
import 'package:dart_eval/src/eval/bindgen/operator.dart';
import 'package:dart_eval/src/eval/bindgen/parameters.dart';
import 'package:dart_eval/src/eval/bindgen/permission.dart';
import 'package:dart_eval/src/eval/bindgen/type.dart';

String $getProperty(BindgenContext ctx, InterfaceElement element) {
  return '''
  @override
  \$Value? \$getProperty(Runtime runtime, String identifier) {
    ${propertyGetters(ctx, element)}
    return _superclass.\$getProperty(runtime, identifier);
  }
''';
}

String $bridgeGet(BindgenContext ctx, InterfaceElement element) {
  return '''
  @override
  \$Value? \$bridgeGet(String identifier) {
    final runtime = \$runtime;
    ${propertyGetters(ctx, element, isBridge: true)}
    return \$bridgeGetObject(identifier,
      hashCode: () => super.hashCode,
      equals: (other) => super == other,
      toString: () => super.toString(),
    );
  }
''';
}

String propertyGetters(
  BindgenContext ctx,
  InterfaceElement element, {
  bool isBridge = false,
}) {
  final methods = [
    if (ctx.implicitSupers)
      for (var s in element.allSupertypes.reversed) ...s.methods,
    ...element.methods,
  ];
  final allGetters = <String, PropertyAccessorElement>{
    if (ctx.implicitSupers)
      for (var s in element.allSupertypes.reversed)
        for (final a in s.getters) a.name!: a,
    for (final a in element.getters) a.name!: a,
  };
  final getters = allGetters.values
      .where((accessor) => !accessor.isStatic && !accessor.isPrivate)
      .where((accessor) => !isBridge || !accessor.isAbstract)
      .where(
        (a) => ctx.memberIncluded(
          a.name!,
          'getter',
          isObjectMember: objectGetterNames.contains(a.name),
        ),
      );

  final methods0 = dedupeMethods(methods)
      .where((method) => !method.isPrivate && !method.isStatic)
      .where((method) => !isBridge || !method.isAbstract)
      .where(
        (m) => ctx.memberIncluded(
          m.name!,
          'method',
          isObjectMember: objectMethodNames.contains(m.name),
        ),
      );

  final synthetic = ctx.classConfig?.synthetic ?? const [];
  final syntheticGetters = synthetic
      .where((s) => s.kind == 'getter' && !s.isStatic)
      .toList();
  final syntheticMethods = synthetic
      .where((s) => s.kind == 'method' && !s.isStatic)
      .toList();

  if (getters.isEmpty &&
      methods0.isEmpty &&
      syntheticGetters.isEmpty &&
      syntheticMethods.isEmpty) {
    return '';
  }
  if (isBridge) {
    return 'switch (identifier) {\n${getters.map((e) => '''
      case '${e.displayName}':
        final _${e.displayName} = super.${e.displayName};
        return ${wrapVar(ctx, e.type.returnType, '_${e.displayName}', metadata: e.metadata.annotations, runtimeTypeOwner: 'bridge')};
      ''').join('\n')}${methods0.map((e) {
      final member = ctx.memberConfig(e.name!, 'method');
      final returnsValue = e.returnType is! VoidType && !e.returnType.isDartCoreNull;
      final callOp = operatorForArity(e.name!, e.formalParameters.length);
      final hook = member?.hook;
      final prefix = hook == null ? null : ctx.hooksPrefix();
      final body = hook != null ? 'return ${prefix == null ? '' : '$prefix.'}$hook(runtime, this, r, s, c);' : '${returnsValue ? 'final result = ' : ''}${callOp.format('super', argumentAccessors(ctx, e.formalParameters, callable: true, exportValues: true, member: member))};\n'
                'return ${wrapVar(ctx, e.returnType, 'result', unionTypeNames: member?.returns?.union, runtimeTypeOwner: 'bridge')};';
      return '''
        case '${operatorMemberName(member?.rename ?? e.name!, e.formalParameters.length)}':
          return \$Function((runtime, target, r, s, c) {
            ${assertMethodPermissions(e, callable: true)}
            ${assertConfigPermissions(ctx, member, e.formalParameters, callable: true)}
            $body
          });''';
    }).join('\n')}\n}';
  }
  final prefix = ctx.hooksPrefix();
  return 'switch (identifier) {\n${getters.map((e) {
    final member = ctx.memberConfig(e.name!, 'getter');
    final name = member?.rename ?? e.name!;
    if (member?.hook != null) {
      return '''
      case '$name':
        return ${prefix != null ? '$prefix.' : ''}${member!.hook}(runtime, this);''';
    }
    if (member?.expr != null) {
      return '''
      case '$name':
        return ${member!.expr};''';
    }
    return '''
      case '$name':
        final _$name = \$value.${e.name};
        return ${wrapVar(ctx, e.type.returnType, '_$name', metadata: e.metadata.annotations, unionTypeNames: member?.returns?.union, runtimeTypeOwner: 'this')};''';
  }).join('\n')}${syntheticGetters.map((s) {
    if (s.hook != null) {
      return '''
      case '${s.name}':
        return ${prefix != null ? '$prefix.' : ''}${s.hook}(runtime, this);''';
    }
    return '''
      case '${s.name}':
        return ${s.expr ?? 'null'};''';
  }).join('\n')}${methods0.map((e) => '''
      case '${operatorMemberName(ctx.memberConfig(e.name!, 'method')?.rename ?? e.name!, e.formalParameters.length)}':
        return \$Closure(__${operatorForArity(ctx.memberConfig(e.name!, 'method')?.rename ?? e.name!, e.formalParameters.length).name}.func, this);
      ''').join('\n')}${syntheticMethods.map((s) => '''
      case '${operatorMemberName(s.name, s.params.length)}':
        return \$Closure(__${operatorForArity(s.name, s.params.length).name}.func, this);
      ''').join('\n')}\n}';
}

String $setProperty(BindgenContext ctx, InterfaceElement element) {
  return '''
  @override
  void \$setProperty(Runtime runtime, String identifier, \$Value value) {
    ${propertySetters(ctx, element)}
    return _superclass.\$setProperty(runtime, identifier, value);
  }
''';
}

String $bridgeSet(BindgenContext ctx, InterfaceElement element) {
  return '''
  @override
  void \$bridgeSet(String identifier, \$Value value) {
    ${propertySetters(ctx, element, isBridge: true)}
  }
''';
}

String propertySetters(
  BindgenContext ctx,
  InterfaceElement element, {
  bool isBridge = false,
}) {
  final allSetters = <String, PropertyAccessorElement>{
    if (ctx.implicitSupers)
      for (var s in element.allSupertypes.reversed)
        for (final a in s.setters) a.name!: a,
    for (final a in element.setters) a.name!: a,
  };
  final setters = allSetters.values.where(
    (element) =>
        !element.isStatic &&
        !element.isPrivate &&
        (!isBridge || !element.isAbstract) &&
        ctx.memberIncluded(element.name!, 'setter'),
  );
  final synthetic = ctx.classConfig?.synthetic ?? const [];
  final syntheticSetters = synthetic.where(
    (s) => s.kind == 'setter' && !s.isStatic,
  );
  if (setters.isEmpty && syntheticSetters.isEmpty) {
    return '';
  }
  if (isBridge) {
    final needsRuntime = setters.any((setter) {
      final type = setter.formalParameters.single.type;
      return type is FunctionType || type.isDartCoreFunction;
    });
    return '${needsRuntime ? 'final runtime = \$runtime;\n' : ''}switch (identifier) {\n${setters.map((e) => '''
        case '${ctx.memberConfig(e.name!, 'setter')?.rename ?? e.displayName}':
          super.${e.displayName} = ${_setterValue(ctx, e, isBridge: true)};
          return;
        ''').join('\n')}\n}';
  }
  final prefix = ctx.hooksPrefix();
  return 'switch (identifier) {\n${setters.map((e) {
    final member = ctx.memberConfig(e.name!, 'setter');
    if (member?.hook != null) {
      return '''
        case '${member?.rename ?? e.displayName}':
          ${prefix != null ? '$prefix.' : ''}${member!.hook}(runtime, this, value);
          return;''';
    }
    if (member?.expr != null) {
      return '''
        case '${member?.rename ?? e.displayName}':
          ${member!.expr};
          return;''';
    }
    return '''
        case '${member?.rename ?? e.displayName}':
          \$value.${e.displayName} = ${_setterValue(ctx, e)};
          return;''';
  }).join('\n')}${syntheticSetters.map((s) {
    if (s.hook != null) {
      return '''
        case '${s.name}':
          ${prefix != null ? '$prefix.' : ''}${s.hook}(runtime, this, value);
          return;''';
    }
    return '''
        case '${s.name}':
          ${s.expr ?? ''};
          return;''';
  }).join('\n')}\n}';
}

String _setterValue(
  BindgenContext ctx,
  PropertyAccessorElement setter, {
  bool isBridge = false,
}) {
  final parameter = setter.formalParameters.single;
  if (parameter.type is! FunctionType && !parameter.type.isDartCoreFunction) {
    return 'value.\$reified';
  }
  return argumentAccessor(
    ctx,
    0,
    parameter,
    argumentSource: 'value',
    argumentSourceIsNullable: false,
    exportValues: isBridge,
    includeNamedLabel: false,
    useDefaultValue: false,
  );
}
