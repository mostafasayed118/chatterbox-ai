/// Layer-boundary rules for `lib/`, expressed as pure functions so the engine
/// can be exercised against synthetic graphs.
///
/// [buildImportGraph] is the only function that touches the disk. Keys and
/// project values are `lib/`-relative POSIX paths. Third-party imports stay in
/// the value sets as their full `package:` URI so the package bans can see
/// them; `dart:` imports are dropped because no rule bans them.
library;

import 'dart:io';

/// Package name the app's own imports use.
const String _packageName = 'chat_ai_app';

/// Directory names that mark a layer in a path.
const Set<String> _layerNames = <String>{'domain', 'data', 'presentation'};

/// Lexical form of `import`/`export` directives. The `if (...)` branch of a
/// conditional directive is on the following line and is not matched.
final RegExp _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
);

/// Packages a `domain/` file may never import (spec §5, R3).
const List<String> _domainPackageBans = <String>[
  'flutter/material.dart',
  'flutter/widgets.dart',
  'flutter/services.dart',
  'flutter_riverpod',
  'http/',
  'shared_preferences/',
  'flutter_secure_storage/',
  'pointycastle/',
];

/// Packages a `data/` file may never import (spec §5, R4). `flutter_riverpod`
/// is checked separately and reported as R7.
const List<String> _dataPackageBans = <String>[
  'flutter/material.dart',
  'flutter/widgets.dart',
];

/// One broken dependency edge: [importer] imports [imported] and breaks [rule].
///
/// `STALE` is not a layer rule: it marks an allow-list row that no longer
/// matches a real violation, so the list cannot rot.
class Violation {
  const Violation(this.importer, this.imported, this.rule);

  final String importer;
  final String imported;
  final String rule;

  @override
  String toString() => '$importer -> $imported [$rule]';

  @override
  bool operator ==(Object other) =>
      other is Violation &&
      other.importer == importer &&
      other.imported == imported &&
      other.rule == rule;

  @override
  int get hashCode => Object.hash(importer, imported, rule);
}

/// Maps every `.dart` file under [root] to the targets its `import` and
/// `export` directives resolve to. Files without directives map to an empty
/// set.
///
/// `package:<app>/x` becomes `x`, relative imports are resolved against the
/// importing file, and `..` is normalized away.
Map<String, Set<String>> buildImportGraph({String root = 'lib'}) =>
    _scan(root).edges;

/// The subset of [buildImportGraph] edges produced by `export` directives.
///
/// [findViolations] needs it to tell R8 (an export of `data/` from
/// `presentation/`) from R5 (an import of the same edge).
Map<String, Set<String>> buildExportGraph({String root = 'lib'}) =>
    _scan(root).exports;

/// Every rule break in [graph] that [allowList] does not excuse, plus a
/// `STALE` violation for each allow-list row that no longer matches an edge.
///
/// Results are sorted by importer, then imported, then rule so failures read
/// the same on every platform.
List<Violation> findViolations(
  Map<String, Set<String>> graph,
  Map<String, Set<String>> allowList, {
  Map<String, Set<String>> exports = const <String, Set<String>>{},
}) {
  final found = <String, Violation>{};
  for (final importer in graph.keys.toList()..sort()) {
    for (final imported in graph[importer]!.toList()..sort()) {
      final rule = _ruleFor(importer, imported, exports);
      if (rule == null) continue;
      found['$importer\u0000$imported'] = Violation(importer, imported, rule);
    }
  }

  final excused = <String>{};
  for (final entry in allowList.entries) {
    for (final imported in entry.value) {
      excused.add('${entry.key}\u0000$imported');
    }
  }

  final violations = <Violation>[
    for (final entry in found.entries)
      if (!excused.contains(entry.key)) entry.value,
  ];

  for (final entry in allowList.entries) {
    for (final imported in entry.value) {
      if (!found.containsKey('${entry.key}\u0000$imported')) {
        violations.add(Violation(entry.key, imported, 'STALE'));
      }
    }
  }

  violations.sort((a, b) {
    final byImporter = a.importer.compareTo(b.importer);
    if (byImporter != 0) return byImporter;
    final byImported = a.imported.compareTo(b.imported);
    if (byImported != 0) return byImported;
    return a.rule.compareTo(b.rule);
  });
  return violations;
}

/// The single rule, if any, that [imported] breaks for [importer].
///
/// Rules overlap on purpose (a cross-feature presentation import breaks R2,
/// R5 and R6), so the first match wins and every edge is reported once.
String? _ruleFor(
  String importer,
  String imported,
  Map<String, Set<String>> exports,
) {
  final importerLayer = _layerOf(importer);
  final importerModule = _moduleOf(importer);
  final importedIsPath = !imported.startsWith('package:');
  final importedLayer = importedIsPath ? _layerOf(imported) : null;

  if (_isUnder(importer, 'core') &&
      importedIsPath &&
      _isUnder(imported, 'features')) {
    return 'R1';
  }
  if (importerModule != null &&
      importerModule.startsWith('features/') &&
      importedIsPath) {
    final importedModule = _moduleOf(imported);
    if (importedModule != null &&
        importedModule.startsWith('features/') &&
        importedModule != importerModule) {
      return 'R2';
    }
  }
  if (importerLayer == 'domain') {
    if (!importedIsPath) {
      final banned = _domainPackageBans.any(
        (spec) => _matchesPackage(imported, spec),
      );
      return banned ? 'R3' : null;
    }
    if (importedLayer == 'data' || importedLayer == 'presentation') {
      return 'R3';
    }
    return _domainTargetAllowed(importerModule, imported) ? null : 'R3';
  }
  if (importerLayer == 'data') {
    if (!importedIsPath) {
      if (_matchesPackage(imported, 'flutter_riverpod')) return 'R7';
      final banned = _dataPackageBans.any(
        (spec) => _matchesPackage(imported, spec),
      );
      return banned ? 'R4' : null;
    }
    return importedLayer == 'presentation' ? 'R4' : null;
  }
  if (importerLayer == 'presentation' && importedLayer == 'data') {
    final isExport = exports[importer]?.contains(imported) ?? false;
    return isExport ? 'R8' : 'R5';
  }
  if (!_isUnder(importer, 'app') &&
      importerLayer != 'data' &&
      importedLayer == 'data') {
    return 'R6';
  }
  return null;
}

/// `domain/` may reach its own feature's domain, the shared pure layers, and
/// the two `core/utils` helpers.
bool _domainTargetAllowed(String? importerModule, String imported) {
  if (_isUnder(imported, 'core/domain') ||
      _isUnder(imported, 'core/ai/domain') ||
      _isUnder(imported, 'core/utils')) {
    return true;
  }
  return importerModule != null &&
      importerModule.startsWith('features/') &&
      _isUnder(imported, '$importerModule/domain');
}

/// True when [path] is [prefix] or a descendant of it (segment-aware, so
/// `features2/` is not under `features`).
bool _isUnder(String path, String prefix) =>
    path == prefix || path.startsWith('$prefix/');

/// First path segment in {domain, data, presentation}, else null.
String? _layerOf(String path) {
  for (final segment in path.split('/')) {
    if (_layerNames.contains(segment)) return segment;
  }
  return null;
}

/// `core`, `features/<name>`, or null for paths outside both trees.
String? _moduleOf(String path) {
  final segments = path.split('/');
  if (segments.isEmpty) return null;
  if (segments.first == 'core') return 'core';
  if (segments.first == 'features' && segments.length > 1) {
    return 'features/${segments[1]}';
  }
  return null;
}

/// Matches a `package:` token against a spec such as `flutter/material.dart`,
/// `flutter_riverpod`, or `http/` (a trailing slash means the whole package).
bool _matchesPackage(String imported, String spec) {
  if (!imported.startsWith('package:')) return false;
  final library = imported.substring('package:'.length);
  if (spec.endsWith('/')) {
    final packageName = spec.substring(0, spec.length - 1);
    return library == packageName || library.startsWith('$packageName/');
  }
  if (spec.contains('.dart')) return library == spec;
  return library == spec || library.startsWith('$spec/');
}

/// Resolves a directive URI against [importer]; null means "not a dependency
/// the rules care about" (`dart:` and files outside the app package).
String? _resolve(String importer, String uri) {
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:')) {
    final library = uri.substring('package:'.length);
    if (library == _packageName) return null;
    if (library.startsWith('$_packageName/')) {
      return _normalize(library.substring(_packageName.length + 1));
    }
    return uri;
  }
  return _normalize('${_dirname(importer)}/$uri');
}

String _dirname(String path) {
  final index = path.lastIndexOf('/');
  return index < 0 ? '' : path.substring(0, index);
}

String _normalize(String path) {
  final segments = <String>[];
  for (final segment in path.replaceAll(r'\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
      continue;
    }
    segments.add(segment);
  }
  return segments.join('/');
}

String _relativeToRoot(String filePath, String root) {
  final rootPath = _normalize(Directory(root).absolute.path);
  final normalized = _normalize(File(filePath).absolute.path);
  if (!normalized.startsWith('$rootPath/')) {
    throw StateError('$filePath is outside the graph root $root');
  }
  return normalized.substring(rootPath.length + 1);
}

({Map<String, Set<String>> edges, Map<String, Set<String>> exports}) _scan(
  String root,
) {
  final directory = Directory(root);
  if (!directory.existsSync()) {
    throw StateError('Import graph root does not exist: $root');
  }
  final edges = <String, Set<String>>{};
  final exports = <String, Set<String>>{};
  final files =
      directory
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final importer = _relativeToRoot(file.path, root);
    final targets = <String>{};
    final exported = <String>{};
    for (final line in file.readAsLinesSync()) {
      final match = _directive.firstMatch(line);
      if (match == null) continue;
      final target = _resolve(importer, match.group(1)!);
      if (target == null) continue;
      targets.add(target);
      if (line.trimLeft().startsWith('export')) exported.add(target);
    }
    edges[importer] = targets;
    if (exported.isNotEmpty) exports[importer] = exported;
  }

  return (edges: edges, exports: exports);
}
