import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/cloud/firebase_sync.dart';
import 'data/local/save_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final saves = await SaveSession.open();
  runApp(ProviderScope(child: MFlipApp(saves: saves)));
  unawaited(saves.persist());
  unawaited(_connect(saves));
}

Future<void> _connect(SaveSession saves) async {
  try {
    saves.cloud = await configureFirebase();
    await saves.sync();
  } on Exception {
    // Local gameplay remains available when Firebase cannot initialize.
  }
}
