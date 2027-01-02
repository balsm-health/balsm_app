import 'dart:async';

import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../../widgets/qr_viewfinder.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_controller.dart';
import '../private_screen.dart';
import 'own_sync_words.dart';

/// The key of the copy [setId] in [cloud], from the code that the patient's
/// other phone shows: scanned, or typed. Null when they left.
Future<SyncKeys?> scanOwnSyncCode(
  BuildContext context,
  PatientAppState s,
  StorageTarget cloud, {
  required String setId,
}) =>
    showAppSheet<SyncKeys>(
      context,
      name: 'own_sync/scan_code',
      textDirection: s.dir,
      accent: s.accent,
      builder: (_) => _ScanCodeSheet(s: s, cloud: cloud, setId: setId),
    );

/// The way in to [scanOwnSyncCode], beside the password.
class OwnSyncScanButton extends StatelessWidget {
  const OwnSyncScanButton({required this.s, required this.onTap, super.key});
  final PatientAppState s;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(top: 12),
        child: Semantics(
          identifier: 'ownSync.scan',
          container: true,
          child: PButton(
            s.strings.own_sync.js_btn,
            icon: LucideIcons.scanLine,
            block: true,
            variant: BtnVariant.secondary,
            accent: s.accent,
            ar: s.rtl,
            onTap: onTap,
          ),
        ),
      );
}

class _ScanCodeSheet extends ConsumerStatefulWidget {
  const _ScanCodeSheet({required this.s, required this.cloud, required this.setId});
  final PatientAppState s;
  final StorageTarget cloud;
  final String setId;

  @override
  ConsumerState<_ScanCodeSheet> createState() => _ScanCodeSheetState();
}

class _ScanCodeSheetState extends ConsumerState<_ScanCodeSheet> {
  final _typed = TextEditingController();
  final _view = ValueNotifier<({bool isBusy, bool isFound, String? error})>(
    (isBusy: false, isFound: false, error: null),
  );

  late final PrivateScreen? _screen = ref.read(privateScreenProvider);

  /// The last code that opened nothing, until it is tried again: a cloud may
  /// take a moment to list a new one.
  String? _refused;
  Timer? _untilRefusedAgain;
  static const _refusedFor = Duration(seconds: 5);

  /// The connection broke a moment ago: the camera goes on reading the code,
  /// but it is not tried with every picture.
  Timer? _pause;

  static const _tryAgainAfter = Duration(seconds: 2);

  PatientAppState get s => widget.s;

  @override
  void initState() {
    super.initState();
    unawaited(_hide());
  }

  /// A typed code stays out of pictures too. It works without: the code is
  /// used up as soon as it opens the copy.
  Future<void> _hide() async {
    try {
      await _screen?.hide();
    } on Exception {
      // Nothing more can be done about it here.
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    _untilRefusedAgain?.cancel();
    unawaited(_screen?.show());
    _typed.dispose();
    _view.dispose();
    super.dispose();
  }

  Future<String?> _scanned(String text) async {
    // The camera reads the same code again and again.
    if (_view.value.isBusy || text == _refused || (_pause?.isActive ?? false)) return null;
    final code = JoinCode.tryParse(text);
    if (code == null) return s.strings.own_sync.js_not;
    await _open(code, scanned: text);
    return null;
  }

  Future<void> _openTyped() async {
    final code = JoinCode.tryParse(_typed.text);
    return code == null ? _failed(s.strings.own_sync.js_length(JoinCode.length)) : await _open(code);
  }

  /// Closes the sheet with the key [code] gives; else says why it does not.
  Future<void> _open(JoinCode code, {String? scanned}) async {
    // A code that is scanned again keeps what was said of it until it is known.
    _view.value = (isBusy: true, isFound: false, error: scanned == null ? null : _view.value.error);
    try {
      final keys = await ref.read(ownSyncProvider.notifier).openWithCode(widget.cloud, widget.setId, code);
      if (!mounted) return;
      _view.value = (isBusy: true, isFound: true, error: null);
      unawaited(HapticFeedback.mediumImpact());
      ScreenReader.announce(context, s.strings.common.fam_code_found);
      Navigator.pop(context, keys);
    } on SyncJoinCodeException catch (e) {
      if (mounted && scanned != null) _refuse(scanned);
      _failed(e is SyncJoinOfferGoneException ? s.strings.own_sync.js_gone : s.strings.own_sync.js_bad);
    } on Object catch (e) {
      if (mounted) _pause = Timer(_tryAgainAfter, () {});
      _failed(s.cloudError(e, widget.cloud));
    }
  }

  void _refuse(String scanned) {
    _refused = scanned;
    _untilRefusedAgain?.cancel();
    _untilRefusedAgain = Timer(_refusedFor, () => _refused = null);
  }

  void _failed(String message) {
    if (mounted) _view.value = (isBusy: false, isFound: false, error: message);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.strings.own_sync;
    final words = Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5);
    return ListenableBuilder(
      listenable: Listenable.merge([_view, _typed]),
      builder: (context, _) {
        final view = _view.value;
        return Padding(
          padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: StorageSheetChrome(
            s: s,
            icon: LucideIcons.scanLine,
            title: t.js_title,
            footer: Semantics(
              identifier: 'ownSync.code.open',
              container: true,
              child: PButton(
                t.jo_open,
                large: true,
                block: true,
                accent: s.accent,
                ar: s.rtl,
                loading: view.isBusy,
                blockedReason: t.js_first,
                onTap: _typed.text.trim().isEmpty ? null : () => unawaited(_openTyped()),
              ),
            ),
            children: [
              const SizedBox(height: 14),
              Text(t.js_how(s.cloudName(widget.cloud)), style: words),
              const SizedBox(height: 14),
              QrViewfinder(
                pointText: t.js_point,
                noCameraText: t.js_no_camera,
                onCode: _scanned,
                isFound: view.isFound,
              ),
              if (view.error case final error?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 12),
                  child:
                      LiveMessage(message: error, child: Text(error, style: words.copyWith(color: AppColors.danger))),
                ),
              const SizedBox(height: 16),
              _CodeField(s: s, controller: _typed),
            ],
          ),
        );
      },
    );
  }
}

/// For a code that is typed. The keyboard learns nothing from it.
class _CodeField extends StatelessWidget {
  const _CodeField({required this.s, required this.controller});
  final PatientAppState s;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final label = s.strings.own_sync.js_type;
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.md),
          borderSide: BorderSide(color: color, width: width),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'ownSync.code.field',
          label: label,
          child: TextField(
            controller: controller,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            textCapitalization: TextCapitalization.characters,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: FontSizes.body, letterSpacing: 1.2, color: AppColors.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: AppColors.surface,
              contentPadding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 14),
              enabledBorder: border(AppColors.ink500),
              focusedBorder: border(s.accent.main, 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
