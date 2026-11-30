import 'package:analyzer/dart/ast/ast.dart';
import 'package:collection/collection.dart';
import 'package:control_flow_graph/control_flow_graph.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/src/eval/compiler/backend/typed_backend.dart';
import 'package:dart_eval/src/eval/ir/representation.dart';
import 'package:dart_eval/src/eval/runtime/typed/typed_program.dart';
import 'package:dart_eval/src/eval/compiler/optimizer/validate.dart';
import 'package:dart_eval/src/eval/compiler/optimizer/ssa.dart';
import 'package:dart_eval/src/eval/compiler/optimizer/inline.dart';
import 'package:dart_eval/src/eval/compiler/declaration/declaration.dart';
import 'package:dart_eval/src/eval/compiler/declaration/field.dart';
import 'package:dart_eval/src/eval/compiler/declaration/method.dart';
import 'package:dart_eval/src/eval/compiler/helpers/extension.dart';
import 'helpers/conditional_import.dart';
import 'helpers/primary_constructor.dart';
import 'helpers/value_class.dart';
import 'package:dart_eval/src/eval/compiler/model/diagnostic_mode.dart';
import 'package:dart_eval/src/eval/compiler/model/override_spec.dart';
import 'package:dart_eval/src/eval/compiler/model/library.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/program.dart';
import 'package:dart_eval/src/eval/bridge/declaration.dart';
import 'package:dart_eval/src/eval/compiler/model/compilation_unit.dart';

import 'package:dart_eval/src/eval/compiler/util/custom_crawler.dart';
import 'package:dart_eval/src/eval/compiler/util/graph.dart';
import 'package:dart_eval/src/eval/compiler/util/library_graph.dart';
import 'package:dart_eval/src/eval/compiler/util/source_loader.dart';
import 'package:dart_eval/src/eval/compiler/util/tree_shake.dart';
import 'package:dart_eval/src/eval/shared/stdlib/async.dart';
import 'package:dart_eval/src/eval/shared/stdlib/collection.dart';
import 'package:dart_eval/src/eval/shared/stdlib/convert.dart';
import 'package:dart_eval/src/eval/shared/stdlib/core.dart';
import 'package:dart_eval/src/eval/shared/stdlib/developer.dart';
import 'package:dart_eval/src/eval/shared/stdlib/isolate.dart';
import 'package:dart_eval/src/eval/shared/stdlib/io.dart';
import 'package:dart_eval/src/eval/shared/stdlib/math.dart';
import 'package:dart_eval/src/eval/shared/stdlib/typed_data.dart';
import 'package:directed_graph/directed_graph.dart';

import 'context.dart';
import 'errors.dart';
import 'member/member_name.dart';

/// Compiles Dart source code into EVC bytecode, outputting a [Program].
///
/// To use, call [compile] or [compileSources].
///
/// You may define bridge libraries using a combination of [defineBridgeClass],
/// [defineBridgeTopLevelFunction], and [defineBridgeEnum].
///
/// Additional sources can be added with [addSource].
class Compiler implements BridgeDeclarationRegistry, EvalPluginRegistry {
  Compiler({this.onPhase});

  /// Optional compilation timings in microseconds. Phases are sequential and
  /// exclude time spent in this callback. No clock runs when this is unset.
  final void Function(String phase, int microseconds)? onPhase;

  Stopwatch? _phaseWatch;

  void _finishPhase(String phase) {
    final watch = _phaseWatch;
    if (watch == null) return;
    watch.stop();
    onPhase!(phase, watch.elapsedMicroseconds);
    watch.reset();
    watch.start();
  }

  Set<String> _entrypointLibraries = {};
  var _bridgeStaticFunctionIdx = 0;
  final _bridgeDeclarations = <String, List<BridgeDeclaration>>{};

  /// A map of library IDs / indexes to a map of String declaration names to
  /// [DeclarationOrBridge]s. Populated in [_populateLookupTablesForDeclaration]
  /// and copied to [CompilerContext.topLevelDeclarationsMap].
  var _topLevelDeclarationsMap = <int, Map<String, DeclarationOrBridge>>{};
  var _topLevelGlobalIndices = <int, Map<String, int>>{};
  var _instanceDeclarationsMap = <int, Map<String, Map<String, Declaration>>>{};

  /// The semantic version of the compiled code, for runtime overrides
  String? version;

  var _ctx = CompilerContext();

  /// Typed control-flow graphs from the last compilation, keyed by function ID.
  /// These precede SSA conversion, register allocation, and bytecode lowering.
  Map<int, ControlFlowGraph> get functionGraphs =>
      Map.unmodifiable(_ctx.functionGraphs);

  Map<int, String> get functionNames => Map.unmodifiable(_ctx.functionNames);

  Map<int, MachineFunctionSignature> get functionSignatures =>
      Map.unmodifiable(_ctx.functionSignatures);

  /// SSA graphs prepared for reachable functions by the backend.
  /// Weak-reference analysis also prepares functions needed for escape analysis.
  Map<int, ControlFlowGraph> get ssaFunctionGraphs =>
      Map.unmodifiable(_ctx.ssaFunctionGraphs);

  /// List of additional [DartSource] files to be compiled when [compile] is run
  final additionalSources = <DartSource>[];
  final _sourceLoader = SourceLoader();

  /// [EvalPlugin]s that will be applied to the compiler
  final _plugins = <EvalPlugin>[
    DartAsyncPlugin(),
    DartCollectionPlugin(),
    DartConvertPlugin(),
    DartCorePlugin(),
    DartDeveloperPlugin(),
    DartIsolatePlugin(),
    DartIoPlugin(),
    DartMathPlugin(),
    DartTypedDataPlugin(),
  ];
  final _appliedPlugins = <String>[];

  /// List of files whose functions should be used as entrypoints. These can be
  /// full URIs (e.g. `package:foo/main.dart`) or just filenames (e.g.
  /// `main.dart`). Adding a file to this list prevents it from being dead-code
  /// eliminated.
  final entrypoints = ['/main.dart'];

  /// Select exported function roots for an entrypoint library, keyed by the
  /// same URI or filename suffix as [entrypoints]. Unselected libraries keep
  /// exporting all their functions.
  final entrypointFunctions = <String, Set<String>>{};

  /// The diagnostic mode to use when parsing.
  var diagnosticMode = DiagnosticMode.throwIfError;

  /// Disable leaf inlining when inspecting the unoptimized call graph.
  bool enableLeafInlining = true;

  // Add a plugin, which will only be run once.
  @override
  void addPlugin(EvalPlugin plugin) {
    _plugins.add(plugin);
  }

  // Manually define a (unresolved) bridge class
  @override
  void defineBridgeClass(BridgeClassDef classDef) {
    if (!classDef.bridge && !classDef.wrap) {
      throw CompileError(
        'Cannot define a bridge class that\'s not either bridge or wrap',
      );
    }
    final type = classDef.type;
    final spec = type.type.spec;

    if (spec == null) {
      throw CompileError(
        'Cannot define a bridge class that\'s already resolved, a ref, or a generic function type',
      );
    }

    final libraryDeclarations = _bridgeDeclarations[spec.library];
    if (libraryDeclarations == null) {
      _bridgeDeclarations[spec.library] = [classDef];
    } else {
      libraryDeclarations.add(classDef);
    }
  }

  /// Define a bridged enum definition to be used when compiling.
  @override
  void defineBridgeEnum(BridgeEnumDef enumDef) {
    final spec = enumDef.type.spec;
    if (spec == null) {
      throw CompileError(
        'Cannot define a bridge enum that\'s already resolved, a ref, or a generic function type',
      );
    }

    final libraryDeclarations = _bridgeDeclarations[spec.library];
    if (libraryDeclarations == null) {
      _bridgeDeclarations[spec.library] = [enumDef];
    } else {
      libraryDeclarations.add(enumDef);
    }
  }

  /// Add a unit source to the list of additional sources which will be compiled
  /// alongside the packages specified in [compile].
  @override
  void addSource(DartSource source) => additionalSources.add(source);

  /// Define a bridged top-level function declaration.
  @override
  void defineBridgeTopLevelFunction(BridgeFunctionDeclaration function) {
    final libraryDeclarations = _bridgeDeclarations[function.library];
    if (libraryDeclarations == null) {
      _bridgeDeclarations[function.library] = [function];
    } else {
      libraryDeclarations.add(function);
    }
  }

  /// Define a set of unresolved bridge classes
  void defineBridgeClasses(List<BridgeClassDef> classDefs) {
    for (final classDef in classDefs) {
      defineBridgeClass(classDef);
    }
  }

  /// A list of libraries that have been bridged
  List<String> get bridgedLibraries => _bridgeDeclarations.keys.toList();

  /// Compile a set of Dart code into a program. Shorthand for
  /// [compileSources]. Code should be specified in a map as such:
  /// ```
  /// {
  ///   'package_name': {
  ///     'file_name1.dart': '''code''',
  ///     'file_name2.dart': '''code'''
  ///   }
  /// }
  ///```
  Program compile(Map<String, Map<String, String>> packages) {
    final sources = packages.entries.expand(
      (packageEntry) => packageEntry.value.entries.map(
        (library) => DartSource(
          'package:${packageEntry.key}/${library.key}',
          library.value,
        ),
      ),
    );

    return compileSources(sources);
  }

  /// Compile a unit set of Dart code into a program
  Program compileSources([
    Iterable<DartSource> sources = const [],
    bool debugPerf = true,
  ]) => _compileSources(sources, debugPerf, _emitProgram);

  /// Compile an entrypoint directly to a typed bytecode payload.
  /// Unsupported language operations fail explicitly during lowering.
  TypedProgram compileTyped(
    Map<String, Map<String, String>> packages, {
    required String entrypoint,
    String function = 'main',
  }) => _compileSources(
    packages.entries.expand(
      (package) => package.value.entries.map(
        (file) => DartSource('package:${package.key}/${file.key}', file.value),
      ),
    ),
    false,
    () {
      final typed = TypedBackend(
        _ctx,
        onPhase: onPhase == null ? null : _finishPhase,
      ).compile(entrypoint, function);
      _finishPhase('bytecode assembly');
      return typed;
    },
    extraEntrypoints: {entrypoint},
  );

  T _compileSources<T>(
    Iterable<DartSource> sources,
    bool debugPerf,
    T Function() emit, {
    Set<String> extraEntrypoints = const {},
  }) {
    _phaseWatch = onPhase == null ? null : (Stopwatch()..start());
    _topLevelDeclarationsMap = <int, Map<String, DeclarationOrBridge>>{};
    _topLevelGlobalIndices = <int, Map<String, int>>{};
    _instanceDeclarationsMap = <int, Map<String, Map<String, Declaration>>>{};
    _bridgeStaticFunctionIdx = 0;

    // Create a compilation context
    _ctx = CompilerContext(version: version);

    for (final plugin in _plugins) {
      if (!_appliedPlugins.contains(plugin.identifier)) {
        plugin.configureForCompile(this);
        _appliedPlugins.add(plugin.identifier);
      }
    }

    final units = _sourceLoader.load(
      sources.followedBy(additionalSources),
      roots: {
        for (final uri in _bridgeDeclarations.keys) Uri.parse(uri),
        for (final uri in extraEntrypoints) Uri.parse(uri),
        Uri.parse('dart:core'),
        Uri.parse('dart:async'),
        Uri.parse('dart:io'),
      },
      entrypoints: entrypoints,
      diagnosticMode: diagnosticMode,
    );
    _finishPhase('frontend plugins and parsing');

    // Map unit sources into a Set of [Library]s using [_buildLibraries].
    final unitLibraries = {..._buildLibraries(units)};

    // Establish a mapping relationship from URI to Library
    final unitLibraryUriMap = {
      for (final library in unitLibraries) library.uri: library,
    };

    // Merge bridge libraries with unit libraries that share an identical URI
    final libraries = <Library>{};
    final mergedLibraryUris = <Uri>{};

    // Iterate over bridge libraries
    for (final bridgeLibrary in _bridgeDeclarations.keys) {
      // Wrap bridge declarations in this library as [DeclarationOrBridge]s
      final bridgeLibDeclarations = [
        for (final bridgeDeclaration in _bridgeDeclarations[bridgeLibrary]!)
          DeclarationOrBridge(-1, bridge: bridgeDeclaration),
      ];

      final uri = Uri.parse(bridgeLibrary);

      // See if there is already a unit library with an identical URI
      // If the two overlap, perform a merge operation
      final unitLibrary = unitLibraryUriMap[uri];
      if (unitLibrary != null) {
        /// Merge source code declarations from the unit library with the bridge
        libraries.add(
          unitLibrary.copyWith(
            declarations: [
              ...unitLibrary.declarations,
              ...bridgeLibDeclarations,
            ],
          ),
        );

        /// Document this is a merged library
        mergedLibraryUris.add(uri);
      } else {
        // If there is no existing unit library with an identical URI, create
        // a new [Library] with the bridge declarations
        libraries.add(
          Library(
            uri,
            imports: [],
            exports: [],
            declarations: bridgeLibDeclarations,
          ),
        );
      }
    }

    // At this point bridge libraries and merged libraries are already in the
    // [libraries] Set. Add the rest of the unit libraries that were not merged.
    unitLibraryUriMap.forEach((uri, library) {
      if (!mergedLibraryUris.contains(uri)) {
        libraries.add(library);
      }
    });

    var i = 0;
    final libraryIndexMap = <Library, int>{};
    final inverseIndexMap = <int, Library>{};
    final computedEntrypoints = <Uri>{};

    for (final library in libraries) {
      if (libraryIndexMap[library] == null) {
        libraryIndexMap[library] = i++;
      }

      inverseIndexMap[libraryIndexMap[library]!] = library;

      var isEntrypoint = extraEntrypoints.contains(library.uri.toString());
      if (isEntrypoint) computedEntrypoints.add(library.uri);
      for (final entrypoint in entrypoints) {
        if (library.uri.toString().endsWith(entrypoint)) {
          computedEntrypoints.add(library.uri);
          isEntrypoint = true;
        }
      }

      if (!isEntrypoint) {
        /// Discover entrypoints
        for (final declaration in library.declarations) {
          if (declaration.isBridge) {
            computedEntrypoints.add(library.uri);
            continue;
          }
          final d = declaration.declaration!;
          if (hasRuntimeOverride(d)) computedEntrypoints.add(library.uri);
        }
      }
    }

    final reachableLibraries = _discoverReachableLibraries(
      libraries,
      computedEntrypoints,
    ).toSet();
    _entrypointLibraries = {
      for (final library in libraries)
        if (extraEntrypoints.contains(library.uri.toString()) ||
            entrypoints.any(
              (suffix) => library.uri.toString().endsWith(suffix),
            ))
          library.uri.toString(),
    };

    final discoveredIdentifiers = <Library, Map<String, Set<String>>>{};
    final discoveredMemberReferences = <Library, Map<String, Set<String>>>{};

    for (final lib in reachableLibraries) {
      final treeShaker = TreeShakeVisitor();
      discoveredIdentifiers[lib] = {};
      discoveredMemberReferences[lib] = {};
      for (final decl in lib.declarations) {
        final d = decl.declaration;
        final names = DeclarationOrBridge.nameOf(decl);
        if (d != null) {
          d.visitChildren(treeShaker);
        }
        // Declarations with no name (e.g. unnamed `extension on T`) still
        // reference identifiers from their member bodies — attribute them to
        // a synthetic key so those references keep the targets alive.
        if (names.isEmpty) {
          (discoveredIdentifiers[lib]!['#'] ??= {}).addAll(
            treeShaker.ctx.identifiers,
          );
          (discoveredMemberReferences[lib]!['#'] ??= {}).addAll(
            treeShaker.ctx.memberReferences,
          );
        } else {
          for (final name in names) {
            discoveredIdentifiers[lib]![name] = treeShaker.ctx.identifiers;
            discoveredMemberReferences[lib]![name] =
                treeShaker.ctx.memberReferences;
          }
        }
        treeShaker.ctx.identifiers = {};
        treeShaker.ctx.memberReferences = {};
      }
    }

    final referencedNames = <String>{};
    // Resolve the export and import relationship of the libraries
    final (visibleDeclarations, visibleExtensions) = _resolveImportsAndExports(
      reachableLibraries,
      discoveredIdentifiers,
      discoveredMemberReferences,
      computedEntrypoints,
      libraryIndexMap,
      referencedNames,
      _ctx,
      () => _bridgeStaticFunctionIdx++,
    );

    // Populate lookup tables [_topLevelDeclarationsMap],
    // [_instanceDeclarationsMap], and [_topLevelGlobalIndices], and generate
    // remaining library IDs
    for (final library in reachableLibraries) {
      final libraryIndex = libraryIndexMap[library]!;
      for (final declarationOrBridge in library.declarations) {
        _populateLookupTablesForDeclaration(
          libraryIndex,
          declarationOrBridge,
          visibleDeclarations[library]!,
        );
      }
      // Extensions declared in a tree-shaken library are removed from its
      // `declarations` (their name is never referenced as an identifier), but
      // they remain visible and callable — register the `E.member` namespace
      // keys so explicit application and tear-offs resolve.
      for (final ext in visibleExtensions[library] ?? const <EvalExtension>[]) {
        if (ext.library != libraryIndex) continue;
        _topLevelDeclarationsMap.putIfAbsent(libraryIndex, () => {});
        for (final member in ext.members.whereType<MethodDeclaration>()) {
          _topLevelDeclarationsMap[libraryIndex]![ext.memberKey(member)] =
              DeclarationOrBridge(libraryIndex, declaration: member);
        }
        for (final field in ext.members.whereType<FieldDeclaration>()) {
          if (!field.isStatic) continue;
          for (final variable in field.fields.variables) {
            _declareGlobal(
              libraryIndex,
              '${ext.name}.${variable.name.lexeme}',
              DeclarationOrBridge(libraryIndex, declaration: variable),
              variable,
            );
          }
        }
      }
    }

    // Pass a mapping of library URI to integer index into the context
    final libraryMapString = {
      for (final lib in reachableLibraries)
        lib.uri.toString(): libraryIndexMap[lib]!,
    };
    _ctx.libraryMap = libraryMapString;

    final visibleDeclarationsByIndex = {
      for (final lib in reachableLibraries)
        libraryIndexMap[lib]!: {...visibleDeclarations[lib]!},
    };

    final declarationTypes = <DeclarationOrBridge, TypeRef>{};

    for (final library in reachableLibraries) {
      final libraryIndex = libraryIndexMap[library]!;
      for (final declaration in library.declarations) {
        final type = _cacheTypeRef(libraryIndex, declaration);
        if (type != null) {
          declarationTypes[declaration] = type;
        }
      }
    }

    // Every visible namespace shares its declaration wrapper. Resolve bridge
    // wrappers once, after all nominal types have been registered.
    for (final entry in declarationTypes.entries) {
      final bridge = entry.key.bridge;
      if (bridge is BridgeClassDef || bridge is BridgeEnumDef) {
        final resolved = BridgeTypeRef.type(
          _ctx.runtimeTypes.indexMap[nominalDeclOf(entry.value)!],
        );
        entry.key.bridge = bridge is BridgeClassDef
            ? bridge.copyWith(type: bridge.type.copyWith(type: resolved))
            : (bridge as BridgeEnumDef).copyWith(type: resolved);
      }
    }

    final visibleTypesByIndex = <int, Map<String, TypeRef>>{};
    for (final library in reachableLibraries) {
      final libraryIndex = libraryIndexMap[library]!;
      final declarations = visibleDeclarations[library]!;

      for (final entry in declarations.entries) {
        final name = entry.key;
        final dop = entry.value;
        if (dop.children != null) {
          final res = <String, TypeRef>{};
          for (final childName in dop.children!.keys) {
            final child = dop.children![childName]!;
            if (!child.isBridge &&
                child.declaration is TypeAlias &&
                child.declaration is! ClassTypeAlias) {
              final alias = child.declaration! as TypeAlias;
              _ctx.typeAliases.putIfAbsent(
                libraryIndex,
                () => {},
              )['$name.$childName'] = alias;
              _ctx.typeAliasFiles[alias] = child.sourceLib;
              continue;
            }
            final cached = declarationTypes[child];
            if (cached == null) continue;
            res['$name.$childName'] = cached;
          }
          visibleTypesByIndex[libraryIndex] ??= {};
          visibleTypesByIndex[libraryIndex]!.addAll(res);
          continue;
        }
        visibleTypesByIndex[libraryIndex] ??= {};
        final declarationOrBridge = dop.declaration!;
        if (!declarationOrBridge.isBridge &&
            declarationOrBridge.declaration is TypeAlias &&
            declarationOrBridge.declaration is! ClassTypeAlias) {
          final alias = declarationOrBridge.declaration! as TypeAlias;
          _ctx.typeAliases.putIfAbsent(libraryIndex, () => {})[name] = alias;
          _ctx.typeAliasFiles[alias] = declarationOrBridge.sourceLib;
          continue;
        }
        final type = declarationTypes[declarationOrBridge];
        if (type == null) continue;
        visibleTypesByIndex[libraryIndex]![name] = type;
      }
    }

    _ctx.topLevelDeclarationsMap = _topLevelDeclarationsMap;
    _ctx.instanceDeclarationsMap = _instanceDeclarationsMap;
    _ctx.visibleDeclarations = visibleDeclarationsByIndex;
    _ctx.visibleTypes = visibleTypesByIndex;
    _ctx.visibleExtensions = {
      for (final lib in reachableLibraries)
        libraryIndexMap[lib]!: visibleExtensions[lib] ?? const [],
    };
    _ctx.extensions = [
      for (final lib in reachableLibraries) ...?visibleExtensions[lib],
    ];

    // Fold `with`-clause mixin members into each applying class's instance
    // map (own members win; a later mixin shadows an earlier one), and give a
    // class type alias an entry for each superclass constructor so `C.name`
    // calls bind against `S.name`'s parameter layout.
    for (final library in reachableLibraries) {
      final libraryIndex = libraryIndexMap[library]!;
      _ctx.library = libraryIndex;
      for (final dop in library.declarations) {
        final dec = dop.declaration;
        if (dec is! ClassDeclaration &&
            dec is! ClassTypeAlias &&
            dec is! EnumDeclaration) {
          continue;
        }
        final (superclass, mixins, _, _) = classLikeClauses(dec!);
        final clsName = declarationName(dec);
        final classMembers = _instanceDeclarationsMap[libraryIndex]![clsName];
        for (final mixinType in mixins.reversed) {
          // Only the mixin's member names matter here, so resolve the bare
          // name — generic arguments (e.g. `M<T>`) may reference type
          // parameters that don't resolve during the prepass.
          final prefix = mixinType.importPrefix;
          final mixinName = prefix == null
              ? mixinType.name.lexeme
              : '${prefix.name.lexeme}.${mixinType.name.lexeme}';
          final ref = _ctx.visibleTypes[libraryIndex]![mixinName];
          if (ref == null) {
            continue;
          }
          _instanceDeclarationsMap[ref.file]?[ref.name]?.forEach(
            (mName, member) => classMembers?.putIfAbsent(mName, () => member),
          );
        }
        if (dec is ClassTypeAlias && superclass != null) {
          final prefix = superclass.importPrefix;
          final superName = prefix == null
              ? superclass.name.lexeme
              : '${prefix.name.lexeme}.${superclass.name.lexeme}';
          final superRef = _ctx.visibleTypes[libraryIndex]![superName];
          if (superRef != null) {
            final superCtors = [
              for (final entry
                  in _topLevelDeclarationsMap[superRef.file]!.entries)
                if (entry.key.startsWith('${superRef.name}.') &&
                    entry.value.declaration is ConstructorDeclaration &&
                    (entry.value.declaration! as ConstructorDeclaration)
                            .factoryKeyword ==
                        null)
                  entry,
            ];
            for (final entry in superCtors) {
              final ctorName = entry.key.substring(superRef.name.length + 1);
              _topLevelDeclarationsMap[libraryIndex]!.putIfAbsent(
                '$clsName.$ctorName',
                () => entry.value,
              );
            }
          }
        }
      }
    }

    for (final library in reachableLibraries) {
      final libraryIndex = libraryIndexMap[library]!;
      for (final dec in library.declarations) {
        if (dec.isBridge) {
          final bridge = dec.bridge;
          if (bridge is BridgeClassDef) {
            _assignBridgeStaticFunctionIndicesForClass(bridge);
          } else if (bridge is BridgeEnumDef) {
            _assignBridgeGlobalValueIndicesForEnum(bridge);
          } else if (bridge is BridgeFunctionDeclaration) {
            _assignBridgeStaticFunctionIndicesForFunction(libraryIndex, bridge);
          }
        }
      }
    }

    _ctx.topLevelGlobalIndices = _topLevelGlobalIndices;

    // Index superinterfaces and declared members for direct-call decisions.
    void addAncestor(String selfKey, TypeRef ancestorType) {
      final ancestorKey = '${ancestorType.file}:${ancestorType.name}';
      (_ctx.subclassEdges[selfKey] ??= []).add(ancestorKey);
      // A mixin contributes members to the applying class even when they are
      // not written in its body.
      final ancestor = _ctx
          .topLevelDeclarationsMap[ancestorType.file]?[ancestorType.name]
          ?.declaration;
      final members = _ctx.declaredInstanceMembers[selfKey];
      if (ancestor is MixinDeclaration && members != null) {
        for (final m in ancestor.body.members) {
          if (m is MethodDeclaration && !m.isStatic) {
            members.add(
              _ctx.instanceMethodKey(m.name.lexeme, positionalArityOf(m)),
            );
          } else if (m is FieldDeclaration && !m.isStatic) {
            for (final v in m.fields.variables) {
              members.add(_ctx.memberNameKey(v.name.lexeme));
            }
          }
        }
      }
    }

    TypeRef? bridgeAncestor(BridgeTypeRef reference) {
      final cacheId = reference.cacheId;
      if (cacheId != null) return _ctx.runtimeTypes.list[cacheId];
      final spec = reference.spec;
      if (spec == null) return null;
      final library = _ctx.libraryMap[spec.library];
      return library == null ? null : _ctx.visibleTypes[library]?[spec.name];
    }

    final sourceAnchoredTypes = <String>{};
    final bridgeEdges = <(String, TypeRef)>[];
    _topLevelDeclarationsMap.forEach((libraryIndex, declarations) {
      _ctx.library = libraryIndex;
      for (final tlDeclaration in declarations.values) {
        if (tlDeclaration.bridge case BridgeClassDef bridge) {
          final selfType = TypeRef.fromBridgeTypeRef(_ctx, bridge.type.type);
          final selfKey = '${selfType.file}:${selfType.name}';
          _ctx.declaredInstanceMembers[selfKey] = {
            for (final method in bridge.methods.entries)
              if (!method.value.isStatic)
                _ctx.instanceMethodKey(
                  method.key,
                  method.value.functionDescriptor.params.length,
                ),
            for (final getter in bridge.getters.entries)
              if (!getter.value.isStatic) _ctx.memberNameKey(getter.key),
            for (final setter in bridge.setters.entries)
              if (!setter.value.isStatic) _ctx.memberNameKey(setter.key),
            for (final field in bridge.fields.entries)
              if (!field.value.isStatic) _ctx.memberNameKey(field.key),
          };
          for (final parent in [
            ?bridge.type.$extends,
            ...bridge.type.$implements,
            ...bridge.type.$with,
          ]) {
            final ancestor = bridgeAncestor(parent);
            if (ancestor != null) bridgeEdges.add((selfKey, ancestor));
          }
          continue;
        }
        if (tlDeclaration.isBridge) continue;
        final declaration = tlDeclaration.declaration;
        final (name, typeParameters) = switch (declaration) {
          ClassDeclaration(:final namePart) => (
            namePart.typeName.lexeme,
            namePart.typeParameters,
          ),
          MixinDeclaration(:final name, :final typeParameters) => (
            name.lexeme,
            typeParameters,
          ),
          EnumDeclaration(:final namePart) => (
            namePart.typeName.lexeme,
            namePart.typeParameters,
          ),
          ClassTypeAlias(:final name, :final typeParameters) => (
            name.lexeme,
            typeParameters,
          ),
          _ => ('', null),
        };
        final ownParams = classTypeParameterRefs(
          _ctx,
          libraryIndex,
          name,
          typeParameters,
        );
        // Member names the class declares, plus its direct superinterface
        // edges — used to decide whether `this.m()` can devirtualize.
        if (declaration is ClassDeclaration ||
            declaration is MixinDeclaration ||
            declaration is EnumDeclaration) {
          final members =
              (declaration as dynamic).body.members as List<ClassMember>;
          _ctx.declaredInstanceMembers['$libraryIndex:$name'] = {
            for (final m in members)
              if (m is MethodDeclaration && !m.isStatic)
                _ctx.instanceMethodKey(m.name.lexeme, positionalArityOf(m))
              else if (m is FieldDeclaration && !m.isStatic)
                for (final v in m.fields.variables)
                  _ctx.memberNameKey(v.name.lexeme),
          };
        }
        final selfKey = '$libraryIndex:$name';
        if (name.isNotEmpty) sourceAnchoredTypes.add(selfKey);
        for (final namedType in superinterfacesOf(declaration)) {
          TypeRef? resolved;
          try {
            resolved = TypeRef.fromAnnotation(
              _ctx,
              libraryIndex,
              namedType,
              typeParameters: ownParams,
            );
          } on CompileError {
            // Unresolvable clause types (e.g. mixins that aren't registered
            // as types yet) — leave the class eligible for devirtualization;
            // the missing name would fail compilation anyway elsewhere.
            continue;
          }
          addAncestor(selfKey, resolved);
        }
      }
    });
    // Only bridge chains descending from source declarations affect source
    // direct-call proofs. Indexing every SDK bridge under Object would also
    // turn its built-in runtimeType getter into a virtual host bridge call.
    var pending = bridgeEdges;
    while (pending.isNotEmpty) {
      final remaining = <(String, TypeRef)>[];
      var changed = false;
      for (final (selfKey, ancestor) in pending) {
        final ancestorKey = '${ancestor.file}:${ancestor.name}';
        if (!sourceAnchoredTypes.contains(ancestorKey)) {
          remaining.add((selfKey, ancestor));
          continue;
        }
        addAncestor(selfKey, ancestor);
        changed |= sourceAnchoredTypes.add(selfKey);
      }
      if (!changed) break;
      pending = remaining;
    }

    _finishPhase('frontend library and type resolution');
    try {
      /// Compile statics first so we can infer their type
      _topLevelDeclarationsMap.forEach((key, value) {
        final visibleInLibrary = visibleDeclarationsByIndex[key];
        if (visibleInLibrary == null) {
          return;
        }
        value.forEach((name, tlDeclaration) {
          if (tlDeclaration.isBridge || !visibleInLibrary.containsKey(name)) {
            return;
          }
          final declaration = tlDeclaration.declaration!;
          _ctx.library = key;
          if (declaration is VariableDeclaration &&
              declaration.parent!.parent is TopLevelVariableDeclaration) {
            compileDeclaration(declaration, _ctx);
          } else if (declaration is ClassDeclaration) {
            _ctx.currentClass = declaration;
            for (final d
                in declaration.body.members.whereType<FieldDeclaration>().where(
                  (e) => e.isStatic,
                )) {
              compileFieldDeclaration(-1, d, _ctx, declaration);
            }
            _ctx.currentClass = null;
          } else if (declaration is MixinDeclaration) {
            _ctx.currentClass = declaration;
            for (final d
                in declaration.body.members.whereType<FieldDeclaration>().where(
                  (e) => e.isStatic,
                )) {
              compileFieldDeclaration(-1, d, _ctx, declaration);
            }
            _ctx.currentClass = null;
          } else if (declaration is EnumDeclaration) {
            _ctx.currentClass = declaration;
            for (final d
                in declaration.body.members.whereType<FieldDeclaration>().where(
                  (e) => e.isStatic,
                )) {
              compileFieldDeclaration(-1, d, _ctx, declaration);
            }
            _ctx.currentClass = null;
          }
        });
      });

      /// Compile the rest of the declarations
      _topLevelDeclarationsMap.forEach((key, value) {
        _ctx.topLevelDeclarationPositions[key] = {};
        _ctx.instanceDeclarationPositions[key] = {};
        _ctx.instanceGetterIndices[key] = {};
        final visibleInLibrary = visibleDeclarationsByIndex[key];
        if (visibleInLibrary == null) {
          return;
        }
        value.forEach((name, tlDeclaration) {
          if (tlDeclaration.isBridge || !visibleInLibrary.containsKey(name)) {
            return;
          }
          final declaration = tlDeclaration.declaration!;
          if (declaration is ConstructorDeclaration ||
              declaration is MethodDeclaration ||
              declaration is VariableDeclaration) {
            return;
          }
          _ctx.library = key;
          compileDeclaration(declaration, _ctx);

          _ctx.finishMethod();
        });
      });

      /// Compile extension members. They keep instance-parameter layout
      /// (arg_0 is the receiver) but register under `E.member` keys so call
      /// sites emit static calls with the receiver as the first argument.
      for (final ext in _ctx.extensions) {
        _ctx.library = ext.library;
        for (final member in ext.members) {
          if (member is FieldDeclaration) {
            if (!member.isStatic) continue;
            _ctx.currentExtension = ext.declaration;
            compileFieldDeclaration(-1, member, _ctx, ext.declaration);
            _ctx.currentExtension = null;
            _ctx.finishMethod();
            continue;
          }
          if (member is! MethodDeclaration) continue;
          // An implicit extension invocation `value(...)` never names `call`
          // in the AST, but still needs its extension implementation.
          if (!_isReferencedExtensionMember(member, referencedNames)) {
            continue;
          }
          compileMethodDeclaration(
            member,
            _ctx,
            ext.declaration,
            extensionName: ext.name,
          );
          _ctx.finishMethod();
        }
      }
    } on CompileError catch (e, stk) {
      Error.throwWithStackTrace(e.copyWithContext(_ctx), stk);
    }

    _ctx.finishMethod();

    _finishPhase('frontend declaration compilation');
    for (final entry in _ctx.functionGraphs.entries) {
      final graph = entry.value;
      graph.removeUnreachableBlocks();
      validateFrontendGraph(graph);
    }
    if (enableLeafInlining) inlineLeafCalls(_ctx);
    _finishPhase('graph cleanup and inlining');
    // Weak escape analysis follows inlined and escaped callees beyond the
    // ordinary backend walk. Keep its complete graph set; otherwise prepare
    // SSA only when that walk discovers a reachable function.
    if (_ctx.hasWeakTearOffReferences) {
      for (final id in _ctx.functionGraphs.keys) {
        prepareFunctionSSA(_ctx, id);
      }
    }

    // Optimization and lowering are separate stages. Keep the typed graphs
    // available for inspection while the register VM backend is being built.

    for (final library in reachableLibraries) {
      for (final dec in library.declarations) {
        if (dec.isBridge) {
          final bridge = dec.bridge;
          if (bridge is BridgeClassDef && bridge.bridge) {
            _reassignBridgeStaticFunctionIndicesForClass(bridge);
          }
        }
      }
    }

    _finishPhase('SSA construction');
    final result = emit();
    _finishPhase('program metadata');
    _phaseWatch = null;
    return result;
  }

  Program _emitProgram() {
    final typeIds = <int, Map<String, int>>{};

    for (final t in _ctx.runtimeTypes.indexMap.entries) {
      final type = t.key;
      typeIds.putIfAbsent(type.library, () => {})[type.name] = t.value;
    }
    final backend = TypedBackend(
      _ctx,
      onPhase: onPhase == null ? null : _finishPhase,
    );
    final typed = backend.compileEntrypoints([
      for (final library in _entrypointLibraries)
        for (final name in {
          ...?_ctx
              .topLevelDeclarationPositions[_ctx.libraryMap[library]]
              ?.keys,
          for (final entry
              in (_ctx.exportedDeclarationLibraries[_ctx.libraryMap[library]] ??
                      const <String, int>{})
                  .entries)
            if (_ctx.topLevelDeclarationPositions[entry.value]?.containsKey(
                  entry.key,
                ) ??
                false)
              entry.key,
        })
          if ((entrypointFunctions.entries
                      .firstWhereOrNull((entry) => library.endsWith(entry.key))
                      ?.value
                      .contains(name) ??
                  true) &&
              !(_ctx.extensionMemberFunctions[_ctx.libraryMap[library]]
                      ?.contains(name) ??
                  false))
            (library, name),
    ]);
    _finishPhase('bytecode assembly');
    // Backend metadata can introduce instantiated parameter and collection
    // types. Build both tables in an index loop: resolving one descriptor can
    // discover its type arguments or supertypes and append more descriptors.
    _ctx.runtimeTypes.typeSets.clear();
    _ctx.runtimeTypes.descriptors.clear();
    // Instantiated supertypes are emitted only up to a bound scaling with
    // each root type's instantiated hierarchy — a divergent interface
    // (`F<T> implements Future<F<F<T>>>`) would otherwise expand the table
    // forever. Supertypes deeper than the bound contribute only their
    // nominal index.
    var maxEmittedArgDepth = 0;
    for (final type in _ctx.runtimeTypes.list) {
      final depth = _ctx.typeSystem.supertypeArgumentDepth(type);
      if (depth > maxEmittedArgDepth) maxEmittedArgDepth = depth;
    }
    for (var i = 0; i < _ctx.runtimeTypes.list.length; i++) {
      final type = _ctx.runtimeTypes.list[i];
      _ctx.runtimeTypes.typeSets.add(
        _ctx.typeSystem.supertypeIds(
          type,
          maxEmittedArgDepth: maxEmittedArgDepth,
        ),
      );
      _ctx.runtimeTypes.descriptors.add(_ctx.runtimeTypes.descriptorOf(type));
    }
    int relocate(int id) =>
        backend.functionIndices[id] ??
        (throw StateError('No bytecode for function $id'));
    return Program(
      typeIds,
      _ctx.runtimeTypes.typeSets,
      typed,
      _ctx.libraryMap,
      _ctx.bridgeStaticFunctionIndices,
      _ctx.constantPool.pool,
      _ctx.enumValueIndices,
      {
        for (final entry in _ctx.runtimeOverrideMap.entries)
          if (backend.functionIndices.containsKey(entry.value.offset))
            entry.key: OverrideSpec(
              relocate(entry.value.offset),
              entry.value.versionConstraint,
            ),
      },
      typeDescriptors: _ctx.runtimeTypes.descriptors,
      typeVariances: {
        for (final entry in _ctx.runtimeTypes.indexMap.entries)
          if (entry.key.typeParameters.any(
            (parameter) =>
                parameter.variance != TypeParameterVariance.covariant,
          ))
            entry.value: [
              for (final parameter in entry.key.typeParameters)
                parameter.variance,
            ],
      },
    );
  }

  /// For testing purposes. Compile code, write it to a byte stream, load it,
  /// and run it.
  Runtime compileWriteAndLoad(Map<String, Map<String, String>> packages) {
    final program = compile(packages);

    final ob = program.write();

    return Runtime(ob.buffer);
  }

  /// Registers [name] in the library's top-level declaration map, failing on
  /// duplicate definitions.
  void _declareTopLevel(
    int libraryIndex,
    String name,
    DeclarationOrBridge value,
    AstNode source,
  ) {
    final map = _topLevelDeclarationsMap[libraryIndex]!;
    if (map.containsKey(name)) {
      throw CompileError(
        'Cannot define "$name" twice in the same library',
        source,
        libraryIndex,
      );
    }
    map[name] = value;
  }

  /// Declares a top-level binding and allocates it a global slot.
  void _declareGlobal(
    int libraryIndex,
    String name,
    DeclarationOrBridge value,
    AstNode source,
  ) {
    _declareTopLevel(libraryIndex, name, value, source);
    _topLevelGlobalIndices.putIfAbsent(libraryIndex, () => {})[name] =
        _ctx.globalIndex++;
    _ctx.topLevelVariableInferredTypes.putIfAbsent(libraryIndex, () => {});
  }

  void _populateLookupTablesForDeclaration(
    int libraryIndex,
    DeclarationOrBridge declarationOrBridge,
    Map<String, DeclarationOrPrefix> visibleDeclarations,
  ) {
    _topLevelDeclarationsMap.putIfAbsent(libraryIndex, () => {});
    _instanceDeclarationsMap.putIfAbsent(libraryIndex, () => {});

    if (declarationOrBridge.isBridge) {
      final bridge = declarationOrBridge.bridge!;
      if (bridge is BridgeClassDef) {
        final spec = bridge.type.type.spec!;
        _topLevelDeclarationsMap[libraryIndex]![spec.name] =
            DeclarationOrBridge(libraryIndex, bridge: bridge);
        for (final constructor in bridge.constructors.entries) {
          _topLevelDeclarationsMap[libraryIndex]!['${spec.name}.${constructor.key}'] =
              DeclarationOrBridge(libraryIndex, bridge: constructor.value);
        }
        for (final method in bridge.methods.entries) {
          if (method.value.isStatic) {
            _topLevelDeclarationsMap[libraryIndex]!['${spec.name}.${method.key}'] =
                DeclarationOrBridge(libraryIndex, bridge: method.value);
          }
        }
      } else if (bridge is BridgeEnumDef) {
        final spec = bridge.type.spec!;
        _topLevelDeclarationsMap[libraryIndex]![spec.name] =
            DeclarationOrBridge(libraryIndex, bridge: bridge);
      } else if (bridge is BridgeFunctionDeclaration) {
        _topLevelDeclarationsMap[libraryIndex]![bridge.name] =
            DeclarationOrBridge(libraryIndex, bridge: bridge);
      }
      return;
    }

    var declaration = declarationOrBridge.declaration!;
    if (declaration is ClassDeclaration || declaration is EnumDeclaration) {
      declaration = lowerPrimaryConstructor(declaration);
      declarationOrBridge.declaration = declaration;
    }
    if (declaration is ClassDeclaration) {
      declaration = lowerValueClass(declaration, visibleDeclarations);
      declarationOrBridge.declaration = declaration;
    }

    // Extensions declare no top-level name binding themselves; their
    // `E.member` namespace keys are registered from `visibleExtensions` in
    // the caller (they survive tree-shaking of the declaration list).
    if (declaration is ExtensionDeclaration) {
      return;
    }

    if (declaration is TopLevelVariableDeclaration) {
      for (final variable in declaration.variables.variables) {
        _declareGlobal(
          libraryIndex,
          variable.name.lexeme,
          DeclarationOrBridge(libraryIndex, declaration: variable),
          variable,
        );
      }
      return;
    }

    // Top-level accessors use the `*g`/`*s` suffix (same keying as class
    // members) so a getter and setter of the same name don't collide.
    final name = switch (declaration) {
      FunctionDeclaration d when d.isGetter => MemberName.getter(
        declarationName(d),
      ).key,
      FunctionDeclaration d when d.isSetter => MemberName.setter(
        declarationName(d),
      ).key,
      _ => declarationName(declaration),
    };
    _declareTopLevel(
      libraryIndex,
      name,
      DeclarationOrBridge(libraryIndex, declaration: declaration),
      declaration,
    );

    final members = switch (declaration) {
      ClassDeclaration d => d.body.members,
      EnumDeclaration d => d.body.members,
      MixinDeclaration d => d.body.members,
      ExtensionTypeDeclaration d => d.body.members,
      _ => null,
    };
    if (declaration is ClassTypeAlias) {
      // No own members, but the mixin fold pass writes into this map.
      _instanceDeclarationsMap[libraryIndex]![name] = {};
    }
    if (members == null) return;

    _instanceDeclarationsMap[libraryIndex]![name] = {};
    final instanceDeclarations = _instanceDeclarationsMap[libraryIndex]![name]!;

    if (declaration is EnumDeclaration) {
      _ctx.enumValueIndices.putIfAbsent(libraryIndex, () => {})[name] = {};
      for (final constant in declaration.body.constants) {
        final cname = '$name.${constant.name.lexeme}';
        _declareGlobal(
          libraryIndex,
          cname,
          DeclarationOrBridge(libraryIndex, declaration: constant),
          constant,
        );
        _ctx.enumValueIndices[libraryIndex]![name]![constant.name.lexeme] =
            _topLevelGlobalIndices[libraryIndex]![cname]!;
      }
    }

    for (final member in members) {
      if (member is MethodDeclaration) {
        final memberName = member.isStatic
            ? MemberName(
                member.name.lexeme,
                member.isGetter
                    ? MemberKind.getter
                    : member.isSetter
                    ? MemberKind.setter
                    : MemberKind.method,
              )
            : member.isGetter
            ? MemberName.getter(member.name.lexeme)
            : member.isSetter
            ? MemberName.setter(member.name.lexeme)
            : MemberName.method(member.name.lexeme, positionalArityOf(member));
        if (member.isStatic) {
          _topLevelDeclarationsMap[libraryIndex]!['$name.${memberName.key}'] =
              DeclarationOrBridge(libraryIndex, declaration: member);
        } else {
          instanceDeclarations[memberName.key] = member;
        }
      } else if (member is FieldDeclaration) {
        for (final field in member.fields.variables) {
          if (member.isStatic) {
            _declareGlobal(
              libraryIndex,
              '$name.${field.name.lexeme}',
              DeclarationOrBridge(libraryIndex, declaration: field),
              field,
            );
          } else {
            instanceDeclarations[field.name.lexeme] = field;
          }
        }
      } else if (member is ConstructorDeclaration) {
        final mName = ctorNameOf(member.name?.lexeme);
        _topLevelDeclarationsMap[libraryIndex]!['$name.$mName'] =
            DeclarationOrBridge(libraryIndex, declaration: member);
      } else if (member is PrimaryConstructorBody &&
          declaration is ExtensionTypeDeclaration) {
        // The representation constructor compiles this body separately.
      } else {
        throw CompileError(
          'Not a NamedCompilationUnitMember',
          member,
          libraryIndex,
        );
      }
    }
  }

  TypeRef? _cacheTypeRef(
    int libraryIndex,
    DeclarationOrBridge declarationOrBridge,
  ) {
    if (declarationOrBridge.isBridge) {
      final bridge = declarationOrBridge.bridge;
      if (bridge is! BridgeClassDef && bridge is! BridgeEnumDef) {
        return null;
      }
      final type = bridge is BridgeClassDef
          ? bridge.type.type
          : (bridge as BridgeEnumDef).type;
      if (type.cacheId != null) {
        return TypeRef.fromBridgeTypeRef(_ctx, type);
      }
      final spec = type.spec!;
      // `types.find` may have already materialized the decl for member
      // lookup — keep one canonical decl per (library, name).
      final decl =
          _ctx.types.find(libraryIndex, spec.name) ??
          BridgeTypeDecl(
            _ctx,
            libraryIndex,
            _ctx.libraryUri(libraryIndex),
            spec.name,
            classDef: bridge is BridgeClassDef ? bridge : null,
            enumDef: bridge is BridgeEnumDef ? bridge : null,
          );
      _ctx.types.register(decl);
      return _registerTypeRef(libraryIndex, spec.name, decl);
    } else {
      final declaration = declarationOrBridge.declaration!;
      if (declaration is! ClassDeclaration &&
          declaration is! EnumDeclaration &&
          declaration is! MixinDeclaration &&
          declaration is! ClassTypeAlias &&
          declaration is! ExtensionTypeDeclaration) {
        return null;
      }
      final name = declarationName(declaration);
      final decl =
          _ctx.types.find(libraryIndex, name) ??
          SourceTypeDecl(
            _ctx,
            libraryIndex,
            _ctx.libraryUri(libraryIndex),
            name,
            declaration,
          );
      _ctx.types.register(decl);
      if (declaration is ExtensionTypeDeclaration) {
        return InterfaceTypeRef(decl);
      }
      return _registerTypeRef(libraryIndex, name, decl);
    }
  }

  /// Registers [decl]'s canonical use-site [TypeRef] in the runtime type
  /// tables — the same three writes the old `TypeRef.cache` performed, in
  /// the same order.
  TypeRef _registerTypeRef(int libraryIndex, String name, TypeDecl decl) {
    final type = InterfaceTypeRef(decl);
    _ctx.runtimeTypes.indexMap[decl] = _ctx.runtimeTypes.names.length;
    _ctx.runtimeTypes.descriptorIds[type] = _ctx.runtimeTypes.names.length;
    _ctx.runtimeTypes.list.add(type);
    _ctx.runtimeTypes.names.add(name);
    return type;
  }

  /// Allocates a bridge static function index to a member key of the form
  /// `ClassName.member` (with `*g`/`*s` suffixes for accessors).
  void _assignBridgeIndex(int library, String key) {
    _ctx.bridgeStaticFunctionIndices.putIfAbsent(library, () => {})[key] =
        _bridgeStaticFunctionIdx++;
  }

  void _assignBridgeStaticFunctionIndicesForClass(BridgeClassDef classDef) {
    final type = TypeRef.fromBridgeTypeRef(_ctx, classDef.type.type);
    final lib = type.file;
    classDef.constructors.forEach(
      (name, _) => _assignBridgeIndex(lib, '${type.name}.$name'),
    );
    classDef.methods.forEach((name, method) {
      if (method.isStatic) _assignBridgeIndex(lib, '${type.name}.$name');
    });
    classDef.getters.forEach((name, getter) {
      if (getter.isStatic) {
        _assignBridgeIndex(lib, '${type.name}.${MemberName.getter(name).key}');
      }
    });
    classDef.setters.forEach((name, setter) {
      if (setter.isStatic) {
        _assignBridgeIndex(lib, '${type.name}.${MemberName.setter(name).key}');
      }
    });
    classDef.fields.forEach((name, field) {
      if (field.isStatic) {
        _assignBridgeIndex(lib, '${type.name}.${MemberName.getter(name).key}');
        _assignBridgeIndex(lib, '${type.name}.${MemberName.setter(name).key}');
      }
    });
  }

  void _reassignBridgeStaticFunctionIndicesForClass(BridgeClassDef classDef) {
    final type = TypeRef.fromBridgeTypeRef(_ctx, classDef.type.type);
    final lib = type.file;

    classDef.constructors.forEach((name, constructor) {
      final idc = _ctx.bridgeStaticFunctionIndices[lib]!;
      final id = '${type.name}.$name';
      final prev = classDef.wrap ? idc[id]! : idc.remove(id)!;
      _ctx.bridgeStaticFunctionIndices[lib]!['#${type.name}.$name'] = prev;
    });
  }

  void _assignBridgeGlobalValueIndicesForEnum(BridgeEnumDef enumDef) {
    final type = TypeRef.fromBridgeTypeRef(_ctx, enumDef.type);
    _ctx.enumValueIndices.putIfAbsent(type.file, () => {})[type.name] = {
      for (final value in enumDef.values) value: _ctx.globalIndex++,
    };
  }

  void _assignBridgeStaticFunctionIndicesForFunction(
    int libraryIndex,
    BridgeFunctionDeclaration functionDef,
  ) {
    _ctx.bridgeStaticFunctionIndices.putIfAbsent(
      libraryIndex,
      () => {},
    )[functionDef.name] = _bridgeStaticFunctionIdx++;
  }

  @override
  void addExportedLibraryMapping(String libraryUri, String exportUri) {
    // does nothing in compiler context
  }
}

List<Library> _buildLibraries(Iterable<DartCompilationUnit> units) {
  /// Self-incrementing ID generator, each [DartCompilationUnit] has a unique
  /// integer ID that identifies it. These IDs are local to this function, since
  /// they are only used to build the [Library]s which will be later associated
  /// with their own IDs.
  var i = 0;

  /// ID to [DartCompilationUnit] mapping
  final compilationUnitMap = <int, DartCompilationUnit>{};

  /// URI to ID mapping
  final uriMap = <String, int>{};

  /// Library name to ID mapping
  final libraryIdMap = <String, List<int>>{};

  for (final unit in units) {
    /// Establish a mapping relationship
    compilationUnitMap[i] = unit;
    uriMap[unit.uri.toString()] = i;
    if (unit.library != null && unit.library!.name != null) {
      /// Library instruction for source files that start with "library *****"
      (libraryIdMap[unit.library!.name!.toString()] ??= []).add(i);
    }
    i++;
  }

  /// CompilationUnit graph structure
  final cuGraph = CompilationUnitGraph(
    compilationUnitMap,
    uriMap,
    libraryIdMap,
  );

  // Calculate strong link components using the Dijkstra path-based strong
  // component algorithm.
  // Accounting for `library` directives and `part` / `part of` relationships,
  // the algorithm will group source files into libraries.
  // Return type is List<List<int>> where each inner list is a list of source
  // file IDs that should be joined into a single library
  final libGroups = computeStrongComponents(cuGraph);

  final libraries = <Library>[];
  for (final group in libGroups) {
    final primaryId = group.length == 1
        ? group[0]
        : group.firstWhere((e) => compilationUnitMap[e]!.partOf == null);
    final primary = compilationUnitMap[primaryId]!;
    final library = Library(
      primary.uri,
      library: primary.library?.name?.toString(),
      imports: primary.imports,
      exports: primary.exports,
      declarations: group
          .map((e) => compilationUnitMap[e]!)
          .fold(
            [],
            (pv, element) => pv
              ..addAll(
                element.declarations.map(
                  (d) => DeclarationOrBridge(-1, declaration: d),
                ),
              ),
          ),
    );
    libraries.add(library);
  }

  return libraries;
}

/// Analyze the import and export relationships of the library, and return a
/// mapping of library to its visible declarations.
/// The visible declarations of a library are the declarations of the library
/// itself, as well as the declarations of the libraries it imports, including
/// declarations exported by another imported library. A graph is used to
/// resolve long export chains.
(
  Map<Library, Map<String, DeclarationOrPrefix>>,
  Map<Library, List<EvalExtension>>,
)
_resolveImportsAndExports(
  Iterable<Library> libraries,
  Map<Library, Map<String, Set<String>>> usedIdentifiers,
  Map<Library, Map<String, Set<String>>> memberReferences,
  Set<Uri> entrypoints,
  Map<Library, int> libraryIds,
  Set<String> referencedNames,
  CompilerContext ctx,
  int Function() allocateBridgeIndex,
) {
  /// URI-Library mapping
  final uriMap = {for (final l in libraries) l.uri: l};

  /// A directed graph based on library exports, allowing the resolution of
  /// export chains.
  /// See test/lib_composition_test.dart "Export chains" for an example of how
  /// this is used.
  final exportGraph = DirectedGraph<Uri>({
    // Pass in a Map representing edges in the graph.
    // Each edge represents a library, with the key being the library's URI
    // and the value being a set of its exports.
    for (final l in libraries)
      l.uri: {
        for (final export in l.exports)
          l.uri.resolve(selectedDirectiveUri(export)),
      },
  });

  final crawler = CachedFastCrawler(exportGraph.edges);

  final result = <Library, Map<String, DeclarationOrPrefix>>{};
  final visibleExtensions = <Library, List<EvalExtension>>{};
  var extCounter = 0;
  final extensionsByLib = <Library, List<EvalExtension>>{};
  List<EvalExtension> extensionsOf(Library lib) => extensionsByLib.putIfAbsent(
    lib,
    () => [
      for (final d in lib.declarations)
        if (!d.isBridge && d.declaration is ExtensionDeclaration)
          EvalExtension(
            libraryIds[lib]!,
            d.declaration as ExtensionDeclaration,
            (d.declaration as ExtensionDeclaration).name?.lexeme ??
                '#ext${extCounter++}',
          ),
    ],
  );
  final usedDeclarationsForLibrary = <int, Set<String>>{};
  final libraryById = {for (final l in libraries) libraryIds[l]!: l};

  final worklist = <Library>[];
  final importMap = <Library, List<_Import>>{};
  // An unsupported SDK dependency in a wholly tree-shaken library needs no
  // runtime binding. Defer its diagnostic until declaration reachability is
  // known; retained libraries must still resolve every SDK dependency.
  final unresolvedSdkImports = <Library, Set<Uri>>{};
  // Expansion creates wrappers for static members and top-level variables.
  // Reuse them while declarations are unchanged during import resolution.
  final expandedDeclarationsByLib =
      <Library, List<(String, DeclarationOrBridge)>>{};
  List<(String, DeclarationOrBridge)> expandedDeclarationsOf(Library lib) =>
      expandedDeclarationsByLib.putIfAbsent(
        lib,
        () => DeclarationOrBridge.expand(lib.declarations).toList(),
      );

  // Traversing libraries
  for (final l in libraries) {
    // All visible declarations under this Library
    final visibleDeclarationsLib = <String, DeclarationOrPrefix>{
      for (final d in expandedDeclarationsOf(l))
        // Key: the expanded name of the declaration (see [_expandDeclarations])
        // Value: DeclarationOrPrefix (declaration content, and store the ID
        // of the containing library)
        d.$1: DeclarationOrPrefix(
          declaration: d.$2..sourceLib = libraryIds[l]!,
        ),
    };
    // Names declared in the library itself — a same-named import does not
    // overwrite them (top-level declarations shadow imported names).
    final ownDeclarationNames = visibleDeclarationsLib.keys.toSet();

    final dartCoreUri = Uri.parse('dart:core');
    final isDartCore = l.uri == dartCoreUri;

    final isEntrypoint = entrypoints.contains(l.uri);
    final ids = isEntrypoint
        ? usedIdentifiers[l]?.values.expand((e) => e).toSet()
        : null;

    final imports = [
      ...l.imports
          .map((e) => _Import.resolve(e, l.uri, e.prefix?.name, e.combinators))
          .whereNot(
            (import) =>
                import.uri.toString().startsWith('package:eval_annotation'),
          ),
      if (!isDartCore) _Import(dartCoreUri, null),
    ];

    importMap[l] = imports;
    for (final ext in extensionsOf(l)) {
      final list = visibleExtensions[l] ??= [];
      if (!list.contains(ext)) list.add(ext);
    }

    /// Iterate over the library's imports including the implicit import of
    /// dart:core.
    for (final import in imports) {
      /// Use the export graph to find all declarations that become visible
      /// through this import.
      /// directed_graph returns a tree structure with import.uri as the root
      /// and exported libraries as leaves.
      final tree = crawler.tree(import.uri);

      /// Flatten and deduplicate the tree to get a list of all libraries that
      /// are visible through this import.
      final importedLibs = <Library>{};
      for (final uri in [...tree.map((e) => e.last), import.uri]) {
        final library = uriMap[uri];
        if (library != null) {
          importedLibs.add(library);
        } else if (uri.scheme == 'dart') {
          (unresolvedSdkImports[l] ??= {}).add(uri);
        } else {
          throw CompileError(
            "Cannot find import '$uri' (while parsing '${l.uri}')",
          );
        }
      }

      /// Get all the [ExportDirective]s of the imported library tree. While
      /// we've already found all of the libraries that are visible through
      /// this import, we still need access to the raw [ExportDirective]s to
      /// identify which declarations are visible (since some exports may use
      /// `show` or `hide`).
      final exportsPerUri = <Uri, List<ExportDirective>>{};
      for (final lib in importedLibs) {
        for (final export in lib.exports) {
          final uri = lib.uri.resolve(selectedDirectiveUri(export));
          final uriList = exportsPerUri[uri];
          if (uriList != null) {
            uriList.add(export);
          } else {
            exportsPerUri[uri] = [export];
          }
        }
      }

      final visibleDeclarations = <(String, DeclarationOrBridge)>{};

      for (final lib in importedLibs) {
        final libId = libraryIds[lib]!;
        final importedDeclarations = expandedDeclarationsOf(lib)
            .where(
              (element) =>
                  _combinatorListAccepts(import.combinators, element.$1, true),
            )
            .toList();

        final result = <(String, DeclarationOrBridge)>{};

        for (final declaration in importedDeclarations) {
          if (lib.uri == import.uri) {
            result.add(declaration..$2.sourceLib = libId);
          }
          final exports = exportsPerUri[lib.uri] ?? <ExportDirective>[];
          for (final export in exports) {
            final combinators = export.combinators;
            if (_combinatorListAccepts(combinators, declaration.$1, false)) {
              result.add(declaration..$2.sourceLib = libId);
            }
          }
          // Accessor keys (`x*g`/`x*s`) match a body referencing the base
          // name `x` — both accessor directions keep each other alive.
          final declName = declaration.$1;
          final baseName = (declName.endsWith('*g') || declName.endsWith('*s'))
              ? declName.substring(0, declName.length - 2)
              : declName;
          if (isEntrypoint && ids!.contains(baseName)) {
            usedDeclarationsForLibrary[libId] ??= {'main'};
            usedDeclarationsForLibrary[libId]!.add(declaration.$1);
            if (!worklist.contains(lib)) {
              worklist.add(lib);
            }
          }
        }

        visibleDeclarations.addAll(result);
        for (final ext in extensionsOf(lib)) {
          // Import combinators apply to extensions too — an unnamed
          // extension's synthetic '#extN' name never matches a
          // show/hide entry, matching the spec (unnamed extensions
          // cannot be hidden and are excluded by `show`).
          if (!_combinatorListAccepts(import.combinators, ext.name, true)) {
            continue;
          }
          final list = visibleExtensions[l] ??= [];
          if (!list.contains(ext)) list.add(ext);
        }
      }

      if (import.prefix != null) {
        // Multiple imports may share one prefix (`import a as p; import b as
        // p;`) — merge their members instead of overwriting.
        final dop = visibleDeclarationsLib[import.prefix!] ??=
            DeclarationOrPrefix(children: {});
        (dop.children ??= {}).addAll({
          for (final d in visibleDeclarations) d.$1: d.$2,
        });
        if (import.deferred) {
          (ctx.deferredPrefixes[libraryIds[l]!] ??= {}).add(import.prefix!);
          // The prefix's implicit `loadLibrary` member is served by a fixed
          // dart:core bridge returning a `() -> Future<Null>` closure.
          ctx.bridgeStaticFunctionIndices.putIfAbsent(
              libraryIds[uriMap[dartCoreUri]!]!,
              () => {},
            )
            ..putIfAbsent('deferred_loadLibrary', allocateBridgeIndex)
            ..putIfAbsent('deferred_checkLoaded', allocateBridgeIndex);
        }
      } else {
        for (final d in visibleDeclarations) {
          // Local declarations shadow imported names, and the implicit
          // dart:core import (processed last) yields to explicit imports.
          if (visibleDeclarationsLib.containsKey(d.$1) &&
              (ownDeclarationNames.contains(d.$1) ||
                  import.uri == dartCoreUri)) {
            continue;
          }
          visibleDeclarationsLib[d.$1] = DeclarationOrPrefix(declaration: d.$2);
        }
      }
    }

    if (isEntrypoint && l.exports.isNotEmpty) {
      final exportedLibs = <String, int>{};
      final ambiguous = <String>{};
      bool exportCombinatorsAccept(
        NodeList<Combinator> combinators,
        String name,
      ) {
        if (name.startsWith('_')) return false;
        for (final combinator in combinators) {
          if (combinator is ShowCombinator) {
            if (!combinator.shownNames.any((n) => n.name == name)) {
              return false;
            }
          } else if (combinator is HideCombinator) {
            if (combinator.hiddenNames.any((n) => n.name == name)) {
              return false;
            }
          }
        }
        return true;
      }

      void collectExports(
        Library current,
        bool Function(String) allowed,
        Set<Uri> visiting,
      ) {
        for (final export in current.exports) {
          final targetUri = current.uri.resolve(selectedDirectiveUri(export));
          final target = uriMap[targetUri];
          if (target == null || !visiting.add(targetUri)) continue;
          bool nextAllowed(String name) =>
              allowed(name) &&
              exportCombinatorsAccept(export.combinators, name);
          final targetId = libraryIds[target]!;
          for (final d in expandedDeclarationsOf(target)) {
            final name = d.$1;
            if (ownDeclarationNames.contains(name) || !nextAllowed(name)) {
              continue;
            }
            final existing = exportedLibs[name];
            if (existing != null && existing != targetId) {
              ambiguous.add(name);
            } else {
              exportedLibs[name] = targetId;
            }
            (usedDeclarationsForLibrary[targetId] ??= {'main'}).add(name);
            if (!worklist.contains(target)) {
              worklist.add(target);
            }
          }
          collectExports(target, nextAllowed, visiting);
          visiting.remove(targetUri);
        }
      }

      collectExports(l, (_) => true, {l.uri});
      ambiguous.forEach(exportedLibs.remove);
      if (exportedLibs.isNotEmpty) {
        ctx.exportedDeclarationLibraries[libraryIds[l]!] = exportedLibs;
      }
    }

    result[l] = visibleDeclarationsLib;
  }

  final processedImports = <(Library, int, String)>{};

  // Extension members compile separately from top-level declarations. Add
  // dependencies only for members selected by the same compilation rule,
  // then revisit selection when those dependencies expose more member calls.
  bool seedExtensionDependencies() {
    referencedNames.clear();
    for (final library in libraries) {
      final used = usedDeclarationsForLibrary[libraryIds[library]] ?? {};
      final identifiers = usedIdentifiers[library] ?? {};
      final names = entrypoints.contains(library.uri) ? identifiers.keys : used;
      for (final name in names) {
        referencedNames.addAll(memberReferences[library]?[name] ?? const {});
      }
    }

    var added = false;
    for (final library in libraries) {
      for (final extension in extensionsOf(library)) {
        for (var i = 0; i < extension.members.length; i++) {
          final member = extension.members[i];
          if (!_isReferencedExtensionMember(member, referencedNames)) continue;
          // Synthetic keys process dependencies without retaining the whole
          // extension AST, which would name all of its unused members too.
          final key = '#extension:${extension.name}:$i';
          final identifiers = usedIdentifiers[library]!;
          if (identifiers.containsKey(key)) continue;
          final visitor = TreeShakeVisitor();
          extension.declaration.onClause?.accept(visitor);
          extension.declaration.typeParameters?.accept(visitor);
          member.accept(visitor);
          identifiers[key] = visitor.ctx.identifiers;
          memberReferences[library]![key] = visitor.ctx.memberReferences;
          (usedDeclarationsForLibrary[libraryIds[library]!] ??= {}).add(key);
          if (!worklist.contains(library)) worklist.add(library);
          added = true;
        }
      }
    }
    return added;
  }

  /// Run tree-shaking
  while (worklist.isNotEmpty || seedExtensionDependencies()) {
    final library = worklist.removeLast();
    Map<int, Set<String>> applyUsedDeclarations = {};
    for (final dec
        in (usedDeclarationsForLibrary[libraryIds[library]] ??
            const <String>{})) {
      final ids = usedIdentifiers[library]?[dec];
      if (ids == null) continue;
      final importsWithImplicitSelf = [
        ...importMap[library]!,
        _Import(library.uri, null),
      ];

      final usedSelf = <String>{};
      final selfList = result[library]?.entries.toList() ?? [];
      while (selfList.isNotEmpty) {
        final declaration = selfList.removeLast();
        // Accessor keys (`x*g`/`x*s`) match a body referencing `x`.
        final declBase = _accessorBaseName(declaration.key);
        if (usedSelf.contains(declaration.key) || !ids.contains(declBase)) {
          continue;
        }
        final s = usedIdentifiers[library]![declaration.key];
        for (final id in s ?? {}) {
          ids.add(id);
          final selfDec = result[library]?[id];
          if (usedSelf.contains(id) || selfDec == null) continue;
          selfList.add(MapEntry(id, selfDec));
        }
        usedSelf.add(declaration.key);
      }

      for (final (importIndex, import) in importsWithImplicitSelf.indexed) {
        // The scan of this import's declarations is specific to [dec]: each
        // used declaration contributes its own identifier set, so dedupe per
        // (library, import, dec) rather than per (library, import).
        // Same-URI imports can expose different names through prefixes and
        // combinators. Each directive must contribute its dependencies.
        final iid = (library, importIndex, dec);
        if (processedImports.contains(iid)) {
          continue;
        }
        processedImports.add(iid);
        // Scan names visible through the import. A facade may only export
        // declarations from other libraries and contain none of its own.
        final decs = <(String, DeclarationOrBridge)>[];
        if (import.prefix == null) {
          for (final entry
              in result[library]?.entries ??
                  const <MapEntry<String, DeclarationOrPrefix>>[]) {
            if (entry.value.declaration case final declaration?) {
              decs.add((entry.key, declaration));
            }
          }
        } else {
          for (final entry
              in result[library]?[import.prefix]?.children?.entries ??
                  const <MapEntry<String, DeclarationOrBridge>>[]) {
            decs.add((entry.key, entry.value));
          }
        }
        for (final declaration in decs) {
          if (ids.contains(_accessorBaseName(declaration.$1))) {
            final applyLib = declaration.$2.sourceLib;
            applyUsedDeclarations[applyLib] ??= {'main'};
            applyUsedDeclarations[applyLib]!.add(declaration.$1);
            final owner = libraryById[applyLib]!;
            if (!worklist.contains(owner)) {
              worklist.add(owner);
            }
          }
        }
      }
    }
    for (final libId in applyUsedDeclarations.keys) {
      usedDeclarationsForLibrary[libId] ??= {};
      usedDeclarationsForLibrary[libId]!.addAll(applyUsedDeclarations[libId]!);
    }
  }

  for (final l in libraries) {
    if (entrypoints.contains(l.uri)) {
      continue;
    }
    final usedDeclarations = usedDeclarationsForLibrary[libraryIds[l]];
    l.declarations = l.declarations
        .where(
          (declaration) =>
              declaration.isBridge ||
              DeclarationOrBridge.nameOf(
                declaration,
              ).any((name) => usedDeclarations?.contains(name) ?? false),
        )
        .toList();
    /*result[l]!.removeWhere((key, d) {
      final dec = d.declaration;
      if (dec == null || !dec.isBridge) {
        return !(usedDeclarationsForLibrary[libraryIds[l]]?.contains(key) ?? true);
      }
      return false; // Bridges are always visible
    });*/
  }

  for (final entry in unresolvedSdkImports.entries) {
    final library = entry.key;
    // Extensions remain callable through the separate extension namespace,
    // even when their declarations have been removed by tree shaking.
    if (entrypoints.contains(library.uri) ||
        library.declarations.isNotEmpty ||
        extensionsOf(library).isNotEmpty) {
      throw CompileError(
        "Cannot find import '${entry.value.first}' "
        "(while parsing '${library.uri}')",
      );
    }
  }

  return (result, visibleExtensions);
}

String _accessorBaseName(String name) {
  if (name.endsWith('*g') || name.endsWith('*s')) {
    return name.substring(0, name.length - 2);
  }
  return name;
}

bool _isReferencedExtensionMember(ClassMember member, Set<String> names) =>
    switch (member) {
      FieldDeclaration() => member.isStatic,
      MethodDeclaration() =>
        member.isOperator ||
            member.name.lexeme == 'call' ||
            names.contains(member.name.lexeme),
      _ => false,
    };

bool _combinatorListAccepts(
  Iterable<Combinator> combinators,
  String name,
  bool rejectInvalid,
) {
  if (name.startsWith('_')) return false;
  // `show x`/`hide x` apply to both `x*g` and `x*s` — compare base names.
  if (name.endsWith('*g') || name.endsWith('*s')) {
    name = name.substring(0, name.length - 2);
  }
  if (combinators.isEmpty) {
    return true;
  }
  for (final combinator in combinators) {
    if (combinator is ShowCombinator) {
      final shown = {for (final n in combinator.shownNames) n.name};
      if (shown.contains(name)) {
        return true;
      }
      if (rejectInvalid) return false;
    } else if (combinator is HideCombinator) {
      final hidden = {for (final n in combinator.hiddenNames) n.name};
      if (!hidden.contains(name)) {
        return true;
      }
      if (rejectInvalid) return false;
    } else {
      throw CompileError(
        'Unsupported import combinator ${combinator.runtimeType}',
      );
    }
  }
  return false;
}

/// Given the list of entrypoint libraries, recursively find all library IDs
/// that are reachable through imports and exports using a graph.
Iterable<Library> _discoverReachableLibraries(
  Iterable<Library> libraries,
  Iterable<Uri> entrypoints,
) sync* {
  final uriMap = {for (final l in libraries) l.uri: l};
  final libraryGraph = DirectedGraph<Uri>({
    for (final l in libraries)
      l.uri: {
        for (final import in l.imports)
          l.uri.resolve(selectedDirectiveUri(import)),
        for (final export in l.exports)
          l.uri.resolve(selectedDirectiveUri(export)),
      },
  });

  yield uriMap[Uri.parse('dart:core')]!;
  yield uriMap[Uri.parse('dart:async')]!;
  yield uriMap[Uri.parse('dart:io')]!;

  for (final entrypoint in entrypoints) {
    yield uriMap[entrypoint]!;
    final tree = FastCrawler(libraryGraph.edges).tree(entrypoint);
    yield* tree
        .map((branch) => branch.last)
        .whereNot((e) => e.toString().startsWith('package:eval_annotation'))
        .where((e) => uriMap.containsKey(e))
        .map((e) => uriMap[e]!);
  }
}

class _Import {
  final Uri uri;
  final String? prefix;
  final List<Combinator> combinators;
  final bool deferred;

  _Import(
    this.uri,
    this.prefix, [
    this.combinators = const [],
    this.deferred = false,
  ]);

  factory _Import.resolve(
    ImportDirective import,
    Uri base,
    String? prefix, [
    List<Combinator> combinators = const [],
  ]) {
    final uri = Uri.parse(selectedDirectiveUri(import));
    return _Import(
      base.resolveUri(uri),
      import.prefix?.name,
      import.combinators,
      import.deferredKeyword != null,
    );
  }
}

/// The named types a class-like declaration places in superinterface position
/// (`extends`, `with`, `implements`, `on`), used to suppress unsound
/// devirtualization of member calls on the named types.
Iterable<NamedType> superinterfacesOf(AstNode? declaration) sync* {
  switch (declaration) {
    case ClassDeclaration(
      :final extendsClause,
      :final withClause,
      :final implementsClause,
    ):
      if (extendsClause != null) yield extendsClause.superclass;
      yield* withClause?.mixinTypes ?? const Iterable.empty();
      yield* implementsClause?.interfaces ?? const Iterable.empty();
    case MixinDeclaration(:final onClause, :final implementsClause):
      yield* onClause?.superclassConstraints ?? const Iterable.empty();
      yield* implementsClause?.interfaces ?? const Iterable.empty();
    case ClassTypeAlias(
      :final superclass,
      :final withClause,
      :final implementsClause,
    ):
      yield superclass;
      yield* withClause.mixinTypes;
      yield* implementsClause?.interfaces ?? const Iterable.empty();
    case EnumDeclaration(:final withClause, :final implementsClause):
      yield* withClause?.mixinTypes ?? const Iterable.empty();
      yield* implementsClause?.interfaces ?? const Iterable.empty();
  }
}
