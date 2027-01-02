import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, ValueListenable, defaultTargetPlatform;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../widgets/backup_ui.dart';

/// Opens the recovery key screen (route `backup/recovery_key`), which makes a
/// new key on open.
///
/// The page sits on the navigator, above the caller's [AccentScope], so the
/// caller's accent, or [accent] where it has no scope, goes with it.
Future<void> openRecoveryKey(BuildContext context, {Accent? accent}) {
  final pageAccent = accent ?? AccentScope.of(context);
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'backup/recovery_key'),
      builder: (_) => AccentScope(accent: pageAccent, child: const RecoveryKeyScreen()),
    ),
  );
}

/// Where making the key stands.
sealed class _Load {
  const _Load();
}

class _Making extends _Load {
  const _Making();
}

class _Failed extends _Load {
  const _Failed();
}

class _Made extends _Load {
  const _Made(this.key);

  final NewRecoveryKey key;
}

/// "Your recovery key" (`backup.jsx` BkRecoveryKey, frame 5.5): makes a new
/// key ([BackupService.makeRecoveryKey]), shows it once, lets the patient
/// copy it, and asks them to confirm it is saved off the phone before Done
/// ([BackupService.markRecoveryKeySaved]).
///
/// The new key opens the backup only once the patient taps Done; leaving
/// without it keeps any earlier key working. The key is only ever in this
/// screen's state, never logged nor kept: the plain key is not stored
/// anywhere, so opening the screen again makes a new one. It is dropped when
/// the screen closes. The design's "Save as PDF" is left out: the module has
/// no PDF support.
class RecoveryKeyScreen extends ConsumerStatefulWidget {
  const RecoveryKeyScreen({super.key});

  @override
  ConsumerState<RecoveryKeyScreen> createState() => _RecoveryKeyScreenState();
}

class _RecoveryKeyScreenState extends ConsumerState<RecoveryKeyScreen> {
  // Not setState: view state lives in listenables (CODING_STANDARDS §7). The
  // key lives only here and is cleared in [dispose].
  final _load = ValueNotifier<_Load>(const _Making());
  final _ack = ValueNotifier<bool>(false);
  final _copied = ValueNotifier<bool>(false);
  final _saving = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    unawaited(_make());
  }

  @override
  void dispose() {
    _load
      ..value = const _Making()
      ..dispose();
    _ack.dispose();
    _copied.dispose();
    _saving.dispose();
    super.dispose();
  }

  Future<void> _make() async {
    final service = ref.read(backupServiceProvider);
    _load.value = const _Making();
    _ack.value = false;
    _copied.value = false;
    try {
      final made = await service.makeRecoveryKey();
      if (!mounted) return;
      _load.value = _Made(made);
    } on Object {
      if (!mounted) return;
      _load.value = const _Failed();
    }
  }

  Future<void> _copy(RecoveryKey key) async {
    await Clipboard.setData(ClipboardData(text: key.grouped));
    if (mounted) _copied.value = true;
  }

  /// How to turn on the screen lock / iCloud Keychain: neither setting can be
  /// opened from here, so it says where it is.
  Future<void> _showInstead(Messages m, {required bool android}) => showAppSheet<void>(
        context,
        name: 'backup/recovery_key_instead',
        builder: (ctx) => BackupSheetFrame(
          title: android ? m.rkScreenLockTitle : m.rkKeychainTitle,
          closeLabel: m.close,
          children: [
            BackupIconLine(
              icon: android ? LucideIcons.lockKeyhole : LucideIcons.keyRound,
              text: android ? m.rkScreenLockHowTo : m.rkKeychainHowTo,
            ),
            const SizedBox(height: 10),
            Semantics(
              identifier: 'recoveryKey.insteadDone',
              container: true,
              child: PButton(m.gotIt, block: true, onTap: () => Navigator.pop(ctx)),
            ),
          ],
        ),
      );

  Future<void> _done(Messages m) async {
    if (_saving.value) return;
    _saving.value = true;
    try {
      await ref.read(backupServiceProvider).markRecoveryKeySaved();
      if (!mounted) return;
      ref.invalidate(recoveryKeyStatusProvider);
      await Navigator.maybePop(context);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m.backupFailed)));
    } finally {
      if (mounted) _saving.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(accountStringsProvider);
    final android = defaultTargetPlatform == TargetPlatform.android;
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BalsmAppBar.withBack(title: m.recoveryKeyTitle, onBack: () => Navigator.maybePop(context)),
            Expanded(
              child: ValueListenableBuilder<_Load>(
                valueListenable: _load,
                builder: (context, load, _) => switch (load) {
                  _Making() => const Center(child: CircularProgressIndicator()),
                  _Failed() => ListView(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 32),
                      children: [
                        BackupNote(icon: LucideIcons.cloudOff, tone: BackupTone.warn, body: m.rkError),
                        const SizedBox(height: 12),
                        Semantics(
                          identifier: 'recoveryKey.retry',
                          container: true,
                          child: PButton(
                            m.tryAgain,
                            block: true,
                            variant: BtnVariant.secondary,
                            onTap: () => unawaited(_make()),
                          ),
                        ),
                      ],
                    ),
                  _Made(:final key) => _KeyBody(
                      m: m,
                      made: key,
                      copied: _copied,
                      onCopy: () => unawaited(_copy(key.key)),
                    ),
                },
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 16),
              child: ListenableBuilder(
                listenable: Listenable.merge([_load, _ack, _saving]),
                builder: (context, _) {
                  final made = _load.value is _Made;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (made) ...[
                        BackupCheckRow(
                          id: 'recoveryKey.ack',
                          label: m.rkAck,
                          value: _ack.value,
                          onChanged: (v) => _ack.value = v,
                        ),
                        const SizedBox(height: 8),
                        Semantics(
                          identifier: 'recoveryKey.done',
                          container: true,
                          child: PButton(
                            m.rkDone,
                            block: true,
                            size: BtnSize.lg,
                            loading: _saving.value,
                            onTap: _ack.value ? () => unawaited(_done(m)) : null,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Semantics(
                        identifier: 'recoveryKey.instead',
                        container: true,
                        child: PButton(
                          android ? m.rkInsteadAndroid : m.rkInsteadIos,
                          block: true,
                          variant: BtnVariant.ghost,
                          onTap: () => unawaited(_showInstead(m, android: android)),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The key, what it is for, Copy and the warning.
class _KeyBody extends StatelessWidget {
  const _KeyBody({required this.m, required this.made, required this.copied, required this.onCopy});

  final Messages m;
  final NewRecoveryKey made;
  final ValueListenable<bool> copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final accent = AccentScope.of(context);
    final groups = made.key.groups;
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 16),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: accent.bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
              child: Icon(LucideIcons.keySquare, size: 26, color: accent.d),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(
            m.rkHeadline,
            style: Typo.displayFace(rtl).copyWith(
              fontSize: FontSizes.title,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(m.rkBody, style: const TextStyle(fontSize: FontSizes.body, height: 1.5, color: AppColors.textSecondary)),
        const SizedBox(height: 16),
        Semantics(
          identifier: 'recoveryKey.key',
          container: true,
          child: Container(
            padding: const EdgeInsetsDirectional.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: AppColors.border),
            ),
            // The key reads left to right in every language.
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Column(
                children: [groups.take(3), groups.skip(3)]
                    .map(
                      (line) => Text(
                        line.join(' - '),
                        textAlign: TextAlign.center,
                        style: Typo.mono().copyWith(
                          fontSize: FontSizes.subhead,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          height: 1.6,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<bool>(
          valueListenable: copied,
          builder: (context, done, _) => Semantics(
            identifier: 'recoveryKey.copy',
            container: true,
            child: PButton(
              done ? m.rkCopied : m.rkCopy,
              block: true,
              variant: BtnVariant.secondary,
              icon: done ? LucideIcons.check : LucideIcons.copy,
              onTap: onCopy,
            ),
          ),
        ),
        const SizedBox(height: 14),
        BackupNote(icon: LucideIcons.triangleAlert, tone: BackupTone.warn, body: m.rkWarn),
      ],
    );
  }
}
