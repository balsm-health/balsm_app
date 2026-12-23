import 'dart:async';

import 'package:core/core.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:emergency_card/src/i18n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Resolve extends Mock implements ResolveEmergencyQrTokenUseCase {}

ProfileQrPayload _payload({String? name, String? dateOfBirth, String? gender}) => ProfileQrPayload(
      name: name,
      dateOfBirth: dateOfBirth,
      gender: gender,
      lang: 'en',
      createdAt: DateTime.utc(2000),
    );

void main() {
  final m = emergencyCardStrings.current;
  late _Resolve resolve;

  setUp(() => resolve = _Resolve());

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  Future<void> pump(WidgetTester tester, Future<AppResult<ResolvedProfileQr>> Function() answer) async {
    when(() => resolve.call(tokenId: 't', keyBase64Url: 'key')).thenAnswer((_) => answer());
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [resolveEmergencyQrTokenUseCaseProvider.overrideWithValue(resolve)],
        // Not const, so the constructor runs.
        // ignore: prefer_const_constructors
        child: MaterialApp(home: PublicEmergencyResolveScreen(tokenId: 't', keyOverride: 'key')),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<AppResult<ResolvedProfileQr>> ok(ProfileQrPayload? payload) async =>
      AppResult.success((payload: payload, type: 'profile'));

  testWidgets('shows each field as one node under a heading', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, () => ok(_payload(name: 'Test Person', dateOfBirth: '2000-01-01', gender: 'other')));
    expect(tester.getSemantics(find.text(m.profileHeading)), isSemantics(isHeader: true));
    expect(tester.getSemantics(find.text('Test Person')).label, '${m.fieldName}\nTest Person');
    expect(tester.getSemantics(find.text('2000-01-01')).label, '${m.fieldDateOfBirth}\n2000-01-01');
    expect(tester.getSemantics(find.text('other')).label, '${m.fieldGender}\nother');
    await expectAccessible(tester);
    semantics.dispose();
  });

  testWidgets('empty: a profile with no identity shows only the heading', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, () => ok(_payload(name: '')));
    expect(find.text(m.profileHeading), findsOneWidget);
    expect(find.text(m.fieldName), findsNothing);
    expect(find.text(m.fieldDateOfBirth), findsNothing);
    expect(find.text(m.fieldGender), findsNothing);
    await expectAccessible(tester);
    semantics.dispose();
  });

  testWidgets('a legacy code asks for a refresh', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, () => ok(null));
    expect(find.text(m.needsRefresh), findsOneWidget);
    expect(find.text(m.needsRefreshBody), findsOneWidget);
    await expectAccessible(tester);
    semantics.dispose();
  });

  testWidgets('a failure shows its message', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, () async => AppResult.failure(const NotFoundFailure('QR is not valid')));
    expect(find.text('QR is not valid'), findsOneWidget);
    expect(find.text(m.qrUnavailable), findsOneWidget);
    await expectAccessible(tester);
    semantics.dispose();
  });

  testWidgets('loading is labelled, then a thrown error is just "unavailable"', (tester) async {
    final semantics = tester.ensureSemantics();
    final answer = Completer<AppResult<ResolvedProfileQr>>();
    await pump(tester, () => answer.future);
    expect(find.byType(BalsmLoadingIndicator), findsOneWidget);
    await expectAccessible(tester);
    answer.completeError(Exception('internal detail'));
    await tester.pumpAndSettle();
    expect(find.text(m.unavailable), findsOneWidget);
    expect(find.textContaining('internal detail'), findsNothing);
    semantics.dispose();
  });

  testWidgets('without a key it resolves with an empty one', (tester) async {
    when(() => resolve.call(tokenId: 't', keyBase64Url: ''))
        .thenAnswer((_) async => AppResult.failure(const ValidationFailure('Invalid or missing decryption key')));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [resolveEmergencyQrTokenUseCaseProvider.overrideWithValue(resolve)],
        child: const MaterialApp(home: PublicEmergencyResolveScreen(tokenId: 't')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Invalid or missing decryption key'), findsOneWidget);
  });

  test('a request is equal, and hashes equally, by token and key', () {
    const a = EmergencyQrRequest(tokenId: 't', keyBase64Url: 'k');
    // ignore: prefer_const_constructors, a second instance is the point
    final b = EmergencyQrRequest(tokenId: 't', keyBase64Url: 'k');
    expect(b, a);
    expect(b.hashCode, a.hashCode);
    expect(a == const EmergencyQrRequest(tokenId: 't', keyBase64Url: 'x'), isFalse);
  });

  test('locale-explicit strings load Arabic and ignore the region', () async {
    await emergencyCardStrings.loadFor(const Locale('ar'));
    expect(emergencyCardMessagesOf('ar-EG').title, 'بطاقة الطوارئ');
    expect(emergencyCardMessagesOf('en').title, 'Emergency card');
  });
}
