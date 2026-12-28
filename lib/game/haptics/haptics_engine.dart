import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

final class HapticsEngine {
  bool enabled = true;
  bool hardwareAllowed = true;

  bool get supportsHaptics =>
      hardwareAllowed &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void lightTap() => _send(HapticFeedback.lightImpact);
  void mediumMatch() => _send(HapticFeedback.mediumImpact);
  void softRigidMismatch() => _send(HapticFeedback.selectionClick);
  void bossWarning() => _send(HapticFeedback.mediumImpact);
  void heavyWin() => _send(HapticFeedback.heavyImpact);

  void _send(Future<void> Function() effect) {
    if (!enabled || !supportsHaptics) return;
    unawaited(_invoke(effect));
  }

  Future<void> _invoke(Future<void> Function() effect) async {
    try {
      await effect();
    } on PlatformException {
      // Some mobile targets have no supported actuator.
    } on MissingPluginException {
      // Embedders without haptic support can keep playing.
    }
  }
}
