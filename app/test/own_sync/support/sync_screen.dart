import 'dart:async';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/own_sync/own_sync.dart';
import 'package:app/balsm_app/own_sync/own_sync_controller.dart';
import 'package:app/balsm_app/own_sync/own_sync_files.dart';
import 'package:app/balsm_app/own_sync/own_sync_move.dart';
import 'package:app/balsm_app/own_sync/private_screen.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/vault/memory_file_store.dart';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:family/family.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/flag_overrides.dart';
import '../../support/profiles_data_harness.dart' show backedUp;

const StorageTarget drive = StorageTarget.gdrive;
const StorageTarget icloud = StorageTarget.icloud;

/// There iCloud can be chosen.
final TargetPlatformVariant onAndroid = TargetPlatformVariant.only(TargetPlatform.android);
final TargetPlatformVariant onIPhone = TargetPlatformVariant.only(TargetPlatform.iOS);

/// Invented people: the patient, a child and an adult.
const HealthProfileId selfId = HealthProfileId.value('test-self');
final FamilyMember testChild = FamilyMember(
  id: const HealthProfileId.value('test-child'),
  kind: ProfileKind.dependent,
  displayName: 'Testkid Sample',
  dateOfBirth: DateTime(DateTime.now().year - 5),
);
final FamilyMember testAdult = FamilyMember(
  id: const HealthProfileId.value('test-adult'),
  kind: ProfileKind.dependent,
  displayName: 'Testelder Sample',
  dateOfBirth: DateTime(1950),
);

final DateTime _at = DateTime.utc(2026);

SyncPolicy get emptyPolicy => SyncPolicy.empty(baseScope: 'base')
    .withNewProfiles(isOn: true, at: _at, phone: 'a')
    .withMember(SyncPolicy.selfProfile, isOn: true, at: _at, phone: 'a')
    .withMember('test-child', isOn: true, at: _at, phone: 'a');

int _scope = 0;

extension TestPolicy on SyncPolicy {
  SyncPolicy all(SyncKind kind, {bool isOn = true}) =>
      withDefault(kind, isOn: isOn, at: _at, phone: 'a', newId: () => 'scope${_scope++}');
  SyncPolicy ownFor(String profile, SyncKind kind, {required bool isOn}) =>
      withOwn(profile, kind, isOn: isOn, at: _at, phone: 'a', newId: () => 'scope${_scope++}');
}

SyncPolicy get careForAll => emptyPolicy.all(SyncKind.care);

/// Sync that is on in Google Drive with [policy]; the last run ended with
/// [state] for all of it, except that [waiting]'s agreement is waited for.
OwnSync syncing(
  SyncPolicy policy, {
  OwnSyncState state = OwnSyncState.synced,
  DateTime? syncedAt,
  Map<String, DateTime>? agreements,
  bool isAllowed = true,
  SyncPolicy? inICloud,
  List<OwnSyncMove> moves = const [],
  StorageTarget? runningIn,
  SyncProgress? progress,
  bool isStopped = false,
  bool hasStopped = false,
  String? waiting,
  List<({String kind, String profile, int missing})> paused = const [],
  List<SyncReview> reviews = const [],
  List<SetAsideItem> setAside = const [],
  List<UnknownProfile> unknownProfiles = const [],
  List<OwnSyncCopy> leftBehind = const [],
  Set<String> mayDelete = const {},
}) =>
    OwnSync(
      isAllowed: isAllowed,
      isReady: true,
      clouds: {
        drive: OwnSyncCloud(
          setId: 'set',
          policy: policy,
          syncedAt: syncedAt ?? DateTime.now().subtract(const Duration(minutes: 5, seconds: 1)),
          result: SyncRunResult(
            state: waiting == null ? state : OwnSyncState.needsAgreement,
            scopes: policy.scopes
                .map(
                  (s) => ScopeStatus(
                    cloud: drive.id,
                    kind: s.kind,
                    profile: s.profile,
                    state: s.profile == waiting ? OwnSyncState.needsAgreement : state,
                  ),
                )
                .toList(),
          ),
        ),
        if (inICloud != null)
          icloud: OwnSyncCloud(
            setId: 'icloud-set',
            policy: inICloud,
            syncedAt: syncedAt ?? DateTime.now().subtract(const Duration(minutes: 5, seconds: 1)),
          ),
      },
      moves: moves,
      profileIds: const {'test-self': 'self', 'test-child': 'test-child', 'test-adult': 'test-adult'},
      agreements: agreements ?? {'self': _at},
      paused: paused,
      reviews: reviews,
      setAside: setAside,
      unknownProfiles: unknownProfiles,
      leftBehind: leftBehind,
      mayDelete: mayDelete,
      runningIn: runningIn,
      progress: progress,
      isStopped: isStopped,
      hasStopped: hasStopped,
    );

const OwnSync notSetUp = OwnSync(
  isAllowed: true,
  isReady: true,
  profileIds: {'test-self': 'self', 'test-child': 'test-child', 'test-adult': 'test-adult'},
);

/// Shows a given state, does nothing, and remembers what was asked of it.
class RecordingSync extends OwnSyncController {
  RecordingSync(this._shown);

  final OwnSync _shown;
  final List<String> asked = [];
  bool allowsAccess = true;
  OwnSyncFound found = (copy: null, isMine: false, hasOthers: false, isUnfinished: false);
  JoinPreview? whatHappens;
  FoundCopy? inUse;

  /// Holds up what is asked until it is completed.
  Completer<void>? holds;

  /// Thrown by the next thing asked.
  Exception? fails;

  /// What there is to show once the next thing was asked.
  OwnSync? becomes;

  @override
  OwnSync build() => _shown;

  /// What ending sync, or starting again, would lose until that is accepted.
  OwnSyncOnlyThereException? onlyThere;

  Future<void> _askLosing(String what, {required bool losesFiles}) {
    if (onlyThere case final onlyThere? when !losesFiles) throw onlyThere;
    return _ask(losesFiles ? '$what and lose files' : what);
  }

  Future<void> _ask(String what) async {
    asked.add(what);
    await holds?.future;
    state = becomes ?? state;
    if (fails case final fails?) throw fails;
  }

  @override
  Future<void> refresh() async {}
  @override
  Future<bool> connect(StorageTarget cloud, {bool otherAccount = false}) async {
    await _ask(otherAccount ? 'choose account' : 'connect');
    return allowsAccess;
  }

  @override
  Future<OwnSyncFound> find(StorageTarget cloud, {required bool isDeviceOnly}) async => found;
  @override
  Future<SyncKeys?> keysOf(FoundCopy copy) async => null;
  @override
  Future<JoinPreview?> preview(StorageTarget cloud, FoundCopy copy, SyncKeys keys) async => whatHappens;
  @override
  Future<void> turnOn(StorageTarget cloud, {String? password}) =>
      _ask(password == null ? 'turn on without password' : 'turn on');
  @override
  Future<void> join(StorageTarget cloud, FoundCopy copy, SyncKeys keys, {bool waits = true}) => _ask('join');

  /// Whether the code can be taken out of the cloud.
  bool canWithdraw = true;

  /// The code that is shown, and the one that opens the copy.
  final JoinCode code = JoinCode.tryParse('0123 4567 89AB CDEF')!;
  @override
  Future<JoinCode> offerJoin(StorageTarget cloud) => _ask('offer').then((_) => code);
  @override
  Future<bool> withdrawJoin(StorageTarget cloud) => _ask('withdraw').then((_) => canWithdraw);
  @override
  Future<SyncKeys> openWithCode(StorageTarget cloud, String setId, JoinCode code) async {
    await _ask('open $setId');
    return code.value == this.code.value ? SyncKeys.generate() : throw const SyncJoinCodeException();
  }

  @override
  Future<FoundCopy?> copyInUse(StorageTarget cloud) async => inUse;
  @override
  Future<void> passwordChanged(String password) => _ask('new password');
  @override
  Future<void> syncNow() => _ask('sync now');
  @override
  Future<void> syncQuietly() => _ask('sync quietly');
  @override
  Future<void> unlock(StorageTarget cloud, SyncKeys keys) => _ask('unlock');
  @override
  Future<void> syncOnWifi() => _ask('sync on Wi-Fi');
  @override
  void stop() => asked.add('stop');
  @override
  Future<void> choose(Map<StorageTarget, bool> clouds, Iterable<SyncKind> kinds, {Set<String> profiles = const {}}) => _ask(
      'choose ${clouds.entries.map((c) => '${c.key == drive ? '' : '${c.key.id} '}${c.value ? 'on' : 'off'}').join(', ')} ${kinds.map((k) => k.name).join('+')} '
      'for ${profiles.isEmpty ? 'all' : profiles.join('+')}');
  @override
  Future<void> followAll(Iterable<SyncKind> kinds, Set<String> profiles) =>
      _ask('same ${kinds.map((k) => k.name).join('+')} for ${profiles.join('+')}');
  @override
  Future<void> addNewProfiles({required bool isOn}) => _ask('new profiles $isOn');
  @override
  Future<void> agreeFor(String profile, {bool follows = true}) => _ask('agree $profile $follows');
  @override
  Future<void> samePerson(String cloudProfile, String? localProfile) => _ask('same person $cloudProfile $localProfile');
  @override
  Future<void> answerPaused(({String kind, String profile, int missing}) paused, {required bool onPurpose}) =>
      _ask('on purpose $onPurpose');
  @override
  Future<void> answerLeftBehind(OwnSyncCopy copy, {required bool deletes}) => _ask('left behind, deletes $deletes');
  @override
  Future<void> answerDeletion(SyncReview review, {required bool keep}) => _ask('keep $keep');
  @override
  Future<void> answerReview(SyncReview review, Map<String, ReviewVersion> use) =>
      _ask('use ${use.values.map((v) => v.value.values.join(', ')).join(' + ')}');
  @override
  Future<void> carryOn() => _ask('carry on');
  @override
  Future<void> stopHere(StorageTarget cloud, {bool losesFiles = false}) async =>
      _askLosing('stop here', losesFiles: losesFiles);
  @override
  Future<void> startAgain(
    StorageTarget cloud, {
    String? password,
    bool losesFiles = false,
    bool keepsKeyHere = false,
  }) async {
    keyStaysHere = keepsKeyHere;
    return _askLosing('start again', losesFiles: losesFiles);
  }

  /// Whether the key of the last copy that was started again stays on this
  /// device.
  bool? keyStaysHere;
  @override
  Future<void> deleteCopy(StorageTarget cloud, {bool losesFiles = false}) async =>
      _askLosing('delete copy', losesFiles: losesFiles);
}

/// A phone whose lock gives [answer], and that remembers what was asked of it.
class RecordingScreen implements PrivateScreen {
  LockAnswer answer = LockAnswer.opened;
  bool isHidden = false;
  bool cannotHide = false;
  final _pictures = StreamController<void>.broadcast();
  void takePicture() => _pictures.add(null);

  @override
  Stream<void> get pictures => _pictures.stream;
  @override
  Future<LockAnswer> unlock(String reason) async => answer;
  @override
  Future<void> hide() async {
    if (cannotHide) throw PlatformException(code: 'invented');
    isHidden = true;
  }

  @override
  Future<void> show() async => isHidden = false;
}

class _BackupService extends Mock implements BackupService {}

/// A screen of own-cloud sync, in English or Arabic.
class SyncScreen {
  SyncScreen._(this.s, this.sync);
  final PatientAppState s;
  final RecordingSync sync;

  static Future<SyncScreen> pump(
    WidgetTester tester,
    OwnSync state, {
    required Widget Function(PatientAppState s) home,
    LanguageCode lang = LanguageCode.en,
    BackupTarget? backup = BackupTarget.drive,
    bool hasPassword = true,
    bool hasFamily = true,
    List<FamilyMember> others = const [],
    double textScale = 1,
    Size size = const Size(390, 1500),
    void Function(RecordingSync sync)? prepare,
    AppDatabase? db,
    int fileBytes = 0,
    bool isOnMobileData = false,
    bool isSyncOn = true,
    List<Override> overrides = const [],
    StorageUsage usage = const StorageUsage({}),
    SyncStatus? status,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = PatientAppState()
      ..attachFlags(flagsWith({AppFlags.cloudBackup: true, AppFlags.ownCloudSync: isSyncOn}))
      ..lang = lang;
    await s.backup.setTarget(backup ?? BackupTarget.drive);
    await s.backup.setEnabled(backup != null);
    await s.backup.setPasswordSet(hasPassword);
    final sync = RecordingSync(state);
    prepare?.call(sync);
    final backupService = _BackupService();
    when(backupService.wouldUseMobileData).thenAnswer((_) async => isOnMobileData && !s.backup.cellular);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [
        backupPrefsProvider.overrideWith((_) => s.backup),
        featureFlagsProvider.overrideWithValue(s.flags),
        ownSyncProvider.overrideWith(() => sync),
        selfProfileIdProvider.overrideWith((_) => selfId),
        accountSummaryProvider.overrideWith((_) => null),
        currentProfileIdProvider.overrideWith((_) => selfId),
        familyMembersProvider.overrideWith(
          (_) => Stream.value([
            if (hasFamily) ...[testChild, testAdult],
            ...others,
          ]),
        ),
        storageUsageProvider.overrideWith((_) async => usage),
        ownSyncFileBytesProvider.overrideWith((_, __) async => fileBytes),
        backupServiceProvider.overrideWithValue(backupService),
        if (db != null) appDatabaseProvider.overrideWithValue(db),
        userFileStoreProvider.overrideWithValue(MemoryUserFileStore()),
        currentUserIdProvider.overrideWithValue(const UserId.value('test-user')),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    container.read(syncStatusProvider.notifier).current = status ?? backedUp;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: AppScope(
          state: s,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(textDirection: s.dir, child: child!),
            ),
            home: AccentScope(accent: s.accent, child: home(s)),
          ),
        ),
      ),
    );
    await settle(tester);
    return SyncScreen._(s, sync);
  }

  /// Like pumpAndSettle, but a spinner or a running bar does not hold it up.
  static Future<void> settle(WidgetTester tester) => Future.forEach(
        List.filled(8, const Duration(milliseconds: 100)),
        tester.pump,
      );
}

Finder byId(String id) => find.bySemanticsIdentifier(id);

Future<void> tapId(WidgetTester tester, String id) async {
  // Its middle, where it is tapped: a row can be higher than the page is.
  await Scrollable.ensureVisible(tester.element(byId(id)), alignment: 0.5);
  await tester.pump();
  await tester.tap(byId(id));
  await SyncScreen.settle(tester);
}

/// A button that opens something, for sheets.
class Opener extends StatelessWidget {
  const Opener(this.open, {super.key});
  final void Function(BuildContext context) open;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Semantics(
            identifier: 'open',
            child: TextButton(onPressed: () => open(context), child: const Text('open')),
          ),
        ),
      );
}
