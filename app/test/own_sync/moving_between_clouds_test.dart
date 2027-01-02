import 'package:app/balsm_app/own_sync/own_sync_choices.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/sync_phone.dart';

/// An iPhone with both of the patient's clouds, and a kind of data that goes
/// from one to the other: uploaded, checked, and only then deleted.
void main() {
  late MemorySyncStore inDrive;
  late MemorySyncStore inICloud;
  late SyncPhone a;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // One clock, as in the world.
    var time = DateTime.utc(2026, 5);
    DateTime now() => time = time.add(const Duration(milliseconds: 10));
    inDrive = MemorySyncStore(now: now);
    inICloud = MemorySyncStore(now: now, account: 'apple');
    a = await SyncPhone.create(inDrive, icloud: inICloud);
    await a.addProvider('x');
    await a.turnOn();
    await a.controller.turnOn(icloud, password: 'invented-password');
  });

  SyncSelection careIn(StorageTarget cloud) => OwnSyncChoices(a.sync).inCloud(cloud, SyncKind.care);
  bool isChosenIn(StorageTarget cloud) => a.sync.clouds[cloud]!.policy!.defaults[SyncKind.care.name]?.isOn ?? false;
  Future<void> move() => a.controller.choose({icloud: true, drive: false}, [SyncKind.care]);

  Future<SyncPhone> anotherIPhone() async {
    final b = await SyncPhone.create(inDrive, icloud: inICloud, name: 'b');
    await b.joinWith('invented-password', icloud);
    return b;
  }

  void breakDown(MemorySyncStore cloud) => cloud.onCall = (_, {required done}) => throw const SyncOfflineException();
  void repair(MemorySyncStore cloud) => cloud.onCall = null;

  group('two clouds at once', () {
    test('a kind can sync to both', () async {
      await a.controller.choose({icloud: true}, [SyncKind.care]);
      expect([careIn(drive), careIn(icloud)], [SyncSelection.on, SyncSelection.on]);
    });

    test('what comes from one goes on to the other in the same run', () async {
      await a.controller.choose({icloud: true}, [SyncKind.care]);
      final android = await SyncPhone.create(inDrive, name: 'c');
      await android.joinWith();
      await android.addProvider('from-android');
      await android.controller.syncNow();
      await a.controller.syncNow();
      final b = await anotherIPhone();
      expect(await b.providers(), contains('from-android'));
    });

    test('open screens show what came from one before the other is asked', () async {
      final android = await SyncPhone.create(inDrive, name: 'c');
      await android.joinWith();
      await android.addProvider('from-android');
      await android.controller.syncNow();
      final seen = <int>[];
      final before = a.container.read(dataRevisionProvider);
      inICloud.onCall = (_, {required done}) => seen.add(a.container.read(dataRevisionProvider));
      await a.controller.syncNow();
      expect(seen.first, before + 1);
    });

    test('and nothing goes round between them', () async {
      await a.controller.choose({icloud: true}, [SyncKind.care]);
      await a.controller.syncNow();
      final before = [inDrive, inICloud].expand((c) => c.objectsOf(_setIn(a, c == inDrive ? drive : icloud)).keys);
      final names = before.toSet();
      await a.controller.syncNow();
      final after = [inDrive, inICloud].expand((c) => c.objectsOf(_setIn(a, c == inDrive ? drive : icloud)).keys);
      expect(after.toSet(), names);
    });

    test('one that is out of reach does not hold up the other', () async {
      await a.controller.choose({icloud: true}, [SyncKind.care]);
      breakDown(inICloud);
      await a.controller.syncNow();
      expect(a.sync.clouds[drive]!.result!.state, OwnSyncState.synced);
    });
  });

  group('moving', () {
    test('ends in the new cloud', () async {
      await move();
      expect(isChosenIn(icloud), isTrue);
    });

    test('is taken off the former one', () async {
      await move();
      expect(isChosenIn(drive), isFalse);
    });

    test('leaves nothing to finish', () async {
      await move();
      expect(a.sync.moves, isEmpty);
    });

    test('keeps the data on this phone', () async {
      await move();
      expect(await a.providers(), ['x']);
    });

    test('nothing is deleted from Drive before iCloud has it', () async {
      final icloudHadAtDeletion = <int>[];
      final before = inICloud.objectsOf(_setIn(a, icloud)).length;
      inDrive.onCall = (call, {required done}) => {
            'delete': () => icloudHadAtDeletion.add(inICloud.objectsOf(_setIn(a, icloud)).length),
          }[call]
              ?.call();
      await move();
      expect(icloudHadAtDeletion, everyElement(greaterThan(before)));
    });

    test('something is deleted from Drive', () async {
      final deleted = <String>[];
      inDrive.onCall = (call, {required done}) => call == 'delete' ? deleted.add(call) : null;
      await move();
      expect(deleted, isNotEmpty);
    });

    test('takes along what another phone had sent to the former cloud', () async {
      final android = await SyncPhone.create(inDrive, name: 'c');
      await android.joinWith();
      await android.addProvider('from-android');
      await android.controller.syncNow();
      await move();
      final b = await anotherIPhone();
      expect(await b.providers(), ['from-android', 'x']);
    });

    test('of one person leaves the others where they are', () async {
      await a.addMember('child', born: '2020-01-01');
      await a.controller.syncNow();
      final child = a.sync.profileIds['child']!;
      await a.controller.choose({icloud: true, drive: false}, [SyncKind.care], profiles: {child});
      expect(careIn(drive), SyncSelection.on);
    });
  });

  group('while the new cloud cannot be reached', () {
    setUp(() async {
      breakDown(inICloud);
      await move();
    });

    test('the former one keeps its copy', () {
      expect(isChosenIn(drive), isTrue);
    });

    test('it counts as leaving', () {
      expect(OwnSyncChoices(a.sync).movingTo(drive, SyncKind.care), icloud);
    });

    test('it no longer counts as chosen there', () {
      expect(careIn(drive), SyncSelection.off);
    });

    test('it is finished once the cloud is back', () async {
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isFalse);
    });

    test('and after Balsm was closed', () async {
      repair(inICloud);
      await a.reopen();
      await a.controller.syncNow();
      expect(isChosenIn(drive), isFalse);
    });

    test('choosing the former cloud again keeps it', () async {
      await a.controller.choose({drive: true}, [SyncKind.care]);
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isTrue);
    });

    test('turning the new cloud off again keeps the former one', () async {
      await a.controller.choose({icloud: false}, [SyncKind.care]);
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isTrue);
    });

    test('stopping sync with the new cloud keeps the former one', () async {
      await a.controller.stopHere(icloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isTrue);
    });

    test('a new copy in the former cloud is left behind just the same', () async {
      await a.controller.startAgain(drive, password: 'invented-password');
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isFalse);
    });
  });

  group('from a cloud that is full', () {
    /// iCloud takes nothing, not even the record that tells its time.
    void fillUp({bool isReadable = true}) => inICloud.onCall = (call, {required done}) => switch (call) {
          'put' || 'time' => throw const SyncStoreFullException(),
          'get' when !isReadable => throw const SyncStoreFullException(),
          _ => null,
        };
    Future<void> moveBack() => a.controller.choose({icloud: false, drive: true}, [SyncKind.care]);

    setUp(() async {
      await move();
      final b = await anotherIPhone();
      await b.addProvider('from-b');
      await b.controller.syncNow();
    });

    test('takes along what another phone had sent there', () async {
      fillUp();
      await moveBack();
      final android = await SyncPhone.create(inDrive, name: 'c');
      await android.joinWith();
      expect(await android.providers(), ['from-b', 'x']);
    });

    test('is finished, and frees the space', () async {
      fillUp();
      await moveBack();
      expect(isChosenIn(icloud), isFalse);
    });

    test('is not finished while that could not be read', () async {
      fillUp(isReadable: false);
      await moveBack();
      expect(isChosenIn(icloud), isTrue);
    });
  });

  test('what cannot be read back from the new cloud is not taken off the former one', () async {
    final before = inICloud.objectsOf(_setIn(a, icloud)).keys.toSet();
    // Uploaded, but not to be had again: the check has to see that.
    inICloud.onCall = (call, {required done}) => call == 'put' && done
        ? inICloud.unreadable.addAll(inICloud.objectsOf(_setIn(a, icloud)).keys.where((k) => !before.contains(k)))
        : null;
    await move();
    expect(isChosenIn(drive), isTrue);
  });

  test('a choice made while it is being checked counts', () async {
    final calls = <String>[];
    Future<void>? choice;
    // After sending, only the check reads from iCloud.
    inICloud.onCall = (call, {required done}) {
      calls.add(call);
      choice ??= call == 'get' && calls.contains('put') ? a.controller.choose({drive: true}, [SyncKind.care]) : null;
    };
    await move();
    await choice!;
    expect(isChosenIn(drive), isTrue);
  });

  group('the new cloud turned off while it is being checked', () {
    for (final (name, delay) in [
      ('at once', Duration.zero),
      ('and the check is slow', const Duration(milliseconds: 60)),
    ]) {
      for (final look in [1, 2, 3, 4]) {
        test('leaves the former one as the patient saw it, at look $look, $name', () async {
          var looks = 0;
          Future<void>? choice;
          var wasInDrive = true;
          inICloud.onCall = (call, {required done}) {
            // Once Drive is off on the screen too, the move is over.
            wasInDrive = choice == null ? isChosenIn(drive) : wasInDrive;
            looks += call == 'changes' && !done ? 1 : 0;
            choice ??= looks == look ? a.controller.choose({icloud: false}, [SyncKind.care]) : null;
            return looks == look ? Future<void>.delayed(delay) : null;
          };
          await move();
          await (choice ?? a.controller.choose({icloud: false}, [SyncKind.care]));
          repair(inICloud);
          await a.controller.syncNow();
          expect(isChosenIn(drive), wasInDrive);
        });
      }
    }
  });

  group('the new cloud left while it is being checked', () {
    for (final (name, leave) in <(String, Future<void> Function())>[
      ('its copy deleted', () => a.controller.deleteCopy(icloud)),
      ('sync stopped with it', () => a.controller.stopHere(icloud)),
    ]) {
      for (final look in [1, 2]) {
        test('$name: the former one keeps the data, at look $look', () async {
          var looks = 0;
          Future<void>? leaving;
          inICloud.onCall = (call, {required done}) {
            looks += call == 'changes' && !done ? 1 : 0;
            leaving ??= looks == look ? leave() : null;
            return looks == look ? Future<void>.delayed(const Duration(milliseconds: 60)) : null;
          };
          await move();
          await leaving!;
          repair(inICloud);
          await a.controller.syncNow();
          expect(isChosenIn(drive), isTrue);
        });
      }
    }
  });

  group('deleting the new copy fails while data moves to it', () {
    setUp(() async {
      breakDown(inICloud);
      await move();
      await expectLater(a.controller.deleteCopy(icloud), throwsA(anything));
    });

    test('the move goes on', () async {
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(drive), isFalse);
    });

    test('and the data is in the new cloud', () async {
      repair(inICloud);
      await a.controller.syncNow();
      expect(isChosenIn(icloud), isTrue);
    });
  });

  test('a choice in a copy that was joined and not read yet is refused, not lost', () async {
    final b = await SyncPhone.create(inDrive, icloud: inICloud, name: 'b');
    final found = await b.controller.find(drive, isDeviceOnly: false);
    final keys = await found.copy!.header!.openWithPassword('invented-password');
    await b.controller.join(drive, found.copy!, keys, waits: false);
    await expectLater(b.controller.choose({drive: false}, [SyncKind.care]), throwsStateError);
  });

  group('killed at any point', () {
    // From here on the phone does nothing any more.
    void killAfter(int calls) {
      var left = calls;
      void count(String _, {required bool done}) => left-- > 0 ? null : throw const SyncOfflineException();
      inDrive.onCall = count;
      inICloud.onCall = count;
    }

    Future<void> goOnLater() async {
      repair(inDrive);
      repair(inICloud);
      await a.reopen();
      await a.controller.syncNow();
      await a.controller.syncNow();
    }

    for (final calls in List.generate(16, (i) => i * 4 + 1)) {
      test('after $calls calls, the data is in a cloud', () async {
        killAfter(calls);
        await move();
        repair(inDrive);
        repair(inICloud);
        final c = await SyncPhone.create(inDrive, icloud: inICloud, name: 'c');
        await c.joinAll([drive, icloud]);
        await c.controller.syncNow();
        expect(await c.providers(), ['x']);
      });

      test('after $calls calls, it is finished later', () async {
        killAfter(calls);
        await move();
        await goOnLater();
        final onOther = (await (await anotherIPhone()).providers()).join(',');
        expect((onOther, isChosenIn(drive), a.sync.moves.length), ('x', false, 0));
      });
    }

    test('sixteen steps reach the end of it', () async {
      final before = inDrive.calls + inICloud.calls;
      await move();
      expect(inDrive.calls + inICloud.calls - before, lessThan(61));
    });
  });

  test('a phone that has no iCloud leaves that copy to the others', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await a.reopen();
    expect(a.sync.clouds.keys, [drive]);
  });
}

String _setIn(SyncPhone phone, StorageTarget cloud) => phone.sync.clouds[cloud]!.setId;
