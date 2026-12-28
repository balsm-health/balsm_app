import 'dart:async';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:medications/medications.dart' show doseTime;
import 'package:qr_flutter/qr_flutter.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_controller.dart';
import '../private_screen.dart';
import 'own_sync_text_button.dart';
import 'own_sync_words.dart';

/// "Add another phone": a code the patient's other phone scans or types to
/// open the synced copy in [cloud], after this phone's own lock.
Future<void> showOwnSyncCode(BuildContext context, PatientAppState s, StorageTarget cloud) => showAppSheet<void>(
      context,
      name: 'own_sync/show_code',
      textDirection: s.dir,
      accent: s.accent,
      builder: (_) => _ShowCodeSheet(s: s, cloud: cloud),
    );

sealed class _Step {
  const _Step();
}

/// What to do, and why there is no code (any more).
class _Before extends _Step {
  const _Before({this.message, this.isAgain = false});
  final String? message;
  final bool isAgain;
}

class _Making extends _Step {
  const _Making();
}

class _Shown extends _Step {
  const _Shown(this.code, {required this.until, this.isTyped = false});
  final JoinCode code;
  final DateTime until;

  /// Shown as text too, for a phone that cannot scan.
  final bool isTyped;
}

class _ShowCodeSheet extends ConsumerStatefulWidget {
  const _ShowCodeSheet({required this.s, required this.cloud});
  final PatientAppState s;
  final StorageTarget cloud;

  @override
  ConsumerState<_ShowCodeSheet> createState() => _ShowCodeSheetState();
}

/// The code is held here only, while it is on the screen. It ends when its
/// time is over, when Balsm is left, when a picture is taken, and when the
/// sheet closes: the offer is then taken out of the cloud.
class _ShowCodeSheetState extends ConsumerState<_ShowCodeSheet> {
  final ValueNotifier<_Step> _step = ValueNotifier(const _Before());
  late final PrivateScreen _screen = ref.read(privateScreenProvider)!;
  late final OwnSyncController _controller = ref.read(ownSyncProvider.notifier);
  late final AppLifecycleListener _life;
  late final StreamSubscription<void> _pictures;
  Timer? _end;
  bool _isAway = false;

  /// A picture was taken, or the screen recorded, since it was asked to hide.
  bool _isSeen = false;

  PatientAppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: () {
        _isAway = true;
        _over(s.strings.own_sync.jc_left);
      },
      onShow: () => _isAway = false,
    );
    _pictures = _screen.pictures.listen((_) {
      _isSeen = true;
      _over(s.strings.own_sync.jc_seen);
    });
  }

  @override
  void dispose() {
    _life.dispose();
    unawaited(_pictures.cancel());
    _withdraw();
    _step.dispose();
    super.dispose();
  }

  /// The code on the screen, if there is one, opens nothing any more.
  void _withdraw() {
    _end?.cancel();
    if (_step.value is! _Shown) return;
    unawaited(_screen.show());
    unawaited(_controller.withdrawJoin(widget.cloud));
  }

  void _over(String message) {
    if (_step.value is! _Shown) return;
    _withdraw();
    _step.value = _Before(message: message, isAgain: true);
  }

  Future<void> _showCode() async {
    final t = s.strings.own_sync;
    void stay(String message) => _step.value = _Before(message: message);
    _step.value = const _Making();
    final answer = await _screen.unlock(t.jc_reason);
    if (!mounted) return;
    if (answer != LockAnswer.opened) return stay(answer == LockAnswer.none ? t.jc_no_lock : t.jc_refused);
    try {
      // First of all: a phone that cannot keep it out of pictures makes none.
      _isSeen = false;
      await _screen.hide();
      final code = await _controller.offerJoin(widget.cloud);
      if (!mounted || _isAway || _isSeen) {
        unawaited(_controller.withdrawJoin(widget.cloud));
        unawaited(_screen.show());
        return mounted ? stay(_isSeen ? t.jc_seen : t.jc_left) : null;
      }
      _end = Timer(kJoinCodeLasts, () => _over(t.jc_over));
      _step.value = _Shown(code, until: DateTime.now().add(kJoinCodeLasts));
      ScreenReader.announce(context, t.jc_ready);
    } on Object catch (e) {
      unawaited(_screen.show());
      if (mounted) stay(s.cloudError(e, widget.cloud));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final words = Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5);
    return ValueListenableBuilder(
      valueListenable: _step,
      builder: (context, step, _) => StorageSheetChrome(
        s: s,
        icon: LucideIcons.smartphone,
        title: t.jc_title,
        footer: Semantics(
          identifier: step is _Shown ? 'ownSync.code.done' : 'ownSync.code.show',
          container: true,
          child: PButton(
            switch (step) {
              _Shown() => t.jc_done,
              _Before(isAgain: true) => t.jc_again,
              _ => t.jc_show,
            },
            large: true,
            block: true,
            accent: s.accent,
            ar: s.rtl,
            loading: step is _Making,
            onTap: step is _Shown ? () => Navigator.pop(context) : () => unawaited(_showCode()),
          ),
        ),
        children: switch (step) {
          final _Shown shown => [
              const SizedBox(height: 16),
              _Code(s: s, code: shown.code),
              const SizedBox(height: 14),
              Text(
                t.jc_until(s.isolate(doseTime(shown.until))),
                textAlign: TextAlign.center,
                style: words,
              ),
              if (shown.isTyped)
                _Typed(s: s, code: shown.code)
              else
                Center(
                  child: OwnSyncTextButton(
                    s: s,
                    id: 'ownSync.code.type',
                    label: t.jc_type,
                    icon: LucideIcons.keyboard,
                    onTap: () => _step.value = _Shown(shown.code, until: shown.until, isTyped: true),
                  ),
                ),
            ],
          _ => [
              if (step case _Before(:final message?))
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 14),
                  child: LiveMessage(
                    message: message,
                    child: Text(message, style: words.copyWith(color: AppColors.textPrimary)),
                  ),
                ),
              const SizedBox(height: 14),
              Text(t.jc_how(s.cloudName(widget.cloud)), style: words),
              const SizedBox(height: 10),
              Text(t.jc_once, style: words),
              if (step is _Making) ...[
                const SizedBox(height: 10),
                LiveMessage(message: t.jc_making, child: Text(t.jc_making, style: words)),
              ],
            ],
        },
      ),
    );
  }
}

/// Black on white in every theme: that is what a camera reads.
class _Code extends StatelessWidget {
  const _Code({required this.s, required this.code});
  final PatientAppState s;
  final JoinCode code;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.xl),
            border: Border.all(color: AppColors.border),
          ),
          child: QrImageView(
            data: code.qrText,
            size: 220,
            padding: EdgeInsets.zero,
            semanticsLabel: s.strings.own_sync.jc_qr_a11y,
            backgroundColor: AppColors.white,
            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink900),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: AppColors.ink900,
            ),
          ),
        ),
      );
}

/// The code to type, read out one character at a time.
class _Typed extends StatelessWidget {
  const _Typed({required this.s, required this.code});
  final PatientAppState s;
  final JoinCode code;

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 14),
      child: Semantics(
        identifier: 'ownSync.code.text',
        container: true,
        label: '${t.jc_typed} ${code.groups.map((g) => g.split('').join(' ')).join(', ')}',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(t.jc_typed, style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Text(
              code.groups.join(' '),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: Typo.subhead().copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: AppColors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
