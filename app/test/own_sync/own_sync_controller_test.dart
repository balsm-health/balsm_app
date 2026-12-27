import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/own_sync_choices.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_owed.dart';
import 'package:app/balsm_app/own_sync/own_sync_runner.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// What the screens rely on, with two pretend phones and a pretend cloud.
void main() {
  var time = DateTime.utc(2026, 5);
  late MemorySyncStore cloud;
  late SyncPhone a;

  setUp(() async {
    time = DateTime.utc(2026, 5);
    cloud = MemorySyncStore(now: () => time = time.add(const Duration(milliseconds: 10)));
    a = await SyncPhone.create(cloud);
  });

  OwnSyncState careOf(SyncPhone phone) => phone.sync.stateOf(SyncKind.care).state;

  group('turning on', () {
    test('sends nothing before a kind is chosen', () async {
      await a.addProvider('x');
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(cloud.objectsOf(a.sync.clouds[drive]!.setId), hasLength(1));
    });

    test('records that the patient agreed', () async {
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(a.sync.agreements, contains(SyncPolicy.selfProfile));
    });

    test('adds new profiles automatically, as designed', () async {
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(a.policy.addsNewProfiles, isTrue);
    });

    test('a child takes part', () async {
      await a.addMember('child', born: '2020-01-01');
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(a.policy.takesPart('child'), isTrue);
    });

    test('an adult does not, until they agreed', () async {
      await a.addMember('adult', born: '1970-01-01');
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(a.policy.takesPart('adult'), isFalse);
    });

    test('an adult takes part once the patient said that they agree', () async {
      await a.addMember('adult', born: '1970-01-01');
      await a.controller.turnOn(drive, password: 'invented-password');
      await a.controller.agreeFor('adult');
      expect(a.policy.takesPart('adult'), isTrue);
    });

    test('an adult stays out when a run looks for new profiles', () async {
      await a.addMember('adult', born: '1970-01-01');
      await a.turnOn();
      await a.controller.syncNow();
      expect(a.policy.takesPart('adult'), isFalse);
    });

    test('fails while a restore is not settled', () {
      a.isRestoring = true;
      expect(a.controller.turnOn(drive), throwsA(isA<OwnSyncBusyException>()));
    });

    test('without the cloud, sync stays off', () async {
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await expectLater(a.controller.turnOn(drive), throwsA(isA<SyncOfflineException>()));
      expect(a.sync.isOn, isFalse);
    });

    test('with the flag off, nothing can be turned on', () async {
      await a.flags.setOverride(AppFlags.ownCloudSync, false);
      expect(a.controller.turnOn(drive), throwsStateError);
    });
  });

  group('states', () {
    test('a kind that is not chosen is off', () async {
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(careOf(a), OwnSyncState.off);
    });

    test('a kind is synced once it was sent', () async {
      await a.turnOn();
      expect(careOf(a), OwnSyncState.synced);
    });

    test('a change here makes it not synced', () async {
      await a.turnOn();
      await a.addProvider('x');
      await a.controller.hasChanges();
      expect(careOf(a), OwnSyncState.notSyncedYet);
    });

    test('offline is said', () async {
      await a.turnOn();
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await a.controller.syncQuietly();
      expect(careOf(a), OwnSyncState.offline);
    });

    test('waiting for Wi-Fi is said', () async {
      await a.turnOn();
      a.isOnWifi = false;
      await a.controller.syncQuietly();
      expect(careOf(a), OwnSyncState.waitingForWifi);
    });

    test('"Sync now" also runs on mobile data', () async {
      await a.turnOn();
      a.isOnWifi = false;
      await a.controller.syncNow();
      expect(careOf(a), OwnSyncState.synced);
    });

    test('after a restart the last result still stands', () async {
      await a.turnOn();
      a.container.invalidate(ownSyncProvider);
      a.sync;
      await a.refresh();
      expect(careOf(a), OwnSyncState.synced);
    });

    test('turned off while offline, it waits to be removed', () async {
      await a.addProvider('x');
      await a.turnOn();
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await a.controller.choose({drive: false}, [SyncKind.care]);
      expect(careOf(a), OwnSyncState.waitingToRemove);
    });

    test('with the flag off, nothing runs', () async {
      await a.turnOn();
      await a.flags.setOverride(AppFlags.ownCloudSync, false);
      final before = cloud.calls;
      await a.controller.syncNow();
      expect(cloud.calls, before);
    });

    test('while the background task runs, the app leaves the cloud alone', () async {
      await a.turnOn();
      final task = a.lock();
      await task.tryAcquire();
      final before = cloud.calls;
      await a.controller.syncQuietly();
      await task.release();
      expect(cloud.calls, before);
    });
  });

  group('stopping', () {
    test('a stopped run leaves the kind not synced', () async {
      await a.controller.turnOn(drive, password: 'invented-password');
      cloud.onCall = (_, {required done}) => a.controller.stop();
      await a.controller.choose({drive: true}, [SyncKind.care]);
      expect(careOf(a), OwnSyncState.notSyncedYet);
    });

    test('nothing runs by itself after a stop', () async {
      await a.turnOn();
      a.controller.stop();
      final before = cloud.calls;
      await a.controller.syncQuietly();
      expect(cloud.calls, before);
    });

    test('"Sync now" carries on', () async {
      await a.turnOn();
      a.controller.stop();
      await a.controller.syncNow();
      expect(a.sync.isStopped, isFalse);
    });
  });

  group('joining', () {
    late SyncPhone b;
    setUp(() async {
      await a.addProvider('from-a');
      await a.turnOn();
      b = await SyncPhone.create(cloud, name: 'b');
      await b.addProvider('from-b');
    });

    test('the account finds its own copy', () async {
      expect((await b.controller.find(drive, isDeviceOnly: false)).isMine, isTrue);
    });

    test("another account's copy is only mentioned", () async {
      final other = await SyncPhone.create(cloud, name: 'c', user: 'somebody');
      expect(
        await other.controller.find(drive, isDeviceOnly: false),
        isA<OwnSyncFound>().having((f) => f.copy, 'copy', isNull).having((f) => f.hasOthers, 'others', isTrue),
      );
    });

    test('a device-only account is offered it, without a claim that it is its own', () async {
      final other = await SyncPhone.create(cloud, name: 'c', user: 'device-only');
      expect(
        await other.controller.find(drive, isDeviceOnly: true),
        isA<OwnSyncFound>().having((f) => f.copy, 'copy', isNotNull).having((f) => f.isMine, 'mine', isFalse),
      );
    });

    test('brings what the other phone has', () async {
      await b.joinWith();
      expect(await b.providers(), ['from-a', 'from-b']);
    });

    test('sends what only this phone has', () async {
      await b.joinWith();
      await a.controller.syncNow();
      expect(await a.providers(), ['from-a', 'from-b']);
    });

    test('tells the open screens to read again', () async {
      await b.joinWith();
      expect(b.container.read(dataRevisionProvider), isPositive);
    });

    test('a wrong password does not open it', () async {
      expect(b.joinWith('another-password'), throwsA(isA<SyncWrongKeyException>()));
    });

    test('says before what will arrive', () async {
      final copy = (await b.controller.find(drive, isDeviceOnly: false)).copy!;
      final keys = await copy.header!.openWithPassword('invented-password');
      expect((await b.controller.preview(drive, copy, keys))!.arriving, {SyncKind.care: 1});
    });

    test('a kind turned off on one phone is off on the other', () async {
      await b.joinWith();
      await b.controller.choose({drive: false}, [SyncKind.care]);
      await a.controller.syncNow();
      expect(a.policy.isOn(SyncPolicy.selfProfile, SyncKind.care), isFalse);
    });

    test('and its data stays on both', () async {
      await b.joinWith();
      await b.controller.choose({drive: false}, [SyncKind.care]);
      await a.controller.syncNow();
      expect(await a.providers(), contains('from-a'));
    });

    test('a new backup password opens the copy', () async {
      await a.controller.passwordChanged('another-password');
      await a.controller.syncNow();
      await b.joinWith('another-password');
      expect(b.sync.isOn, isTrue);
    });

    test('a phone without the key asks for the password', () async {
      await b.joinWith();
      await b.ports.vault.delete(b.sync.clouds[drive]!.setId, everywhere: false);
      await b.controller.syncNow();
      expect(b.sync.cloudState(drive), OwnSyncState.needsPassword);
    });

    test('and goes on once it was typed', () async {
      await b.joinWith();
      await b.ports.vault.delete(b.sync.clouds[drive]!.setId, everywhere: false);
      final copy = await b.controller.copyInUse(drive);
      await b.controller.unlock(drive, await copy!.header!.openWithPassword('invented-password'));
      expect(b.sync.cloudState(drive), OwnSyncState.synced);
    });

    test('"Stop on this phone" leaves the other phone syncing', () async {
      await b.joinWith();
      await b.controller.stopHere(drive);
      await a.controller.syncNow();
      expect(careOf(a), OwnSyncState.synced);
    });

    test('"Delete the copy for all my phones" tells the other phone', () async {
      await b.joinWith();
      await b.controller.deleteCopy(drive);
      await a.controller.syncNow();
      expect(a.sync.cloudState(drive), OwnSyncState.copyGone);
    });

    test('starting again keeps the choices', () async {
      await a.controller.startAgain(drive, password: 'invented-password');
      expect(a.policy.isOn(SyncPolicy.selfProfile, SyncKind.care), isTrue);
    });

    test('starting again deletes the former copy', () async {
      final former = a.sync.clouds[drive]!.setId;
      await a.controller.startAgain(drive, password: 'invented-password');
      expect(cloud.objectsOf(former), isEmpty);
    });
  });

  group('choices', () {
    setUp(() async {
      await a.addMember('child', born: '2020-01-01');
      await a.addMember('adult', born: '1970-01-01');
      await a.turnOn();
    });

    OwnSyncChoices of(Set<String> profiles) => OwnSyncChoices(a.sync, profiles: profiles);

    test('a child follows "All profiles"', () => expect(of({'child'}).isOwn(SyncKind.care), isFalse));

    test('an own choice is shown as one', () async {
      await a.controller.choose({drive: false}, [SyncKind.care], profiles: {'child'});
      expect(of({'child'}).isOwn(SyncKind.care), isTrue);
    });

    test('two people with different choices are mixed', () async {
      await a.controller.choose({drive: false}, [SyncKind.care], profiles: {'child'});
      expect(of({'child', SyncPolicy.selfProfile}).isMixed(SyncKind.care), isTrue);
    });

    test('"Use the same as all profiles" ends it', () async {
      await a.controller.choose({drive: false}, [SyncKind.care], profiles: {'child'});
      await a.controller.followAll([SyncKind.care], {'child'});
      expect(of({'child'}).isOwn(SyncKind.care), isFalse);
    });

    test('someone who does not sync has a choice of their own', () {
      expect(of({'adult'}).isOwn(SyncKind.care), isTrue);
    });

    test('a first choice for someone brings only that kind', () async {
      await a.controller.agreeFor('adult', follows: false);
      await a.controller.choose({drive: true}, [SyncKind.medical], profiles: {'adult'});
      expect(of({'adult'}).cloudsOf(SyncKind.care), isEmpty);
    });

    group('an adult who was never asked never takes part:', () {
      Future<void> careFor(Set<String> profiles, {required bool isOn}) =>
          a.controller.choose({drive: isOn}, [SyncKind.care], profiles: profiles);

      test('by "Use the same as all profiles"', () async {
        await a.controller.followAll([SyncKind.care], {'adult'});
        expect(a.policy.takesPart('adult'), isFalse);
      });

      test('by turning a kind on for them', () async {
        await careFor({'adult'}, isOn: true);
        expect(a.policy.takesPart('adult'), isFalse);
      });

      test('by turning a kind on for a child and them', () async {
        await careFor({'child', 'adult'}, isOn: true);
        expect(a.policy.takesPart('adult'), isFalse);
      });

      test('by turning a kind off for them', () async {
        await careFor({'adult'}, isOn: false);
        expect(a.policy.takesPart('adult'), isFalse);
      });

      test('so a kind turned on for everyone later does not sync for them', () async {
        await careFor({'child', 'adult'}, isOn: false);
        await a.controller.choose({drive: true}, [SyncKind.medical]);
        expect(a.policy.isOn('adult', SyncKind.medical), isFalse);
      });

      test('by "Add new profiles automatically"', () async {
        await a.controller.addNewProfiles(isOn: false);
        await a.controller.addNewProfiles(isOn: true);
        expect(a.policy.takesPart('adult'), isFalse);
      });
    });

    test('a choice for a child and an adult still counts for the child', () async {
      await a.controller.choose({drive: false}, [SyncKind.care], profiles: {'child', 'adult'});
      expect(a.policy.isOn('child', SyncKind.care), isFalse);
    });

    test('the switch for new profiles is kept', () async {
      await a.controller.addNewProfiles(isOn: false);
      expect(a.policy.addsNewProfiles, isFalse);
    });
  });

  group('when the account changes', () {
    setUp(() async {
      await a.addProvider('x');
      await a.turnOn();
    });

    Future<void> becomes(String user) async {
      a.user = UserId.value(user);
      a.container.invalidate(currentUserIdProvider);
      await a.refresh();
    }

    Future<void> merge() async {
      await a.sql("INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES ('other', 'server', 1, '1')");
      await mergeOwner(a.db, from: 'user', to: 'server');
      await becomes('server');
    }

    test('going online keeps the copy', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await rekeyOwner(a.db, from: 'user', to: 'server', dropOutbox: true);
      await becomes('server');
      expect(a.sync.clouds[drive]?.setId, setId);
    });

    test('and goes on syncing', () async {
      await rekeyOwner(a.db, from: 'user', to: 'server', dropOutbox: true);
      await becomes('server');
      await a.controller.syncNow();
      expect(careOf(a), OwnSyncState.synced);
    });

    test('merging into another account pauses it', () async {
      await merge();
      await a.controller.syncNow();
      expect(a.sync.cloudState(drive), OwnSyncState.pausedAccount);
    });

    test('until the patient has seen the choices again', () async {
      await merge();
      await a.controller.carryOn();
      expect(careOf(a), OwnSyncState.synced);
    });
  });

  group('when the account leaves this phone', () {
    setUp(() => a.turnOn());

    Future<void> end({required bool deletesCopies}) =>
        endOwnSyncOf('user', db: a.db, ports: a.ports, deletesCopies: deletesCopies);

    test('the copy stays', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await end(deletesCopies: false);
      expect(cloud.objectsOf(setId), isNotEmpty);
    });

    test('its key does not', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await end(deletesCopies: false);
      expect(await a.ports.vault.read(setId), isNull);
    });

    test('a deleted account takes the copy with it', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await end(deletesCopies: true);
      expect(cloud.objectsOf(setId), isEmpty);
    });

    test('a copy out of reach is deleted later', () async {
      final setId = a.sync.clouds[drive]!.setId;
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await end(deletesCopies: true);
      cloud.onCall = null;
      await OwnSyncOwed(a.ports).retry();
      expect(cloud.objectsOf(setId), isEmpty);
    });

    test('signed out, nothing runs', () async {
      a.user = null;
      a.container.invalidate(currentUserIdProvider);
      final before = cloud.calls;
      await a.controller.syncNow();
      expect(cloud.calls, before);
    });
  });
}
