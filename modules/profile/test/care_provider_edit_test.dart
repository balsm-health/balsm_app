import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:profile/profile.dart';

/// Editing a care-team member, and the map link the card's Directions action
/// reads (`home.jsx` — the card's remove button became an edit button).
///
/// Editing has to keep the row id: the provider's attached files hang off it,
/// and the old remove-and-re-add path silently dropped them.
void main() {
  late AppDatabase db;
  late HealthProfilesDataSource dao;
  late CareProvidersDataSource providers;
  late EventBus bus;
  late AddCareProviderUseCase add;
  late UpdateCareProviderUseCase update;
  const user = UserId.value('u-care-edit');

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureSelfHealthProfile(user);
    dao = DriftProfileDataSource(db: db, activeUser: () => user);
    providers = DriftCareProvidersDataSource(db: db, activeProfile: () => null);
    bus = EventBus();
    add = AddCareProviderUseCase(dao: dao, providers: providers, eventBus: bus);
    update = UpdateCareProviderUseCase(providers: providers, eventBus: bus);
  });
  tearDown(() => db.close());

  Future<CareProvider> seed({String? mapUrl}) async {
    final r = await add.execute(
      userId: user,
      type: CareProviderType.doctor,
      name: 'Dr. Sara Kamal',
      specialty: 'Internal medicine',
      phone: '+20 2 2555 0100',
      clinic: 'Maadi Medical Centre',
      mapUrl: mapUrl,
    );
    return r.value;
  }

  group('changed by another phone while the form was open:', () {
    late CareProvider stored;
    setUp(() async {
      final opened = await seed();
      await update.execute(
        userId: user,
        provider: opened,
        type: opened.type,
        name: opened.name,
        specialty: opened.specialty,
        phone: '+20 2 2555 0155',
        clinic: opened.clinic,
        notes: 'Invented note',
      );
      await update.execute(
        userId: user,
        provider: opened,
        type: CareProviderType.pharmacy,
        name: opened.name,
        phone: opened.phone,
        clinic: opened.clinic,
      );
      stored = (await providers.find(opened.id, scope: opened.healthProfileId))!;
    });

    test('its phone number stays', () => expect(stored.phone, '+20 2 2555 0155'));
    test('its note stays', () => expect(stored.notes, 'Invented note'));
    test('what was picked here is stored', () => expect(stored.type, CareProviderType.pharmacy));
    test('what was emptied here is empty', () => expect(stored.specialty, isNull));
  });

  group('deleted by another phone while the form was open:', () {
    late CareProvider opened;
    late AppResult<CareProvider> result;
    setUp(() async {
      opened = await seed();
      await providers.delete(opened.id, scope: opened.healthProfileId);
      result = await update.execute(userId: user, provider: opened, type: opened.type, name: 'Dr. Other Name');
    });

    test('saving does not bring it back', () async {
      expect(await providers.find(opened.id, scope: opened.healthProfileId), isNull);
    });
    test('and says that it is gone', () => expect(result.error, isA<NotFoundFailure>()));
  });

  group('editing', () {
    test('an edit keeps the row id, so attached files survive it', () async {
      final p = await seed();
      await providers.putFile(p.id, 'vault/card.png');

      final r = await update.execute(
        userId: user,
        provider: p,
        type: p.type,
        name: 'Dr. Sara Kamal',
        phone: '+20 2 2555 0199',
      );

      expect(r.isSuccess, isTrue);
      expect(r.value.id, p.id, reason: 'a new id would orphan the files');
      expect([for (final a in await providers.findFiles(p.id)) a.locator], ['vault/card.png']);
    });

    test('cleared fields persist as null, not empty strings', () async {
      final p = await seed();
      await update.execute(
        userId: user,
        provider: p,
        type: p.type,
        name: 'Dr. Sara Kamal',
        specialty: '',
        clinic: '   ',
      );
      final stored = (await providers.findAll(scope: p.healthProfileId)).single;
      expect(stored.specialty, isNull);
      expect(stored.clinic, isNull);
    });

    test('the type can change — a clinic becomes a lab', () async {
      final p = await seed();
      await update.execute(
        userId: user,
        provider: p,
        type: CareProviderType.lab,
        name: p.name,
      );
      expect((await providers.findAll(scope: p.healthProfileId)).single.type, CareProviderType.lab);
    });

    test('a nameless edit is refused and changes nothing', () async {
      final p = await seed();
      final r = await update.execute(userId: user, provider: p, type: p.type, name: '  ');
      expect(r.isSuccess, isFalse);
      expect((await providers.findAll(scope: p.healthProfileId)).single.name, 'Dr. Sara Kamal');
    });

    test('editing does not add a second row', () async {
      final p = await seed();
      await update.execute(userId: user, provider: p, type: p.type, name: 'Dr. S. Kamal');
      final all = await providers.findAll(scope: p.healthProfileId);
      expect(all, hasLength(1));
      expect(all.single.name, 'Dr. S. Kamal');
    });

    test('createdAt is not rewritten by an edit', () async {
      final p = await seed();
      // Compared row-to-row: `created_at` is stored as epoch milliseconds, so
      // the in-memory entity's microseconds do not survive the first write.
      final before = (await providers.findAll(scope: p.healthProfileId)).single.createdAt;
      await update.execute(userId: user, provider: p, type: p.type, name: 'Dr. S. Kamal');
      expect((await providers.findAll(scope: p.healthProfileId)).single.createdAt, before);
    });
  });

  group('map link', () {
    test('an https link round-trips and offers directions', () async {
      final p = await seed(mapUrl: 'https://maps.app.goo.gl/abc123');
      final stored = (await providers.findAll(scope: p.healthProfileId)).single;
      expect(stored.mapUrl, 'https://maps.app.goo.gl/abc123');
      expect(stored.hasDirections, isTrue);
    });

    test('no link, no directions', () async {
      final p = await seed();
      expect((await providers.findAll(scope: p.healthProfileId)).single.hasDirections, isFalse);
    });

    test('a typed address is stored but is not a destination', () async {
      final p = await seed(mapUrl: '12 Street 9, Maadi');
      final stored = (await providers.findAll(scope: p.healthProfileId)).single;
      expect(stored.mapUrl, '12 Street 9, Maadi', reason: 'what the patient typed is kept');
      expect(stored.hasDirections, isFalse, reason: 'but it is not launchable');
    });

    test('a non-web scheme is never offered as a link', () async {
      for (final bad in ['javascript:alert(1)', 'file:///etc/passwd', 'tel:+20225550100']) {
        final p = await seed(mapUrl: bad);
        expect(
          (await providers.findAll(scope: p.healthProfileId)).last.hasDirections,
          isFalse,
          reason: '$bad must not become a tappable link',
        );
      }
    });

    test('a link can be added by editing a provider saved without one', () async {
      final p = await seed();
      await update.execute(
        userId: user,
        provider: p,
        type: p.type,
        name: p.name,
        mapUrl: 'https://maps.apple.com/?q=Maadi',
      );
      expect((await providers.findAll(scope: p.healthProfileId)).single.hasDirections, isTrue);
    });
  });
}
