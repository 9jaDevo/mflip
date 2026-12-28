import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/atomic_save_repository.dart';
import 'package:mflip/data/local/save_session.dart';

void main() {
  test(
    'erasure serializes with saves and removes primary, backup and receipt',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'mflip-delete-test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = AtomicSaveRepository(directory);
      final session = SaveSession(repo, null);
      await session.persist();
      await session.persist();
      await repo.rememberDeletion('receipt-fixture');
      expect(await repo.deletionProof(), 'receipt-fixture');
      await session.pauseForDeletion();
      await repo.eraseAccount();
      await session.persist();
      expect(await repo.load(), isNull);
      expect(await repo.deletionProof(), isNull);
      expect(await directory.list().toList(), isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
