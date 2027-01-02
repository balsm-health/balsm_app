import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/src/own_sync/crypto/sync_envelope.dart';
import 'package:core/src/own_sync/crypto/sync_keys.dart';
import 'package:core/src/own_sync/crypto/sync_set_header.dart';
import 'package:core/src/own_sync/engine/own_sync_engine.dart';
import 'package:core/src/own_sync/engine/sync_files.dart';
import 'package:core/src/own_sync/engine/sync_run_result.dart';
import 'package:core/src/own_sync/model/sync_kind.dart';
import 'package:core/src/own_sync/policy/sync_policy.dart';
import 'package:core/src/own_sync/status/file_standing.dart';
import 'package:core/src/own_sync/store/memory_sync_store.dart';
import 'package:core/src/own_sync/store/sync_store.dart';
import 'package:core/src/own_sync/track/sync_schema.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const String self = SyncPolicy.selfProfile;

/// Real databases, a pretend cloud and one controlled clock. Every value is
/// invented.
class SimWorld {
  SimWorld() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  DateTime now = DateTime.utc(2020, 6, 1, 12);
  late final MemorySyncStore drive = MemorySyncStore(now: () => now);
  late final MemorySyncStore icloud = MemorySyncStore(now: () => now);
  final List<SimPhone> _phones = [];

  /// Whether phones have an encrypted store for files.
  bool hasFiles = false;

  /// The synced copy in each pretend cloud, once started.
  final Map<MemorySyncStore, ({String setId, SyncKeys keys})> copies = {};

  String cloudName(MemorySyncStore store) => identical(store, drive) ? 'drive' : 'icloud';

  void pass(Duration time) => now = now.add(time);

  /// A phone with its own account id and its own self profile.
  Future<SimPhone> phone(String name, {Duration clock = Duration.zero}) async {
    final phone = SimPhone._(this, name, AppDatabase(NativeDatabase.memory()), clock);
    _phones.add(phone);
    return _withSelf(phone);
  }

  Future<SimPhone> _withSelf(SimPhone phone) async {
    await phone.db.customStatement(
      'INSERT INTO health_profile (id, user_id, is_self, updated_at) VALUES (?, ?, 1, ?)',
      ['self-${phone.name}', phone.user, '1577836800000'],
    );
    return phone;
  }

  /// A second account on [other]'s phone.
  Future<SimPhone> accountOn(SimPhone other, String name) => _withSelf(SimPhone._(this, name, other.db, other.clock));

  Future<void> close() => Future.forEach(_phones, (p) => p.db.close());

  /// Everything left in [store], opened, as text.
  Future<String> readable(MemorySyncStore store) async => (await opened(store)).map((o) => jsonEncode(o.$2)).join('\n');

  /// The object in [store] that holds [item] ("entity/id"), opened.
  Future<(SyncObjectInfo, Map<String, Object?>)> objectWith(MemorySyncStore store, String item) async =>
      (await opened(store)).firstWhere((o) => (o.$2['i'] as Map<String, Object?>?)?.containsKey(item) ?? false);

  Future<List<(SyncObjectInfo, Map<String, Object?>)>> opened(MemorySyncStore store) {
    final copy = copies[store]!;
    final envelope = SyncEnvelope(copy.keys);
    return Future.wait(
      store.infosOf(copy.setId).where((i) => i.tag != SyncSetHeader.tag && !store.files.contains(i.name)).map(
            (i) async => (
              i,
              await envelope.open(
                store.objectsOf(copy.setId)[i.name]!,
                setId: copy.setId,
                name: i.name,
                tag: i.tag,
              ),
            ),
          ),
    );
  }
}

typedef OnCall = FutureOr<void> Function(String call, {required bool done});

/// Refuses every call called [name].
OnCall failing(String name, [SyncStoreException error = const SyncOfflineException()]) =>
    (call, {required done}) => call == name ? throw error : null;

/// Breaks off at call number [n] and refuses every one after it, as when the
/// app is closed.
OnCall failingAt(int n, {required bool done}) {
  var moments = 0;
  final last = n * 2 + (done ? 1 : 0);
  return (call, {required done}) => moments++ >= last ? throw const SyncOfflineException() : null;
}

class SimPhone {
  SimPhone._(this.world, this.name, this.db, this.clock) : user = 'user-$name';

  final SimWorld world;
  final String name;
  AppDatabase db;

  /// How far this phone's clock is off.
  final Duration clock;

  /// The account signed in here; [useAccount] changes it.
  String user;
  bool flag = true;

  /// Whether the account has no login on Balsm's server.
  bool isDeviceOnly = false;
  int _restores = 0;
  bool mayAddProfiles = false;

  /// Adults of whom nobody has said yet that they agree.
  final Set<String> askFirst = {};

  DateTime get now => world.now.add(clock);

  late final Directory _folder = () {
    final dir = Directory.systemTemp.createTempSync('own_sync_files');
    addTearDown(() => dir.deleteSync(recursive: true));
    return dir;
  }();
  Directory get temp => Directory('${_folder.path}/temp');
  late final SimVault vault = SimVault(
    root: Directory('${_folder.path}/vault'),
    activeUser: () => UserId.value(user),
    keyFor: (_) async => List.filled(32, name.codeUnitAt(0)),
  );

  late OwnSyncEngine engine = _engine();

  OwnSyncEngine _engine() => OwnSyncEngine(
        db: db,
        userId: user,
        allowed: () => flag,
        now: () => now,
        isDeviceOnly: () async => isDeviceOnly,
        mayAddProfile: (_) async => mayAddProfiles,
        mustAgree: (profile) async => askFirst.contains(profile),
        place: world.hasFiles ? SyncFilePlace(vault: vault, temp: temp) : null,
      );

  /// The system ends Balsm as soon as [run] reads or writes a file of the
  /// vault: nothing after that happens, not even an error. Then it is opened
  /// again.
  Future<void> endedIn(Future<void> Function() run) async {
    final ended = Completer<void>();
    vault.onFile = () {
      ended.complete();
      return Completer<void>().future;
    };
    unawaited(run());
    await ended.future;
    vault.onFile = null;
    engine = _engine();
  }

  /// Another account id is signed in, as after going online.
  void useAccount(String id) {
    user = id;
    engine = _engine();
  }

  /// Writes as the patient does, one second after the last thing that
  /// happened, and gives what the triggers recorded this phone's own time.
  Future<void> write(String sql, [List<Object?> args = const []]) async {
    world.pass(const Duration(seconds: 1));
    await db.customStatement(sql, args);
    await db.customStatement(
      'UPDATE own_sync_dirty SET at = ? WHERE at > ?',
      [now.millisecondsSinceEpoch, DateTime.utc(2024).millisecondsSinceEpoch],
    );
  }

  Future<List<Object?>> values(String sql) async =>
      (await db.customSelect(sql).get()).map((r) => r.data.values.first).toList();

  Future<List<Map<String, Object?>>> rows(String sql) async =>
      (await db.customSelect(sql).get()).map((r) => r.data).toList();

  /// Starts a copy in [store], with [kinds] on for the account holder.
  Future<void> start(MemorySyncStore store, {Iterable<SyncKind>? kinds}) async {
    final started = await engine.startNew(cloud: world.cloudName(store), store: store, ownerTag: 'owner');
    world.copies[store] = (setId: started.setId, keys: started.keys);
    await choose(store, (p, e) => (kinds ?? SyncKind.choices).fold(p, (p, k) => e.all(p, k, isOn: true)));
  }

  Future<void> join(MemorySyncStore store) => engine.join(
        cloud: world.cloudName(store),
        setId: world.copies[store]!.setId,
        account: store.account,
      );

  Future<void> choose(MemorySyncStore store, SyncPolicy Function(SyncPolicy p, PolicyEdits e) change) {
    world.pass(const Duration(seconds: 1));
    return engine.updatePolicy(world.cloudName(store), change);
  }

  Future<SyncRunResult> sync(MemorySyncStore store) {
    world.pass(const Duration(seconds: 1));
    return engine.run(cloud: world.cloudName(store), store: store, keys: world.copies[store]!.keys);
  }

  /// A copy of this phone's database as a backup holds it.
  Future<File> backup() async {
    final dir = Directory.systemTemp.createTempSync('own_sync_sim');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/backup.db');
    await db.customStatement("VACUUM INTO '${file.path}'");
    return file;
  }

  /// Replaces this phone's data with [backup]'s, as a restore does. The
  /// backup can be restored again.
  Future<void> restore(File backup) async {
    await db.close();
    db = AppDatabase(NativeDatabase(backup.copySync('${backup.path}.${_restores++}')));
    await Future.forEach(kSyncTablesOfInstallation, (t) => db.customStatement('DELETE FROM $t'));
    engine = _engine();
  }
}

/// Lets [other] happen just before the first call called [name].
OnCall onceBefore(String name, Future<void> Function() other) {
  final pending = [other];
  return (call, {required done}) =>
      call == name && !done && pending.isNotEmpty ? pending.removeLast()() : Future<void>.value();
}

/// The same, just after the call is done.
OnCall onceAfter(String name, Future<void> Function() other) {
  final pending = [other];
  return (call, {required done}) =>
      call == name && done && pending.isNotEmpty ? pending.removeLast()() : Future<void>.value();
}

/// Two phones of one person, the first with a copy in the pretend Drive.
class SimPair {
  SimPair._(this.world, this.a, this.b);

  static Future<SimPair> create({
    Iterable<SyncKind>? kinds,
    Duration clockB = Duration.zero,
    bool hasFiles = false,
  }) async {
    final world = SimWorld()..hasFiles = hasFiles;
    final a = await world.phone('a');
    final b = await world.phone('b', clock: clockB);
    await a.start(world.drive, kinds: kinds);
    await a.sync(world.drive);
    await b.join(world.drive);
    await b.sync(world.drive);
    return SimPair._(world, a, b);
  }

  final SimWorld world;
  final SimPhone a;
  final SimPhone b;

  MemorySyncStore get drive => world.drive;

  /// Until both have what the other had.
  Future<void> settle() => Future.forEach([a, b, a, b], (p) => p.sync(drive));
}

extension InventedData on SimPhone {
  Future<void> addProvider(String id, {String name = 'Invented Clinic', String? phone, String profile = ''}) => write(
        'INSERT INTO care_provider (id, health_profile_id, type, name, phone, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        [id, if (profile.isEmpty) 'self-${this.name}' else profile, 'doctor', name, phone, 1577836800000],
      );

  Future<void> addAllergy(String id, {String name = 'Invented Pollen'}) => write(
        'INSERT INTO allergy (id, health_profile_id, name, severity, created_at) VALUES (?, ?, ?, ?, ?)',
        [id, 'self-${this.name}', name, 'mild', '2020-01-01T00:00:00.000Z'],
      );

  Future<void> addMedicine(String id, {String dose = '1'}) => write(
        'INSERT INTO medications (id, user_id, health_profile_id, name, dose_amount, schedule_type, schedule_config, '
        'start_date) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [id, user, 'self-$name', 'Medicine A', dose, 'daily', '{}', '2020-01-01'],
      );

  Future<void> addDose(String id, {String medicine = 'm', String outcome = 'taken'}) => write(
        'INSERT INTO dose_events (id, medication_id, scheduled_at, recorded_at, outcome) VALUES (?, ?, ?, ?, ?)',
        [id, medicine, '2020-06-01T08:00:00.000Z', now.toIso8601String(), outcome],
      );

  Future<void> addCheckIn(String id, {int mood = 0, int? heartRate, String? note}) => write(
        'INSERT INTO check_in (id, health_profile_id, recorded_at, mood, heart_rate, note) VALUES (?, ?, ?, ?, ?, ?)',
        [id, 'self-$name', '2020-06-01T08:00:00.000Z', mood, heartRate, note],
      );

  Future<void> addRecord(String id, {String type = 'lab', String title = 'Invented Result'}) => write(
        'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_path, taken_at, '
        'created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [id, user, 'self-$name', type, title, '[]', 'self', 'private/$id.enc', '2020-01-01', '2020-01-01'],
      );

  /// A record with a file of its own, of invented bytes.
  Future<void> addFiled(
    String id, {
    String type = 'lab',
    String source = 'self',
    String content = 'invented scan',
    String name = 'Invented name.pdf',
  }) async {
    final path = await vault.save('$id-$name', Uint8List.fromList(content.codeUnits));
    await write(
      'INSERT INTO health_record (id, user_id, health_profile_id, type, title, tags, source, file_path, file_type, '
      'taken_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [id, user, 'self-${this.name}', type, 'Invented Result', '[]', source, path, 'pdf', '2020-01-01', '2020-01-01'],
    );
  }

  /// A record whose file is [size] long on the disk. What is in it can only be
  /// told to be damaged: nothing may read it.
  Future<void> addLarge(String id, {required int size}) async {
    await addFiled(id);
    final path = (await values("SELECT file_path FROM health_record WHERE id = '$id'")).single! as String;
    final file = await File('${_folder.path}/vault/$path').open(mode: FileMode.append);
    await file.truncate(size + 28);
    await file.close();
  }

  /// What the file of record [id] holds here; null when it is not here.
  Future<String?> contentOf(String id) => contentAt("SELECT file_path FROM health_record WHERE id = '$id'");

  Future<String?> contentAt(String sql) async {
    final path = (await values(sql)).firstOrNull as String?;
    final bytes = path == null ? null : await vault.read(path);
    return bytes == null ? null : String.fromCharCodes(bytes);
  }

  /// What the screens say of the file of the only record.
  Future<FileStanding?> standing() async => fileStandingOf(
        db,
        userId: user,
        vault: vault,
        path: (await values('SELECT file_path FROM health_record')).single! as String,
      );

  Future<void> addMember(String id, {String name = 'Invented Child', String? group}) => write(
        'INSERT INTO health_profile (id, user_id, is_self, kind, display_name, group_id, updated_at) '
        "VALUES (?, ?, 0, 'dependent', ?, ?, ?)",
        [id, user, name, group, '1577836800000'],
      );
}

/// The encrypted store of a [SimPhone]. [onFile] is called before a file is
/// read or written.
class SimVault extends EncryptedFileStore {
  SimVault({required super.root, required super.activeUser, required super.keyFor});

  Future<void> Function()? onFile;
  final List<String> reads = [];

  @override
  Future<Uint8List?> read(String path, {UserId? scope}) async {
    reads.add(path);
    await onFile?.call();
    return super.read(path, scope: scope);
  }

  @override
  Future<String> save(String fileName, Uint8List bytes, {UserId? scope}) async {
    await onFile?.call();
    return super.save(fileName, bytes, scope: scope);
  }
}
