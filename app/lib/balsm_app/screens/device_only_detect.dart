import 'dart:async';

import 'package:account/account.dart' show BackupNote, accountStrings;
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../backup/app_backup_prefs.dart';
import '../prefs.dart';
import '../widgets/backup_step.dart';
import 'restore_flow.dart' show RestoreSearching;

// ── What "Use on this device only" finds before setup ──────────────────────

/// What a silent look for a backup found, before the device-only setup.
sealed class DeviceOnlyDetection {
  const DeviceOnlyDetection();
}

/// Nothing found, or the look could not finish (no iCloud account, offline,
/// slow, any error): the setup opens as usual.
class NoBackupDetected extends DeviceOnlyDetection {
  const NoBackupDetected();
}

/// iPhone: backups in this Apple account's iCloud, newest first.
class ICloudBackupsDetected extends DeviceOnlyDetection {
  const ICloudBackupsDetected(this.found);
  final List<BackupCandidate> found;
}

/// Android: Block Store holds a Balsm backup key, so this Google account has
/// a backup in Google Drive. Drive itself is not searched until the patient
/// connects it.
class DriveBackupKeyDetected extends DeviceOnlyDetection {
  const DriveBackupKeyDetected();
}

/// Looks for a backup without asking the patient anything. May throw or
/// hang: [detectDeviceOnlyBackup] bounds it.
typedef DeviceOnlyBackupDetector = Future<DeviceOnlyDetection> Function();

/// The port "Use on this device only" detects through; overridden in tests.
///
/// - iPhone: lists Balsm backups in the private CloudKit database of the
///   phone's iCloud account (no prompt; no iCloud account reads as none).
/// - Android: asks Block Store whether it holds any Balsm backup key, a
///   yes/no with no key read and no prompt. Google Drive is never asked
///   here: connecting it is the patient's choice on the next screen.
final deviceOnlyBackupDetectorProvider = Provider<DeviceOnlyBackupDetector>(
  (ref) => () async => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => switch (await ref.read(restoreEngineForProvider)(BackupTarget.icloud).discover()) {
            final found when found.isNotEmpty => ICloudBackupsDetected(found),
            _ => const NoBackupDetected(),
          },
        TargetPlatform.android =>
          await BlockStoreKeyStore().hasAnyKey() ? const DriveBackupKeyDetected() : const NoBackupDetected(),
        _ => const NoBackupDetected(),
      },
);

/// How long the look may take before the setup opens without it.
const kDeviceOnlyDetectTimeout = Duration(seconds: 5);

/// Runs [detect], bounded by [kDeviceOnlyDetectTimeout]. Never throws: a
/// timeout or error is [NoBackupDetected].
Future<DeviceOnlyDetection> detectDeviceOnlyBackup(DeviceOnlyBackupDetector detect) async {
  try {
    return await detect().timeout(kDeviceOnlyDetectTimeout);
  } on Object {
    return const NoBackupDetected();
  }
}

/// Whether the first device-only setup screen shows "Restore from a
/// backup", the manual way to a backup the look cannot see (Google Drive on
/// an iPhone, a cleared Block Store). With the `cloud_backup` flag off it is
/// kept where the old rule offered a restore without a search: Android,
/// whose Drive cannot be searched without asking, so turning the flag off
/// never strands a backup. An iPhone with the flag off has had iCloud
/// searched already.
bool deviceOnlyRestoreLinkShown(AppBackupPrefs prefs) =>
    prefs.featureOn || PatientAppPrefs.defaultBackupTarget() == BackupTarget.drive;

// ── The screen ─────────────────────────────────────────────────────────────

/// "Use on this device only", before setup: a brief check for a backup
/// (`deviceOnly.checking`), then
/// - iCloud backups: "We found your backup from …", Restore
///   (`deviceOnly.found.restore`) or Start fresh (`deviceOnly.found.startFresh`),
///   other backups behind `deviceOnly.found.others`;
/// - a Block Store key: "You have a Balsm backup in Google Drive", Connect
///   Google Drive (`deviceOnly.connectDrive`) or Start fresh;
/// - nothing: [onSetup] at once, no screen to answer.
///
/// [onRestore] opens the restore flow (with a found backup, or on Google
/// Drive to search it) and handles how it ends. Back returns to Welcome.
class DeviceOnlyDetectPage extends ConsumerStatefulWidget {
  const DeviceOnlyDetectPage({required this.s, required this.onSetup, required this.onRestore, super.key});

  final PatientAppState s;

  /// To the device-only setup (nothing found, or Start fresh).
  final VoidCallback onSetup;

  final Future<void> Function(BackupTarget target, BackupCandidate? candidate) onRestore;

  @override
  ConsumerState<DeviceOnlyDetectPage> createState() => _DeviceOnlyDetectPageState();
}

class _DeviceOnlyDetectPageState extends ConsumerState<DeviceOnlyDetectPage> {
  late final Future<DeviceOnlyDetection> _detection = _detect();

  /// The found backup to restore (index into the iCloud list).
  final _picked = ValueNotifier<int>(0);

  /// "Other backups" opened.
  final _others = ValueNotifier<bool>(false);

  Future<DeviceOnlyDetection> _detect() async {
    final detect = ref.read(deviceOnlyBackupDetectorProvider);
    // The cards' dates are the account module's formatting, in the app's
    // language (Arabic is a deferred library).
    final (found, _) = await (
      detectDeviceOnlyBackup(detect),
      accountStrings.loadFor(Locale(widget.s.lang.value)).then<void>((_) {}, onError: (Object _) {}),
    ).wait;
    if (found is NoBackupDetected && mounted) widget.onSetup();
    return found;
  }

  @override
  void dispose() {
    _picked.dispose();
    _others.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final r = s.strings.restore;
    void back() => Navigator.maybePop(context);
    final fresh = BackupStepButton(
      s: s,
      id: 'deviceOnly.found.startFresh',
      label: r.start_fresh,
      variant: BtnVariant.ghost,
      onTap: widget.onSetup,
    );
    return FutureBuilder<DeviceOnlyDetection>(
      future: _detection,
      builder: (context, snap) => switch (snap.data) {
        ICloudBackupsDetected(:final found) => ValueListenableBuilder<int>(
            valueListenable: _picked,
            builder: (context, picked, _) => BackupStep(
              s: s,
              onBack: back,
              foot: [
                BackupStepButton(
                  s: s,
                  id: 'deviceOnly.found.restore',
                  label: r.offer_restore,
                  icon: LucideIcons.cloudDownload,
                  onTap: () => unawaited(widget.onRestore(BackupTarget.icloud, found[picked])),
                ),
                fresh,
              ],
              children: [
                const BackupHero(icon: LucideIcons.sparkles, tone: BackupHeroTone.mint),
                BackupStepHeading(
                  s: s,
                  title: r.found_title(backupWhen(s, found.first.header.createdAt)),
                  body: r.found_body,
                ),
                _card(found, 0, picked),
                if (found.length > 1)
                  _OtherBackups(s: s, open: _others, found: found, card: (i) => _card(found, i, picked)),
                const SizedBox(height: 14),
                BackupNote(body: r.offer_note),
              ],
            ),
          ),
        DriveBackupKeyDetected() => BackupStep(
            s: s,
            onBack: back,
            foot: [
              BackupStepButton(
                s: s,
                id: 'deviceOnly.connectDrive',
                label: r.detect_drive_connect,
                icon: LucideIcons.cloudDownload,
                onTap: () => unawaited(widget.onRestore(BackupTarget.drive, null)),
              ),
              fresh,
            ],
            children: [
              const BackupHero(icon: LucideIcons.cloudDownload),
              BackupStepHeading(s: s, title: r.detect_drive_title, body: r.detect_drive_body),
              BackupNote(body: r.offer_note),
            ],
          ),
        // Checking, and the moment before setup opens.
        NoBackupDetected() || null => BackupStep(
            s: s,
            onBack: back,
            children: [
              Semantics(
                identifier: 'deviceOnly.checking',
                container: true,
                child: RestoreSearching(s: s, title: r.detect_checking),
              ),
            ],
          ),
      },
    );
  }

  /// The card of found backup [i], picked like a radio when there are
  /// several (`deviceOnly.found.candidate.<i>`).
  Widget _card(List<BackupCandidate> found, int i, int picked) => BackupFoundCard(
        s: widget.s,
        target: BackupTarget.icloud,
        header: found[i].header,
        thisDevice: found[i].thisDevice,
        id: 'deviceOnly.found.candidate.$i',
        selected: found.length > 1 && i == picked,
        onTap: found.length > 1 ? () => _picked.value = i : null,
      );
}

/// "n other backups": opens the older backups under the newest one.
class _OtherBackups extends StatelessWidget {
  const _OtherBackups({required this.s, required this.open, required this.found, required this.card});

  final PatientAppState s;
  final ValueNotifier<bool> open;
  final List<BackupCandidate> found;
  final Widget Function(int index) card;

  @override
  Widget build(BuildContext context) {
    final r = s.strings.restore;
    return ValueListenableBuilder<bool>(
      valueListenable: open,
      builder: (context, isOpen, _) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Semantics(
              identifier: 'deviceOnly.found.others',
              button: true,
              expanded: isOpen,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => open.value = !isOpen,
                child: MinTapTarget(
                  child: Row(
                    spacing: 6,
                    children: [
                      Flexible(
                        child: Text(
                          isOpen ? r.others_title : r.detect_others(found.length - 1),
                          style: Typo.meta(ar: s.rtl).copyWith(color: s.accent.main, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Icon(isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: s.accent.main),
                    ],
                  ),
                ),
              ),
            ),
            if (isOpen) ...List.generate(found.length - 1, (k) => card(k + 1)),
          ],
        ),
      ),
    );
  }
}
