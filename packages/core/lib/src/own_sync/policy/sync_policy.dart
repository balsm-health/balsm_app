import 'package:meta/meta.dart';

import '../clock/sync_stamp.dart';
import '../merge/item_state.dart' show canonicalJson;
import '../model/sync_kind.dart';

/// What only a newer version of Balsm knows: kept and passed on.
Map<String, Object?> _unknownIn(Map<String, Object?> json, Set<String> known) =>
    Map.fromEntries(json.entries.where((e) => !known.contains(e.key)));

/// An older version may have dropped some of it from one of the two.
Map<String, Object?> _joinUnknown(Map<String, Object?> a, Map<String, Object?> b) => {
      ...a,
      ...b.map(
        (k, v) => MapEntry(k, a.containsKey(k) && canonicalJson(a[k]).compareTo(canonicalJson(v)) > 0 ? a[k] : v),
      ),
    };

/// "This kind syncs here" or "it does not", and when that was chosen.
@immutable
class SyncChoice {
  const SyncChoice({
    required this.isOn,
    required this.scopeId,
    required this.buckets,
    required this.at,
    this.unknown = const {},
  });

  factory SyncChoice.fromJson(Map<String, Object?> json) => SyncChoice(
        isOn: json['on']! as bool,
        scopeId: json['id']! as String,
        buckets: json['b']! as int,
        at: SyncStamp.parse(json['at']! as String),
        unknown: _unknownIn(json, const {'on', 'id', 'b', 'at'}),
      );

  final bool isOn;

  /// New each time the kind is turned on, so what is left from before is
  /// recognised and deleted.
  final String scopeId;
  final int buckets;
  final SyncStamp at;
  final Map<String, Object?> unknown;

  SyncChoice clampedTo(DateTime ceiling) => _copy(at: at.clampedTo(ceiling));

  SyncChoice _copy({SyncStamp? at, Map<String, Object?>? unknown}) => SyncChoice(
        isOn: isOn,
        scopeId: scopeId,
        buckets: buckets,
        at: at ?? this.at,
        unknown: unknown ?? this.unknown,
      );

  /// The later choice; when two were made at the same moment, "off".
  static SyncChoice later(SyncChoice a, SyncChoice b) {
    final chosen = _later(a, b);
    return a.at == b.at ? chosen._copy(unknown: _joinUnknown(a.unknown, b.unknown)) : chosen;
  }

  static SyncChoice _later(SyncChoice a, SyncChoice b) {
    final sameMoment = a.at.ms == b.at.ms && a.at.counter == b.at.counter;
    if (sameMoment && a.isOn != b.isOn) return a.isOn ? b : a;
    return a.at >= b.at ? a : b;
  }

  Map<String, Object?> toJson() => {...unknown, 'on': isOn, 'id': scopeId, 'b': buckets, 'at': at.encode()};
}

/// A profile's own choice for a kind; [choice] null means it was given up
/// ("Use the same as all profiles").
@immutable
class SyncOwnChoice {
  const SyncOwnChoice({required this.at, this.choice, this.unknown = const {}});

  factory SyncOwnChoice.later(SyncOwnChoice a, SyncOwnChoice b) {
    final (chosen, choice) = switch ((a.choice, b.choice)) {
      (final x?, final y?) => (SyncChoice._later(x, y) == x ? a : b, SyncChoice.later(x, y)),
      _ when a.at >= b.at => (a, a.choice),
      _ => (b, b.choice),
    };
    return SyncOwnChoice(
      at: chosen.at,
      choice: choice,
      unknown: a.at == b.at ? _joinUnknown(a.unknown, b.unknown) : chosen.unknown,
    );
  }

  final SyncStamp at;
  final SyncChoice? choice;
  final Map<String, Object?> unknown;

  SyncOwnChoice clampedTo(DateTime ceiling) =>
      SyncOwnChoice(at: at.clampedTo(ceiling), choice: choice?.clampedTo(ceiling), unknown: unknown);
}

/// A switch with the time it was last set. When two phones set it at the same
/// moment, "off" wins.
@immutable
class SyncSwitch {
  const SyncSwitch({required this.isOn, required this.at, this.hasAgreed = false, this.unknown = const {}});

  final bool isOn;
  final SyncStamp at;

  /// Of a member: the patient said on one of their phones that this person,
  /// an adult, agrees. Asked once, so it stays whatever the switch says.
  final bool hasAgreed;
  final Map<String, Object?> unknown;

  SyncSwitch get agreed => hasAgreed ? this : _copy(hasAgreed: true);

  SyncSwitch clampedTo(DateTime ceiling) => _copy(at: at.clampedTo(ceiling));

  SyncSwitch _copy({SyncStamp? at, bool? hasAgreed, Map<String, Object?>? unknown}) => SyncSwitch(
        isOn: isOn,
        at: at ?? this.at,
        hasAgreed: hasAgreed ?? this.hasAgreed,
        unknown: unknown ?? this.unknown,
      );

  static SyncSwitch later(SyncSwitch a, SyncSwitch b) {
    final chosen = _later(a, b);
    final later = a.at == b.at ? chosen._copy(unknown: _joinUnknown(a.unknown, b.unknown)) : chosen;
    return a.hasAgreed || b.hasAgreed ? later.agreed : later;
  }

  static SyncSwitch _later(SyncSwitch a, SyncSwitch b) {
    final sameMoment = a.at.ms == b.at.ms && a.at.counter == b.at.counter;
    if (sameMoment && a.isOn != b.isOn) return a.isOn ? b : a;
    return a.at >= b.at ? a : b;
  }
}

/// Where one kind of one profile's data sits in a cloud.
@immutable
class SyncScope {
  const SyncScope({required this.id, required this.kind, required this.profile, required this.buckets});

  final String id;

  /// A [SyncKind] name, or a newer app version's.
  final String kind;

  /// The profile's id in the cloud; empty for the account's own data.
  final String profile;
  final int buckets;

  /// What `SyncKeys.tagOf` turns into the tag of bucket [index].
  String bucketName(int index) => '$id|$profile|$kind|$index';

  @override
  bool operator ==(Object other) =>
      other is SyncScope &&
      other.id == id &&
      other.kind == kind &&
      other.profile == profile &&
      other.buckets == buckets;

  @override
  int get hashCode => Object.hash(id, kind, profile, buckets);
}

/// How the profiles the patient has selected stand for one kind.
enum SyncSelection { on, off, mixed }

/// The choice list of one cloud: what syncs there, for whom. It belongs to
/// the cloud, not to the phone; every phone reads it before sending anything.
///
/// Immutable. Two lists merge choice by choice, the later one winning
/// ([merge]), whatever the order.
@immutable
class SyncPolicy {
  const SyncPolicy._({
    required this.baseScope,
    required this.defaults,
    required this.own,
    required this.members,
    required this.newProfiles,
    required this.retired,
    this.unknown = const {},
  });

  /// An empty list for a new synced copy: nothing syncs.
  factory SyncPolicy.empty({required String baseScope}) => SyncPolicy._(
        baseScope: baseScope,
        defaults: const {},
        own: const {},
        members: const {},
        newProfiles: null,
        retired: const {},
      );

  /// Throws on anything [toJson] did not write.
  factory SyncPolicy.fromJson(Map<String, Object?> json) => SyncPolicy._(
        baseScope: json['base']! as String,
        defaults: _object(json['all']).map((k, v) => MapEntry(k, SyncChoice.fromJson(_object(v)))),
        own: _object(json['own']).map((k, v) => MapEntry(k, _object(v).map((k, v) => MapEntry(k, _ownFrom(v))))),
        members: _object(json['who']).map((k, v) => MapEntry(k, _switchFrom(v))),
        newProfiles: json['new'] == null ? null : _switchFrom(json['new']),
        retired: _object(json['past']).map((k, v) => MapEntry(k, _object(v))),
        unknown: _unknownIn(json, const {'base', 'all', 'own', 'who', 'new', 'past'}),
      );

  /// Names the scopes of data that is no choice by itself (profile cards and
  /// family groups).
  final String baseScope;

  /// "All profiles", by kind.
  final Map<String, SyncChoice> defaults;

  /// Own choices, by profile and kind.
  final Map<String, Map<String, SyncOwnChoice>> own;

  /// Which profiles take part. One not listed does not sync.
  final Map<String, SyncSwitch> members;

  /// "Add new profiles automatically"; null until it is set, which is off.
  final SyncSwitch? newProfiles;

  /// Scopes no longer in use, so leftovers can be told from another phone's
  /// new data: scope id to its kind and bucket count.
  final Map<String, Map<String, Object?>> retired;

  /// What only a newer version of Balsm knows.
  final Map<String, Object?> unknown;

  /// These choices, none of them made later than [ceiling]: a phone whose
  /// clock is ahead must not win forever.
  SyncPolicy clampedTo(DateTime ceiling) => _copy(
        defaults: defaults.map((k, c) => MapEntry(k, c.clampedTo(ceiling))),
        own: own.map((p, kinds) => MapEntry(p, kinds.map((k, c) => MapEntry(k, c.clampedTo(ceiling))))),
        members: members.map((p, m) => MapEntry(p, m.clampedTo(ceiling))),
        newProfiles: newProfiles?.clampedTo(ceiling),
      );

  bool get addsNewProfiles => newProfiles?.isOn ?? false;

  bool takesPart(String profile) => members[profile]?.isOn ?? false;

  bool hasOwnChoice(String profile, SyncKind kind) => own[profile]?[kind.name]?.choice != null;

  bool isOn(String profile, SyncKind kind) => takesPart(profile) && (_choice(profile, kind.name)?.isOn ?? false);

  SyncSelection selection(Iterable<String> profiles, SyncKind kind) {
    final states = profiles.map((p) => isOn(p, kind)).toSet();
    return states.length > 1 ? SyncSelection.mixed : (states.contains(true) ? SyncSelection.on : SyncSelection.off);
  }

  SyncChoice? _choice(String profile, String kind) => own[profile]?[kind]?.choice ?? defaults[kind];

  Set<String> get _kinds => {...defaults.keys, ...own.values.expand((k) => k.keys)};

  Iterable<String> get _taking => members.entries.where((e) => e.value.isOn).map((e) => e.key);

  /// Everything that syncs here, the kinds only a newer app knows included.
  Set<SyncScope> get scopes {
    final chosen = _taking
        .expand(
          (p) => _kinds.map((k) => (profile: p, kind: k, choice: _choice(p, k))).where((s) => s.choice?.isOn ?? false),
        )
        .map(
          (s) => SyncScope(id: s.choice!.scopeId, kind: s.kind, profile: s.profile, buckets: s.choice!.buckets),
        )
        .toSet();
    final shared = chosen.map((s) => s.profile).toSet();
    return {
      if (shared.any((p) => p != selfProfile)) _groups,
      ...shared.map(_card),
      ...chosen,
    };
  }

  /// Everything that once synced here and no longer does.
  Set<SyncScope> get formerScopes {
    final people = members.keys;
    final past = retired.entries.expand(
      (e) => people.map(
        (p) => SyncScope(id: e.key, kind: e.value['k']! as String, profile: p, buckets: e.value['b']! as int),
      ),
    );
    final held = [
      ...defaults.entries.map((e) => (e.key, e.value)),
      ...own.values.expand((k) => k.entries).map((e) => (e.key, e.value.choice)),
    ].where((e) => e.$2 != null).expand(
          (e) => people.map((p) => SyncScope(id: e.$2!.scopeId, kind: e.$1, profile: p, buckets: e.$2!.buckets)),
        );
    return {...past, ...held, ...people.map(_card), _groups}.difference(scopes);
  }

  SyncScope _card(String profile) =>
      SyncScope(id: baseScope, kind: SyncKind.card.name, profile: profile, buckets: SyncKind.card.buckets);

  SyncScope get _groups =>
      SyncScope(id: baseScope, kind: SyncKind.groups.name, profile: '', buckets: SyncKind.groups.buckets);

  /// The account holder's own profile in every cloud: there is one per
  /// account, though each phone gave it a different id.
  static const selfProfile = 'self';

  SyncStamp _stamp(DateTime at, String phone, SyncStamp? previous) =>
      SyncStamp.next(at, phone, after: [if (previous != null) previous]);

  /// "All profiles": [kind] on or off here.
  SyncPolicy withDefault(
    SyncKind kind, {
    required bool isOn,
    required DateTime at,
    required String phone,
    required String Function() newId,
  }) {
    final old = defaults[kind.name];
    if (old?.isOn == isOn) return this;
    return _copy(
      defaults: {
        ...defaults,
        kind.name: SyncChoice(
          isOn: isOn,
          scopeId: isOn ? newId() : old?.scopeId ?? newId(),
          buckets: old != null && !isOn ? old.buckets : kind.buckets,
          at: _stamp(at, phone, old?.at),
          unknown: old?.unknown ?? const {},
        ),
      },
      retired: isOn && old != null ? {...retired, ..._retire(kind.name, old)} : null,
    );
  }

  /// [profile]'s own choice for [kind]. Data already here stays where it is.
  SyncPolicy withOwn(
    String profile,
    SyncKind kind, {
    required bool isOn,
    required DateTime at,
    required String phone,
    required String Function() newId,
  }) {
    final old = own[profile]?[kind.name];
    if (old?.choice?.isOn == isOn) return this;
    final before = _choice(profile, kind.name);
    final keep = isOn && (before?.isOn ?? false);
    return _withOwn(
      profile,
      kind.name,
      SyncOwnChoice(
        at: _stamp(at, phone, old?.at),
        choice: SyncChoice(
          isOn: isOn,
          scopeId: keep || !isOn && before != null ? before!.scopeId : newId(),
          buckets: before != null && (keep || !isOn) ? before.buckets : kind.buckets,
          at: _stamp(at, phone, old?.at),
          unknown: old?.choice?.unknown ?? const {},
        ),
        unknown: old?.unknown ?? const {},
      ),
      retiring: old?.choice,
    );
  }

  /// "Use the same as all profiles".
  SyncPolicy withoutOwn(String profile, SyncKind kind, {required DateTime at, required String phone}) {
    final old = own[profile]?[kind.name];
    if (old?.choice == null) return this;
    return _withOwn(
      profile,
      kind.name,
      SyncOwnChoice(at: _stamp(at, phone, old!.at), unknown: old.unknown),
      retiring: old.choice,
    );
  }

  SyncPolicy withMember(String profile, {required bool isOn, required DateTime at, required String phone}) {
    final old = members[profile];
    if (old?.isOn == isOn) return this;
    return _copy(
      members: {
        ...members,
        profile: SyncSwitch(
          isOn: isOn,
          at: _stamp(at, phone, old?.at),
          hasAgreed: old?.hasAgreed ?? false,
          unknown: old?.unknown ?? const {},
        ),
      },
    );
  }

  /// Those of [profiles] that are listed agreed to syncing.
  SyncPolicy withAgreed(Set<String> profiles) =>
      _copy(members: members.map((p, m) => MapEntry(p, profiles.contains(p) ? m.agreed : m)));

  SyncPolicy withNewProfiles({required bool isOn, required DateTime at, required String phone}) => _copy(
        newProfiles:
            SyncSwitch(isOn: isOn, at: _stamp(at, phone, newProfiles?.at), unknown: newProfiles?.unknown ?? const {}),
      );

  SyncPolicy _withOwn(String profile, String kind, SyncOwnChoice choice, {SyncChoice? retiring}) => _copy(
        own: {
          ...own,
          profile: {...?own[profile], kind: choice},
        },
        retired: retiring == null || retiring.scopeId == choice.choice?.scopeId
            ? null
            : {...retired, ..._retire(kind, retiring)},
      );

  static Map<String, Map<String, Object?>> _retire(String kind, SyncChoice choice) => {
        choice.scopeId: {'k': kind, 'b': choice.buckets},
      };

  /// Both phones' lists as one. A choice that loses to another leaves its
  /// scope in [retired].
  SyncPolicy merge(SyncPolicy other) {
    Map<String, T> join<T>(Map<String, T> a, Map<String, T> b, T Function(T, T) later) => {
          ...a,
          ...b.map((k, v) => MapEntry(k, a.containsKey(k) ? later(a[k] as T, v) : v)),
        };
    final joined = SyncPolicy._(
      // Two phones never start one copy; if they did, all must agree on one.
      baseScope: baseScope.compareTo(other.baseScope) <= 0 ? baseScope : other.baseScope,
      defaults: join(defaults, other.defaults, SyncChoice.later),
      own: join(own, other.own, (a, b) => join(a, b, SyncOwnChoice.later)),
      members: join(members, other.members, SyncSwitch.later),
      newProfiles: switch ((newProfiles, other.newProfiles)) {
        (final a?, final b?) => SyncSwitch.later(a, b),
        (final a, final b) => a ?? b,
      },
      retired: {...retired, ...other.retired},
      unknown: _joinUnknown(unknown, other.unknown),
    );
    final used = joined._scopeIds.keys.toSet();
    final lost = {..._scopeIds, ...other._scopeIds, ...joined.retired};
    return joined._copy(retired: Map.fromEntries(lost.entries.where((e) => !used.contains(e.key))));
  }

  Map<String, Map<String, Object?>> get _scopeIds => [
        ...defaults.entries.map((e) => _retire(e.key, e.value)),
        ...own.values.expand((k) => k.entries).where((e) => e.value.choice != null).map(
              (e) => _retire(e.key, e.value.choice!),
            ),
      ].fold({}, (all, m) => {...all, ...m});

  SyncPolicy _copy({
    Map<String, SyncChoice>? defaults,
    Map<String, Map<String, SyncOwnChoice>>? own,
    Map<String, SyncSwitch>? members,
    SyncSwitch? newProfiles,
    Map<String, Map<String, Object?>>? retired,
  }) =>
      SyncPolicy._(
        baseScope: baseScope,
        defaults: defaults ?? this.defaults,
        own: own ?? this.own,
        members: members ?? this.members,
        newProfiles: newProfiles ?? this.newProfiles,
        retired: retired ?? this.retired,
        unknown: unknown,
      );

  Map<String, Object?> toJson() => {
        ...unknown,
        'base': baseScope,
        'all': defaults.map((k, v) => MapEntry(k, v.toJson())),
        'own': own.map((p, k) => MapEntry(p, k.map((k, v) => MapEntry(k, _ownJson(v))))),
        'who': members.map((k, v) => MapEntry(k, _switchJson(v))),
        if (newProfiles case final s?) 'new': _switchJson(s),
        'past': retired,
      };

  static Map<String, Object?> _ownJson(SyncOwnChoice c) =>
      {...c.unknown, 'at': c.at.encode(), if (c.choice != null) 'c': c.choice!.toJson()};

  static SyncOwnChoice _ownFrom(Object? json) => SyncOwnChoice(
        at: SyncStamp.parse(_object(json)['at']! as String),
        choice: _object(json)['c'] == null ? null : SyncChoice.fromJson(_object(_object(json)['c'])),
        unknown: _unknownIn(_object(json), const {'at', 'c'}),
      );

  static Map<String, Object?> _switchJson(SyncSwitch s) => {
        ...s.unknown,
        'on': s.isOn,
        'at': s.at.encode(),
        if (s.hasAgreed) 'ok': true,
      };

  static SyncSwitch _switchFrom(Object? json) => SyncSwitch(
        isOn: _object(json)['on']! as bool,
        at: SyncStamp.parse(_object(json)['at']! as String),
        hasAgreed: _object(json)['ok'] as bool? ?? false,
        unknown: _unknownIn(_object(json), const {'on', 'at', 'ok'}),
      );

  static Map<String, Object?> _object(Object? json) => (json ?? const <String, Object?>{}) as Map<String, Object?>;

  @override
  bool operator ==(Object other) => other is SyncPolicy && canonicalJson(other.toJson()) == canonicalJson(toJson());

  @override
  int get hashCode => canonicalJson(toJson()).hashCode;
}
