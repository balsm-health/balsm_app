import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:records/records.dart';

class _Files extends Fake implements UserFileStore {
  final deleted = <(String, UserId)>[];

  @override
  Future<void> delete(String relativePath, {UserId? scope}) async => deleted.add((relativePath, scope!));
}

/// Synthetic data only.
void main() {
  late AppDatabase db;
  late HealthProfileId self;
  late ProviderContainer container;
  late _Files files;
  const user = UserId.value('u-1');
  const a = RecordDocumentId.value('a');
  const b = RecordDocumentId.value('b');

  RecordDocument doc(RecordDocumentId id, {String? path, String title = 'Test record'}) => RecordDocument(
        id: id,
        userId: user,
        type: RecordType.lab,
        title: title,
        filePath: path,
        takenAt: DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
      );

  ProviderContainer make(HealthProfileId? profile) {
    final c = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentProfileIdProvider.overrideWithValue(profile),
        userFileStoreProvider.overrideWithValue(files),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  RecordsDataSource ds() => container.read(recordsDataSourceProvider);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    self = await db.ensureSelfHealthProfile(user);
    files = _Files();
    container = make(self);
  });
  tearDown(() => db.close());

  test('deleting a record removes its file first, then the row', () async {
    await ds().put(a, doc(a, path: 'vault/a.pdf'));
    await container.read(deleteRecordDocumentUseCaseProvider)(doc(a, path: 'vault/a.pdf'), scope: user);
    expect(files.deleted, [('vault/a.pdf', user)]);
    expect(await ds().findAll(), isEmpty);
  });

  test('a record with no file only removes the row', () async {
    await ds().putBulk({a: doc(a), b: doc(b, path: '')});
    final delete = container.read(deleteRecordDocumentUseCaseProvider);
    await delete(doc(a), scope: user);
    await delete(doc(b, path: ''), scope: user, profile: self);
    expect(files.deleted, isEmpty);
    expect(await ds().findAll(), isEmpty);
  });

  test('the wired update edits the stored record', () async {
    await ds().put(a, doc(a));
    final result = await container.read(updateRecordDocumentUseCaseProvider)(
      a,
      title: 'Edited',
      type: RecordType.scan,
      takenAt: DateTime.utc(2026),
    );
    expect(result.value.title, 'Edited');
    expect((await ds().find(a))!.type, RecordType.scan);
  });

  test('a storage error while updating is a StorageFailure', () async {
    await ds().put(a, doc(a));
    await db.customStatement("UPDATE health_record SET type = 'unknown'");
    final result = await container.read(updateRecordDocumentUseCaseProvider)(
      a,
      title: 'Edited',
      type: RecordType.scan,
      takenAt: DateTime.utc(2026),
    );
    expect(result.error, isA<StorageFailure>());
  });

  test('a failed write is reported as a StorageWriteException', () async {
    await db.customStatement('DROP TABLE health_record');
    await expectLater(ds().put(a, doc(a)), throwsA(isA<StorageWriteException>()));
  });

  test('exists, findMany with nothing and deleteMany with nothing', () async {
    await ds().put(a, doc(a));
    expect(await ds().exists(a), isTrue);
    expect(await ds().exists(b), isFalse);
    expect(await ds().findMany(const []), isEmpty);
    await ds().deleteMany(const []);
    expect(await ds().findAll(), hasLength(1));
  });

  test('signed out: nothing to find or watch', () async {
    await ds().put(a, doc(a));
    final signedOut = make(null).read(recordsDataSourceProvider);
    expect(await signedOut.findMany([a]), isEmpty);
    expect(await signedOut.watch(a).first, isNull);
    expect(await signedOut.watchAll().first, isEmpty);
  });

  test('a record compares and copies every field', () {
    final base = doc(a);
    final edited = base.copyWith(
      tags: const ['t'],
      source: RecordSource.checkIn,
      fileType: 'PDF',
      filePath: 'p',
      pages: 1,
      resultNote: 'n',
    );
    expect(edited.tags, ['t']);
    expect((edited.source, edited.fileType, edited.filePath), (RecordSource.checkIn, 'PDF', 'p'));
    expect((edited.pages, edited.resultNote, edited.id, edited.createdAt), (1, 'n', a, base.createdAt));
    expect(base.copyWith(), base);
  });

  test('a source says where it came from, by value', () {
    const make = RecordSource.new;
    expect(make('self').isSelf, isTrue);
    expect(make('check-in').isCheckIn, isTrue);
    expect(make('check-in').isSelf, isFalse);
    expect(make('x'), make('x'));
    expect(make('x').hashCode, make('x').hashCode);
  });

  test('ids are minted local, parse, or stay null', () {
    expect(RecordDocumentId.uuid().value, isNot(RecordDocumentId.uuid().value));
    expect(RecordDocumentId.fromString('a'), a);
    expect(RecordDocumentId.fromString(null), isNull);
    const empty = RecordDocumentId.empty;
    expect(empty().value, isEmpty);
  });
}
