import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_members.dart';

/// The scoped data-source contract of the growth log and the member groups,
/// the module's providers, and the small value objects. Synthetic data only.
void main() {
  const user = UserId.value('u-src');
  const child = HealthProfileId.value('hp-src-child');
  const g1 = GrowthEntryId.value('g1');
  const g2 = GrowthEntryId.value('g2');
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureSelfHealthProfile(user);
    await db.customStatement('INSERT INTO health_profile (id, user_id, is_self, kind, updated_at) '
        "VALUES ('${child.value}', '${user.value}', 0, 'dependent', 0)");
  });
  tearDown(() => db.close());

  GrowthEntry entry(GrowthEntryId id, int month) => GrowthEntry(
        id: id,
        measuredOn: DateTime.utc(2026, month),
        weightKg: 10,
        createdAt: DateTime.utc(2026),
      );

  group('growth log source', () {
    DriftGrowthLogDataSource source({HealthProfileId? profile = child, UserId? signedIn = user}) =>
        DriftGrowthLogDataSource(db: db, activeProfile: () => profile, activeUser: () => signedIn);

    test('bulk write, keyed reads, live watch, then clear and clearAll', () async {
      final ds = source();
      await ds.putBulk({g1: entry(g1, 1), g2: entry(g2, 2)});

      expect((await ds.find(g1))!.measuredOn, DateTime.utc(2026));
      expect(await ds.exists(g2), isTrue);
      expect([
        for (final e in await ds.findMany([g2])) e.id,
      ], [
        g2,
      ]);
      expect((await ds.watch(g1).first)!.id, g1);

      await ds.deleteMany(const []);
      expect(await ds.findAll(), hasLength(2));
      await ds.clear();
      expect(await ds.findAll(), isEmpty);
      expect(await ds.exists(g1), isFalse);

      await ds.put(g1, entry(g1, 1));
      await ds.clearAll();
      expect(await ds.findAll(), isEmpty);
    });

    test('with no active profile reads are empty, clear is a no-op and writes throw', () async {
      await source().put(g1, entry(g1, 1));
      final ds = source(profile: null);

      expect(await ds.find(g1), isNull);
      expect(await ds.findAll(), isEmpty);
      expect(await ds.watch(g1).first, isNull);
      expect(await ds.watchAll().first, isEmpty);
      await ds.clear();
      expect(await source().exists(g1), isTrue);
      await expectLater(ds.delete(g1), throwsA(isA<NoActiveProfileException>()));
    });

    test('signed out cannot write; a failed write and an undecodable row are typed', () async {
      await expectLater(source(signedIn: null).put(g1, entry(g1, 1)), throwsA(isA<NoActiveUserException>()));

      await db.customStatement('INSERT INTO growth_entry (id, health_profile_id, measured_on, weight_kg, created_at) '
          "VALUES ('bad', '${child.value}', 'not-a-day', 1, 0)");
      await expectLater(source().findAll(), throwsA(isA<StorageDecodeException>()));

      await db.customStatement('DROP TABLE growth_entry');
      await expectLater(source().put(g1, entry(g1, 1)), throwsA(isA<StorageWriteException>()));
    });

    test('an edit of an entry in a closed profile is a StorageFailure', () async {
      final ds = source();
      await ds.put(g1, entry(g1, 1));
      await db.customStatement("UPDATE health_profile SET status = 'closed' WHERE id = '${child.value}'");

      final result = await UpdateGrowthEntryUseCase(ds)(
        id: g1,
        measuredOn: DateTime(2026, 2),
        weightKg: 11,
        heightCm: null,
        now: DateTime(2026, 11),
      );
      expect(result.error, isA<StorageFailure>());
    });
  });

  group('member groups source', () {
    DriftMemberGroupsDataSource source({UserId? signedIn = user}) =>
        DriftMemberGroupsDataSource(db: db, activeUser: () => signedIn);

    MemberGroup named(String id, int sort) => MemberGroup(
          id: MemberGroupId.value(id),
          userId: user,
          name: 'Group $id',
          sort: sort,
          createdAt: DateTime.utc(2026),
        );
    const a = MemberGroupId.value('a');
    const b = MemberGroupId.value('b');

    test('keyed reads, live watch, soft delete, clear and clearAll', () async {
      final ds = source();
      await ds.putBulk({a: named('a', 1), b: named('b', 2)});

      expect((await ds.find(a))!.name, 'Group a');
      expect(await ds.exists(b), isTrue);
      expect([
        for (final g in await ds.findMany([b])) g.id,
      ], [
        b,
      ]);
      expect((await ds.watch(a).first)!.id, a);

      final counts = <int>[];
      final sub = ds.watchAll().listen((l) => counts.add(l.length));
      await pumpEventQueue();
      await ds.deleteMany([a]);
      await pumpEventQueue();
      await ds.delete(b);
      await pumpEventQueue();
      await ds.clear();
      await pumpEventQueue();
      await sub.cancel();
      expect(counts, [2, 1, 0, 0]);

      await ds.put(const MemberGroupId.value('c'), named('c', 3));
      await ds.clearAll();
      expect(await ds.findAll(), isEmpty);
    });

    test('signed out reads are empty, clear is a no-op and writes throw', () async {
      await source().put(a, named('a', 1));
      final ds = source(signedIn: null);

      expect(await ds.find(a), isNull);
      expect(await ds.findAll(), isEmpty);
      expect(await ds.watch(a).first, isNull);
      expect(await ds.watchAll().first, isEmpty);
      await ds.clear();
      expect(await source().exists(a), isTrue);
      await expectLater(ds.delete(a), throwsA(isA<NoActiveUserException>()));
    });

    test('a failed write is typed', () async {
      await db.customStatement('DROP TABLE member_group');
      await expectLater(source().put(a, named('a', 1)), throwsA(isA<StorageWriteException>()));
    });
  });

  group('use case and value edges', () {
    test('updating with an over-long new group name fails without touching the member', () async {
      final members = FakeMembers();
      final result = await SaveFamilyMemberUseCase(
        members: members,
        groups: DriftMemberGroupsDataSource(db: db, activeUser: () => user),
      ).update(
        child,
        MemberDraft(
          displayName: 'Test Child',
          relationship: Relationship.child,
          dateOfBirth: DateTime(2022),
          sex: Sex.female,
          newGroupName: 'x' * (MemberGroup.maxNameLength + 1),
        ),
        userId: user,
        now: DateTime(2026, 11),
      );
      expect((result.error as ValidationFailure).message, 'groupNameTooLong');
      expect(members.calls, isEmpty);
    });

    test('an edit that breaks the form rules never reaches the port', () async {
      final members = FakeMembers();
      final result = await SaveFamilyMemberUseCase(
        members: members,
        groups: DriftMemberGroupsDataSource(db: db, activeUser: () => user),
      ).update(
        child,
        const MemberDraft(displayName: '', relationship: null, dateOfBirth: null, sex: null),
        userId: user,
        now: DateTime(2026, 11),
      );
      expect(result.error, isA<ValidationFailure>());
      expect(members.calls, isEmpty);
    });

    test('MemberAge compares by value; MemberTone parses its stored code', () {
      final age = MemberAge.between(DateTime(2020, 1, 15), DateTime(2026, 4, 14));
      expect(age, const MemberAge(6, 2));
      expect(age.hashCode, const MemberAge(6, 2).hashCode);
      expect('$age', 'MemberAge(6 y 2 m)');
      expect(MemberTone.tryFromWire(MemberTone.violet.wire), MemberTone.violet);
      expect(MemberTone.tryFromWire('other'), isNull);
    });
  });

  group('providers', () {
    ProviderContainer container({UserId? signedIn = user, HealthProfileId? active = child, FakeMembers? members}) {
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          currentUserIdProvider.overrideWithValue(signedIn),
          currentProfileIdProvider.overrideWithValue(active),
          familyMembersPortProvider.overrideWithValue(members ?? FakeMembers()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<FamilyMember> addChild(ProviderContainer c) async => (await c.read(saveFamilyMemberUseCaseProvider).add(
              MemberDraft(
                displayName: 'Test Child',
                relationship: Relationship.child,
                dateOfBirth: DateTime(2022),
                sex: Sex.female,
              ),
              userId: user,
              now: DateTime(2026, 11),
            ))
        .value;

    test('the port must be bound by the app', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(
        () => c.read(familyMembersPortProvider),
        throwsA(isA<ProviderException>().having((e) => e.exception, 'cause', isA<UnimplementedError>())),
      );
    });

    test('members, groups and sections load; the active member is resolved; close works', () async {
      final members = FakeMembers();
      final c = container(members: members, active: const HealthProfileId.value('hp-0'));
      await addChild(c);
      c
        ..listen(familySectionsProvider, (_, __) {})
        ..listen(activeFamilyMemberProvider, (_, __) {});

      expect(await c.read(familyMembersProvider.future), hasLength(1));
      expect(await c.read(memberGroupsProvider.future), hasLength(DefaultGroup.values.length));
      expect(await c.read(memberGroupsDataSourceProvider).findAll(), hasLength(DefaultGroup.values.length));
      expect(c.read(familySectionsProvider)!.expand((s) => s.members), hasLength(1));
      expect(c.read(activeFamilyMemberProvider)!.displayName, 'Test Child');

      final closed = await c.read(closeFamilyMemberUseCaseProvider)(
        const HealthProfileId.value('hp-0'),
        now: DateTime(2026, 11),
      );
      expect(closed.isSuccess, isTrue);
      expect(members.members, isEmpty);
    });

    test('signed out, everything is empty and no active member', () async {
      final c = container(signedIn: null, active: null)
        ..listen(familySectionsProvider, (_, __) {})
        ..listen(growthEntriesProvider(child), (_, __) {});

      expect(await c.read(familyMembersProvider.future), isEmpty);
      expect(await c.read(memberGroupsProvider.future), isEmpty);
      expect(await c.read(growthEntriesProvider(child).future), isEmpty);
      expect(c.read(activeFamilyMemberProvider), isNull);
    });

    test('the growth use cases write to the log the screen watches', () async {
      final c = container();
      final watching = c.listen(growthEntriesProvider(child), (_, __) {});
      addTearDown(watching.close);
      final added = await c.read(recordGrowthEntryUseCaseProvider)(
        measuredOn: DateTime(2026),
        weightKg: 10,
        heightCm: null,
        now: DateTime(2026, 11),
      );
      await c.read(updateGrowthEntryUseCaseProvider)(
        id: added.value.id,
        measuredOn: DateTime(2026),
        weightKg: 12,
        heightCm: null,
        now: DateTime(2026, 11),
      );
      await pumpEventQueue();
      expect(c.read(growthEntriesProvider(child)).value!.single.weightKg, 12);

      await c.read(deleteGrowthEntryUseCaseProvider)(added.value.id);
      await pumpEventQueue();
      expect(c.read(growthEntriesProvider(child)).value, isEmpty);
    });
  });
}
