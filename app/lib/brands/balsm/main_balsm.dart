import 'dart:async';

import 'package:account/account.dart';
import 'package:app_links/app_links.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:emergency_card/emergency_card.dart';
import 'package:family/family.dart';
import 'package:family_link/family_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:geofence_block/geofence_block.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';

import '../../balsm_app/app_state.dart';
import '../../balsm_app/auth/boot_session.dart';
import '../../balsm_app/auth/go_online_controller.dart';
import '../../balsm_app/auth/server_social_providers.dart';
import '../../balsm_app/backup/app_backup_erasure_port.dart';
import '../../balsm_app/backup/backup_scheduler.dart';
import '../../balsm_app/backup/backup_wiring.dart';
import '../../balsm_app/care/map_packs/drift_map_pack_download_store.dart';
import '../../balsm_app/care/map_packs/map_pack_download_controller.dart';
import '../../balsm_app/care/map_packs/map_pack_download_store.dart';
import '../../balsm_app/deletion_reauth.dart';
import '../../balsm_app/family/profile_family_members.dart';
import '../../balsm_app/family/profile_own_emergency_card.dart';
import '../../balsm_app/flags.dart';
import '../../balsm_app/own_sync/own_sync_controller.dart';
import '../../balsm_app/own_sync/own_sync_ports.dart';
import '../../balsm_app/own_sync/own_sync_push.dart';
import '../../balsm_app/own_sync/own_sync_triggers.dart';
import '../../balsm_app/own_sync/own_sync_wiring.dart';
import '../../balsm_app/own_sync/ui/own_sync_cloud_section.dart';
import '../../balsm_app/own_sync/ui/own_sync_setup_sheet.dart';
import '../../balsm_app/own_sync/ui/own_sync_words.dart';
import '../../balsm_app/prefs.dart';
import '../../balsm_app/pregnancy/api_pregnancy_guidance.dart';
import '../../balsm_app/pregnancy/profile_pregnancy_babies.dart';
import '../../balsm_app/routes.dart';
import '../../balsm_app/screens/backup_consent_sheet.dart' show startBackupConsent;
import '../../balsm_app/screens/care_team_screen.dart';
import '../../balsm_app/screens/restore_flow.dart' show reopenAppDatabaseProvider, restoreBackupVersion;
import '../../balsm_app/shell.dart';
import '../../balsm_app/storage_target.dart';
import '../../balsm_app/vault/bind_file_store.dart';
import '../../balsm_app/widgets/lost_data_screen.dart';
import '../../balsm_app/widgets/profiles_data.dart' show CloudSyncSection;
import '../../balsm_app/widgets/storage_locations.dart' show balsmCloudSyncAvailable;
import '../../balsm_app/widgets/storage_overview.dart' show StorageCloudSpace, StorageSyncSection;
import 'install_source.dart';

/// In-session holder for the signed-in user id. `currentUserIdProvider` reads
/// this, so an in-session sign-in / sign-out is reflected immediately (the
/// boot-time secure-storage value only seeds it). Updated by the
/// UserSignedIn / UserSignedOut bus listeners in [main].
final _sessionUserIdProvider = StateProvider<UserId?>((ref) => null);

/// Entrypoint for the claude.ai/design "Patient App" Flutter port.
/// Restores the persisted session so a signed-in user skips the auth flow.
/// Run: flutter run -t lib/brands/balsm/main_balsm.dart --flavor balsm \
///        --dart-define-from-file=env/balsm/dev.json \
///        --dart-define-from-file=env/shared.json
/// Boots the app. [extraOverrides] is appended AFTER the production overrides,
/// so an entry for the same provider wins — that is the seam the e2e build and
/// the Patrol tests use to swap the API layer for fakes.
///
/// [onContainerReady] runs once the container is built and the API layer is
/// initialised, immediately before `runApp`. Same idea as [extraOverrides]: a
/// seam for alternate entrypoints, used by the docshots build to seed the
/// on-device database. Production callers pass neither.
Future<void> bootstrap({
  List<Override> extraOverrides = const [],
  Future<void> Function(ProviderContainer container)? onContainerReady,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Web: swap in the secret store whose key the browser will not hand out,
  // before anything reads a token or the database key.
  installWebSecureStorage();
  FlavorConfig.initFromEnvironment();

  // Android 15+ always draws the app under the navigation bar. Left at the
  // default, 3-button navigation lays a grey scrim over the app's bottom edge,
  // so the tab bar looks cut short and the whole screen reads as raised. A
  // transparent bar with no forced contrast lets the app's own surface run
  // under the buttons; the tab bar already keeps its labels clear of them.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        systemNavigationBarColor: AppColors.transparent,
        systemNavigationBarDividerColor: AppColors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
    );
  }

  // Telemetry: crash reporting + user-action analytics via the AnalyticsLogger
  // facade (Sentry backend). See docs/superpowers/specs/2026-07-03-telemetry-*.
  await initSentry();

  // Dev Config log capture: hook debugPrint + framework/async errors into the
  // in-memory ring buffer surfaced by the Dev Config Logs tab. Installed AFTER
  // Sentry so our handler chains on top (Sentry still receives every error).
  // Gated to dev/staging — never hold app logs in prod memory.
  if (FlavorConfig.current.serverSwitchingEnabled) {
    DevLogBuffer.instance.install();
  }
  // Global KV store (shared_preferences behind the interface) — the only
  // place that constructs it; everything else sees KeyValueDataSource.
  final globalKV = await SharedPrefsKVDataSource.create();

  // Product analytics (PostHog): behaviour, funnels, campaign attribution.
  // Opt-OUT — on unless the patient turned it off in Profile → Privacy & data.
  // The choice is read from disk BEFORE the SDK is set up, so an opted-out
  // device emits nothing on this launch, not even the native
  // `$application_opened`. Crash reporting (Sentry, above) is deliberately NOT
  // gated by it — see kAnalyticsConsentDefault.
  final analyticsConsent = await AnalyticsConsent.load(globalKV);
  // Events come only from a production build installed from a store on a real
  // phone. Dev and staging builds, simulators, TestFlight, App Review and
  // Play's pre-launch devices still start the SDK, so PostHog feature flags
  // work for testers, but send no events.
  final postHogCapture = await postHogCaptureAllowedHere(FlavorConfig.current.flavor);
  final postHogAnalytics = PostHogAnalyticsLogger(
    enabled: analyticsConsent.enabled,
    captureEvents: postHogCapture,
    // Remembers which account PostHog last identified, across launches.
    identityStore: globalKV,
  );
  analyticsConsent.addSink(postHogAnalytics);
  // First-touch campaign attribution: the utm_* parameters on the link that
  // first opened the app, if any. Read here rather than in DeepLinkHandler
  // because it has to reach the SDK before the first event — and because
  // attribution is about the FIRST launch, which is a boot-time question.
  // The link's own token/fragment is never touched; only the marketing
  // parameters are read, and only the allowlisted ones.
  final campaign = await CampaignAttribution.resolve(
    globalKV,
    launchUri: await _launchUri(),
  );
  // Surveys: choice-only, and only with analytics consent. The guard sits
  // between the native SDK and the survey UI, so a survey configured in
  // PostHog with a free-text question is refused here and reported, never
  // shown. Android and iOS only — elsewhere no native-triggered survey renders.
  AnalyticsLogger? surveyRefusals; // bound once the app logger exists, below
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
    final surveyGuard = ChoiceOnlySurveyPlatform.install(
      onRefused: (reason) => surveyRefusals?.log(
        'PostHog survey refused',
        level: LogLevel.warning,
        props: {
          'reason': reason,
        },
      ),
    );
    analyticsConsent.addSink(surveyGuard);
  }
  // Session replay is for support only: off unless the patient turned on
  // "Share screen recordings" (Privacy & data) in the last 7 days, because
  // Balsm support asked them to — and never without analytics consent. Read
  // before setup: the native recorder starts AT setup when replay is on, so
  // the SDK config is the only gate; a change takes effect on the next start.
  // Android and iOS only.
  final replayConsent = await ReplayConsent.load(globalKV);
  final replayOnThisPlatform =
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  final postHogConfigured = (FlavorConfig.current.posthogApiKey ?? '').isNotEmpty;
  final supportReplay = postHogConfigured &&
      postHogCapture &&
      replayOnThisPlatform &&
      supportReplayActive(analyticsEnabled: analyticsConsent.enabled, replay: replayConsent);
  await initPostHog(
    analyticsEnabled: analyticsConsent.enabled,
    captureEvents: postHogCapture,
    supportReplay: supportReplay,
    supportRecording: supportReplay
        ? supportRecordingSuperProperties(until: replayConsent.until!, code: replayConsent.supportCode!)
        : const {},
    campaign: campaign,
  );
  if (supportReplay) {
    // Withdrawing either consent stops the recording now, not next launch.
    replayConsent.markRecording();
    final stopper = SupportReplayStopper(recorder: const PostHogReplayRecorder(), replay: replayConsent);
    analyticsConsent.addSink(stopper);
  }
  if (postHogConfigured) {
    // Keep the linked-flag person property in step with the switch, so the
    // next launch's preloaded flags already match it, and switching it off
    // also turns the project's linked flag off for this device at once.
    // Not back on within a recording launch: that recorder was stopped and
    // must stay stopped until the next start.
    replayConsent.addListener(() {
      final on = replayConsent.enabled;
      if (!analyticsConsent.enabled || (on && supportReplay)) return;
      unawaited(applyFlagTargetingProperties(replaySupportConsent: on));
    });
  }

  // Feature flags. Sources are asked in order and the first that knows a flag
  // wins: PostHog (remote, consent-gated), then this build's FEATURE_FLAGS
  // define. Swapping or adding a tool is a line here and nowhere else.
  // load() restores what the last launch learned, so the first frame already
  // has real values; the refresh runs behind it and never blocks start-up.
  final flags = FeatureFlags(
    flags: AppFlags.all,
    sources: [
      PostHogFlagSource(
        allowed: () => (FlavorConfig.current.posthogApiKey ?? '').isNotEmpty && analyticsConsent.enabled,
      ),
      StaticFlagSource.fromEnvironment(),
    ],
    store: globalKV,
    allowOverrides: FlavorConfig.current.serverSwitchingEnabled,
  );
  await flags.load();
  FeatureFlags.current = flags;
  unawaited(flags.refresh());
  // Opting in or out of analytics changes what PostHog may be asked.
  analyticsConsent.addListener(() => unawaited(flags.refresh()));

  // A cloud-backup restore the app was killed in the middle of is finished or
  // undone first: it decides which database file and key are current, so it
  // runs before anything (the key check included) looks at either. Runs even
  // with the cloud_backup flag off.
  try {
    await recoverInterruptedRestoreAtBoot(SecureStorageWrapper());
  } on Object catch (e, st) {
    // Never fatal: recovery only moves files back into place, and the key
    // check below still catches a database left without its key.
    const SentryAnalyticsLogger().logError(e, stackTrace: st, message: 'restore recovery failed');
  }

  // An encrypted database whose key the keychain no longer returns (the iOS
  // app moving Apple teams does this) can never be opened. Ask the patient
  // first instead of starting on a database where every read fails (#172).
  if (await checkDbKey() == DbKeyStatus.lost) {
    await recoverLostData(lang: await PatientAppPrefs(globalKV).lang());
  }
  // On-device encrypted PHI database. Opened once; a cloud-backup restore
  // swaps the file underneath, so providers read it through this handle and
  // the restore flow invalidates `appDatabaseProvider` to reopen it.
  final dbHandle = AppDatabaseHandle(await AppDatabase.open());
  // Map-pack downloads live here — see map_pack_download_controller.dart.
  //
  // Not on web: path_provider has no web implementation, so the call throws
  // MissingPluginException — and, awaited here, that stopped the whole app
  // from starting in a browser. There is no file system to download a pack
  // into there anyway; the map's download button is hidden to match.
  final mapPacksDir = kIsWeb ? null : await getApplicationSupportDirectory();
  final keychain = SecureStorageWrapper();
  // App-shell prefs load before the session: the session check below reads
  // them to tell a reinstall (prefs empty, keychain kept) from a normal start.
  final paPrefs = PatientAppPrefs(globalKV);
  await paPrefs.migrate();
  // Current authenticated user id (opaque, non-PHI), if signed in, after the
  // crash/reinstall repairs in resolveBootSession — which must run before
  // anything else reads balsm.user_id / balsm.account_mode. The container
  // isn't built yet, so the offline service is constructed directly; it
  // publishes nothing here, so a throwaway EventBus is fine.
  final boot = await resolveBootSession(
    storage: keychain,
    prefs: paPrefs,
    offline: OfflineAccountService(
      storage: keychain,
      hasher: Argon2idOfflinePasswordHasher(),
      eventBus: EventBus(),
    ),
  );
  final accountMode = boot.accountMode;
  var containerUserId = boot.sessionUserId;

  // Route on the credentials, not just the prefs flag — see load()'s doc.
  final state = await PatientAppState.load(
    paPrefs,
    hasSession: containerUserId != null,
    accountMode: accountMode,
    pendingMerge: boot.pendingMerge,
    hasOfflinePassword: boot.hasOfflinePassword,
  );
  state.backup.scheduler =
      (enabled, {required cellular}) => registerBackupScheduler(enabled: enabled, cellular: cellular);
  state.attachFlags(flags);
  // Before the first frame: someone else's backup shows nothing.
  state.backup.isOthers = () => backupIsOthers(keychain);
  await state.backup.refreshOwner();
  final fileStore = await createUserFileStore(
    activeUser: () => containerUserId,
    keychain: keychain,
  );
  // Cloud backup: where it reads and writes, and who this phone is. Not on web
  // (no file system); backup settings report it disabled there.
  final backupLocations = kIsWeb ? null : await BackupLocations.resolve();
  final backupDevice = kIsWeb ? null : await loadDeviceIdentity(paPrefs);

  final container = ProviderContainer(
    retry: noProviderRetry,
    overrides: [
      // The app-shell state: one instance, owned by Riverpod (see app_state).
      patientAppStateProvider.overrideWith((ref) => state),
      featureFlagsProvider.overrideWithValue(flags),
      backupPrefsProvider.overrideWith((ref) => state.backup),
      // Profile › Storage & sync (the account module's screen) shows the
      // app's "Profiles and data" row and storage overview in its storage slot.
      backupStorageSectionProvider.overrideWithValue((_) => const StorageSyncSection()),
      // Each cloud's own screen there: its space ("In <cloud>"), what
      // syncs to it, and "Back up to <cloud>" through the one-time ask.
      backupCloudSlotsProvider.overrideWithValue(
        BackupCloudSlots(
          space: (_, target) => StorageCloudSpace(cloud: target),
          profilesData: (_, target) => CloudSyncSection(target),
          offersSync: (ref, target) => ref.watch(ownSyncProvider).offers(storageTargetFor(target)),
          syncLine: (context, ref, target, {required hasBackup}) => AppScope.of(context).cloudSyncLine(
            ref.watch(ownSyncProvider),
            storageTargetFor(target),
            hasBackup: hasBackup,
          ),
          syncTrouble: (context, ref, target) =>
              AppScope.of(context).cloudSyncTrouble(ref.watch(ownSyncProvider), storageTargetFor(target)),
          connectSync: (context, target) => showOwnSyncSetUp(context, AppScope.of(context), storageTargetFor(target)),
          disconnectSync: disconnectSyncFromPage,
          startBackup: startBackupConsent,
          balsmCloudSync: (context) => balsmCloudSyncAvailable(AppScope.of(context)),
          // Backup history: an older copy of this phone's own backup.
          restoreVersion: restoreBackupVersion,
        ),
      ),
      // Fan out telemetry to a list of providers: Sentry (crash/diagnostics) and
      // PostHog (product analytics, consent-gated) always, plus a console sink
      // (scrubbed) added only in debug builds, and the Dev Config log buffer in
      // dev/staging.
      analyticsLoggerProvider.overrideWithValue(
        MultiAnalyticsLogger([
          const SentryAnalyticsLogger(),
          postHogAnalytics,
          if (kDebugMode) const ConsoleAnalyticsLogger(),
          // Feeds Dev Config's log bundle; only where that buffer is installed.
          if (FlavorConfig.current.serverSwitchingEnabled) DevLogAnalyticsLogger(),
        ]),
      ),
      // In-app feedback → Sentry's User Feedback inbox.
      feedbackReporterProvider.overrideWithValue(const SentryFeedbackReporter()),
      // The patient's product-analytics choice, so Privacy & data can flip it.
      analyticsConsentProvider.overrideWith((ref) => analyticsConsent),
      replayConsentProvider.overrideWith((ref) => replayConsent),
      // Bind the account module's adapter into core's cross-module read port so
      // other modules (e.g. home) read the account summary without importing it.
      readAccountRepositoryProvider.overrideWith(
        (ref) => buildAccountAdapter(
          ref,
          locale: () {
            final s = ref.read(patientAppStateProvider);
            return (country: s.country.value, language: s.lang.value);
          },
        ),
      ),
      globalKVDataSourceProvider.overrideWithValue(globalKV),
      // ── Real P001 module provider seams (recovered from bootstrap.dart) ─────
      appDatabaseProvider.overrideWith((ref) => dbHandle.current),
      // Restored rows kept in the signed-in account: a fresh connection makes
      // every open screen re-read them (see `RestoredData.keep`).
      reopenAppDatabaseProvider.overrideWithValue(dbHandle.closeForRestore),
      // Cached server read models (account summary, deny list, care directory).
      // Shares the encrypted database but its own table — see `_cacheSchema`.
      cacheStoreProvider.overrideWith((ref) => DriftCacheStore(ref.watch(appDatabaseProvider))),
      // Map-pack download state — its own two tables, see `_mapPacksSchema`.
      mapPackDownloadStoreProvider.overrideWith((ref) => DriftMapPackDownloadStore(ref.watch(appDatabaseProvider))),
      if (mapPacksDir != null) mapPackSupportDirProvider.overrideWithValue(mapPacksDir),
      // Reactive: reads the in-session holder (seeded from storage below), so
      // sign-in/out updates every PHI reader without an app restart.
      currentUserIdProvider.overrideWith((ref) => ref.watch(_sessionUserIdProvider)),
      // Flutter-side API controller owns the shared BalsmApiClient; the derived
      // balsmApiClientProvider reads `.client` off it.
      // Emails the server writes (deletion confirmation, codes) follow the app's
      // language, read through apiLanguageProvider (overridden below).
      balsmApiControllerProvider.overrideWith(
        (ref) => balsmApiControllerFor(ref, storage: SecureStorageWrapper.storage),
      ),
      secureStorageProvider.overrideWithValue(keychain),
      userFileStoreProvider.overrideWithValue(fileStore),
      // Family (Mother & Child) reads and writes member profiles through the
      // profile module; the two modules never import each other.
      familyMembersPortProvider.overrideWith(profileFamilyMembersPort),
      // Pregnancy's babies are prenatal profiles of the profile module, bound
      // the same way.
      pregnancyBabiesPortProvider.overrideWith(profilePregnancyBabiesPort),
      // Weekly pregnancy guidance: general content from the API, last good copy
      // kept on the device.
      pregnancyGuidanceSourceProvider.overrideWith(apiPregnancyGuidanceSource),
      // Family links seal the account holder's own emergency card from the
      // profile and account modules, bound the same way.
      ownEmergencyCardReaderProvider.overrideWith(profileOwnEmergencyCard),
      // Emergency card reads the on-device HealthProfile (PHI stays on-device).
      emergencySnapshotReaderProvider.overrideWith(
        _ProfileEmergencySnapshotReader.new,
      ),
      // Profile QR identity payload (spec v2.0): name/DOB/gender from the
      // account profile, language from app prefs. Offline → null identity
      // fields; the standing refresh path fills them in later.
      profileIdentityReaderProvider.overrideWith(
        (ref) => _AccountProfileIdentityReader(ref, PatientAppPrefs(globalKV)),
      ),
      // Account country-change consults the geofence denied-countries repo.
      apiLanguageProvider.overrideWithValue(() => state.lang.value),
      reauthPortProvider.overrideWith(_AuthReauthPort.new),
      // Re-auth before a signed-in deletion request: password, or Apple/Google
      // through the sign-in credential ports.
      deletionReauthPortProvider.overrideWith(AppDeletionReauthPort.new),
      deniedCountriesPortProvider.overrideWith(
        (ref) => _GeofenceDeniedCountriesPort(
          ref.watch(deniedCountriesRepositoryProvider),
        ),
      ),
      // ── Encrypted cloud backup (whole phone → user's own iCloud / Drive) ────
      // Behind AppFlags.cloudBackup: with the flag off the settings say
      // disabled, so nothing runs and nothing is deleted.
      // Account deletion erases the account from the backup (GDPR).
      backupErasurePortProvider.overrideWith(
        (ref) => AppBackupErasurePort(
          service: () => ref.read(backupServiceProvider),
          endSync: (userId) => ref.read(endOwnSyncProvider)(userId, deletesCopies: true),
        ),
      ),
      backupServiceProvider.overrideWith((ref) {
        final keychain = ref.watch(secureStorageProvider);
        final accounts = AppBackupAccountsReader(
          keychain: keychain,
          displayName: (id) async => (await ref.read(readAccountRepositoryProvider).getAccount(id))?.displayName,
        );
        void progress(BackupProgress? p) => ref.read(backupProgressProvider.notifier).state = p;
        final service = BackupService(
          bus: ref.watch(eventBusProvider),
          engineFor: (target) {
            if (backupLocations == null || backupDevice == null) throw UnsupportedError('no cloud backup here');
            return buildBackupEngine(
              target,
              // Read per run: a restore may have swapped the database since.
              db: ref.read(appDatabaseProvider),
              vault: fileStore,
              keychain: keychain,
              accounts: accounts,
              device: backupDevice,
              locations: backupLocations,
              onProgress: (done, total) => progress(BackupProgress(done, total)),
            );
          },
          status: ref.watch(syncStatusProvider.notifier),
          secondStatus: ref.watch(secondBackupStatusProvider.notifier),
          analytics: ref.watch(analyticsLoggerProvider),
          settings: () => loadBackupSettings(flags: flags, prefs: paPrefs, keychain: keychain),
          onWifi: onUnmeteredNetwork,
          onMobileData: onMobileDataOnly,
          extraTime: backupExtraTime,
          local: keychain,
          localOwners: () => localBackupOwners(ref.read(appDatabaseProvider), fileStore),
          hasCloudCopy: () => hasKeptBackup(keychain),
          restorePending: () => restoreUnsettled(paPrefs, keychain),
          currentAccount: () => currentBackupAccount(keychain),
          onClaimed: state.backup.resetForNewOwner,
          driveQuota: () async {
            final drive = DriveBackupStore(clientFactory: driveAppDataClient);
            try {
              return await drive.quota();
            } finally {
              await drive.close();
            }
          },
          driveEmail: () async {
            final drive = DriveBackupStore(clientFactory: driveAppDataClient);
            try {
              return await drive.accountEmail();
            } finally {
              await drive.close();
            }
          },
          // Whether the device is signed in to iCloud, asked before backup is
          // turned on there.
          icloudAccountStatus: () => CloudKitBackupStore().accountStatus(),
          // The one interactive Google prompt (account picker + the
          // drive.appdata permission); every run then uses it silently.
          connectDrive: () async {
            final client = await driveAppDataClient(interactive: true);
            client?.close();
            return client != null;
          },
          onlineStream: connectivityOnlineStream(),
          onProgress: progress,
          // iCloud Keychain always counts as syncing (iOS cannot tell when it
          // is off); Block Store only with a screen lock. A key made before
          // the store could take it is copied there now.
          keySyncs: () => backupKeyVault(keychain).keepSynced(),
          // One password for backup and own-cloud sync.
          onPasswordSet: (password) => ref.read(ownSyncProvider.notifier).passwordChanged(password),
        );
        ref.onDispose(service.dispose);
        return service;
      }),
      // Restore reads the platform's default target (iCloud on iPhone, Drive
      // on Android) without a sign-in prompt; the restore flow picks a target
      // explicitly through restoreEngineFor (Drive may then show the account
      // picker). Closing the database goes through the handle, so the flow
      // can reopen the restored file.
      if (backupLocations != null) ...[
        ownSyncPortsProvider.overrideWithValue(
          buildOwnSyncPorts(
            prefs: paPrefs,
            kv: globalKV,
            keychain: keychain,
            files: fileStore,
            locations: backupLocations,
            onSyncedChanged: state.backup.syncChanged,
          ),
        ),
        // What the Storage sheet's breakdown measures; the database is read
        // per use, so a restore's swapped file is never a stale handle.
        storageUsageProvider.overrideWith(
          (ref) => StorageUsageService(
            db: ref.read(appDatabaseProvider),
            dbFile: backupLocations.dbFile,
            vaultRoot: backupLocations.vaultRoot,
            vault: fileStore,
          ).compute(),
        ),
        backupUsageProvider.overrideWith((ref, target) async {
          final db = ref.read(appDatabaseProvider);
          final contents = await ref.read(backupServiceProvider).contents(target);
          if (contents == null) return null;
          return StorageUsageService(
            db: db,
            dbFile: backupLocations.dbFile,
            vaultRoot: backupLocations.vaultRoot,
            vault: fileStore,
          ).compute(backup: contents);
        }),
        restoreEngineForProvider.overrideWith(
          (ref) {
            final db = ref.watch(appDatabaseProvider);
            final keychain = ref.watch(secureStorageProvider);
            return (target) => buildRestoreEngine(
                  target,
                  db: db,
                  vault: fileStore,
                  keychain: keychain,
                  locations: backupLocations,
                  closeDb: dbHandle.closeForRestore,
                  liveDb: () => dbHandle.current,
                  interactive: true,
                  // Marks the backup this installation wrote ("This phone").
                  installId: backupDevice?.installId,
                );
          },
        ),
        restoreEngineProvider.overrideWith(
          (ref) => buildRestoreEngine(
            PatientAppPrefs.defaultBackupTarget(),
            db: ref.watch(appDatabaseProvider),
            vault: fileStore,
            keychain: ref.watch(secureStorageProvider),
            locations: backupLocations,
            closeDb: dbHandle.closeForRestore,
            liveDb: () => dbHandle.current,
            installId: backupDevice?.installId,
          ),
        ),
      ],
      // ── Care-team cloud sync (structured PHI rows → Balsm's own database) ──
      // Distinct from the Drive blob backup above, and running alongside it: this
      // mirrors care_provider rows to Balsm so the roster survives device loss for
      // patients with no Google session (email-OTP / Apple), who get no blob at all.
      careTeamSyncServiceProvider.overrideWith(
        (ref) => CareTeamSyncService(
          api: ref.watch(careTeamApiProvider),
          outbox: SyncOutboxDao(ref.watch(appDatabaseProvider)),
          db: ref.watch(appDatabaseProvider),
          // Its OWN status, not the Drive backup's — see careTeamSyncStatusProvider.
          status: ref.watch(careTeamSyncStatusProvider.notifier),
          activeUser: () => ref.read(currentUserIdProvider),
          // The sync flags, then the patient's switch in Storage & sync; read
          // per run so a change to either takes effect on the next trigger.
          enabled: () async => cloudSyncOn(DataCategory.care, flags) && await PatientAppPrefs(globalKV).careCloudSync(),
          // customStatement does not notify drift streams, so merged rows stay
          // invisible without this.
          onChanged: () => ref.invalidate(careTeamProvider),
        ),
      ),
      ...extraOverrides,
    ],
  );
  final analytics = container.read(analyticsLoggerProvider);
  surveyRefusals = analytics;

  // Every framework error → telemetry (still shown in debug console).
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    analytics.logError(
      details.exception,
      stackTrace: details.stack,
      message: details.context?.toString(),
    );
  };
  // Every uncaught async / platform error → telemetry (fatal).
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    analytics.logError(error, stackTrace: stack, fatal: true);
    return true;
  };

  // Every domain AppEvent published on the bus → analytics event/breadcrumb.
  EventBusAnalyticsForwarder(
    bus: container.read(eventBusProvider),
    analytics: analytics,
  ).start();

  // Seed the in-session user id from the boot-time session.
  container.read(_sessionUserIdProvider.notifier).state = containerUserId;
  // Cloud backup triggers: data changes (debounced ~1 h), the device coming
  // back online (inside the service) and the daily OS task. Each run checks
  // the flag and the patient's settings first.
  // Own-cloud sync, for whoever turned it on: at start, after a change, and
  // every few minutes while Balsm is open.
  container
    ..read(backupDebouncerProvider)
    ..read(ownSyncTriggersProvider)
    ..read(ownSyncPushProvider);
  unawaited(container.read(backupServiceProvider).hydrateStatus());
  // The backup is one account's: someone else signing in sees none of it.
  state.backup.onOwnerChanged = () => unawaited(container.read(backupServiceProvider).hydrateStatus());
  void refreshBackupOwner(Object _) => unawaited(state.backup.refreshOwner());
  container.read(eventBusProvider).on<UserSignedIn>().listen(refreshBackupOwner);
  container.read(eventBusProvider).on<UserSignedOut>().listen(refreshBackupOwner);
  container.read(eventBusProvider).on<SessionExpired>().listen(refreshBackupOwner);
  // The weekly quiet check that the backup can be restored (`BkHealth`):
  // only when it is a week old, on Wi-Fi unless mobile data is allowed.
  unawaited(container.read(backupServiceProvider).checkHealthIfDue());
  // A backup this phone made earlier stays restorable with the flag off.
  unawaited(
    backupKeyVault(keychain).read().then((k) => state.backup.setHasKeptBackup(k != null)).catchError((_) {}),
  );
  unawaited(
    loadBackupSettings(flags: flags, prefs: paPrefs, keychain: keychain).then(
      (s) => registerBackupScheduler(
        enabled: s.enabled && s.frequency != BackupFrequency.manual,
        cellular: s.cellular,
      ),
    ),
  );
  // Which social providers the server accepts (GET /auth/providers): asked at
  // every start; Welcome, the email screen and Account details ask again.
  unawaited(container.read(serverSocialProvidersProvider.notifier).refresh());
  // Bind telemetry to the restored session (opaque id only), on every launch.
  // Nothing when there is no id — signed out, or a device-only account, whose
  // id never leaves the phone: only an explicit sign-out resets the analytics
  // identity (see the sign-out listener), so a launch after a session expired
  // stays on the same person.
  final restoredTelemetryId = telemetryUserId(accountMode, containerUserId);
  if (restoredTelemetryId != null) analytics.setUser(restoredTelemetryId);

  // Keep the in-session user id live: sign-in sets it, sign-out clears it, so
  // every PHI reader (profile/meds/emergency/backup) sees the current user
  // without an app restart.
  container.read(eventBusProvider).on<UserSignedIn>().listen((e) {
    // A different account taking over mid-process (crash skipped the
    // sign-out sweep): the stored permanent QR belongs to the PREVIOUS
    // account — its jti resolves to their identity payload. Drop it before
    // the new session can display or refresh it.
    if (containerUserId != null && containerUserId != e.userId) {
      unawaited(container.read(permanentQrStoreProvider).clear());
    }
    containerUserId = e.userId;
    container.read(_sessionUserIdProvider.notifier).state = e.userId;
    // The backup manifest names the account's email and provider so restore
    // can ask for the right sign-in; nothing else keeps them on the phone.
    unawaited(
      AppBackupAccountsReader.rememberSignIn(
        container.read(secureStorageProvider),
        userId: e.userId.value,
        email: e.email,
        provider: e.provider,
      ),
    );
    // Also on sign-IN, not just sign-out: a crash mid-session leaves rows
    // behind, and the next account to sign in would inherit them. Re-fetching
    // a summary on sign-in is correct anyway.
    unawaited(container.read(cacheStoreProvider).clearAll());
    // Opaque id only. Attributes this session's telemetry to the account that
    // is actually signed in — without it every event stays on the device's
    // anonymous id and cohort/retention reporting is meaningless. A
    // device-only account (created, or still not online) stays anonymous:
    // the mode is read after the event because go-online flips it to online
    // before announcing the sign-in. No reset first: PostHogAnalyticsLogger
    // resets only when a different account was identified, so the anonymous
    // journey that led to this sign-in stays on the person.
    unawaited(
      telemetryUserIdAfterSignIn(keychain, e).then((id) {
        // Skip if another account took over while the mode was read.
        if (id != null && containerUserId == e.userId) analytics.setUser(id);
      }).catchError((Object _) {}),
    );
  });
  container.read(eventBusProvider).on<UserSignedOut>().listen((_) {
    containerUserId = null;
    container.read(_sessionUserIdProvider.notifier).state = null;
    // Severs the analytics identity. Without this the next account to sign in
    // on this device keeps emitting under the previous patient's person — the
    // telemetry equivalent of the cache and permanent-QR sweeps below, and the
    // reason this is a privacy fix rather than a metrics one.
    analytics.setUser(null);
    // Cached read models are per-account. Leaving them would show the previous
    // user's handle to whoever signs in next on this device.
    unawaited(container.read(cacheStoreProvider).clearAll());
    // The permanent profile QR is account-owned (jti + AES key). Left in the
    // keychain it would render the previous user's QR — and decrypt their
    // identity payload — for whoever signs in next on this device.
    unawaited(container.read(permanentQrStoreProvider).clear());
  });

  // T173: country change → refresh locale-derived state. Re-fetches the
  // account summary so greeting/locale-dependent reads reflect the change.
  // App-lifetime subscription, mirrors the forwarder above.
  container.read(eventBusProvider).on<CountryChanged>().listen((_) async {
    await container.read(readAccountRepositoryProvider).refresh('self');
    container.invalidate(accountSummaryProvider);
  });

  // Apply the persisted server preset BEFORE the first API call: init() reads
  // the saved preset (`saved ?? defaultServer`) and sets the client base URL.
  // Without this the dev server-selector choice (Local / Staging) is dropped on
  // every relaunch and the app silently reverts to the default server. Must run
  // before runApp — no API request is issued before this point.
  await container.read(balsmApiControllerProvider).init();

  // Go-online retry: an account that went online but whose offline password
  // (`balsm.offline.pw_plain`) or disclosure acceptance never reached the
  // server tries again now. retryPending never throws; the catchError is a
  // backstop so a keychain error can't surface as an unhandled zone error.
  if (accountMode == AccountMode.online && containerUserId != null) {
    unawaited(container.read(goOnlineControllerProvider).retryPending().catchError((Object _) {}));
  }

  // Permanent medical-profile QR: if one exists, silently re-sync its
  // server-side ciphertext with the current on-device profile so a scan
  // always shows current data. No-op when nothing changed or no permanent
  // QR exists; failures retry on the next launch / sheet open.
  if (containerUserId != null) {
    unawaited(container.read(refreshPermanentQrUseCaseProvider)());
  }

  // Migrate the app-shell preference group before its first read.
  // A dead API session (the refresh was REJECTED — the transport has already
  // cleared the stored tokens). Mirror it in-app: drop the in-session user id
  // so every PHI reader goes null, persist signed-out, and leave the shell NOW.
  //
  // The route change is the part that was missing. Without it the patient sat
  // in the signed-in shell with no session: every read resolved to nothing, and
  // because the tokens were already gone there was no second failure to fire
  // another event. The only escape was relaunching the app — and Profile, where
  // the sign-out button lives, was one of the screens showing nothing.
  //
  // Declared after load() because it needs the state object it routes on.
  container.read(eventBusProvider).on<SessionExpired>().listen((_) {
    containerUserId = null;
    container.read(_sessionUserIdProvider.notifier).state = null;
    // The analytics identity is kept: the same patient usually signs back in,
    // and their events must stay on one person. Someone else signing in is
    // handled by PostHogAnalyticsLogger, which resets for a different account.
    unawaited(paPrefs.setSignedIn(false));
    unawaited(container.read(cacheStoreProvider).clearAll());
    if (state.route == AppRoutes.app) state.go(AppRoutes.welcome);
  });
  // The shell's own screens (welcome, sign-in, each tab…) change inside the
  // root route, which no navigator observer sees.
  var shownScreen = state.screenName;
  state.addListener(() {
    final screen = state.screenName;
    if (screen == shownScreen) return;
    shownScreen = screen;
    logScreenView(analytics, screen, action: 'switch');
  });
  if (onContainerReady != null) await onContainerReady(container);
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: _ReplayRoot(
        supportReplay,
        PatientApp(
          navObservers: [
            // The root route is the shell, which swaps its screens in place;
            // the listener below logs those swaps.
            AnalyticsRouteObserver(analytics, rootScreen: () => state.screenName),
            // Where a survey sheet opens; sends no screen events of its own.
            surveyContextObserver(),
          ],
        ),
      ),
    ),
  );
}

/// Adapts the `profile` package's on-device DAO into the `emergency_card`
/// [EmergencySnapshotReader] port. PHI never leaves the device here.
class _AccountProfileIdentityReader implements ProfileIdentityReader {
  _AccountProfileIdentityReader(this._ref, this._prefs);

  final Ref _ref;
  final PatientAppPrefs _prefs;

  @override
  Future<ProfileQrPayload> readIdentity() async {
    String? name;
    String? dob;
    String? gender;
    try {
      final details = await _ref.read(accountProfileUseCaseProvider).load();
      if (details != null) {
        final joined =
            [details.firstName, details.lastName].whereType<String>().where((part) => part.isNotEmpty).join(' ');
        name = details.displayName ?? (joined.isEmpty ? null : joined);
        dob = details.dateOfBirth;
        gender = details.gender?.name;
      }
    } on Object catch (_) {
      // Offline or signed out mid-flow — mint an identity-less payload; the
      // refresh use case rewrites it once the profile is reachable.
    }
    final lang = await _prefs.lang();
    return ProfileQrPayload(
      name: name,
      dateOfBirth: dob,
      gender: gender,
      lang: lang,
      createdAt: DateTime.now(),
    );
  }
}

class _ProfileEmergencySnapshotReader implements EmergencySnapshotReader {
  _ProfileEmergencySnapshotReader(this._ref);

  final Ref _ref;

  @override
  Future<EmergencyCardSnapshot?> readSnapshot() async {
    final userId = _ref.read(currentUserIdProvider);
    if (userId == null) return null;
    final profile = await _ref.read(profileDataSourceProvider).getProfile(userId);
    if (profile == null) return null;

    final primary = profile.emergencyContacts
        .where((c) => c.isPrimary)
        .cast<EmergencyContact?>()
        .firstWhere((_) => true, orElse: () => null);

    return EmergencyCardSnapshot(
      bloodType: profile.bloodType,
      allergyNames: profile.allergies.map((a) => a.name).toList(),
      conditionNames: profile.conditions.map((c) => c.name).toList(),
      primaryContact: primary == null ? null : (name: primary.name, phone: primary.phone),
      createdAt: DateTime.now(),
    );
  }
}

/// Adapts `geofence_block`'s [ReadDeniedCountriesRepository] into the `account`
/// [DeniedCountriesPort].
class _GeofenceDeniedCountriesPort implements DeniedCountriesPort {
  _GeofenceDeniedCountriesPort(this._repo);

  final ReadDeniedCountriesRepository _repo;

  @override
  Future<bool> isDenied(String countryCode) => _repo.isDenied(countryCode);
}

/// The link that launched this run, or null for a normal launch.
///
/// Guarded and time-boxed: this is a platform-channel call on the boot path, and
/// campaign attribution is never worth delaying — let alone failing — a launch
/// over. `DeepLinkHandler` reads the same link again for routing; querying it
/// twice is free.
Future<Uri?> _launchUri() async {
  try {
    return await AppLinks().getInitialLink().timeout(const Duration(seconds: 2));
  } on Object catch (_) {
    return null;
  }
}

/// Production entrypoint. See [bootstrap].
Future<void> main() => bootstrap();

/// Binds `deletion`'s [ReauthPort] to `auth`'s OTP use cases.
///
/// `deletion` must not import `auth`, so the composition happens here. This
/// reuses the same challenge the app's own sign-in uses: proving control of
/// the mailbox is exactly the bar for deleting what that mailbox owns.
class _AuthReauthPort implements ReauthPort {
  _AuthReauthPort(this._ref);

  final Ref _ref;

  @override
  Future<AppResult<void>> requestChallenge(ReauthChannel channel, String identifier) async {
    if (channel != ReauthChannel.email) {
      return AppResult.failure(const ValidationFailure('Use your account email.'));
    }
    final country = _ref.read(patientAppStateProvider).country.value;
    final result = await _ref.read(signInUseCaseProvider).requestDeletionOtp(identifier, country);
    return result.isFailure ? AppResult.failure(_explained(result.error)) : result;
  }

  /// A device-only account is in the way: says where its email goes.
  AppFailure _explained(AppFailure failure) => failure is ConflictFailure
      ? ConflictFailure(_ref.read(patientAppStateProvider).strings.auth.link_device_only)
      : failure;

  @override
  Future<AppResult<void>> verify(ReauthCredentials credentials) async {
    if (credentials.channel != ReauthChannel.email) {
      return AppResult.failure(const ValidationFailure('Use your account email.'));
    }
    final result = await _ref.read(signInUseCaseProvider).verifyEmailOtp(
          email: credentials.identifier,
          code: credentials.secret,
        );
    return switch (result) {
      AppSuccess() => AppResult.success(null),
      AppFailureResult(:final failure) => AppResult.failure(_explained(failure)),
    };
  }
}

class _ReplayRoot extends StatelessWidget {
  const _ReplayRoot(this.enabled, this.app);
  final bool enabled;
  final Widget app;

  @override
  Widget build(BuildContext context) => enabled ? sessionReplayRoot(app) : app;
}
