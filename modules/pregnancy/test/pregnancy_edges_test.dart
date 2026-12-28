import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';
import 'package:pregnancy/pregnancy.dart';

import 'support/fake_babies.dart';

/// The rest of the scoped contract, the module's providers and the small
/// value objects. Synthetic data only.
void main() {
  const user = UserId.value('u-preg-edges');
  const itemId = PregnancyItemId.value('pgi-x');
  final now = DateTime(2026, 11, 3);
  late AppDatabase db;
  late HealthProfileId self;
  late FakeBabies babies;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    self = await db.ensureSelfHealthProfile(user);
    babies = FakeBabies(db, user);
  });
  tearDown(() => db.close());

  DriftPregnanciesDataSource source({bool bound = true}) =>
      DriftPregnanciesDataSource(db: db, activeProfile: () => [self].where((_) => bound).firstOrNull);

  Future<Pregnancy> start(PregnanciesDataSource ds) async =>
      (await StartPregnancyUseCase(pregnancies: ds, babies: babies)(
        motherId: self,
        dueDate: DateTime(2027, 2),
        babyCount: 1,
        now: now,
      ))
          .value;

  group('DriftPregnanciesDataSource', () {
    test('keyed reads, bulk write, live watch, soft delete, clear and clearAll', () async {
      final ds = source();
      final p = await start(ds);

      expect(await ds.exists(p.id), isTrue);
      expect([
        for (final r in await ds.findMany([p.id])) r.id,
      ], [
        p.id,
      ]);
      expect((await ds.watch(p.id).first)!.id, p.id);
      await ds.putBulk({p.id: p});
      await ds.deleteMany([p.id]);
      expect(await ds.findAll(), isEmpty);

      await ds.clear();
      await ds.put(p.id, p);
      expect(await ds.findAll(), hasLength(1), reason: 'clear removes the soft-deleted row outright');
      await ds.clearAll();
      final raw = await db.customSelect('SELECT COUNT(*) AS n FROM pregnancy').getSingle();
      expect(raw.read<int>('n'), 0);
    });

    test('with no bound profile reads are empty, clear is a no-op and writes throw', () async {
      final p = await start(source());
      final ds = source(bound: false);

      expect(await ds.find(p.id), isNull);
      expect(await ds.findAll(), isEmpty);
      expect(await ds.findItems(p.id), isEmpty);
      expect(await ds.watch(p.id).first, isNull);
      expect(await ds.watchAll().first, isEmpty);
      expect(await ds.watchItems(p.id).first, isEmpty);
      await ds.clear();
      expect(await source().exists(p.id), isTrue);
      await expectLater(ds.delete(p.id), throwsA(isA<NoActiveProfileException>()));
    });

    test('detaching nothing is nothing, and an item of an unknown pregnancy is refused', () async {
      final ds = source();

      expect(await ds.detachItems(self, const []), 0);
      expect(await ds.deleteItem(itemId), isFalse);
      await expectLater(
        ds.addItem(
          PregnancyItem(
            id: itemId,
            pregnancyId: const PregnancyId.value('preg-none'),
            about: ItemAbout.me,
            babyIds: const [],
            kind: ItemKind.doc,
            recordedOn: now,
            createdAt: now,
          ),
        ),
        throwsA(isA<StorageWriteException>()),
      );
    });
  });

  group('use cases', () {
    test('a refused item write is a StorageFailure', () async {
      final p = await start(source());

      final result = await PregnancyRecordsUseCase(pregnancies: _Refusing(db, self), babies: babies).addItem(
        pregnancyId: p.id,
        motherId: self,
        about: ItemAbout.me,
        babyIds: const [],
        kind: ItemKind.doc,
        recordedOn: now,
        now: now,
        title: 'Test doc',
      );

      expect(result.error, isA<StorageFailure>());
    });

    test('a visit cannot be set on an unknown pregnancy or with an over-long clinic', () async {
      final ds = source();
      final p = await start(ds);
      final records = PregnancyRecordsUseCase(pregnancies: ds, babies: babies);

      final unknown = await records.setNextVisit(const PregnancyId.value('none'), null, motherId: self, now: now);
      final long = await records.setNextVisit(
        p.id,
        NextVisit(date: now, clinic: 'x' * 500),
        motherId: self,
        now: now,
      );
      final closed = await EndPregnancyUseCase(pregnancies: ds, babies: babies)(p.id, motherId: self, now: now);
      final after = await records.setNextVisit(p.id, null, motherId: self, now: now);

      expect(unknown.error, isA<NotFoundFailure>());
      expect(long.error.message, 'textTooLong');
      expect(closed.isSuccess, isTrue);
      expect(after.error.message, 'closed');
    });
  });

  group('the next visit, changed by another phone while its form was open', () {
    final opened = NextVisit(date: DateTime.utc(2026, 11, 20), time: '10:00', clinic: 'Test Clinic');
    final moved = NextVisit(date: DateTime.utc(2026, 11, 27), time: '12:30', clinic: 'Test Clinic');

    Future<NextVisit?> after(NextVisit? meanwhile, NextVisit form) async {
      final ds = source();
      final p = await start(ds);
      final records = PregnancyRecordsUseCase(pregnancies: ds, babies: babies);
      await records.setNextVisit(p.id, meanwhile, motherId: self, now: now);
      await records.setNextVisit(p.id, form, motherId: self, now: now, since: opened);
      return (await ds.find(p.id))!.nextVisit;
    }

    test('keeps its new day when the form was not touched', () async {
      expect((await after(moved, opened))!.date, moved.date);
    });

    test('keeps its new day and time when only the clinic was typed', () async {
      final kept = (await after(moved, NextVisit(date: opened.date, time: '10:00', clinic: 'Other Clinic')))!;
      expect((kept.date, kept.time, kept.clinic), (moved.date, '12:30', 'Other Clinic'));
    });

    test('stays removed when the form was not touched', () async => expect(await after(null, opened), isNull));

    test('is there again with what was typed after it was removed', () async {
      final typed = NextVisit(date: DateTime.utc(2026, 11, 22), time: '10:00', clinic: 'Test Clinic');
      expect((await after(null, typed))!.date, typed.date);
    });
  });

  group('value objects', () {
    test('a measurement with over-long own wording is refused', () {
      final result = PregnancyItem.create(
        id: itemId,
        pregnancyId: const PregnancyId.value('preg'),
        about: ItemAbout.baby,
        babyIds: [self],
        kind: ItemKind.measure,
        recordedOn: now,
        now: now,
        otherLabel: 'x' * (PregnancyItem.maxOtherLength + 1),
        otherValue: '1',
      );
      expect(result.error.message, 'textTooLong');
    });

    test('item ids parse from strings', () {
      expect(PregnancyItemId.fromString('pgi-1'), const PregnancyItemId.value('pgi-1'));
      expect(PregnancyItemId.fromString(null), isNull);
      // Built at run time, not const, as the app builds them.
      expect([PregnancyItemId.empty].map((make) => make().value), ['']);
    });

    test('guidance size, credits and the sources a week cites', () {
      expect(const GuidanceFetalSize().isEmpty, isTrue);
      expect(const GuidanceFetalSize(weightG: 1).isEmpty, isFalse);
      // Run-time values, as a parsed response gives them.
      final t = self.value;
      final art = GuidanceIllustration(media: Media(renditions: const [], credit: t, sourceUrl: t));
      expect((art.credit, art.sourceUrl), (t, t));
      final credit = GuidanceCredit(author: t, license: t, text: t);
      final symptom = GuidanceSymptom(label: t, selfCare: t);
      final cited = GuidanceSource(id: 'a', title: t, publisher: t, url: t);
      final week = GuidanceWeek(week: 4, title: 't', summary: 's', sources: ['a', 'missing'], illustration: art);
      final guidance = WeeklyGuidance(
        language: 'en',
        version: 'v1',
        source: 's',
        disclaimer: 'd',
        multiplesNote: 'm',
        weeks: [week],
        sources: [cited],
        symptomGuide: {'s': symptom},
        illustrationCredits: {t: credit},
      );
      expect(guidance.sourcesOf(week), [cited]);
      expect(guidance.isPlaceholder, isFalse);
    });
  });

  group('providers', () {
    test('the ports must be bound by the app', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final unbound = throwsA(
        isA<ProviderException>().having((e) => e.exception, 'cause', isA<UnimplementedError>()),
      );
      expect(() => c.read(pregnancyBabiesPortProvider), unbound);
      expect(() => c.read(pregnancyGuidanceSourceProvider), unbound);
    });

    ProviderContainer container({UserId? signedIn = user}) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(signedIn),
          pregnancyBabiesPortProvider.overrideWithValue(babies),
          pregnancyGuidanceSourceProvider.overrideWithValue(_NoGuidance()),
          globalKVDataSourceProvider.overrideWithValue(_KV()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('signed out there are no pregnancies and the prompt cannot be dismissed', () async {
      final c = container(signedIn: null)
        ..listen(pregnanciesProvider, (_, __) {})
        ..listen(pregnancyPromptDismissedProvider, (_, __) {});

      expect(await c.read(pregnanciesProvider.future), isEmpty);
      expect(c.read(activePregnancyProvider), isNull);
      expect(await c.read(pregnancyPromptDismissedProvider.future), isFalse);
      await c.read(pregnancyPromptDismissedProvider.notifier).dismiss();
      expect(c.read(pregnancyPromptDismissedProvider).value, isFalse);
    });

    test('dismissing the prompt is kept per account', () async {
      final c = container()..listen(pregnancyPromptDismissedProvider, (_, __) {});

      expect(await c.read(pregnancyPromptDismissedProvider.future), isFalse);
      await c.read(pregnancyPromptDismissedProvider.notifier).dismiss();
      expect(c.read(pregnancyPromptDismissedProvider).value, isTrue);
    });

    test('a started pregnancy shows as active, with its babies and items, and no guidance', () async {
      final c = container()
        ..listen(pregnanciesProvider, (_, __) {})
        ..listen(pregnancyGuidanceProvider, (_, __) {});
      await c.read(pregnanciesProvider.future);
      final started = (await c.read(startPregnancyUseCaseProvider)(
        motherId: self,
        dueDate: DateTime(2027, 2),
        babyCount: 1,
        now: now,
      ))
          .value;
      await pumpEventQueue();
      final key = started.itemsKey;
      c
        ..listen(pregnancyBabiesProvider(started.id), (_, __) {})
        ..listen(pregnancyItemsProvider(key), (_, __) {});

      expect(c.read(activePregnancyProvider)!.id, started.id);
      expect(await c.read(pregnanciesDataSourceProvider).findAll(), hasLength(1));
      expect(await c.read(pregnancyBabiesProvider(started.id).future), hasLength(1));
      expect(await c.read(pregnancyItemsProvider(key).future), isEmpty);
      expect(await c.read(pregnancyGuidanceProvider.future), isNull);
      expect(c.read(pregnancyRecordsUseCaseProvider), isA<PregnancyRecordsUseCase>());
      expect(c.read(recordBirthUseCaseProvider), isA<RecordBirthUseCase>());
      expect(
        (await c.read(pregnancyBabiesUseCaseProvider).add(started.id, motherId: self, now: now)).value.sequence,
        2,
      );
      expect((await c.read(endPregnancyUseCaseProvider)(started.id, motherId: self, now: now)).isSuccess, isTrue);
    });
  });
}

class _Refusing extends DriftPregnanciesDataSource {
  _Refusing(AppDatabase db, HealthProfileId self) : super(db: db, activeProfile: () => self);

  @override
  Future<void> addItem(PregnancyItem item, {HealthProfileId? scope}) =>
      Future.error(const StorageWriteException('refused'));
}

class _NoGuidance implements PregnancyGuidanceSource {
  @override
  Future<WeeklyGuidance?> cached() async => null;

  @override
  Future<WeeklyGuidance?> refresh() async => null;
}

class _KV extends GlobalKVDataSource {
  final _values = <String, Object?>{};

  @override
  Future<T?> get<T>(String key) async => _values[key] as T?;

  @override
  Future<void> put<T>(String key, T value) async => _values[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
