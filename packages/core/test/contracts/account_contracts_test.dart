// Constructed without const, so that the constructors run.
// ignore_for_file: prefer_const_constructors
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements ReadAccountRepository {}

void main() {
  final json = <String, dynamic>{
    'id': 'u',
    'handle': 'h',
    'displayName': 'n',
    'countryCode': 'EG',
    'preferredLanguage': 'en',
    'deletionState': 'PENDING',
  };

  test('AccountSummary round-trips JSON and compares by every field', () {
    final summary = AccountSummary.fromJson(json);
    expect(summary.toJson(), json);
    expect(summary, AccountSummary.fromJson(json));
    expect(summary.hashCode, AccountSummary.fromJson(json).hashCode);
    expect(summary.copyWith(), summary);
    for (final changed in [
      summary.copyWith(handle: 'x'),
      summary.copyWith(displayName: 'x'),
      summary.copyWith(countryCode: 'SA'),
      summary.copyWith(preferredLanguage: 'ar'),
      summary.copyWith(deletionState: 'ACTIVE'),
    ]) {
      expect(changed, isNot(summary));
    }
  });

  test('a missing deletion state reads as ACTIVE', () {
    expect(AccountSummary.fromJson({...json}..remove('deletionState')).deletionState, 'ACTIVE');
  });

  test('the repository must be provided at bootstrap', () {
    final container = ProviderContainer(retry: noProviderRetry);
    addTearDown(container.dispose);
    expect(() => container.read(readAccountRepositoryProvider), throwsA(anything));
  });

  testWidgets('refreshAccountSummary refreshes the server copy and reads it again', (tester) async {
    final repo = _Repo();
    var name = 'before';
    when(() => repo.getAccount('self'))
        .thenAnswer((_) async => AccountSummary.fromJson({...json, 'displayName': name}));
    when(() => repo.refresh('self')).thenAnswer((_) async => name = 'after');
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readAccountRepositoryProvider.overrideWithValue(repo),
          currentUserIdProvider.overrideWithValue(UserId.value('u')),
        ],
        child: Consumer(
          builder: (_, r, __) {
            ref = r;
            r.watch(accountSummaryProvider);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(ref.read(accountSummaryProvider).value!.displayName, 'before');

    await refreshAccountSummary(ref);
    await tester.pumpAndSettle();

    expect(ref.read(accountSummaryProvider).value!.displayName, 'after');
  });
}
