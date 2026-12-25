import 'package:app/balsm_app/backup/backup_wiring.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Files extends Mock implements UserFileStore {}

/// The accounts the backup treats as still on the phone: pending-deletion
/// exclusion is derived from them, so a deleted account must disappear here
/// once its rows and files are gone.
void main() {
  late AppDatabase db;
  late _Files files;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    files = _Files();
    when(files.listAll).thenAnswer((_) async => const []);
    await db.customStatement('CREATE TABLE owned_probe (user_id TEXT)');
  });

  tearDown(() => db.close());

  test('owners of rows and of vault files, each once', () async {
    await db.customStatement("INSERT INTO owned_probe VALUES ('a'), ('a'), ('b')");
    when(files.listAll).thenAnswer(
      (_) async => const [
        VaultFile(owner: 'b', fileName: 'x.pdf', path: 'b/x.pdf'),
        VaultFile(owner: 'c', fileName: 'y.pdf', path: 'c/y.pdf'),
      ],
    );

    expect(await localBackupOwners(db, files), {'a', 'b', 'c'});
  });

  test('an account whose rows and files are gone is no longer an owner', () async {
    await db.customStatement("INSERT INTO owned_probe VALUES ('a')");
    expect(await localBackupOwners(db, files), {'a'});

    await db.customStatement('DELETE FROM owned_probe');

    expect(await localBackupOwners(db, files), isEmpty);
  });
}
