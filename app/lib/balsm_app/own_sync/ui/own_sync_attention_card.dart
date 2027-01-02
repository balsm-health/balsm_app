import 'dart:async';

import 'package:core/core.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import 'own_sync_answer_button.dart';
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
    this.cloud,
    this.body,
    this.icon = LucideIcons.circleAlert,
    this.notes = const {},
    this.picks = const [],
    this.picksTitle,
    this.wrapsAnswers = false,
  });

  final PatientAppState s;
  final String id;

  /// The cloud it is about, when it is about one.
  final StorageTarget? cloud;
  final IconData icon;
  final String title;
  final String? body;

  /// Lines above answers, by their id.
  final Map<String, String> notes;
  final List<OwnSyncCardAnswer> answers;

  /// Answers there can be many of, as a list above the others. All of it is
  /// shown: a person who is overlooked is added a second time.
  final List<OwnSyncCardAnswer> picks;

  /// Over [picks]: what they are, and how many.
  final String? picksTitle;

  /// The answers differ in what they say, however long: all of it is shown.
  final bool wrapsAnswers;

  @override
  State<OwnSyncAttentionCard> createState() => _OwnSyncAttentionCardState();
}

class _OwnSyncAttentionCardState extends State<OwnSyncAttentionCard> {
  /// The answer being carried out, and what went wrong with the last one.
  final _view = ValueNotifier<({String? running, String? error})>((running: null, error: null));

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  Future<void> _answer(OwnSyncCardAnswer answer) async {
    _view.value = (running: answer.id, error: null);
    String? error;
    try {
      await answer.onTap();
    } on Object catch (e) {
      error = widget.s.cloudError(e, widget.cloud);
    }
    if (mounted) _view.value = (running: null, error: error);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final ink = Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.onWarningBackground, height: 1.5);
    return ListenableBuilder(
      listenable: _view,
      builder: (context, _) => Container(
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
            if (_view.value.error case final error?)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 6),
                child: LiveMessage(message: error, child: Text(error, style: ink.copyWith(color: AppColors.danger))),
              ),
            if (widget.picksTitle case final title?)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 10),
                child: Text(title, style: ink.copyWith(fontWeight: FontWeight.w600)),
              ),
            if (widget.picks.isNotEmpty)
              _Picks(
                s: s,
                id: 'ownSync.card.${widget.id}',
                picks: widget.picks,
                onPick: _view.value.running == null ? (p) => unawaited(_answer(p)) : null,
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
                      child: widget.wrapsAnswers
                          ? OwnSyncAnswerButton(
                              s: s,
                              label: a.label,
                              isRunning: _view.value.running == a.id,
                              onTap: _view.value.running == null ? () => unawaited(_answer(a)) : null,
                            )
                          : PButton(
                              a.label,
                              block: true,
                              variant: BtnVariant.secondary,
                              accent: s.accent,
                              ar: s.rtl,
                              loading: _view.value.running == a.id,
                              onTap: _view.value.running == null ? () => unawaited(_answer(a)) : null,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Picks extends StatelessWidget {
  const _Picks({required this.s, required this.id, required this.picks, required this.onPick});
  final PatientAppState s;
  final String id;
  final List<OwnSyncCardAnswer> picks;
  final ValueChanged<OwnSyncCardAnswer>? onPick;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: '$id.people',
        container: true,
        explicitChildNodes: true,
        child: Container(
          margin: const EdgeInsetsDirectional.only(top: 10),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: picks
                .map(
                  (p) => Semantics(
                    identifier: '$id.${p.id}',
                    container: true,
                    button: true,
                    enabled: onPick != null,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onPick == null ? null : () => onPick!(p),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
                          padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            p.label,
                            style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: s.accent.d),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      );
}
