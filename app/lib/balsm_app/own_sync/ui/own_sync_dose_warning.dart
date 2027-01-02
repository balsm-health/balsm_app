import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_doses.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_now.dart';
import 'own_sync_words.dart';

/// "Last synced 3 hours ago. Doses logged on your other phone may be
/// missing.", where a dose can be logged. It informs and holds nothing back.
/// Empty while there is nothing to say.
class OwnSyncDoseWarning extends ConsumerStatefulWidget {
  const OwnSyncDoseWarning({required this.s, super.key, this.margin = EdgeInsetsDirectional.zero});
  final PatientAppState s;
  final EdgeInsetsDirectional margin;

  @override
  ConsumerState<OwnSyncDoseWarning> createState() => _OwnSyncDoseWarningState();
}

class _OwnSyncDoseWarningState extends ConsumerState<OwnSyncDoseWarning> {
  /// The hour passes while the screen is open.
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => ref.invalidate(staleDosesProvider));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final stale = ref.watch(staleDosesProvider);
    if (stale == null) return const SizedBox.shrink();
    final t = s.strings.own_sync;
    return Padding(
      padding: widget.margin,
      child: OwnSyncAttentionCard(
        s: s,
        id: 'staleDoses',
        icon: LucideIcons.refreshCwOff,
        title: switch (stale.syncedAt) { final at? => t.md_stale(s.syncAgo(at)), null => t.md_never },
        body: t.md_stale_body,
        answers: [
          (
            id: 'sync',
            label: t.ed_sync_now,
            onTap: () async => context.mounted ? await syncNowAsking(context, ref, s) : null,
          ),
        ],
      ),
    );
  }
}
