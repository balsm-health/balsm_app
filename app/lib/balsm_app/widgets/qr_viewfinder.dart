import 'dart:async';

import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app_state.dart';
import 'permission_denied.dart';

// One pass of the scan line.
const _scanLineLoop = Duration(milliseconds: 2200);

/// Two lines of the text below the camera.
const _captionHeight = 40.0;

/// How long a screen reader waits, with nothing read, before suggesting how to
/// hold the phone, and again after each suggestion.
const scanHintEvery = Duration(seconds: 10);

/// Design `QRScanView`: a live camera viewfinder with corner brackets and a
/// sweeping scan line, for any QR code of Balsm. For someone who cannot see it,
/// it says what to do and how to hold the phone while nothing is read.
class QrViewfinder extends StatefulWidget {
  const QrViewfinder({
    required this.pointText,
    required this.onCode,
    required this.isFound,
    this.noCameraText,
    super.key,
  });

  /// What to point the camera at.
  final String pointText;

  /// What to do instead when the camera may not be used.
  final String? noCameraText;

  /// Called with what a code says. What it gives back is shown and spoken for
  /// a moment; null says nothing.
  final Future<String?> Function(String text) onCode;

  /// The code was the right one: the camera stops.
  final bool isFound;

  @override
  State<QrViewfinder> createState() => _QrViewfinderState();
}

class _QrViewfinderState extends State<QrViewfinder> {
  final _controller = MobileScannerController(formats: [BarcodeFormat.qrCode]);

  /// What a code said, for a moment.
  final _flash = ValueNotifier<String?>(null);
  Timer? _flashTimer;
  Timer? _hintTimer;

  /// Whether a code was seen since the last hint (one that did not resolve):
  /// its own message said enough, so that hint is skipped.
  bool _sawCode = false;

  bool get _isRefused => _controller.value.error?.errorCode == MobileScannerErrorCode.permissionDenied;

  /// Whether that was said, as it changes nothing a screen reader is on.
  bool _saidRefused = false;

  void _cameraChanged() {
    if (_isRefused == _saidRefused) return;
    _saidRefused = _isRefused;
    if (!_isRefused || !mounted) return;
    final denied = AppScope.of(context).strings.common.perm_camera_denied;
    ScreenReader.announce(context, [denied, widget.noCameraText].nonNulls.join(' '));
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_cameraChanged);
    if (!ScreenReader.listening) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isRefused) return;
      final s = AppScope.of(context);
      ScreenReader.announce(context, s.strings.common.fam_scan_a11y_start(s.gender));
    });
    _hintTimer = Timer.periodic(scanHintEvery, (_) => _hint());
  }

  @override
  void didUpdateWidget(QrViewfinder old) {
    super.didUpdateWidget(old);
    if (!widget.isFound || old.isFound) return;
    _hintTimer?.cancel();
    unawaited(_controller.stop());
  }

  void _hint() {
    if (!mounted || _isRefused) return;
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
    _flash.dispose();
    unawaited(_controller.dispose());
    super.dispose();
  }

  Future<void> _detected(BarcodeCapture capture) async {
    final text = capture.barcodes.firstOrNull?.rawValue;
    if (text == null || widget.isFound) return;
    final message = await widget.onCode(text);
    if (message == null || !mounted) return;
    _sawCode = true;
    // The line over the camera changes silently; say it.
    ScreenReader.announce(context, message);
    _flashTimer?.cancel();
    _flash.value = message;
    _flashTimer = Timer(const Duration(milliseconds: 1600), () => _flash.value = null);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final found = widget.isFound;
    final accentLine = found ? AppColors.hueMint600 : AppColors.white;
    final frame = AspectRatio(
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
                onDetect: _detected,
                errorBuilder: (context, error) {
                  // A refused camera permission needs its own message and a
                  // way to Settings; "couldn't read this code" would send the
                  // patient round in circles. Every other error keeps the
                  // generic message.
                  final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
                  // Scrolls: at the largest text it is higher than the frame.
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            denied ? s.strings.common.perm_camera_denied : s.strings.common.fam_scan_failed(s.gender),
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
            if (!found)
              ValueListenableBuilder(
                valueListenable: _controller,
                builder: (context, _, __) => _isRefused ? const SizedBox.shrink() : const _ScanLine(),
              ),
            if (found)
              Center(
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: const BoxDecoration(color: AppColors.hueMint600, shape: BoxShape.circle),
                  child: const Icon(LucideIcons.check, size: 32, color: AppColors.white),
                ),
              ),
          ],
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        frame,
        const SizedBox(height: 10),
        // Two lines high, so a message of a code moves nothing below it.
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(_captionHeight)),
          child: ListenableBuilder(
            listenable: Listenable.merge([_flash, _controller]),
            builder: (context, _) => Text(
              _isRefused
                  ? widget.noCameraText ?? ''
                  : _flash.value ?? (found ? s.strings.common.fam_code_found : widget.pointText),
              textAlign: TextAlign.center,
              style: Typo.bodySm(ar: s.rtl).copyWith(
                color: ContrastPalette.of(context).textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The sweeping aqua scan line (`@keyframes scanLine`).
class _ScanLine extends StatefulWidget {
  const _ScanLine() : super(key: const ValueKey('qrScanLine'));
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
