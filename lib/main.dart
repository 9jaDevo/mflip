import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/local/save_session.dart';
import 'services/device_platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final device = await DevicePlatform.detect();
  await _start(device);
}

Future<void> _start(DevicePlatform device) async {
  final saves = await SaveSession.open();
  runApp(
    ProviderScope(
      key: ObjectKey(saves),
      child: MFlipApp(
        saves: saves,
        device: device,
        onAccountReset: () => unawaited(_start(device)),
      ),
    ),
  );
  unawaited(saves.persist());
}
