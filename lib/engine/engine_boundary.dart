/// mFlip Logic Engine: architecture boundary.
///
/// `lib/engine/` is **layer 1** of mFlip's four-layer architecture:
///
/// | # | Layer                       | Path                          | May depend on      |
/// |---|-----------------------------|-------------------------------|--------------------|
/// | 1 | Pure Dart Logic Engine      | `lib/engine/`                 | Pure Dart only     |
/// | 2 | Presentation & Juice        | `lib/game/`                   | 1                  |
/// | 3 | Flutter Feature UI          | `lib/features/`               | 1, 2, 4            |
/// | 4 | Persistence, Sync & SDKs    | `lib/data/`, `lib/services/`  | 1                  |
///
/// Dependencies point **inward**. Nothing in the engine knows that Flutter,
/// Flame, Rive, Firebase, a device or a screen exists.
///
/// ## Rules for every file under `lib/engine/`
///
/// 1. **No framework imports.** No `package:flutter*`, `package:flame*`,
///    `package:rive*`, `package:firebase*` / `package:cloud_firestore`, and no
///    `dart:ui`. These are the hard constraints. CI also rejects anything not
///    on the allowlists below.
/// 2. **No platform I/O.** No `dart:io`, `dart:html`, `dart:js_interop`,
///    `dart:isolate` or `dart:ffi`. The engine must run unchanged on Android,
///    iOS, Google Play Games on PC, future Flutter Web and a plain
///    `dart test` VM. Files, network and clocks are injected by layer 4.
/// 3. **No upward imports.** The engine never imports `lib/game/`,
///    `lib/features/`, `lib/data/`, `lib/services/`, `main.dart` or
///    `app.dart`, whether by `package:mflip/...` or by a relative path.
/// 4. **Deterministic.** Randomness comes from an injected, seedable
///    `dart:math` `Random`, never from wall-clock time, so levels and replays
///    reproduce exactly in tests.
/// 5. **Immutable models.** State transitions return new values; prefer
///    `package:equatable` for value equality.
///
/// ## Enforcement
///
/// `tool/check_engine_boundary.dart` scans every `import`, `export` and
/// `part` directive under `lib/engine/` against [EngineBoundary]. CI runs it
/// as a dedicated step. `test/engine/engine_boundary_test.dart` runs the same
/// check inside `flutter test`, so it also fails locally.
///
/// Widening an allowlist is an architectural decision: change it here, in
/// review, never by working around the checker.
///
/// ## Phase 1 scope
///
/// The sub-folders `fsm/`, `models/`, `levels/` and `scoring/` are
/// intentionally empty. Matching mechanics and the FSM arrive in Phase 2.
library;

/// Machine-readable form of the engine boundary, consumed by
/// `tool/check_engine_boundary.dart`.
///
/// Pure data with no imports, so the rules themselves live inside the
/// boundary they describe.
abstract final class EngineBoundary {
  /// `dart:` libraries the engine may import. Every other `dart:` library
  /// (`dart:ui`, `dart:io`, `dart:html`, ...) is rejected.
  static const Set<String> allowedDartLibraries = <String>{
    'dart:async',
    'dart:collection',
    'dart:convert',
    'dart:core',
    'dart:math',
    'dart:typed_data',
  };

  /// Third-party packages the engine may import (must be pure Dart and
  /// declared in pubspec.yaml).
  static const Set<String> allowedPackages = <String>{'crypto', 'equatable'};

  /// The app's own package. Only its `engine/` subtree is importable.
  static const String appPackage = 'mflip';

  /// Path (relative to the package root) of the engine source tree.
  static const String engineRoot = 'lib/engine';

  /// URI prefixes that are always rejected, reported with a dedicated
  /// message. These mirror the hard constraints.
  static const List<String> forbiddenPrefixes = <String>[
    'package:flutter',
    'package:flame',
    'package:rive',
    'package:firebase',
    'package:cloud_firestore',
    'dart:ui',
  ];
}
