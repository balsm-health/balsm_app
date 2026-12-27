import 'dart:async';

import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync.dart';
import 'own_sync_words.dart';

typedef OwnSyncCardAnswer = ({String id, String label, Future<Object?> Function() onTap});

/// Something about sync that waits for the patient, and what they can answer.
/// The buttons rest while an answer is being carried out; what went wrong is
/// said.
class OwnSyncAttentionCard extends StatefulWidget {
  const OwnSyncAttentionCard({
    required this.s,
    required this.id,
    required this.title,
    required this.answers,
    super.key,
    this.body,
    this.icon = LucideIcons.circleAlert,
    this.notes = const {},
  });

  final PatientAppState s;
  final String id;
  final IconData icon;
  final String title;
  final String? body;

  /// Lines above answers, by their id.
  final Map<String, String> notes;
  final List<OwnSyncCardAnswer> answers;

  @override
  State<OwnSyncAttentionCard> createState() => _OwnSyncAttentionCardState();
}

class _OwnSyncAttentionCardState extends State<OwnSyncAttentionCard> {
  String? _running;
  String? _error;

  Future<void> _answer(OwnSyncCardAnswer answer) async {
    setState(() {
      _running = answer.id;
      _error = null;
    });
    String? error;
    try {
      await answer.onTap();
    } on Object catch (e) {
      error = widget.s.cloudError(e, kOwnSyncClouds.first);
    }
    if (!mounted) return;
    setState(() {
      _running = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final ink = Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.onWarningBackground, height: 1.5);
    return Container(
      margin: const EdgeInsetsDirectional.only(top: 14),
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningBackground,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Icon(widget.icon, size: 18, color: AppColors.onWarningBackground)),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  identifier: 'ownSync.card.${widget.id}',
                  header: true,
                  child: Text(widget.title, style: ink.copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          if (widget.body case final body?)
            Padding(padding: const EdgeInsetsDirectional.only(top: 6), child: Text(body, style: ink)),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6),
              child: LiveMessage(message: error, child: Text(error, style: ink.copyWith(color: AppColors.danger))),
            ),
          ...widget.answers.map(
            (a) => Padding(
              padding: const EdgeInsetsDirectional.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.notes[a.id] case final note?)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 4),
                      child: Text(note, style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.onWarningBackground)),
                    ),
                  Semantics(
                    identifier: 'ownSync.card.${widget.id}.${a.id}',
                    container: true,
                    child: PButton(
                      a.label,
                      block: true,
                      variant: BtnVariant.secondary,
                      accent: s.accent,
                      ar: s.rtl,
                      loading: _running == a.id,
                      onTap: _running == null ? () => unawaited(_answer(a)) : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
