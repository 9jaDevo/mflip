import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_engine_boundary.dart';

void main() {
  test('lib/engine/ has no framework, platform or upward imports', () {
    final report = checkEngineBoundary();

    expect(report.filesChecked, greaterThan(0));
    expect(report.violations, isEmpty, reason: report.violations.join('\n'));
  });

  group('boundary checker', () {
    const file = 'lib/engine/models/sample.dart';

    List<String> rejected(String source) => findViolationsInSource(
      file,
      source,
    ).map((BoundaryViolation v) => v.uri).toList();

    test('rejects Flutter, Flame, Rive and Firebase imports', () {
      expect(
        rejected('''
import 'package:flutter/material.dart';
import "package:flame/game.dart";
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rive/rive.dart';
import 'package:firebase_core/firebase_core.dart';
export 'package:flame/components.dart';
import 'dart:ui';
'''),
        <String>[
          'package:flutter/material.dart',
          'package:flame/game.dart',
          'package:flutter_riverpod/flutter_riverpod.dart',
          'package:rive/rive.dart',
          'package:firebase_core/firebase_core.dart',
          'package:flame/components.dart',
          'dart:ui',
        ],
      );
    });

    test('rejects platform dart: libraries and unlisted packages', () {
      expect(
        rejected('''
import 'dart:io';
import 'dart:html';
import 'package:shared_preferences/shared_preferences.dart';
'''),
        <String>[
          'dart:io',
          'dart:html',
          'package:shared_preferences/shared_preferences.dart',
        ],
      );
    });

    test('rejects upward imports by package URI and relative path', () {
      expect(
        rejected('''
import 'package:mflip/game/mflip_game.dart';
import 'package:mflip/engine/../features/x.dart';
import '../../game/mflip_game.dart';
import '../../app.dart';
'''),
        <String>[
          'package:mflip/game/mflip_game.dart',
          'package:mflip/engine/../features/x.dart',
          '../../game/mflip_game.dart',
          '../../app.dart',
        ],
      );
    });

    test('checks multi-line and conditional directives', () {
      final violations = findViolationsInSource(file, '''
// A comment mentioning import 'package:flutter/material.dart'; is ignored.
import 'dart:math'
    as math;
import 'stub.dart'
    if (dart.library.io) 'dart:io';
''');

      expect(violations.map((BoundaryViolation v) => v.uri), <String>[
        'dart:io',
      ]);
      expect(violations.single.line, 5);
    });

    test('reads actual directives and ignores comments', () {
      expect(
        rejected("""
/*
import 'dart:io';
*/
library engine; import /* comment; */ 'dart:io';
export 'stub.dart' if (dart.library.io == 'true') 'dart:ui';
part 'helper.dart'; part of '../../app.dart';
"""),
        <String>['dart:io', 'dart:ui', '../../app.dart'],
      );
    });

    test('accepts pure Dart, allowlisted packages and engine-local files', () {
      expect(
        rejected('''
import 'dart:async';
import 'dart:math' as math;
import 'package:equatable/equatable.dart';
import 'package:crypto/crypto.dart';
import 'package:mflip/engine/engine_boundary.dart';
import '../fsm/state.dart';
import 'card.dart';
part 'sample.g.dart';
'''),
        isEmpty,
      );
    });
  });
}
