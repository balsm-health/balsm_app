import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart' show familyMembersProvider;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app_state.dart';
import '../own_sync.dart';
import '../own_sync_choices.dart';
import '../own_sync_controller.dart';

/// Someone with a profile on this phone, as "For whom" shows them.
@immutable
class OwnSyncPerson {
  const OwnSyncPerson({
    required this.profile,
    required this.cloudId,
    required this.name,
    this.needsAgreement = false,
  });

  /// The profile's id on this phone.
  final String profile;

  /// Its id in the synced copy.
  final String cloudId;

  /// The first name; empty for an account holder without one.
  final String name;

  /// An adult the patient looks after who was not said to agree yet.
  final bool needsAgreement;

  bool get isSelf => cloudId == SyncPolicy.selfProfile;

  /// What to call them in a sentence or on a chip.
  String called(PatientAppState s) => name.isEmpty ? s.strings.own_sync.you : name;
}

/// The patient, then the family members they look after. A baby before birth
/// has no chip: it follows "All profiles".
final ownSyncPeopleProvider = Provider<List<OwnSyncPerson>>((ref) {
  final self = ref.watch(selfProfileIdProvider).value?.value;
  final own = ref.watch(accountSummaryProvider).value?.displayName ?? '';
  final members = ref.watch(familyMembersProvider).value ?? const [];
  final sync = ref.watch(ownSyncProvider);
  final now = DateTime.now();
  return [
    if (self != null) OwnSyncPerson(profile: self, cloudId: SyncPolicy.selfProfile, name: own.trim().split(' ').first),
    ...members.where((m) => m.kind == ProfileKind.dependent).map(
          (m) => OwnSyncPerson(
            profile: m.id.value,
            cloudId: sync.profileIds[m.id.value] ?? m.id.value,
            name: m.shortName,
            needsAgreement: !sync.agreements.containsKey(m.id.value) && (m.ageOn(now)?.isAdult ?? true),
          ),
        ),
  ];
});

extension OwnSyncPeople on Iterable<OwnSyncPerson> {
  Set<String> get cloudIds => map((p) => p.cloudId).toSet();

  /// What the choices say for them; nobody: "All profiles".
  OwnSyncChoices choices(OwnSync sync) => OwnSyncChoices(
        sync,
        profiles: cloudIds,
        waiting: where((p) => p.needsAgreement).cloudIds,
      );

  /// What to call the profile [cloudId]; null for one this phone does not have.
  String? called(PatientAppState s, String cloudId) => where((p) => p.cloudId == cloudId).firstOrNull?.called(s);

  /// "A, B and C".
  String names(PatientAppState s) {
    final t = s.strings.own_sync;
    final all = map((p) => p.called(s)).toList();
    return all.length < 2 ? all.join() : t.and(all.take(all.length - 1).join(t.comma), all.last);
  }
}

/// Whether [person]'s profile takes part in any of the clouds.
bool takesPartIn(OwnSync sync, OwnSyncPerson person) =>
    sync.clouds.values.any((c) => c.policy?.takesPart(person.cloudId) ?? false);
