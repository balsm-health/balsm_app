import 'package:core/core.dart';
import 'package:disclosure/disclosure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/ui/own_sync_texts.dart';

/// Which half of the notice a sheet shows (settings.jsx `LegalSheet`'s `kind`).
enum LegalKind { terms, privacy }

/// Version of the consolidated notice this build enforces — kept in step with
/// the disclosure gate in `auth_flow.dart` so the footer never claims a
/// revision the user was not actually asked to accept.
const String kLegalNoticeVersion = '1';

/// Terms / privacy sheet reachable from the auth footer.
///
/// The copy is NOT written here: it is the same reviewed consolidated-disclosure
/// text the post-sign-in gate shows, read from the `disclosure` module. `terms`
/// covers what the patient agrees to (rights, sharing, deletion); `privacy`
/// covers what is held and how (collection, protection, supervisory authority).
Future<void> showLegalSheet(BuildContext context, LegalKind kind) async {
  final s = AppScope.of(context);
  // Arabic is a deferred library in the disclosure module — load before render
  // so the sheet never flashes English.
  await disclosureStrings.load();
  if (!context.mounted) return;
  await showAppSheet<void>(
    context,
    name: 'legal',
    textDirection: s.dir,
    builder: (_) => _LegalSheet(s: s, kind: kind),
  );
}

class _LegalSheet extends ConsumerWidget {
  const _LegalSheet({required this.s, required this.kind});
  final PatientAppState s;
  final LegalKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ar = s.rtl;
    final m = disclosureMessagesOf(s.lang.value).section;
    // The complaints body names the regulator for the patient's country.
    final authority = ref.watch(countryRegistryProvider).supervisoryAuthority(s.country.value);
    final sections = switch (kind) {
      LegalKind.terms => [
          (m.yourRights.title, m.yourRights.body),
          (m.sharing.title, m.sharing.body),
          (m.deletion.title, m.deletion.body),
        ],
      LegalKind.privacy => [
          (m.dataCollected.title, s.dataCollectedText(m.dataCollected.body)),
          (m.howProtected.title, m.howProtected.body),
          (m.supervisory.title, m.supervisory.body(authority)),
        ],
    };
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          const SheetGrab(),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    kind == LegalKind.terms ? s.strings.auth.legal_terms_t : s.strings.auth.legal_priv_t,
                    style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                RoundBtn(
                  icon: LucideIcons.x,
                  semanticLabel: s.strings.common.a11y_close,
                  ghost: true,
                  iconSize: 17,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.ink100),
          Flexible(
            child: ListView(
              padding: EdgeInsetsDirectional.fromSTEB(20, 14, 20, sheetBottomInset(context, base: 34)),
              children: [
                ...sections.indexed.map((e) {
                  final (i, sec) = e;
                  return Padding(
                    padding: EdgeInsets.only(bottom: i < sections.length - 1 ? 22 : 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sec.$1,
                          style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        Text(sec.$2, style: Typo.bodySmOf(context, ar: ar).copyWith(height: 1.65)),
                      ],
                    ),
                  );
                }),
                const Padding(padding: EdgeInsets.only(top: 10), child: Divider(height: 1, color: AppColors.ink100)),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${s.strings.auth.legal_updated} '),
                        TextSpan(
                          text: kLegalNoticeVersion,
                          style: Typo.num(size: FontSizes.eyebrow, color: ContrastPalette.of(context).textTertiary),
                        ),
                      ],
                    ),
                    style: Typo.metaOf(context, ar: ar).copyWith(fontSize: FontSizes.eyebrow),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `TermsLine` — the consent sentence with tappable terms / privacy links.
class TermsLine extends StatelessWidget {
  const TermsLine({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context) {
    final a = s.strings.auth;
    final base = Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.5);
    final accent = ContrastPalette.of(context).accent(s.accent).d;
    final link = base.copyWith(
      color: accent,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: accent,
    );
    // Not one text with links inside it: a link in running text is only as tall
    // as its line, and each of these has a 48 target. The links share one row
    // under the sentence, so the form above keeps its height.
    //
    // A screen reader gets the whole sentence first, then the two links, each
    // activatable. The "and" between them would be read as a fragment.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          a.ph_terms_pre,
          textAlign: TextAlign.center,
          style: base,
          semanticsLabel: '${a.ph_terms_pre} ${a.ph_terms_link} ${a.ph_terms_and} ${a.ph_priv_link}.',
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            _LegalLink(label: a.ph_terms_link, style: link, kind: LegalKind.terms),
            ExcludeSemantics(child: Text(a.ph_terms_and, style: base)),
            _LegalLink(label: a.ph_priv_link, style: link, kind: LegalKind.privacy),
          ],
        ),
      ],
    );
  }
}

/// One link of [TermsLine], at least 48 × 48.
class _LegalLink extends StatelessWidget {
  const _LegalLink({required this.label, required this.style, required this.kind});
  final String label;
  final TextStyle style;
  final LegalKind kind;

  @override
  Widget build(BuildContext context) {
    void open() => showLegalSheet(context, kind);
    return Semantics(
      container: true,
      link: true,
      label: label,
      onTap: open,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: BalsmWindow.touchTarget, minHeight: BalsmWindow.touchTarget),
          child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, textAlign: TextAlign.center, style: style)),
        ),
      ),
    );
  }
}
