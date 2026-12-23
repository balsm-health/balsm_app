import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:profile/profile.dart';
import 'package:profile/src/presentation/providers/profile_edit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('typed ids: empty, parsed and newly minted', () {
    // Through tear-offs, so the constructors run rather than fold to constants.
    final empties = [AllergyId.empty, ChronicConditionId.empty, EmergencyContactId.empty, CareProviderId.empty];
    expect(empties.map((make) => make().isEmpty), everyElement(isTrue));
    expect(AllergyId.fromString('a'), const AllergyId.value('a'));
    expect(ChronicConditionId.fromString('a'), const ChronicConditionId.value('a'));
    expect(EmergencyContactId.fromString('a'), const EmergencyContactId.value('a'));
    expect(CareProviderId.fromString('a'), const CareProviderId.value('a'));
    expect(AllergyId.fromString(null), isNull);
    expect(CareProviderId.uuid().prefix, 'cp');
  });

  test('care files', () {
    const makeFile = CareProviderFile.file;
    const makeLink = CareProviderFile.link;
    expect((makeFile('p').kind, makeLink('u').kind), (CareFileKind.file, CareFileKind.link));
    const link = CareProviderFile.link('https://example.test');
    const file = CareProviderFile(kind: CareFileKind.file, locator: 'p');
    expect((link.isLink, file.isLink), (true, false));
    expect(link, const CareProviderFile.link('https://example.test'));
    expect(link.hashCode, const CareProviderFile.link('https://example.test').hashCode);
    expect(file.toString(), 'CareProviderFile(file, p)');
    expect(
      (CareFileKind.fromId('link'), CareFileKind.fromId(null), CareFileKind.link.id),
      (CareFileKind.link, CareFileKind.file, 'link'),
    );
    expect(
      (isStorableLink(' http://a.test '), isStorableLink('ftp://a.test'), isStorableLink('a')),
      (true, false, false),
    );
  });

  test('BMI equality follows its value', () {
    final a = Bmi.fromMeasurements(weightKg: 70, heightCm: 170)!;
    expect(a, Bmi.fromMeasurements(weightKg: 70, heightCm: 170));
    expect(a.hashCode, Bmi.fromMeasurements(weightKg: 70, heightCm: 170).hashCode);
    expect(a, isNot(Bmi.fromMeasurements(weightKg: 80, heightCm: 170)));
  });

  test('a provider moved to a new id keeps every field', () {
    final a = CareProvider(
      id: const CareProviderId.value('a'),
      healthProfileId: const HealthProfileId.value('h'),
      type: CareProviderType.lab,
      name: 'n',
      specialty: 's',
      phone: '1',
      phone2: '2',
      email: 'e',
      clinic: 'c',
      address: 'd',
      mapUrl: 'https://example.test',
      notes: 'o',
      createdAt: DateTime.utc(2026),
    );
    final b = a.withId(const CareProviderId.value('b'));
    expect(b.id.value, 'b');
    expect(
      [b.name, b.specialty, b.phone, b.phone2, b.email, b.clinic, b.address, b.mapUrl, b.notes, b.createdAt],
      [a.name, a.specialty, a.phone, a.phone2, a.email, a.clinic, a.address, a.mapUrl, a.notes, a.createdAt],
    );
    expect(b.placeLine, 'c · d');
    expect(b.hasDirections, isTrue);
  });

  test('the update event names the account and field, no values', () {
    const e = HealthProfileUpdated(userId: UserId.value('u'), fieldChanged: 'blood_type');
    expect(e.eventName, 'health_profile_updated');
    expect(e.toJson(), {'user_id': 'u', 'field_changed': 'blood_type'});
  });

  test('a profile has minimal info once a PHI field is set', () {
    final empty = HealthProfile(
      id: const HealthProfileId.value('h'),
      userId: const UserId.value('u'),
      bloodType: null,
      allergies: const [],
      conditions: const [],
      emergencyContacts: const [],
      updatedAt: DateTime.utc(2026),
    );
    expect(empty.hasMinimalInfo, isFalse);
    expect(empty.copyWith(heightCm: 170).hasMinimalInfo, isTrue);
  });

  test('allergy drafts change one field at a time', () {
    const draft = AllergyDraft();
    expect(draft.withSeverity('severe').severity, 'severe');
    expect(draft.withControlled(value: true).controlled, isTrue);
    expect(draft.withSeverity('mild').hashCode, draft.hashCode);
  });

  test('signed out, the editor changes nothing and clearError resets', () async {
    final c = ProviderContainer(retry: noProviderRetry);
    addTearDown(c.dispose);
    final sub = c.listen(profileEditProvider, (_, __) {});
    addTearDown(sub.close);
    final edit = c.read(profileEditProvider.notifier);
    await edit.addCondition('x');
    edit.clearError();
    expect(sub.read(), isNull);
  });

  group('picked contacts', () {
    ImportedContact? draft({
      String? id,
      String? name,
      List<String> phones = const [],
      List<String> emails = const [],
    }) =>
        NativeContactPicker.toDraft(
          Contact(
            id: id,
            displayName: name,
            phones: [for (final p in phones) Phone(number: p)],
            emails: [for (final e in emails) Email(address: e)],
          ),
        );

    test('trims, drops blanks and keeps the first email', () {
      final d = draft(id: '7', name: ' Test ', phones: [' 1 ', ' '], emails: [' ', 'a@example.test'])!;
      expect((d.id, d.name, d.email), ('7', 'Test', 'a@example.test'));
      expect(d.phones, ['1']);
    });

    test('a number alone names the row; nothing at all is dropped', () {
      final d = draft(phones: ['2'])!;
      expect((d.id, d.name, d.email), ('picked::2', '2', null));
      expect(draft(name: 'Only')!.id, 'picked:Only:');
      expect(draft(), isNull);
    });

    test('off a phone there is no picker', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final c = ProviderContainer(retry: noProviderRetry);
      addTearDown(c.dispose);
      expect(c.read(contactPickerProvider).isAvailable, isFalse);
      expect(await c.read(contactPickerProvider).pick(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    test('a picker that cannot open returns no contacts', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await const NativeContactPicker().pick(), isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
