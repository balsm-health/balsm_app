import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_backup_erasure.dart';
import 'support/fake_deletion_api.dart';

/// Account deletion erases the account from the encrypted cloud backup once
/// the server has accepted it, and a cancelled deletion backs the data up
/// again. A backup problem never changes the outcome of the deletion.
void main() {
  late FakeBackupErasure backup;
  late FakeDeletion api;

  ProviderContainer container({String? user = 'u1', DeletionApi? deletionApi}) {
    final c = ProviderContainer(
      overrides: [
        deletionApiProvider.overrideWithValue(deletionApi ?? api),
        backupErasurePortProvider.overrideWithValue(backup),
        currentUserIdProvider.overrideWithValue(user == null ? null : UserId.value(user)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    backup = FakeBackupErasure();
    api = FakeDeletion(
      requireReauth: false,
      intake: DeletionIntakeResponse(graceUntil: DateTime.utc(2030)),
    );
  });

  group('request deletion', () {
    test('erases the account once after the server schedules it', () async {
      final result = await container().read(requestDeletionUseCaseProvider).call();

      expect(result, isA<AppSuccess<DeletionIntakeResult>>());
      expect(backup.erased, ['u1']);
    });

    test('never erases when the request fails', () async {
      api.intakeError = httpError(500);

      final result = await container().read(requestDeletionUseCaseProvider).call();

      expect(result, isA<AppFailureResult<DeletionIntakeResult>>());
      expect(backup.erased, isEmpty);
    });

    test('does not erase while the emailed confirmation is pending', () async {
      api.intake = const DeletionIntakeResponse(graceUntil: null, confirmation: 'email');

      await container().read(requestDeletionUseCaseProvider).call();

      expect(backup.erased, isEmpty);
    });

    test('does nothing without an account on the phone (public entry)', () async {
      await container(user: null).read(requestDeletionUseCaseProvider).call();

      expect(backup.erased, isEmpty);
    });

    test('a backup failure does not fail the accepted deletion', () async {
      backup.failing = true;

      final result = await container().read(requestDeletionUseCaseProvider).call();

      expect(result, isA<AppSuccess<DeletionIntakeResult>>());
    });
  });

  group('delete account now', () {
    test('erases the account once after the server deletes it', () async {
      final result = await container().read(deleteAccountNowUseCaseProvider).call();

      expect(result, isA<AppSuccess<bool>>());
      expect(backup.erased, ['u1']);
    });

    test('never erases on failure or when the server does not offer it', () async {
      api.immediateError = httpError(500);
      await container().read(deleteAccountNowUseCaseProvider).call();
      api.immediateError = httpError(404);
      await container().read(deleteAccountNowUseCaseProvider).call();

      expect(backup.erased, isEmpty);
    });

    test('a backup failure does not fail the deletion', () async {
      backup.failing = true;

      final result = await container().read(deleteAccountNowUseCaseProvider).call();

      expect(result, isA<AppSuccess<bool>>());
    });
  });

  group('status refresh', () {
    test('a newly scheduled deletion (link confirmed elsewhere) triggers erasure once', () async {
      api.statusResponse = DeletionStatusResponse(state: 'scheduled', graceUntil: DateTime.utc(2030));

      final result = await container().read(loadDeletionStatusUseCaseProvider).call();

      expect(result, isA<AppSuccess<DeletionStatus>>());
      expect(backup.erased, ['u1']);
    });

    test('none or an unknown state never lets an account back in (the server answers none after a purge)', () async {
      await container().read(loadDeletionStatusUseCaseProvider).call();
      api.statusResponse = const DeletionStatusResponse(state: 'something_new');
      await container().read(loadDeletionStatusUseCaseProvider).call();

      expect(backup.erased, isEmpty);
      expect(backup.cancelled, isEmpty);
    });

    test('awaiting the email erases nothing and changes nothing', () async {
      api.statusResponse = const DeletionStatusResponse(state: 'awaiting_email_confirmation');
      await container().read(loadDeletionStatusUseCaseProvider).call();

      expect(backup.erased, isEmpty);
      expect(backup.cancelled, isEmpty);
    });

    test('a failed status read erases nothing', () async {
      api.statusError = httpError(500);

      await container().read(loadDeletionStatusUseCaseProvider).call();

      expect(backup.erased, isEmpty);
    });
  });

  group('cancel deletion', () {
    test('tells the backup once after the server confirms', () async {
      final result = await container().read(cancelDeletionUseCaseProvider).call();

      expect(result, isA<AppSuccess<DeletionState>>());
      expect(backup.cancelled, ['u1']);
    });

    test('never tells the backup when the cancel fails', () async {
      final result = await container(deletionApi: _CancelFails()).read(cancelDeletionUseCaseProvider).call();

      expect(result, isA<AppFailureResult<DeletionState>>());
      expect(backup.cancelled, isEmpty);
    });

    test('a backup failure does not fail the cancel', () async {
      backup.failing = true;

      final result = await container().read(cancelDeletionUseCaseProvider).call();

      expect(result, isA<AppSuccess<DeletionState>>());
    });
  });
}

class _CancelFails extends FakeDeletion {
  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) async => throw httpError(409);
}
