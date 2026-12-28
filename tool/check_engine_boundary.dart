// Engine boundary checker for mFlip.
//
// Fails (exit code 1) if any file under lib/engine/ imports, exports or
// parts in anything outside the Pure Dart allowlist defined in
// lib/engine/engine_boundary.dart. In particular, package:flutter and
// package:flame are always rejected.
//
// Usage (from the package root):
//   dart run tool/check_engine_boundary.dart
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:mflip/engine/engine_boundary.dart';

/// One disallowed directive found under `lib/engine/`.
class BoundaryViolation {
  const BoundaryViolation({
    required this.file,
    required this.line,
    required this.uri,
    required this.reason,
  });

  /// Package-relative path with forward slashes, e.g. `lib/engine/x.dart`.
  final String file;

  /// 1-based line of the offending URI.
  final int line;

  /// The URI exactly as written in the directive.
  final String uri;

  /// Why it is rejected.
  final String reason;

  @override
  String toString() => '$file:$line: "$uri": $reason';
}

/// Result of scanning the engine tree.
class EngineBoundaryReport {
  const EngineBoundaryReport({
    required this.filesChecked,
    required this.violations,
  });

  final int filesChecked;
  final List<BoundaryViolation> violations;

  bool get isClean => violations.isEmpty;
}

/// Scans `lib/engine/` under [packageRoot] (default: current directory).
EngineBoundaryReport checkEngineBoundary({Directory? packageRoot}) {
  final rootUri = (packageRoot ?? Directory.current).absolute.uri;
  final engineDir = Directory.fromUri(
    rootUri.resolve('${EngineBoundary.engineRoot}/'),
  );

  if (!engineDir.existsSync()) {
    return const EngineBoundaryReport(
      filesChecked: 0,
      violations: <BoundaryViolation>[
        BoundaryViolation(
          file: EngineBoundary.engineRoot,
          line: 0,
          uri: '',
          reason: 'engine directory not found; run from the package root',
        ),
      ],
    );
  }

  final files =
      engineDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((File a, File b) => a.path.compareTo(b.path));

  final otherFiles = [
    for (final root in ['lib/features/', 'lib/game/', 'lib/data/repositories/'])
      if (Directory.fromUri(rootUri.resolve(root)).existsSync())
        ...Directory.fromUri(rootUri.resolve(root))
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart')),
  ];
  final violations = <BoundaryViolation>[];
  for (final file in [...files, ...otherFiles]) {
    final relativePath = Uri.decodeComponent(
      file.absolute.uri.path.substring(rootUri.path.length),
    );
    violations.addAll(
      findViolationsInSource(relativePath, file.readAsStringSync()),
    );
  }
  return EngineBoundaryReport(
    filesChecked: files.length,
    violations: violations,
  );
}

/// Checks the directives of one engine source file.
///
/// [relativePath] is the package-relative path (forward slashes) used to
/// resolve relative URIs and to label violations.
List<BoundaryViolation> findViolationsInSource(
  String relativePath,
  String source,
) {
  final parsed = parseString(content: source, throwIfDiagnostics: false);
  final violations = <BoundaryViolation>[];
  for (final directive in parsed.unit.directives) {
    final uris = <StringLiteral>[
      if (directive is UriBasedDirective) directive.uri,
      if (directive is NamespaceDirective)
        for (final configuration in directive.configurations) configuration.uri,
      if (directive case PartOfDirective(uri: final uri?)) uri,
    ];
    for (final literal in uris) {
      final uri = literal.stringValue;
      final reason = uri == null
          ? 'directive URI must be a literal string'
          : _isInsideEngine(relativePath)
          ? _rejectionReason(relativePath, uri)
          : _repositoryRejection(relativePath, uri);
      if (reason != null) {
        violations.add(
          BoundaryViolation(
            file: relativePath,
            line: parsed.lineInfo.getLocation(literal.offset).lineNumber,
            uri: uri ?? literal.toSource(),
            reason: reason,
          ),
        );
      }
    }
  }
  return violations;
}

/// Returns why [uri] is not allowed in [fromFile], or null if it is allowed.
String? _rejectionReason(String fromFile, String uri) {
  final parsed = Uri.tryParse(uri);
  if (parsed == null ||
      uri.isEmpty ||
      parsed.hasAuthority ||
      parsed.hasAbsolutePath ||
      parsed.hasQuery ||
      parsed.hasFragment ||
      parsed.pathSegments.any(
        (segment) => segment.contains('/') || segment.contains(r'\'),
      )) {
    return 'invalid engine directive URI';
  }

  for (final prefix in EngineBoundary.forbiddenPrefixes) {
    if (uri.startsWith(prefix)) {
      return 'framework import is forbidden in the Pure Dart engine';
    }
  }

  if (parsed.scheme == 'dart') {
    return EngineBoundary.allowedDartLibraries.contains(uri)
        ? null
        : '$uri is not on the engine allowlist';
  }

  if (parsed.scheme == 'package') {
    final segments = parsed.pathSegments;
    if (segments.length < 2 || segments.last.isEmpty) {
      return 'malformed package URI';
    }
    final package = segments.first;
    if (package == EngineBoundary.appPackage) {
      final target = _normalize('lib/${segments.skip(1).join('/')}');
      return _isInsideEngine(target)
          ? null
          : 'upward import: the engine may only import lib/engine/';
    }
    return EngineBoundary.allowedPackages.contains(package)
        ? null
        : 'package:$package is not on the engine allowlist';
  }

  if (parsed.hasScheme) {
    return 'only dart:, package: and relative URIs are allowed';
  }

  // Relative URI: resolve against the importing file.
  final target = Uri(path: fromFile).resolveUri(parsed).path;
  return _isInsideEngine(target)
      ? null
      : 'upward import: relative path leaves lib/engine/';
}

String? _repositoryRejection(String file, String uri) {
  final sdk =
      uri.startsWith('package:firebase_') ||
      uri.startsWith('package:cloud_firestore/');
  if (sdk) {
    return 'backend SDK imports must stay in infrastructure adapters';
  }
  return null;
}

String _normalize(String path) => Uri(path: path).normalizePath().path;

bool _isInsideEngine(String packageRelativePath) =>
    packageRelativePath.startsWith('${EngineBoundary.engineRoot}/');

void main() {
  final report = checkEngineBoundary();
  if (report.isClean) {
    stdout.writeln(
      'Engine boundary OK: ${report.filesChecked} file(s) under '
      '${EngineBoundary.engineRoot}/ are pure Dart. SDK boundary checked.',
    );
    return;
  }

  final onGitHub = Platform.environment['GITHUB_ACTIONS'] == 'true';
  stderr.writeln(
    'Engine boundary violated: ${report.violations.length} disallowed '
    'engine or repository directive(s):',
  );
  for (final v in report.violations) {
    stderr.writeln(
      onGitHub
          ? '::error file=${v.file},line=${v.line}::'
                'Engine boundary: "${v.uri}": ${v.reason}'
          : '  $v',
    );
  }
  exitCode = 1;
}
