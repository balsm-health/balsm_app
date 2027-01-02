import 'package:core/src/own_sync/engine/sync_body.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/policy/sync_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final noon = DateTime.utc(2020, 6, 1, 12);
  DateTime minute(int n) => noon.add(Duration(minutes: n));
  var ids = 0;
  String newId() => 'scope${ids++}';
  setUp(() => ids = 0);

  const self = SyncPolicy.selfProfile;
  final empty = SyncPolicy.empty(baseScope: 'base').withMember(self, isOn: true, at: noon, phone: 'a');

  SyncPolicy all(SyncPolicy p, SyncKind kind, {required bool isOn, int at = 1, String phone = 'a'}) =>
      p.withDefault(kind, isOn: isOn, at: minute(at), phone: phone, newId: newId);
  SyncPolicy own(SyncPolicy p, String who, SyncKind kind, {required bool isOn, int at = 1, String phone = 'a'}) =>
      p.withOwn(who, kind, isOn: isOn, at: minute(at), phone: phone, newId: newId);
  Set<String> kindsOf(Iterable<SyncScope> scopes) => scopes.map((s) => '${s.profile}/${s.kind}').toSet();

  final family = empty.withMember('child', isOn: true, at: noon, phone: 'a');

  test('a new list syncs nothing', () => expect(empty.scopes, isEmpty));

  test('"All profiles" turns the kind on for a profile that takes part', () {
    expect(all(empty, SyncKind.care, isOn: true).isOn(self, SyncKind.care), isTrue);
  });

  test('a profile that is not in the list does not sync', () {
    expect(all(empty, SyncKind.care, isOn: true).isOn('stranger', SyncKind.care), isFalse);
  });

  test('a profile that takes part no longer does not sync', () {
    final p = all(family, SyncKind.care, isOn: true).withMember('child', isOn: false, at: minute(2), phone: 'a');
    expect(p.isOn('child', SyncKind.care), isFalse);
  });

  test('an own choice replaces "All profiles"', () {
    final p = own(all(family, SyncKind.care, isOn: true), 'child', SyncKind.care, isOn: false);
    expect([p.isOn(self, SyncKind.care), p.isOn('child', SyncKind.care)], [true, false]);
  });

  test('an own choice is known as one', () {
    expect(own(family, 'child', SyncKind.care, isOn: false).hasOwnChoice('child', SyncKind.care), isTrue);
  });

  test('"Use the same as all profiles" gives the own choice up', () {
    final p = own(all(family, SyncKind.care, isOn: true), 'child', SyncKind.care, isOn: false)
        .withoutOwn('child', SyncKind.care, at: minute(3), phone: 'a');
    expect([p.hasOwnChoice('child', SyncKind.care), p.isOn('child', SyncKind.care)], [false, true]);
  });

  group('selection', () {
    final mixed = own(all(family, SyncKind.care, isOn: true), 'child', SyncKind.care, isOn: false);
    test('Mixed when the profiles differ', () {
      expect(mixed.selection([self, 'child'], SyncKind.care), SyncSelection.mixed);
    });
    test('on when all are', () => expect(mixed.selection([self], SyncKind.care), SyncSelection.on));
    test('off when none is', () => expect(mixed.selection(['child'], SyncKind.care), SyncSelection.off));
  });

  test('"Sync all" is every kind on', () {
    final p = SyncKind.choices.fold(empty, (p, k) => all(p, k, isOn: true));
    expect(SyncKind.choices.where((k) => !p.isOn(self, k)), isEmpty);
  });

  group('new profiles', () {
    test('are not added until the switch is on', () => expect(empty.addsNewProfiles, isFalse));
    test('are added when it is', () {
      expect(empty.withNewProfiles(isOn: true, at: noon, phone: 'a').addsNewProfiles, isTrue);
    });
  });

  group('what travels with a kind', () {
    test("the account holder's card", () {
      expect(kindsOf(all(empty, SyncKind.care, isOn: true).scopes), {'self/care', 'self/card'});
    });
    test("a family member's card and the family groups", () {
      final p = own(family, 'child', SyncKind.care, isOn: true);
      expect(kindsOf(p.scopes), {'child/care', 'child/card', '/groups'});
    });
  });

  group('two phones', () {
    final on = all(empty, SyncKind.care, isOn: true);
    final off = all(on, SyncKind.care, isOn: false, at: 5, phone: 'b');

    test('the later choice wins', () => expect(on.merge(off).isOn(self, SyncKind.care), isFalse));
    test('in either order', () => expect(off.merge(on), on.merge(off)));

    test('"off" wins when both chose at the same moment', () {
      final b = all(all(on, SyncKind.meds, isOn: true, at: 4), SyncKind.meds, isOn: false, at: 7, phone: 'b');
      final c = all(all(b, SyncKind.meds, isOn: false, at: 7), SyncKind.meds, isOn: true, at: 7, phone: 'z');
      // `c` saw `b`, so it is later; made blind at one moment, "off" wins.
      final blind = SyncChoice.later(
        SyncChoice(isOn: true, scopeId: 'x', buckets: 1, at: b.defaults['meds']!.at),
        b.defaults['meds']!,
      );
      expect([c.isOn(self, SyncKind.meds), blind.isOn], [true, false]);
    });

    test('different kinds turned on at once are both on', () {
      final a = all(empty, SyncKind.care, isOn: true);
      final b = all(empty, SyncKind.medical, isOn: true, phone: 'b');
      expect(kindsOf(a.merge(b).scopes), {'self/care', 'self/medical', 'self/card'});
    });

    test('the losing scope of a kind turned on twice is known as former', () {
      final a = all(empty, SyncKind.care, isOn: true);
      final b = all(empty, SyncKind.care, isOn: true, phone: 'b');
      expect(a.merge(b).formerScopes.map((s) => s.id), contains(a.defaults['care']!.scopeId));
    });
  });

  group('off and on again', () {
    final first = all(empty, SyncKind.care, isOn: true);
    final again = all(all(first, SyncKind.care, isOn: false, at: 2), SyncKind.care, isOn: true, at: 3);

    test('uses a new scope', () {
      expect(again.defaults['care']!.scopeId, isNot(first.defaults['care']!.scopeId));
    });
    test('knows the old one as former', () {
      expect(again.formerScopes.map((s) => s.id), contains(first.defaults['care']!.scopeId));
    });
  });

  test('an own choice "on" over "All profiles" on keeps the data where it is', () {
    final before = all(family, SyncKind.care, isOn: true);
    expect(own(before, 'child', SyncKind.care, isOn: true, at: 2).scopes, before.scopes);
  });

  test('a kind only a newer app knows still counts as in use', () {
    final json = all(empty, SyncKind.care, isOn: true).toJson();
    final defaults = json['all']! as Map<String, Object?>;
    final newer = SyncPolicy.fromJson({
      ...json,
      'all': {'dreams': defaults['care']},
    });
    expect(kindsOf(newer.scopes), contains('self/dreams'));
  });

  test('reads back the same', () {
    final p = own(all(family, SyncKind.care, isOn: true), 'child', SyncKind.meds, isOn: true)
        .withoutOwn('child', SyncKind.meds, at: minute(4), phone: 'a')
        .withNewProfiles(isOn: true, at: noon, phone: 'a');
    expect(SyncPolicy.fromJson(p.toJson()), p);
  });

  group('a list from a newer version of Balsm', () {
    Map<String, Object?> withNews(Object? json) => {...json! as Map<String, Object?>, 'news': 'x'};
    final chosen = own(all(empty, SyncKind.care, isOn: true), self, SyncKind.medical, isOn: true)
        .withNewProfiles(isOn: true, at: noon, phone: 'a')
        .toJson();
    Map<String, Object?> ownOf(Map<String, Object?> json) => (json['own']! as Map<String, Object?>).cast();
    final newer = {
      ...withNews(chosen),
      'all': {'care': withNews((chosen['all']! as Map<String, Object?>)['care'])},
      'own': {
        self: {'medical': withNews((ownOf(chosen)[self]! as Map<String, Object?>)['medical'])},
      },
      'who': {self: withNews((chosen['who']! as Map<String, Object?>)[self])},
      'new': withNews(chosen['new']),
    };
    final read = SyncPolicy.fromJson(newer);

    test('is passed on with what this one does not know', () => expect(read.toJson(), newer));

    test('keeps it when joined with a copy that lost it', () {
      expect(SyncPolicy.fromJson(chosen).merge(read).toJson(), newer);
    });

    test('keeps it whichever comes first', () {
      expect(read.merge(SyncPolicy.fromJson(chosen)).toJson(), newer);
    });

    test('keeps it when a kind is turned off', () {
      final off = all(read, SyncKind.care, isOn: false, at: 2).toJson();
      expect(((off['all']! as Map<String, Object?>)['care']! as Map<String, Object?>)['news'], 'x');
    });

    test('keeps it when a profile is taken out', () {
      final off = read.withMember(self, isOn: false, at: minute(2), phone: 'a').toJson();
      expect(((off['who']! as Map<String, Object?>)[self]! as Map<String, Object?>)['news'], 'x');
    });
  });

  group('choices said to be made after they were uploaded', () {
    final late = all(empty, SyncKind.care, isOn: true, at: 999);
    final read = SyncBody.policyFrom(SyncBody.ofPolicy(late), writtenAt: minute(5));

    test('count as made then', () => expect(read.defaults['care']!.at.time, minute(5)));

    test('so a later one wins', () {
      expect(all(read, SyncKind.care, isOn: false, at: 6).merge(read).isOn(self, SyncKind.care), isFalse);
    });

    test('earlier ones keep their time', () => expect(read.members[self]!.at.time, noon));
  });
}
