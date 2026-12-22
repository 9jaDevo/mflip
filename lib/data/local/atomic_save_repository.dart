import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/mflip_save_data.dart';

abstract interface class SaveRepository {
  Future<MFlipSave?> load();
  Future<void> write(MFlipSave save);
  Future<void> flush();
}

final class AtomicSaveRepository implements SaveRepository {
  AtomicSaveRepository(this.directory);
  static Future<AtomicSaveRepository> open() async =>
      AtomicSaveRepository(await getApplicationDocumentsDirectory());

  final Directory directory;
  Future<void> _queue = Future.value();
  File _file([String suffix = '']) =>
      File('${directory.path}${Platform.pathSeparator}mflip_save.json$suffix');

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _queue.then((_) => operation());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<(String, MFlipSave)?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      final source = utf8.decode(await file.readAsBytes());
      return (source, MFlipSave.decode(source));
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<MFlipSave?> load() => _serialize(() async {
    final primary = await _read(_file());
    if (primary != null) return primary.$2;
    final backup = await _read(_file('.bak'));
    if (backup == null) return null;
    await _replace(backup.$1, '');
    return backup.$2;
  });

  @override
  Future<void> write(MFlipSave save) => _serialize(() async {
    await directory.create(recursive: true);
    final primary = await _read(_file());
    if (primary != null) await _replace(primary.$1, '.bak');
    await _replace(save.encode(), '');
  });

  Future<void> _replace(String contents, String suffix) async {
    final temp = _file('$suffix.tmp');
    await temp.writeAsString(contents, flush: true);
    // Same directory and volume. Never delete the destination before rename.
    await temp.rename(_file(suffix).path);
  }

  Future<String?> deletionProof() => _serialize(
    () async => await _file('.delete').exists()
        ? _file('.delete').readAsString()
        : null,
  );

  Future<void> rememberDeletion(String proof) =>
      _serialize(() => _replace(proof, '.delete'));

  Future<void> eraseAccount() => _serialize(() async {
    for (final suffix in [
      '',
      '.bak',
      '.tmp',
      '.bak.tmp',
      '.delete.tmp',
      '.delete',
    ]) {
      final file = _file(suffix);
      if (await file.exists()) await file.delete();
    }
  });

  @override
  Future<void> flush() => _queue;
}
