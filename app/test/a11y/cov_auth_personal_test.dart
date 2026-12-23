import 'package:account/account.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/kit.dart' show Spinner;
import 'package:app/balsm_app/qr/qr_share_controller.dart';
import 'package:app/balsm_app/screens/personal_details.dart';
import 'package:app/balsm_app/screens/profile_subscreens.dart' show healthProfileProvider;
import 'package:app/balsm_app/widgets/phone_field.dart';
import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:profile/profile.dart';

import '../support/cov_auth_harness.dart';

class _Account extends Mock implements AccountProfileUseCase {}

class _Claim extends Mock implements ClaimHandleUseCase {}

class _Api extends Mock implements AccountApi {}

class _AddContact extends Mock implements AddEmergencyContactUseCase {}

class _Profiles extends Mock implements HealthProfilesDataSource {}

class _Scans extends Mock implements GetQrScanHistoryUseCase {}

class _Accounts extends Mock implements ReadAccountRepository {}

class _Snapshot implements EmergencySnapshotReader {
  _Snapshot(this.snapshot);
  final EmergencyCardSnapshot? snapshot;
  @override
  Future<EmergencyCardSnapshot?> readSnapshot() async => snapshot;
}

/// The QR controller with scripted outcomes; no keystore, no network.
class _Qr extends QrShareController {
  _Qr(this.initial, {this.ok = true});
  final QrShareState initial;
  final bool ok;
  @override
  QrShareState build() => initial;
  @override
  Future<bool> mint() async {
    state = state.copyWith(minting: true);
    state =
        ok ? state.copyWith(minting: false, mint: _mint(null)) : state.copyWith(minting: false, error: 'Mint refused');
    return ok;
  }

  @override
  Future<bool> revoke() async {
    state = state.copyWith(revoking: true);
    state = state.copyWith(revoking: false, mint: ok ? null : state.mint);
    return ok;
  }

  @override
  Future<bool> rotate() async => ok;
  @override
  void clearExpired() => state = state.copyWith(mint: null);
}

MintResult _mint(DateTime? expiresAt) => (
      token: EmergencyQrToken(jti: const QrTokenId.value('jti-cov'), expiresAt: expiresAt, ttlSeconds: 0),
      qrUrl: 'https://example.test/e/jti-cov#k=test',
    );

const _user = UserId.value('u-cov');
final _at = DateTime(2025);

const _profile = ProfileDetails(
  handle: 'jane_doe',
  firstName: 'Jane',
  lastName: 'Doe',
  gender: Gender.female,
  nationality: 'EG',
  phone: '+201000000000',
  dateOfBirth: '1990-02-01',
);

EmergencyContact _contact(int i, {String? relation = 'friend', bool primary = false}) => EmergencyContact(
      id: EmergencyContactId.value('ec-$i'),
      healthProfileId: const HealthProfileId.value('hp-cov'),
      name: 'Contact $i',
      phone: '+2010000000$i',
      relation: relation,
      isPrimary: primary,
      createdAt: _at,
    );

HealthProfile _health(List<EmergencyContact> contacts, {BloodType? blood}) => HealthProfile(
      id: const HealthProfileId.value('hp-cov'),
      userId: _user,
      bloodType: blood,
      allergies: const [],
      conditions: const [],
      emergencyContacts: contacts,
      updatedAt: _at,
    );

const _summary = AccountSummary(
  id: _user,
  handle: 'jane_doe',
  displayName: 'Jane Doe',
  countryCode: 'EG',
  preferredLanguage: 'en',
  deletionState: 'ACTIVE',
);

void main() {
  late _Account account;
  late _Claim claim;
  late _Api api;
  late _AddContact addContact;
  late _Profiles profiles;
  late _Scans scans;
  late _Accounts accounts;

  setUpAll(() {
    registerFallbackValue(const UpdateProfileInput());
    registerFallbackValue(const UserId.value('x'));
  });

  setUp(() {
    FlavorConfig.init(
      brand: AppBrand.balsm,
      flavor: Flavor.dev,
      servers: const [ServerPreset(label: 'Local', apiBaseUrl: 'http://localhost:5050')],
    );
    account = _Account();
    claim = _Claim();
    api = _Api();
    addContact = _AddContact();
    profiles = _Profiles();
    scans = _Scans();
    accounts = _Accounts();
    when(() => accounts.refresh('self')).thenAnswer((_) async {});
    when(() => account.load()).thenAnswer((_) async => _profile);
    when(() => account.update(any())).thenAnswer((_) async => AppResult.success(null));
    when(() => profiles.getProfile(_user)).thenAnswer((_) async => _health(const []));
    when(() => api.checkHandleAvailability(any()))
        .thenAnswer((_) async => const HandleAvailabilityResponse(available: true));
    when(() => claim.execute(any())).thenAnswer((_) async => AppResult.success('new_handle'));
  });

  List<Override> overrides({UserId? user = _user, bool summary = true}) => [
        currentUserIdProvider.overrideWithValue(user),
        if (summary) accountSummaryProvider.overrideWith((ref) async => _summary),
        accountProfileUseCaseProvider.overrideWithValue(account),
        readAccountRepositoryProvider.overrideWithValue(accounts),
        claimHandleUseCaseProvider.overrideWithValue(claim),
        accountApiProvider.overrideWithValue(api),
        addEmergencyContactUseCaseProvider.overrideWithValue(addContact),
        profileDataSourceProvider.overrideWithValue(profiles),
      ];

  Future<PatientAppState> open(WidgetTester tester, {PatientAppState? state}) async {
    final s = state ?? PatientAppState();
    return pumpScreen(tester, PersonalDetailsScreen(s: s), state: s, overrides: overrides());
  }

  Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(TextField),
      );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> typeHandle(WidgetTester tester, PatientAppState s, String value) async {
    await tester.enterText(field(s.strings.auth.un_label), value);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
  }

  group('profile gaps', () {
    ProviderContainer container(List<Override> extra) {
      final c = ProviderContainer(retry: noProviderRetry, overrides: [...overrides(), ...extra]);
      addTearDown(c.dispose);
      c.listen(profileGapsProvider, (_, __) {});
      return c;
    }

    test('every mandatory field missing is listed', () async {
      when(() => account.load()).thenAnswer((_) async => const ProfileDetails());
      final c = container([healthProfileProvider.overrideWith((ref) async => null)]);
      expect(await c.read(profileGapsProvider.future), ProfileGap.values.toSet());
    });

    test('a complete profile has none', () async {
      final c = container([
        healthProfileProvider.overrideWith((ref) async => _health(const [], blood: BloodType.oPositive)),
      ]);
      expect(await c.read(profileGapsProvider.future), isEmpty);
    });

    test('signed out never nags', () async {
      final c = ProviderContainer(retry: noProviderRetry, overrides: [currentUserIdProvider.overrideWithValue(null)]);
      addTearDown(c.dispose);
      c.listen(profileGapsProvider, (_, __) {});
      expect(await c.read(profileGapsProvider.future), isEmpty);
    });
  });

  testWidgets('opens as a route and goes back', (tester) async {
    final s = await pumpOpener(tester, openPersonalDetails, overrides: overrides(), size: const Size(402, 2600));
    expect(find.byType(PersonalDetailsScreen), findsOne);
    await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_back));
    await tester.pumpAndSettle();
    expect(find.byType(PersonalDetailsScreen), findsNothing);
  });

  testWidgets('saves the edited fields and shows the saved state for two seconds', (tester) async {
    final s = await open(tester);
    await tester.enterText(field(s.strings.onboarding.pf_fname), ' Janet ');
    await tester.enterText(field(s.strings.profile.pd_nid), '123');
    await tapText(tester, s.strings.onboarding.pf_male);
    await tapText(tester, s.strings.profile.pd_save);
    final input = verify(() => account.update(captureAny())).captured.single as UpdateProfileInput;
    expect((input.firstName, input.lastName, input.nationalId), ('Janet', 'Doe', '123'));
    expect((input.gender, input.nationality, input.dateOfBirth), (Gender.male, 'EG', '1990-02-01'));
    expect(s.gender, Gender.male);
    expect(find.text(s.strings.profile.pd_saved), findsWidgets);
    verifyNever(() => claim.execute(any()));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text(s.strings.profile.pd_save), findsOne);
  });

  testWidgets('a failed save says why; offline gets its own copy', (tester) async {
    when(() => account.update(any())).thenAnswer((_) async => AppResult.failure(const OfflineFailure()));
    final s = await open(tester);
    await tapText(tester, s.strings.profile.pd_save);
    expect(find.text(s.strings.common.offline_write), findsOne);

    when(() => account.update(any())).thenAnswer((_) async => AppResult.failure(const ValidationFailure('Too young')));
    ScaffoldMessenger.of(tester.element(find.byType(PersonalDetailsScreen))).removeCurrentSnackBar();
    await tapText(tester, s.strings.profile.pd_save);
    expect(find.text('Too young'), findsOne);
  });

  testWidgets('a changed handle is confirmed, then claimed', (tester) async {
    final s = await open(tester);
    await typeHandle(tester, s, 'New_Handle!');
    expect(find.text(s.strings.auth.un_avail), findsOne);

    // Cancelling restores the claimed handle and saves nothing.
    await tapText(tester, s.strings.profile.pd_save);
    expect(find.text('@jane_doe'), findsOne);
    await expectGuidelines(tester);
    await tapText(tester, s.strings.profile.hc_cancel);
    verifyNever(() => account.update(any()));
    expect(tester.widget<TextField>(field(s.strings.auth.un_label)).controller!.text, 'jane_doe');

    await typeHandle(tester, s, 'new_handle');
    await tapText(tester, s.strings.profile.pd_save);
    await tapText(tester, s.strings.profile.hc_confirm);
    verify(() => claim.execute('new_handle')).called(1);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a refused claim marks the handle taken', (tester) async {
    when(() => claim.execute(any())).thenAnswer((_) async => AppResult.failure(const ConflictFailure('Handle taken')));
    final s = await open(tester);
    await typeHandle(tester, s, 'new_handle');
    await tapText(tester, s.strings.profile.pd_save);
    await tapText(tester, s.strings.profile.hc_confirm);
    expect(find.text(s.strings.auth.un_taken(s.gender)), findsOne);
    expect(find.text('Handle taken'), findsOne);
  });

  testWidgets('a device-only account keeps the handle without claiming it', (tester) async {
    final s = await open(tester, state: PatientAppState()..setAccountMode(AccountMode.deviceOnly));
    await typeHandle(tester, s, 'new_handle');
    await tapText(tester, s.strings.profile.pd_save);
    await tapText(tester, s.strings.profile.hc_confirm);
    verifyNever(() => claim.execute(any()));
    final input = verify(() => account.update(captureAny())).captured.single as UpdateProfileInput;
    expect(input.handle, 'new_handle');
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a bad, taken or missing handle holds Save and says why', (tester) async {
    final s = await open(tester);
    await typeHandle(tester, s, 'ab');
    expect(find.text(s.strings.auth.un_invalid(s.gender)), findsOne);
    await expectGuidelines(tester);
    when(() => api.checkHandleAvailability(any())).thenAnswer((_) async => const HandleAvailabilityResponse());
    await typeHandle(tester, s, 'someone');
    expect(find.text(s.strings.auth.un_taken(s.gender)), findsOne);
    await typeHandle(tester, s, '');
    expect(find.text(s.strings.auth.un_required(s.gender)), findsOne);
    await tester.enterText(field(s.strings.auth.un_label), 'checking_me');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(s.strings.auth.un_checking), findsOne);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tapText(tester, s.strings.profile.pd_save);
    verifyNever(() => account.update(any()));
  });

  testWidgets('an account with no handle or birthday yet: Save asks for one, the picker opens', (tester) async {
    when(() => account.load()).thenAnswer((_) async => const ProfileDetails(gender: Gender.male));
    final s = await open(tester);
    await tapText(tester, s.strings.profile.pd_save);
    expect(find.text(s.strings.auth.un_required(s.gender)), findsOne);
    verifyNever(() => account.update(any()));
    await tapText(tester, s.strings.onboarding.pf_female);
    await tester.tap(find.text('—').first);
    await tester.pumpAndSettle();
    expect(find.text(s.strings.onboarding.dob_title), findsOne);
    await tapText(tester, s.strings.onboarding.dob_confirm);
    // Only nationality and relationship are still unset.
    expect(find.text('—'), findsNWidgets(2));
  });

  testWidgets('a name with digits holds Save and the avatar shows ? with no name', (tester) async {
    when(() => account.load()).thenAnswer((_) async => const ProfileDetails(handle: 'jane_doe'));
    final s = await open(tester);
    expect(find.text('?'), findsOne);
    await tester.enterText(field(s.strings.onboarding.pf_lname), 'x' * 200);
    await tester.pump();
    expect(find.text(s.strings.onboarding.pf_name_long(s.gender)), findsOne);
    await tester.enterText(field(s.strings.onboarding.pf_lname), '1');
    await tester.pump();
    expect(find.text(s.strings.onboarding.pf_name_bad(s.gender)), findsOne);
  });

  testWidgets('date of birth, nationality and relationship are picked', (tester) async {
    final s = await open(tester);
    await tapText(tester, '01 / 02 / 1990');
    expect(find.text(s.strings.onboarding.dob_title), findsOne);
    await tapText(tester, s.strings.onboarding.dob_confirm);

    final eg = CountryCode.tryFromCode('EG')!.demonym(kCatalog);
    final jo = CountryCode.tryFromCode('JO')!.demonym(kCatalog);
    await tapText(tester, eg);
    await expectGuidelines(tester);
    await tester.enterText(find.byType(TextField).last, 'jordan');
    await tester.pumpAndSettle();
    await tapText(tester, jo);
    expect(find.text(jo), findsOne);

    final relation = Relationship.values.first.label(kCatalog);
    await tester.tap(find.text('—').last);
    await tester.pumpAndSettle();
    await expectGuidelines(tester);
    await tapText(tester, relation);
    expect(find.text(relation), findsOne);
    // Reopening marks the current choice.
    await tapText(tester, relation);
    expect(find.byIcon(LucideIcons.checkCircle2), findsWidgets);
  });

  testWidgets('adds an emergency contact and clears the form', (tester) async {
    when(
      () => addContact.execute(
        userId: any(named: 'userId'),
        name: any(named: 'name'),
        phone: any(named: 'phone'),
        relation: any(named: 'relation'),
      ),
    ).thenAnswer((_) async => AppResult.success(_health(const [])));
    final s = await open(tester);
    await tapText(tester, s.strings.profile.pd_add_contact);
    verifyNever(
      () => addContact.execute(userId: any(named: 'userId'), name: any(named: 'name'), phone: any(named: 'phone')),
    );
    await tester.enterText(field(s.strings.profile.pd_em_name), 'Sam');
    final phone = find.descendant(of: find.byType(PhoneField).last, matching: find.byType(TextField));
    await tester.enterText(phone, '١٠٠');
    await tapText(tester, s.strings.profile.pd_add_contact);
    final sent = verify(
      () => addContact.execute(
        userId: _user,
        name: 'Sam',
        phone: captureAny(named: 'phone'),
      ),
    ).captured.single as String;
    expect(sent, contains('100'));
    expect(tester.widget<TextField>(field(s.strings.profile.pd_em_name)).controller!.text, isEmpty);
  });

  testWidgets('a refused contact says why', (tester) async {
    when(
      () => addContact.execute(
        userId: any(named: 'userId'),
        name: any(named: 'name'),
        phone: any(named: 'phone'),
        relation: any(named: 'relation'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const ValidationFailure('No more contacts')));
    final s = await open(tester);
    await tester.enterText(field(s.strings.profile.pd_em_name), 'Sam');
    final phone = find.descendant(of: find.byType(PhoneField).last, matching: find.byType(TextField));
    await tester.enterText(phone, '100');
    await tapText(tester, s.strings.profile.pd_add_contact);
    expect(find.text('No more contacts'), findsOne);
  });

  testWidgets('three contacts: each listed, the add form is gone', (tester) async {
    when(() => profiles.getProfile(_user)).thenAnswer(
      (_) async => _health([
        _contact(1, primary: true),
        _contact(2, relation: 'Old free text'),
        _contact(3, relation: null),
      ]),
    );
    final s = await open(tester);
    expect(find.text(s.strings.profile.pd_primary), findsOne);
    expect(find.textContaining('Old free text · '), findsOne);
    expect(find.text('+20100000003'), findsOne);
    expect(find.text(s.strings.profile.pd_add_contact), findsNothing);
    await expectGuidelines(tester);
  });

  group('QR share sheet', () {
    final snapshot = EmergencyCardSnapshot(
      createdAt: _at,
      bloodType: BloodType.oPositive,
      allergyNames: const ['Penicillin'],
      conditionNames: const ['Asthma'],
    );

    Future<PatientAppState> openSheet(
      WidgetTester tester, {
      QrShareState initial = const QrShareState(),
      bool ok = true,
      UserId? user = _user,
      EmergencyCardSnapshot? data,
      List<Override> extra = const [],
      bool summary = true,
    }) =>
        pumpOpener(
          tester,
          (c) => openQrShare(c, s: AppScope.of(c), name: 'Jane Doe'),
          overrides: [
            ...overrides(user: user, summary: summary),
            emergencySnapshotReaderProvider.overrideWithValue(_Snapshot(data)),
            getQrScanHistoryUseCaseProvider.overrideWithValue(scans),
            qrShareControllerProvider.overrideWith(() => _Qr(initial, ok: ok)),
            ...extra,
          ],
        );

    testWidgets('signed out: locked, generate disabled, closes', (tester) async {
      final s = await openSheet(tester, user: null);
      expect(find.text(s.strings.emergency.eqr_signin_required), findsOne);
      await expectGuidelines(tester);
      await tester.tap(find.bySemanticsLabel(s.strings.common.a11y_close));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.emergency.eqr_title), findsNothing);
    });

    testWidgets('generate mints; an empty profile is nudged', (tester) async {
      final s = await openSheet(tester);
      expect(find.text(s.strings.emergency.eqr_help_empty(s.gender)), findsOne);
      expect(find.text('@jane_doe'), findsOne);
      await expectGuidelines(tester);
      await tapText(tester, s.strings.emergency.eqr_generate);
      expect(find.text(s.strings.emergency.eqr_revoke), findsOne);
      expect(find.text('https://example.test/e/jti-cov'), findsOne);
    });

    testWidgets('a mint failure is shown', (tester) async {
      final s = await openSheet(tester, ok: false, data: snapshot);
      expect(find.text(s.strings.emergency.eqr_help_create(s.gender)), findsOne);
      await tapText(tester, s.strings.emergency.eqr_generate);
      expect(find.text('Mint refused'), findsOne);
      await expectGuidelines(tester);
    });

    testWidgets('an account that fails to load says so', (tester) async {
      final s = await openSheet(
        tester,
        summary: false,
        extra: [accountSummaryProvider.overrideWith((ref) async => throw StateError('401'))],
      );
      expect(find.text(s.strings.profile.acct_load_failed), findsOne);
    });

    testWidgets('copy and revoke toast what happened', (tester) async {
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)), data: snapshot);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        copied = (call.arguments as Map?)?['text'] as String? ?? copied;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await expectGuidelines(tester);
      await tester.tap(find.text(s.strings.emergency.eqr_copy));
      await tester.pump();
      expect(copied, 'https://example.test/e/jti-cov#k=test');
      expect(find.text(s.strings.emergency.eqr_link_copied), findsOne);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(s.strings.emergency.eqr_link_copied), findsNothing);
      await tester.tap(find.text(s.strings.emergency.eqr_revoke));
      await tester.pumpAndSettle();
      expect(find.text(s.strings.emergency.eqr_revoked_toast), findsOne);
      expect(find.text(s.strings.emergency.eqr_generate), findsOne);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('the QR reads its card aloud', (tester) async {
      final handle = tester.ensureSemantics();
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)), data: snapshot);
      final said = <String>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
          (m) async {
        final data = (m as Map?)?['data'] as Map?;
        said.add('${data?['message']}');
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null),
      );
      tester.semantics.tap(find.semantics.byLabel(s.strings.emergency.a11y_qr));
      await tester.pump();
      expect(said.join(), allOf(contains('Jane Doe.'), contains('Penicillin'), contains('Asthma')));
      handle.dispose();
    });

    testWidgets('rotate asks first, then says whether it worked', (tester) async {
      for (final ok in [true, false]) {
        final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)), ok: ok);
        await tapText(tester, s.strings.emergency.eqr_rotate);
        await tapText(tester, s.strings.common.cancel);
        await tapText(tester, s.strings.emergency.eqr_rotate);
        await tapText(tester, s.strings.emergency.eqr_rotate_yes);
        final toast = {
          true: s.strings.emergency.eqr_rotated_toast,
          false: s.strings.emergency.eqr_rotate_failed(s.gender),
        }[ok]!;
        expect(find.text(toast), findsOne);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('revoking and rotating show a busy button', (tester) async {
      final s = await pumpScreen(tester, const SizedBox());
      for (final busy in [
        QrShareState(mint: _mint(null), revoking: true),
        QrShareState(mint: _mint(null), rotating: true),
        const QrShareState(minting: true),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await pumpScreen(
          tester,
          Builder(
            builder: (c) => TextButton(onPressed: () => openQrShare(c, s: s, name: ''), child: const Text('open')),
          ),
          state: s,
          overrides: [
            ...overrides(),
            emergencySnapshotReaderProvider.overrideWithValue(_Snapshot(null)),
            qrShareControllerProvider.overrideWith(() => _Qr(busy)),
          ],
        );
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(Spinner), findsOne);
      }
    });

    testWidgets('a countdown says how long is left, and expired offers a new code', (tester) async {
      for (final left in [const Duration(days: 2), const Duration(hours: 3), const Duration(minutes: 5)]) {
        final s = await openSheet(
          tester,
          initial: QrShareState(mint: _mint(_at.add(const Duration(days: 4000))), remaining: left),
        );
        final unit = {2880: 'd ', 180: 'h ', 5: 'm '}[left.inMinutes]!;
        expect(find.textContaining(unit), findsOne);
        expect(find.text(s.strings.emergency.eqr_rotate), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(_at)));
      expect(find.text(s.strings.emergency.eqr_expired), findsOne);
      await expectGuidelines(tester);
      await tapText(tester, s.strings.emergency.eqr_generate_new);
      expect(find.text(s.strings.emergency.eqr_generate), findsOne);
    });

    testWidgets('scan history lists each resolve, or says there are none', (tester) async {
      when(() => scans()).thenAnswer(
        (_) async => AppResult.success([
          QrScanEntry(tokenId: 't', resolvedAt: _at, client: 'web'),
          QrScanEntry(tokenId: 't', resolvedAt: _at, client: 'app'),
          QrScanEntry(tokenId: 't', resolvedAt: _at, client: 'unknown'),
        ]),
      );
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)));
      await tapText(tester, s.strings.emergency.eqr_scan_history);
      expect(find.text(s.strings.emergency.eqr_scan_client_web), findsOne);
      expect(find.text(s.strings.emergency.eqr_scan_client_app), findsOne);
      expect(find.text(s.strings.emergency.eqr_scan_client_unknown), findsOne);
      await expectGuidelines(tester);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      when(() => scans()).thenAnswer((_) async => AppResult.failure(const NetworkFailure()));
      await tapText(tester, s.strings.emergency.eqr_scan_history);
      expect(find.text(s.strings.emergency.eqr_scans_empty), findsOne);
    });

    /// Taps [label] and lets the real image encoding finish.
    Future<void> export(WidgetTester tester, String label) async {
      await tester.runAsync(() async {
        await tester.tap(find.text(label));
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('saves the image to the gallery', (tester) async {
      final calls = <String>[];
      mockChannel(tester, 'gal', (c) async {
        calls.add(c.method);
        return true;
      });
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)));
      await export(tester, s.strings.emergency.eqr_save);
      expect(calls, contains('putImageBytes'));
      expect(find.text(s.strings.emergency.eqr_saved_toast), findsOne);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a refused photo permission offers Settings; another failure is generic', (tester) async {
      var code = 'PERMISSION_DENIED';
      mockChannel(
        tester,
        'gal',
        (c) async => {'requestPermission': true, 'hasAccess': true}[c.method] ?? (throw PlatformException(code: code)),
      );
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)));
      await export(tester, s.strings.emergency.eqr_save);
      expect(find.text(s.strings.emergency.eqr_save_denied), findsOne);
      ScaffoldMessenger.of(tester.element(find.text('open'))).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      code = 'NOT_ENOUGH_SPACE';
      await export(tester, s.strings.emergency.eqr_save);
      expect(find.text(s.strings.emergency.eqr_save_failed), findsOne);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('shares the image', (tester) async {
      final calls = <String>[];
      mockChannel(tester, 'dev.fluttercommunity.plus/share', (c) async {
        calls.add(c.method);
        return 'ok';
      });
      mockChannel(tester, 'plugins.flutter.io/path_provider', (c) async => '.dart_tool');
      final s = await openSheet(tester, initial: QrShareState(mint: _mint(null)));
      await export(tester, s.strings.emergency.eqr_share);
      expect(calls, isNotEmpty);
    });
  });
}
