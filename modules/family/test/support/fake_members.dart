import 'dart:async';

import 'package:core/core.dart';
import 'package:family/family.dart';

/// In-memory stand-in for the profile-backed members port. Synthetic data only.
class FakeMembers implements FamilyMembersPort {
  final members = <FamilyMember>[];
  final calls = <String>[];
  final _changes = StreamController<List<FamilyMember>>.broadcast();

  @override
  Stream<List<FamilyMember>> watchMembers() async* {
    yield List.of(members);
    yield* _changes.stream;
  }

  @override
  Future<List<FamilyMember>> listMembers() async => List.of(members);

  @override
  Future<AppResult<FamilyMember>> createMember(
    MemberDraft draft, {
    required MemberGroupId? groupId,
    required MemberTone tone,
    required DateTime now,
  }) async {
    final m = FamilyMember(
      id: HealthProfileId.value('hp-${members.length}'),
      kind: ProfileKind.dependent,
      displayName: draft.displayName.trim(),
      dateOfBirth: draft.dateOfBirth,
      sex: draft.sex,
      relationship: draft.relationship,
      groupId: groupId,
      tone: tone,
    );
    members.add(m);
    return AppResult.success(m);
  }

  @override
  Future<AppResult<FamilyMember>> updateMember(
    HealthProfileId id,
    MemberDraft draft, {
    required MemberGroupId? groupId,
    required DateTime now,
  }) async {
    calls.add('update ${id.value} ${groupId?.value}');
    return AppResult.success(members.firstWhere((m) => m.id == id));
  }

  @override
  Future<AppResult<void>> closeMember(HealthProfileId id, {required DateTime now}) async {
    final i = members.indexWhere((m) => m.id == id);
    if (i < 0) return AppResult.failure(const NotFoundFailure());
    members.removeAt(i);
    return AppResult.success(null);
  }
}
