import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/adult_agreement.dart';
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

    test('or not, when the switch was turned off before', () async {
      await a.controller.addNewProfiles(isOn: false);
      await a.controller.turnOn(drive, password: 'invented-password');
      expect(a.policy.addsNewProfiles, isFalse);
    });

    test('that switch is remembered before anything syncs', () async {
      await a.controller.addNewProfiles(isOn: false);
      expect(OwnSyncChoices(a.sync).addsNewProfiles, isFalse);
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

    group('on mobile data that the patient does not allow', () {
      setUp(() async {
        await a.turnOn();
        a.isOnWifi = false;
      });

      test('a new choice waits for Wi-Fi', () async {
        await a.controller.choose({drive: true}, [SyncKind.medical]);
        expect(careOf(a), OwnSyncState.waitingForWifi);
      });

      test('a copy joined waits for Wi-Fi', () async {
        final b = await SyncPhone.create(cloud, name: 'b');
        b.isOnWifi = false;
        await b.joinWith();
        expect(await b.providers(), isEmpty);
      });

      test('"Start again" sends no data', () async {
        await a.controller.startAgain(drive, password: 'invented-password');
        expect(cloud.objectsOf(a.sync.clouds[drive]!.setId), hasLength(1));
      });

      test('a password typed waits for Wi-Fi', () async {
        final keys = await a.ports.vault.read(a.sync.clouds[drive]!.setId);
        await a.controller.unlock(drive, keys!);
        expect(careOf(a), OwnSyncState.waitingForWifi);
      });

      test('"Carry on" after an account change waits for Wi-Fi', () async {
        await a.controller.carryOn();
        expect(careOf(a), OwnSyncState.waitingForWifi);
      });

      test('the first look is finished all the same', () async {
        await a.sql('UPDATE own_sync_account SET full_scan = 1');
        await a.sql("INSERT INTO own_sync_dirty (tbl, item_id, at) VALUES ('care_provider', 'none', 0)");
        await a.controller.syncQuietly();
        expect(await a.count('own_sync_dirty'), 0);
      });
    });

    test('in another Google account it says so', () async {
      await a.turnOn();
      a.signedInTo = MemorySyncStore(now: () => time, account: 'other');
      await a.controller.syncNow();
      expect(a.sync.cloudState(drive), OwnSyncState.otherAccount);
    });

    test('the flag turned off stops a run under way', () async {
      await a.turnOn();
      await a.addProvider('x');
      final setId = a.sync.clouds[drive]!.setId;
      final before = cloud.objectsOf(setId).keys.toSet();
      cloud.onCall = (call, {required done}) =>
          call == 'changes' && done ? a.flags.setOverride(AppFlags.ownCloudSync, false) : null;
      await a.controller.syncNow();
      expect(cloud.objectsOf(setId).keys.toSet(), before);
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

    test('without the internet, starting again changes nothing', () async {
      final former = a.sync.clouds[drive]!.setId;
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await a.controller.startAgain(drive, password: 'invented-password').catchError((Object _) {});
      expect(a.sync.clouds[drive]?.setId, former);
    });

    test('and nothing is said to be deleted', () async {
      cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
      await a.controller.startAgain(drive, password: 'invented-password').catchError((Object _) {});
      expect(a.sync.owed, isEmpty);
    });

    test('the former copy out of reach is still to be deleted', () async {
      final former = a.sync.clouds[drive]!.setId;
      cloud.onCall = (call, {required done}) => call == 'delete' ? throw const SyncOfflineException() : null;
      await a.controller.startAgain(drive, password: 'invented-password');
      expect((await OwnSyncOwed(a.ports).copiesToDelete()).map((c) => c.setId), [former]);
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

    test('a child who is an adult now waits for their agreement', () async {
      await a.sql("UPDATE health_profile SET date_of_birth = '1970-01-01' WHERE id = 'child'");
      await a.controller.syncNow();
      expect(a.sync.stateOf(SyncKind.care, {'child'}).state, OwnSyncState.needsAgreement);
    });

    test('and syncs again once they agreed', () async {
      await a.sql("UPDATE health_profile SET date_of_birth = '1970-01-01' WHERE id = 'child'");
      await a.controller.syncNow();
      await a.controller.agreeFor('child');
      expect(a.sync.stateOf(SyncKind.care, {'child'}).state, OwnSyncState.synced);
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
      await OwnSyncOwed(a.ports).retry(inUse: await syncedCopiesInUse(a.db));
      expect(cloud.objectsOf(setId), isEmpty);
    });

    test('a deletion waits while the phone is on another Google account', () async {
      final setId = a.sync.clouds[drive]!.setId;
      a.signedInTo = MemorySyncStore(now: () => time, account: 'other');
      await end(deletesCopies: true);
      expect((await OwnSyncOwed(a.ports).copiesToDelete()).map((c) => c.setId), [setId]);
    });

    test('and is done once the right one is back', () async {
      final setId = a.sync.clouds[drive]!.setId;
      a.signedInTo = MemorySyncStore(now: () => time, account: 'other');
      await end(deletesCopies: true);
      a.signedInTo = null;
      await OwnSyncOwed(a.ports).retry(inUse: await syncedCopiesInUse(a.db));
      expect(cloud.objectsOf(setId), isEmpty);
    });

    group('while a run is under way', () {
      late String setId;
      late List<Object> uncaught;
      setUp(() async {
        setId = a.sync.clouds[drive]!.setId;
        uncaught = [];
        await a.addProvider('x');
        // The account leaves as the run is about to send.
        final ending = [() => a.container.read(endOwnSyncProvider)('user', deletesCopies: true)];
        final ended = <Future<void>>[];
        cloud.onCall = (call, {required done}) =>
            call == 'put' && !done && ending.isNotEmpty ? ended.add(ending.removeLast()()) : null;
        await a.controller.syncNow().catchError(uncaught.add);
        await Future.wait(ended);
      });

      test('nothing is left in the cloud', () => expect(cloud.objectsOf(setId), isEmpty));

      test('nothing is still to be deleted', () async {
        expect(await OwnSyncOwed(a.ports).copiesToDelete(), isEmpty);
      });

      test('the run ends quietly', () => expect(uncaught, isEmpty));
    });

    test('a deletion that broke off before sync ended is not lost', () async {
      final engine = ownSyncEngineFor(a.db, userId: 'user', allowed: () => true);
      final runner = OwnSyncRunner(engine: engine, ports: a.ports, userId: 'user');
      await OwnSyncOwed(a.ports).owe((await runner.copies()).values);
      expect(await OwnSyncOwed(a.ports).copiesToDelete(), hasLength(1));
    });

    test('and deletes nothing while the copy is in use', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await OwnSyncOwed(a.ports).owe([(cloud: drive, setId: setId, account: 'account')]);
      await OwnSyncOwed(a.ports).retry(inUse: await syncedCopiesInUse(a.db));
      expect(cloud.objectsOf(setId), isNotEmpty);
    });

    test('"Stop on this phone" takes it back', () async {
      final setId = a.sync.clouds[drive]!.setId;
      await OwnSyncOwed(a.ports).owe([(cloud: drive, setId: setId, account: 'account')]);
      await a.controller.stopHere(drive);
      expect(await OwnSyncOwed(a.ports).copiesToDelete(), isEmpty);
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
