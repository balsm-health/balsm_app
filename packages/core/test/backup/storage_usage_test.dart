import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Directory root;
  late File dbFile;
  late AppDatabase db;
  late EncryptedFileStore vault;
  late StorageUsageService service;

  const owner = 'u1';

  Future<List<int>> keyFor(UserId u) async => List<int>.filled(32, 7);

  /// Saves a file of [n] plaintext bytes and returns its locator.
  Future<String> save(String name, int n) => vault.save(name, Uint8List(n), scope: const UserId.value(owner));

  int encSize(String locator) => File('${root.path}/$locator').lengthSync();

  Future<void> exec(String sql, [List<Object?> args = const []]) => db.customStatement(sql, args);

  Future<void> record(String id, String type, String? path, {String source = 'upload'}) => exec(
        'INSERT INTO health_record (id, user_id, type, title, tags, source, file_path, taken_at, created_at) '
        "VALUES (?, 'u1', ?, 't', '[]', ?, ?, 'x', 'x')",
        [id, type, source, path],
      );

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('storage_usage');
    root = Directory('${dir.path}/vault')..createSync();
    dbFile = File('${dir.path}/$kDbFileName');
    db = AppDatabase(NativeDatabase(dbFile));
    await exec('PRAGMA foreign_keys = OFF');
    vault = EncryptedFileStore(root: root, activeUser: () => const UserId.value(owner), keyFor: keyFor);
    service = StorageUsageService(db: db, dbFile: dbFile, vaultRoot: root, vault: vault);
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  group('by profile', () {
    late String mine;
    late String older;
    late String child;
    late String careFile;

    Future<void> ofProfile(String id, String path, String profile) async {
      await record(id, 'lab', path);
      await exec('UPDATE health_record SET health_profile_id = ? WHERE id = ?', [profile, id]);
    }

    setUp(() async {
      mine = await save('mine.pdf', 100);
      older = await save('older.pdf', 200);
      child = await save('child.pdf', 300);
      careFile = await save('care.pdf', 400);
      await ofProfile('r1', mine, 'self');
      await record('r2', 'lab', older);
      await ofProfile('r3', child, 'kid');
      await exec(
        "INSERT INTO care_provider (id, type, name, created_at, health_profile_id) VALUES ('c1', 'x', 'x', 'x', 'kid')",
      );
      await exec(
        "INSERT INTO care_provider_file (id, care_provider_id, path, created_at) VALUES ('f1', 'c1', ?, 'x')",
        [careFile],
      );
    });

    test("a profile's files are its own", () async {
      final usage = await service.compute();
      expect(usage.of('kid').bytes, {
        UsageCategory.labTests: encSize(child),
        UsageCategory.careFiles: encSize(careFile),
      });
    });

    test("rows without a profile are the account holder's", () async {
      final usage = await service.compute();
      expect(usage.of('self', isSelf: true).total, encSize(mine) + encSize(older));
    });

    test('someone without files has none', () async {
      expect((await service.compute()).of('nobody').total, 0);
    });

    test('a backup is told apart by the same rows, with its own sizes', () async {
      final usage = await service
          .compute(backup: (dbBytes: 7, files: {child.replaceAll('.enc', ''): 11, 'u1/since-deleted.pdf': 13}));
      expect(usage.of('kid').bytes[UsageCategory.labTests], 11);
    });

    test('a backup counts its own database and what is gone from the phone', () async {
      final usage = await service
          .compute(backup: (dbBytes: 7, files: {child.replaceAll('.enc', ''): 11, 'u1/since-deleted.pdf': 13}));
      expect(usage.total, 7 + 11 + 13);
    });
  });

  test('every category equals the sizes of its files; a file counts once', () async {
    final lab = await save('lab.pdf', 100);
    final scan = await save('scan.jpg', 200);
    final report = await save('report.pdf', 300);
    final photo = await save('photo.jpg', 400);
    final pregScan = await save('preg.jpg', 500);
    final rx = await save('rx.jpg', 600);
    final care = await save('care.pdf', 700);
    final orphan = await save('orphan.bin', 800);
    final deleted = await save('gone.jpg', 900);

    await record('r1', 'lab', lab);
    await record('r2', 'scan', scan);
    await record('r3', 'report', report);
    // A scan taken as a check-in photo: counted as a photo, not a scan.
    await record('r4', 'scan', photo, source: 'check-in');
    await exec(
      'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, attachment_ref, created_at) '
      "VALUES ('p1', 'preg', 'baby', 'scan', 'x', ?, 1)",
      [pregScan],
    );
    await exec(
      'INSERT INTO pregnancy_item (id, pregnancy_id, about, kind, recorded_on, attachment_ref, created_at, deleted_at) '
      "VALUES ('p2', 'preg', 'baby', 'scan', 'x', ?, 1, 2)",
      [deleted],
    );
    await exec(
      'INSERT INTO prescription (id, user_id, clinician, items, issued_at, created_at, attachment_path) '
      "VALUES ('rx1', 'u1', 'dr', '[]', 'x', 'x', ?)",
      [rx],
    );
    await exec(
      'INSERT INTO care_provider_file (id, care_provider_id, path, created_at) '
      "VALUES ('c1', 'cp', ?, 1)",
      [care],
    );
    // A second row pointing at the lab file must not count it twice.
    await record('r5', 'report', lab);
    await File('${dbFile.path}-wal').writeAsBytes(Uint8List(1234));

    final usage = await service.compute();

    expect(usage.bytes[UsageCategory.labTests], encSize(lab));
    expect(usage.bytes[UsageCategory.scans], encSize(scan) + encSize(pregScan));
    expect(usage.bytes[UsageCategory.reports], encSize(report));
    expect(usage.bytes[UsageCategory.checkInPhotos], encSize(photo));
    expect(usage.bytes[UsageCategory.prescriptions], encSize(rx));
    expect(usage.bytes[UsageCategory.careFiles], encSize(care));
    expect(usage.bytes[UsageCategory.other], encSize(orphan) + encSize(deleted));
    expect(usage.bytes[UsageCategory.healthData], dbFile.lengthSync() + 1234);
    expect(
      usage.total,
      [lab, scan, report, photo, pregScan, rx, care, orphan, deleted].map(encSize).fold(0, (a, b) => a + b) +
          dbFile.lengthSync() +
          1234,
    );
  });

  test('older locators without the owner or the suffix still match', () async {
    final lab = await save('lab.pdf', 100);
    final scan = await save('scan.jpg', 200);
    await record('r1', 'lab', 'lab.pdf.enc');
    await record('r2', 'scan', '$owner/scan.jpg');

    final usage = await service.compute();

    expect(usage.bytes[UsageCategory.labTests], encSize(lab));
    expect(usage.bytes[UsageCategory.scans], encSize(scan));
    expect(usage.bytes[UsageCategory.other], 0);
  });

  test('a locator that names the account from before it went online still matches', () async {
    final lab = await save('lab.pdf', 100);
    await record('r1', 'lab', lab.replaceFirst('$owner/', 'before/'));
    expect((await service.compute()).bytes[UsageCategory.labTests], encSize(lab));
  });

  test('a care team link claims nothing; a missing wal counts as zero', () async {
    final stray = await save('link', 50);
    await exec(
      'INSERT INTO care_provider_file (id, care_provider_id, path, kind, created_at) '
      "VALUES ('c1', 'cp', 'https://x/link', 'link', 1)",
    );

    final usage = await service.compute();

    expect(usage.bytes[UsageCategory.careFiles], 0);
    expect(usage.bytes[UsageCategory.other], encSize(stray));
    expect(usage.bytes[UsageCategory.healthData], dbFile.lengthSync());
  });

  test('an empty vault is only the database', () async {
    final usage = await service.compute();
    expect(usage.total, usage.bytes[UsageCategory.healthData]);
  });
}
