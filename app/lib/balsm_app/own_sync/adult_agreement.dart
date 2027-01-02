import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart' show MemberAge;

import 'own_sync.dart';

/// Whether [profile], a profile of this phone, may sync: the patient, a child
/// or a baby may; an adult the patient looks after only once the patient has
/// said that they agree. Someone whose age is not known counts as an adult.
Future<bool> mayOwnSync(GeneratedDatabase db, String profile, Set<String> agreed, {required DateTime now}) async {
  if (agreed.contains(profile)) return true;
  final row = (await db.customSelect(
    'SELECT is_self, kind, date_of_birth FROM health_profile WHERE id = ?',
    variables: [Variable.withString(profile)],
  ).get())
      .firstOrNull;
  if (row == null) return false;
  if (row.read<bool>('is_self') || row.readNullable<String>('kind') == ProfileKind.prenatal.wire) return true;
  final born = DateTime.tryParse(row.readNullable<String>('date_of_birth') ?? '');
  return born != null && !MemberAge.between(born, now).isAdult;
}

/// The engine of [userId], with the app's rules on what and who may sync.
OwnSyncEngine ownSyncEngineFor(
  GeneratedDatabase db, {
  required String userId,
  required bool Function() allowed,
  required SyncFilePlace files,
  DateTime Function() now = DateTime.now,
  SecureStorageWrapper? storage,
}) {
  late final OwnSyncEngine engine;
  Future<bool> maySync(String profile) async =>
      mayOwnSync(db, profile, (await engine.agreements()).keys.toSet(), now: now());
  return engine = OwnSyncEngine(
    db: db,
    userId: userId,
    allowed: allowed,
    now: now,
    isDeviceOnly: () async =>
        AccountMode.fromWire(await (storage ?? SecureStorageWrapper()).readToken(kAccountModeKey)) ==
        AccountMode.deviceOnly,
    kinds: kOwnSyncKinds,
    place: files,
    mayAddProfile: maySync,
    mustAgree: (profile) async => !await maySync(profile),
  );
}
