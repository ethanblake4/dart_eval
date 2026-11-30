import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

final _loweredPrimaryConstructors = Expando<bool>('loweredPrimaryConstructor');
final _loweredPrimaryFieldNames = Expando<Set<String>>(
  'loweredPrimaryFieldNames',
);

/// Whether [constructor] was synthesized from a primary constructor header.
bool isLoweredPrimaryConstructor(ConstructorDeclaration constructor) =>
    _loweredPrimaryConstructors[constructor] == true;

/// A declaring parameter's default remains on its lowered field formal.
Expression? primaryConstructorFieldDefault(VariableDeclaration field) {
  final owner = field.parent?.parent?.parent?.parent;
  if (owner == null) return null;
  final fieldNames = _loweredPrimaryFieldNames[owner];
  if (fieldNames == null || !fieldNames.contains(field.name.lexeme)) {
    return null;
  }
  final members = switch (owner) {
    ClassDeclaration() => owner.body.members,
    EnumDeclaration() => owner.body.members,
    _ => const <ClassMember>[],
  };
  for (final constructor in members.whereType<ConstructorDeclaration>()) {
    if (!isLoweredPrimaryConstructor(constructor)) continue;
    for (final parameter in constructor.parameters.parameters) {
      if (parameter is FieldFormalParameter &&
          parameter.name.lexeme == field.name.lexeme) {
        return parameter.defaultClause?.value;
      }
    }
  }
  return null;
}

/// Rewrites a primary constructor declaration into an equivalent class or enum
/// declaration using only the public analyzer parser API, returning the lowered
/// declaration (or [declaration] unchanged if it has no primary constructor).
Declaration lowerPrimaryConstructor(Declaration declaration) {
  final header = switch (declaration) {
    ClassDeclaration() => declaration.namePart,
    EnumDeclaration() => declaration.namePart,
    _ => null,
  };
  if (header is! PrimaryConstructorDeclaration) return declaration;

  final body = header.body;
  final members = switch (declaration) {
    ClassDeclaration() => declaration.body.members,
    EnumDeclaration() => declaration.body.members,
    _ => throw StateError('Unsupported primary constructor owner'),
  };

  final fieldDecls = <String>[];
  final loweredFieldNames = <String>{};
  final positionalParams = <String>[];
  final optionalPositionalParams = <String>[];
  final namedParams = <String>[];

  for (final parameter in header.formalParameters.parameters) {
    final String paramSource;
    if (parameter is RegularFormalParameter &&
        parameter.constFinalOrVarKeyword != null) {
      final name = parameter.name!.lexeme;
      loweredFieldNames.add(name);
      final suffix = parameter.functionTypedSuffix;
      final typeSource = suffix == null
          ? parameter.type?.toSource()
          : '${parameter.type?.toSource() ?? ''} Function'
                '${suffix.typeParameters?.toSource() ?? ''}'
                '${suffix.formalParameters.toSource()}'
                '${suffix.question != null ? '?' : ''}';
      final keyword = typeSource == null || parameter.isFinal
          ? parameter.constFinalOrVarKeyword!.lexeme
          : '';
      final cov = parameter.covariantKeyword != null ? 'covariant ' : '';
      fieldDecls.add(
        '$cov${keyword.isEmpty ? '' : '$keyword '}'
        '${typeSource == null ? '' : '$typeSource '}$name;',
      );
      final meta = parameter.metadata.map((m) => '${m.toSource()} ').join();
      final req = parameter.requiredKeyword != null ? 'required ' : '';
      final def = parameter.defaultClause != null
          ? ' ${parameter.defaultClause!.toSource()}'
          : '';
      paramSource = '$meta$req${cov}this.$name$def';
    } else {
      paramSource = parameter.toSource();
    }

    if (parameter.isRequiredPositional) {
      positionalParams.add(paramSource);
    } else if (parameter.isOptionalPositional) {
      optionalPositionalParams.add(paramSource);
    } else {
      namedParams.add(paramSource);
    }
  }

  final paramList = StringBuffer('(');
  if (positionalParams.isNotEmpty) {
    paramList.write(positionalParams.join(', '));
  }
  if (optionalPositionalParams.isNotEmpty) {
    if (positionalParams.isNotEmpty) paramList.write(', ');
    paramList.write('[${optionalPositionalParams.join(', ')}]');
  }
  if (namedParams.isNotEmpty) {
    if (positionalParams.isNotEmpty) paramList.write(', ');
    paramList.write('{${namedParams.join(', ')}}');
  }
  paramList.write(')');

  final ctorMeta =
      body?.metadata.map((m) => '${m.toSource()} ').join() ?? '';
  final isConst = declaration is EnumDeclaration || header.constKeyword != null;
  final ctorName = header.constructorName?.toSource() ?? '';
  final ctorInits = body != null && body.initializers.isNotEmpty
      ? ' : ${body.initializers.map((i) => i.toSource()).join(', ')}'
      : '';
  final ctorBody = body?.body.toSource() ?? ';';
  final ctorSource =
      '$ctorMeta${isConst ? 'const ' : ''}'
      '${header.typeName.lexeme}$ctorName$paramList$ctorInits$ctorBody';

  final otherMembers = [
    for (final member in members)
      if (member is! PrimaryConstructorBody) member.toSource(),
  ];

  final out = StringBuffer();
  for (final m in declaration.metadata) {
    out.writeln(m.toSource());
  }

  if (declaration is EnumDeclaration) {
    final originalBody = declaration.body as BlockEnumBody;
    out.write('enum ${header.typeName.lexeme}');
    if (header.typeParameters != null) {
      out.write(header.typeParameters!.toSource());
    }
    if (declaration.withClause != null) {
      out.write(' ${declaration.withClause!.toSource()}');
    }
    if (declaration.implementsClause != null) {
      out.write(' ${declaration.implementsClause!.toSource()}');
    }
    out.writeln(' {');
    out.write(originalBody.constants.map((c) => c.toSource()).join(', '));
    out.writeln(';');
    for (final f in fieldDecls) {
      out.writeln(f);
    }
    out.writeln(ctorSource);
    for (final m in otherMembers) {
      out.writeln(m);
    }
    out.writeln('}');
  } else if (declaration is ClassDeclaration) {
    if (declaration.abstractKeyword != null) out.write('abstract ');
    if (declaration.baseKeyword != null) out.write('base ');
    if (declaration.interfaceKeyword != null) out.write('interface ');
    if (declaration.finalKeyword != null) out.write('final ');
    if (declaration.sealedKeyword != null) out.write('sealed ');
    if (declaration.mixinKeyword != null) out.write('mixin ');
    out.write('class ${header.typeName.lexeme}');
    if (header.typeParameters != null) {
      out.write(header.typeParameters!.toSource());
    }
    if (declaration.extendsClause != null) {
      out.write(' ${declaration.extendsClause!.toSource()}');
    }
    if (declaration.withClause != null) {
      out.write(' ${declaration.withClause!.toSource()}');
    }
    if (declaration.implementsClause != null) {
      out.write(' ${declaration.implementsClause!.toSource()}');
    }
    out.writeln(' {');
    for (final f in fieldDecls) {
      out.writeln(f);
    }
    out.writeln(ctorSource);
    for (final m in otherMembers) {
      out.writeln(m);
    }
    out.writeln('}');
  }

  final parsed = parseString(
    content: out.toString(),
    throwIfDiagnostics: false,
  ).unit.declarations.single;
  final parsedMembers = switch (parsed) {
    ClassDeclaration() => parsed.body.members,
    EnumDeclaration() => parsed.body.members,
    _ => const <ClassMember>[],
  };
  final loweredCtor = parsedMembers
      .whereType<ConstructorDeclaration>()
      .firstOrNull;
  if (loweredCtor != null) {
    _loweredPrimaryConstructors[loweredCtor] = true;
  }
  if (loweredFieldNames.isNotEmpty) {
    _loweredPrimaryFieldNames[parsed] = loweredFieldNames;
  }
  return parsed;
}
