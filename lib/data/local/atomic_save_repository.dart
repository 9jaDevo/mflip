import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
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

  // Commit immutable pages first. The atomic root rename commits the whole
  // generation, including wallet receipts. No mutable page is shared with .bak.
  String _hash(String s) => sha256.convert(utf8.encode(s)).toString();
  (String, MFlipSave)? _lastDense;
  Future<String> _partition(MFlipSave save) async {
    if (save.denseHistory case (final String digest, final String content)) {
      final suffix = '.chapter.$digest';
      if (!await _file(suffix).exists() ||
          await _file(suffix).readAsString() != content) {
        // Rebuild a missing or damaged page before committing its reference.
        await _replace(content, suffix);
      }
      // Consecutive roots may reference the same page. Keep a second
      // independent copy so a damaged page cannot invalidate both roots.
      if (_lastDense?.$2.denseHistory?.$1 != digest) {
        await _replace(content, '.history.bak');
      }
      return save.encodeRoot(digest);
    }
    final payload = save.encode();
    if (save.legacy || save.campaign.highest <= 20) return payload;
    final root = readObject(jsonDecode(payload));
    final progression = readObject(root['progression']);
    final records = readObject(progression.remove('generated'));
    final pages = <int, Json>{};
    for (final entry in records.entries) {
      final chapter = (int.parse(entry.key) - 1) ~/ 10 + 1;
      (pages[chapter] ??= {})[entry.key] = entry.value;
    }
    final refs = <String>[];
    for (final page in pages.values) {
      final content = canonicalJson(page);
      final hash = _hash(content);
      final suffix = '.chapter.$hash';
      if (!await _file(suffix).exists() ||
          await _file(suffix).readAsString() != content) {
        await _replace(content, suffix);
      }
      refs.add(hash);
    }
    root['chapterPages'] = refs;
    return canonicalJson(root);
  }

  Future<MFlipSave> _expand(String source) async {
    final root = readObject(jsonDecode(source));
    if (root['historyPage'] case final String digest) {
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
        throw const FormatException('Invalid history reference');
      }
      final file = _file('.chapter.$digest');
      if (await file.exists()) {
        try {
          return MFlipSave.decode(source, history: await file.readAsString());
        } on FormatException {
          // Try the redundant copy against this root's exact checksum.
        }
      }
      final backup = _file('.history.bak');
      if (!await backup.exists()) {
        throw const FormatException('Missing history page');
      }
      final copy = await backup.readAsString();
      final restored = MFlipSave.decode(source, history: copy);
      await _replace(copy, '.chapter.$digest');
      return restored;
    }
    final refs = root.remove('chapterPages');
    if (refs == null) return MFlipSave.decode(source);
    final generated = <String, Object?>{};
    for (final hash in (refs as List).cast<String>()) {
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
        throw const FormatException('Invalid page');
      }
      final file = _file('.chapter.$hash');
      if (!await file.exists()) {
        throw const FormatException('Missing page');
      }
      final content = await file.readAsString();
      if (_hash(content) != hash) {
        throw const FormatException('Corrupt page');
      }
      generated.addAll(readObject(jsonDecode(content)));
    }
    readObject(root['progression'])['generated'] = generated;
    return MFlipSave.decode(canonicalJson(root));
  }

  Future<void> _prune(Set<String> keep) async {
    final prefix = _file('.chapter.').path;
    await for (final file in directory.list(followLinks: false)) {
      if (file is! File || !file.path.startsWith(prefix)) continue;
      final name = file.path.substring(prefix.length);
      if (RegExp(r'^[0-9a-f]{64}(\.tmp)?$').hasMatch(name) &&
          !keep.contains(name)) {
        await file.delete();
      }
    }
  }

  Future<(String, MFlipSave)?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      final source = utf8.decode(await file.readAsBytes());
      // Rotate only a known-good generation. Verify both files before reuse.
      final last = _lastDense;
      if (last != null && last.$1 == source) {
        final page = last.$2.denseHistory!;
        final file = _file('.chapter.${page.$1}');
        if (await file.exists() && await file.readAsString() == page.$2) {
          return last;
        }
        return null;
      }
      return (source, await _expand(source));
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
    _lastDense = null;
    final primary = await _read(_file());
    if (primary != null) {
      if (primary.$2.denseHistory != null) _lastDense = primary;
      return primary.$2;
    }
    final backup = await _read(_file('.bak'));
    if (backup == null) return null;
    await _replace(backup.$1, '');
    return backup.$2;
  });

  @override
  Future<void> write(MFlipSave save) => _serialize(() async {
    await directory.create(recursive: true);
    await save.prepareBase((compute) => Isolate.run(compute));
    final primary = await _read(_file());
    if (primary != null) {
      if (primary.$2.legacy && !save.legacy && !await _file('.v1').exists()) {
        await _replace(primary.$1, '.v1');
      }
      await _replace(primary.$1, '.bak');
    }
    // _read already compared this immutable page with its cached bytes.
    final digest = save.denseHistory?.$1;
    final reuse =
        digest != null &&
        primary != null &&
        identical(primary.$2, _lastDense?.$2) &&
        primary.$2.denseHistory?.$1 == digest;
    final payload = reuse ? save.encodeRoot(digest) : await _partition(save);
    await _replace(payload, '');
    _lastDense = save.denseHistory == null ? null : (payload, save);
    if (primary != null && primary.$2.frontier > 20) {
      Set<String> refs(String json) {
        final root = readObject(jsonDecode(json));
        if (root['historyPage'] case final String digest) return {digest};
        return ((root['chapterPages'] as List?) ?? []).cast<String>().toSet();
      }

      final before = refs(primary.$1), after = refs(payload);
      if (before.difference(after).isNotEmpty ||
          after.difference(before).isNotEmpty) {
        await _prune({...before, ...after});
      }
    }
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
    _lastDense = null;
    if (await directory.exists()) {
      await _prune({});
    }
    for (final suffix in [
      '',
      '.history.bak',
      '.history.bak.tmp',
      '.v1',
      '.v1.tmp',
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
