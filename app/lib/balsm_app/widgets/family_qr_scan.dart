import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../routes.dart';
import '../tokens.dart';
import 'qr_scan_resolve.dart';
import 'qr_viewfinder.dart';

export 'qr_scan_resolve.dart' show ScannedProfile;
export 'qr_viewfinder.dart' show scanHintEvery;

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
  final Object _view = Object();

  /// `/t/{jti}` (spec v2.0) or legacy `/emergency/{jti}`; key in `#k=`.
  ({String jti, String key})? _parse(String raw) {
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

  Future<String?> _onCode(String raw) async {
    final scan = qrScanProvider(_view);
    if (ref.read(scan) is! QrScanIdle) return null;
    final s = AppScope.of(context);
    final parsed = _parse(raw);
    if (parsed == null) return s.strings.common.fam_scan_invalid;
    final outcome = await ref.read(scan.notifier).resolve(jti: parsed.jti, key: parsed.key);
    if (!mounted) return null;
    switch (outcome) {
      case null:
        return null;
      case QrResolveOutcome.ownCode:
        return s.strings.common.fam_self_add;
      case QrResolveOutcome.failed:
        return s.strings.common.fam_scan_failed(s.gender);
      case QrResolveOutcome.found:
        // Felt and heard, not only the green check.
        unawaited(HapticFeedback.mediumImpact());
        ScreenReader.announce(context, s.strings.common.fam_code_found);
        // Design: hold the mint check a beat before handing over.
        Timer(const Duration(milliseconds: 620), () {
          if (!mounted) return;
          if (ref.read(scan) case QrScanFound(:final profile)) widget.onFound(profile);
        });
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    final found = ref.watch(qrScanProvider(_view).select((q) => q is QrScanFound));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QrViewfinder(pointText: s.strings.common.fam_point_camera, onCode: _onCode, isFound: found),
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
