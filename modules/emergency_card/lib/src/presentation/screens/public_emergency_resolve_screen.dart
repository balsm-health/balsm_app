import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show FutureProviderFamily;
import 'package:material_ui/material_ui.dart';

import '../../application/use_cases/resolve_emergency_qr_token_use_case.dart';
import '../../domain/aggregates/profile_qr_payload.dart';
import '../i18n/i18n.dart';

// The patient's name, the largest line on the resolve card.
const _nameFontSize = 24.0;

/// Public, no-auth landing screen reached by scanning an emergency QR.
///
/// The app router's redirect guard MUST allowlist `/emergency/public/` so this
/// route is reachable without authentication.
///
/// The AES key is read from the URL fragment (`#k=...`) on web via
/// `Uri.base.fragment`; on mobile the deeplink router forwards it as a query
/// parameter / route extra (`key`). The fragment is never sent to the server.
/// The scanned token plus the AES key that decrypts it.
///
/// A value type, so Riverpod's family cache keys on the pair rather than on
/// object identity — the same scan re-resolves to the same request.
@immutable
class EmergencyQrRequest {
  const EmergencyQrRequest({required this.tokenId, required this.keyBase64Url});

  final String tokenId;
  final String keyBase64Url;

  @override
  bool operator ==(Object other) =>
      other is EmergencyQrRequest && other.tokenId == tokenId && other.keyBase64Url == keyBase64Url;

  @override
  int get hashCode => Object.hash(tokenId, keyBase64Url);
}

/// Resolves one scanned profile QR.
///
/// autoDispose: the decrypted payload is somebody's identity (PHI) on a
/// public, unauthenticated screen. It must not outlive the route that shows
/// it, and the next scan must hit the network rather than a warm cache.
final FutureProviderFamily<AppResult<ResolvedProfileQr>, EmergencyQrRequest> emergencyQrSnapshotProvider =
    FutureProvider.autoDispose.family<AppResult<ResolvedProfileQr>, EmergencyQrRequest>(
  (ref, request) => ref.watch(resolveEmergencyQrTokenUseCaseProvider).call(
        tokenId: request.tokenId,
        keyBase64Url: request.keyBase64Url,
      ),
);

class PublicEmergencyResolveScreen extends ConsumerWidget {
  const PublicEmergencyResolveScreen({
    required this.tokenId,
    super.key,
    this.keyOverride,
  });

  final String tokenId;

  /// Optional explicit key (mobile deeplink path). When null, the key is read
  /// from the current URL fragment (web).
  final String? keyOverride;

  String _readFragmentKey() {
    final override = keyOverride;
    if (override != null && override.isNotEmpty) return override;
    // kIsWeb is false in VM tests, so this branch cannot run there.
    // coverage:ignore-start
    // Web: parse `k=` out of the URL fragment.
    if (kIsWeb) {
      final fragment = Uri.base.fragment; // e.g. "k=ABC123"
      final part = fragment.split('&').where((p) => p.startsWith('k=')).firstOrNull;
      if (part != null) return part.substring(2);
    }
    // coverage:ignore-end
    return '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The request is derived from the route, so watching it is stable across
    // rebuilds — which is what the initState-cached Future was working around.
    final request = EmergencyQrRequest(tokenId: tokenId, keyBase64Url: _readFragmentKey());
    final result = ref.watch(emergencyQrSnapshotProvider(request));
    final m = ref.watch(emergencyCardStringsProvider);
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: Text(m.title),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: result.when(
          loading: () => const BalsmLoadingIndicator(),
          // A thrown error is still "card unavailable" to a bystander; the
          // reason belongs in telemetry, not on a stranger's screen.
          error: (_, __) => _UnavailableView(message: m.unavailable),
          data: (value) => value.fold(
            (resolved) => switch (resolved.payload) {
              final payloadValue? => _ResolvedView(payload: payloadValue),
              _ => const _LegacyView()
            },
            (failure) => _UnavailableView(message: failure.message),
          ),
        ),
      ),
    );
  }
}

class _UnavailableView extends ConsumerWidget {
  const _UnavailableView({required this.message});
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(emergencyCardStringsProvider);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2_outlined, size: 56, color: AppColors.ink400),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: FontSizes.subhead,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              m.qrUnavailable,
              textAlign: TextAlign.center,
              style: TextStyle(color: ContrastPalette.of(context).textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResolvedView extends ConsumerWidget {
  const _ResolvedView({required this.payload});
  final ProfileQrPayload payload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(emergencyCardStringsProvider);
    // Identity-only payload (spec v2.0 schema v1). Print-friendly + RTL-aware.
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Semantics(
          header: true,
          child: Text(
            m.profileHeading,
            style: const TextStyle(fontSize: FontSizes.headline, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 24),
        if (payload.name case final name? when payload.name!.isNotEmpty) ...[
          _Field(
            label: m.fieldName,
            value: name,
            style: const TextStyle(fontSize: _nameFontSize, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 24),
        ],
        if (payload.dateOfBirth case final dateOfBirth?) ...[
          _Field(label: m.fieldDateOfBirth, value: dateOfBirth),
          const SizedBox(height: 24),
        ],
        if (payload.gender case final gender?) _Field(label: m.fieldGender, value: gender),
      ],
    );
  }
}

/// A pre-v2.0 ciphertext decrypted, but carries no versioned payload: show a
/// refresh hint, never guess at its contents.
class _LegacyView extends ConsumerWidget {
  const _LegacyView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(emergencyCardStringsProvider);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2_outlined, size: 56, color: AppColors.ink400),
            const SizedBox(height: 16),
            Text(
              m.needsRefresh,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: FontSizes.subhead,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              m.needsRefreshBody,
              textAlign: TextAlign.center,
              style: TextStyle(color: ContrastPalette.of(context).textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// A label and its value, read by a screen reader as one node.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.value,
    this.style = const TextStyle(fontSize: FontSizes.subhead, color: AppColors.textPrimary),
  });

  final String label;
  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: FontSizes.bodySm,
                fontWeight: FontWeight.w700,
                color: ContrastPalette.of(context).textTertiary,
                letterSpacing: Directionality.of(context) == TextDirection.rtl ? 0 : 0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(value, style: style),
          ],
        ),
      );
}
