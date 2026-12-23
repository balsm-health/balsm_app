import 'package:core/core.dart';
import 'package:pregnancy/pregnancy.dart';

/// In-memory [PregnancyBabiesPort]. Each baby also gets a bare
/// `health_profile` row so the `pregnancy_item_baby` foreign keys hold.
class FakeBabies implements PregnancyBabiesPort {
  FakeBabies(this._db, this._user);

  final AppDatabase _db;
  final UserId _user;
  final byId = <HealthProfileId, PregnancyBaby>{};
  final births = <BirthDetails>[];

  @override
  Future<AppResult<PregnancyBaby>> addBaby(
    PregnancyId pregnancy, {
    required int sequence,
    required DateTime now,
  }) async {
    final id = HealthProfileId.uuid();
    await _db.customInsert(
      "INSERT INTO health_profile (id, user_id, kind, updated_at) VALUES (?, ?, 'prenatal', 0)",
      variables: [Variable.withString(id.value), Variable.withString(_user.value)],
    );
    final b = PregnancyBaby(id: id, pregnancyId: pregnancy, sequence: sequence, status: BabyStatus.active);
    byId[id] = b;
    return AppResult.success(b);
  }

  @override
  Future<List<PregnancyBaby>> listBabies(PregnancyId pregnancy) async =>
      byId.values.where((b) => b.pregnancyId == pregnancy).toList()..sort((a, b) => a.sequence.compareTo(b.sequence));

  @override
  Stream<List<PregnancyBaby>> watchBabies(PregnancyId pregnancy) => Stream.fromFuture(listBabies(pregnancy));

  @override
  Future<AppResult<void>> renameBaby(HealthProfileId id, String? name, {required DateTime now}) async =>
      _set(id, name: name);

  @override
  Future<AppResult<void>> closeBaby(HealthProfileId id, {required DateTime now}) async =>
      _set(id, status: BabyStatus.closed);

  @override
  Future<AppResult<void>> recordBirth(BirthDetails details, {required DateTime now}) async {
    births.add(details);
    return _set(details.babyId, status: BabyStatus.born, name: details.name);
  }

  AppResult<void> _set(HealthProfileId id, {BabyStatus? status, String? name}) {
    final b = byId[id];
    if (b == null || !b.isActive) return AppResult.failure(const NotFoundFailure());
    byId[id] = PregnancyBaby(
      id: b.id,
      pregnancyId: b.pregnancyId,
      sequence: b.sequence,
      status: status ?? b.status,
      name: name ?? b.name,
    );
    return AppResult.success(null);
  }
}
