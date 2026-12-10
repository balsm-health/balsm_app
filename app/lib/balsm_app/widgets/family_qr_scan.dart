import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app_state.dart';
import '../kit.dart';
import '../routes.dart';
import '../tokens.dart';
import 'permission_denied.dart';
import 'qr_scan_resolve.dart';

export 'qr_scan_resolve.dart' show ScannedProfile;

// One pass of the scan line.
const _scanLineLoop = Duration(milliseconds: 2200);

/// How long a screen reader waits, with nothing read, before suggesting how to
/// hold the phone — and again after each suggestion.
const scanHintEvery = Duration(seconds: 10);

/// Design `QRScanView`: live camera viewfinder with corner brackets and a
/// sweeping scan line. Recognises Balsm profile-QR URLs (`/t/{jti}#k=…`,
/// legacy `/emergency/{jti}#k=…`), resolves the ciphertext through the public
/// endpoint, and decrypts it with the key from the fragment — the identity
/// payload (PHI) stays in memory and is never logged.
class FamilyQrScanView extends ConsumerStatefulWidget {
  const FamilyQrScanView({required this.onFound, required this.onManual, super.key});

  final void Function(ScannedProfile found) onFound;
  final VoidCallback onManual;

  @override
  ConsumerState<FamilyQrScanView> createState() => _FamilyQrScanViewState();
}

class _FamilyQrScanViewState extends ConsumerState<FamilyQrScanView> {
  final _controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);
  final Object _view = Object();
  String? _flash;
  Timer? _flashTimer;

  /// Spoken guidance for someone who cannot see the viewfinder: what to do
  /// when the scanner opens, how to hold the phone while nothing is read, and
  /// a vibration when a code is.
  Timer? _hintTimer;

  /// Whether a code was seen since the last hint (one that did not resolve):
  /// its own message said enough, so that hint is skipped.
  bool _sawCode = false;

  @override
  void initState() {
    super.initState();
    if (!ScreenReader.listening) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = AppScope.of(context);
      ScreenReader.announce(context, s.strings.common.fam_scan_a11y_start(s.gender));
    });
    _hintTimer = Timer.periodic(scanHintEvery, (_) => _hint());
  }

  void _hint() {
    if (!mounted) return;
    if (ref.read(qrScanProvider(_view)) is QrScanFound) {
      _hintTimer?.cancel();
      return;
    }
    if (_sawCode) {
      _sawCode = false;
      return;
    }
    final s = AppScope.of(context);
    ScreenReader.announce(context, s.strings.common.fam_scan_a11y_hint(s.gender));
  }

  @override
  void dispose() {
    _hintTimer?.cancel();
    _flashTimer?.cancel();
    unawaited(_controller.dispose());
    super.dispose();
  }

  /// `/t/{jti}` (spec v2.0) or legacy `/emergency/{jti}`; key in `#k=`.
  ({String jti, String key})? _parse(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    final segs = uri.pathSegments.where((p) => p.isNotEmpty).toList();
    if (segs.length != 2 || (segs[0] != PublicQrPaths.token && segs[0] != PublicQrPaths.legacyEmergency)) {
      return null;
    }
    final key =
        uri.fragment.split('&').where((part) => part.startsWith('k=')).map((part) => part.substring(2)).lastOrNull ??
            '';
    if (key.isEmpty) return null;
    return (jti: segs[1], key: key);
  }

  void _note(String msg) {
    _sawCode = true;
    // The line over the camera changes silently; say it.
    ScreenReader.announce(context, msg);
    _flashTimer?.cancel();
    setState(() => _flash = msg);
    _flashTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    final scan = qrScanProvider(_view);
    if (ref.read(scan) is! QrScanIdle) return;
    final s = AppScope.of(context);
    final raw = capture.barcodes.firstOrNull?.rawValue;
    final parsed = _parse(raw);
    if (parsed == null) {
      if (raw != null) _note(s.strings.common.fam_scan_invalid);
      return;
    }
    final outcome = await ref.read(scan.notifier).resolve(jti: parsed.jti, key: parsed.key);
    if (!mounted) return;
    switch (outcome) {
      case null:
        return;
      case QrResolveOutcome.ownCode:
        _note(s.strings.common.fam_self_add);
      case QrResolveOutcome.failed:
        _note(s.strings.common.fam_scan_failed(s.gender));
      case QrResolveOutcome.found:
        _hintTimer?.cancel();
        // Felt and heard, not only the green check.
        unawaited(HapticFeedback.mediumImpact());
        ScreenReader.announce(context, s.strings.common.fam_code_found);
        unawaited(_controller.stop());
        // Design: hold the mint check a beat before handing over.
        Timer(const Duration(milliseconds: 620), () {
          if (!mounted) return;
          if (ref.read(scan) case QrScanFound(:final profile)) widget.onFound(profile);
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final found = ref.watch(qrScanProvider(_view).select((q) => q is QrScanFound));
    final accentLine = found ? AppColors.hueMint600 : AppColors.white;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.xl),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(
                  color: AppColors.ink900,
                  child: MobileScanner(
                    controller: _controller,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) {
                      // A refused camera permission needs its own message and a
                      // way to Settings; "couldn't read this code" would send the
                      // patient round in circles. Every other error keeps the
                      // generic message.
                      final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                denied
                                    ? s.strings.common.perm_camera_denied
                                    : s.strings.common.fam_scan_failed(s.gender),
                                textAlign: TextAlign.center,
                                style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.white70),
                              ),
                              if (denied) ...[
                                const SizedBox(height: 12),
                                PButton(
                                  s.strings.common.perm_settings,
                                  variant: BtnVariant.secondary,
                                  size: BtnSize.sm,
                                  ar: s.rtl,
                                  onTap: () => unawaited(openAppPermissionSettings()),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Corner brackets.
                ...const ['tl', 'tr', 'bl', 'br'].map(
                  (c) => PositionedDirectional(
                    top: c[0] == 't' ? 26 : null,
                    bottom: c[0] == 'b' ? 26 : null,
                    start: c[1] == 'l' ? 26 : null,
                    end: c[1] == 'r' ? 26 : null,
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: BorderDirectional(
                            top: c[0] == 't' ? BorderSide(color: accentLine, width: 3) : BorderSide.none,
                            bottom: c[0] == 'b' ? BorderSide(color: accentLine, width: 3) : BorderSide.none,
                            start: c[1] == 'l' ? BorderSide(color: accentLine, width: 3) : BorderSide.none,
                            end: c[1] == 'r' ? BorderSide(color: accentLine, width: 3) : BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!found) const _ScanLine(),
                if (found)
                  Center(
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: const BoxDecoration(color: AppColors.hueMint600, shape: BoxShape.circle),
                      child: const Icon(LucideIcons.check, size: 32, color: AppColors.white),
                    ),
                  ),
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(22, 28, 22, 18),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, AppColors.scrimDeep],
                      ),
                    ),
                    child: Text(
                      _flash ?? (found ? s.strings.common.fam_code_found : s.strings.common.fam_point_camera),
                      textAlign: TextAlign.center,
                      style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.white, fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(s.strings.common.fam_code_hint, style: Typo.bodySm(ar: s.rtl).copyWith(color: palette.textTertiary)),
        const SizedBox(height: 10),
        PButton(
          s.strings.common.fam_manual_instead,
          variant: BtnVariant.ghost,
          block: true,
          ar: s.rtl,
          onTap: widget.onManual,
        ),
      ],
    );
  }
}

/// The sweeping aqua scan line (`@keyframes scanLine`).
class _ScanLine extends StatefulWidget {
  const _ScanLine();
  @override
  State<_ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<_ScanLine> with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(vsync: this, duration: _scanLineLoop)..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        // 8% → 88% → 8%, eased.
        final t = _ctrl.value < 0.5 ? _ctrl.value * 2 : (1 - _ctrl.value) * 2;
        final eased = Curves.easeOut.transform(t);
        return Align(
          alignment: Alignment(0, -0.84 + 1.68 * eased),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 26),
            height: 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.hueAqua.withValues(alpha: 0),
                  AppColors.hueAqua,
                  AppColors.hueAqua.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
