import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../auth/account_link_controller.dart';
import '../kit.dart';
import '../responsive.dart';
import '../widgets/auth_fields.dart';

/// Opens "existing account found" over the sign-in screen and returns how it
/// ended (null when the route was removed some other way).
///
/// [providerEmail] is the address the provider gave (Google's, or Apple's
/// private relay), shown on the Linked screen only. Display only — never logged.
/// The route carries the app state itself, as the disclosure gate does, so it
/// works under any navigator.
Future<LinkExit?> showAccountLinkFlow(
  BuildContext context,
  PatientAppState state,
  AccountLinkOffer offer, {
  String? providerEmail,
}) =>
    Navigator.of(context).push<LinkExit>(
      MaterialPageRoute<LinkExit>(
        settings: const RouteSettings(name: 'auth/account_link'),
        builder: (_) => AppScope(
          state: state,
          child: AccountLinkFlow(offer: offer, providerEmail: providerEmail),
        ),
      ),
    );

/// Wraps an email (or code) in a left-to-right isolate, so it reads in order
/// inside an Arabic sentence and its punctuation does not jump.
String _ltr(String text) => '\u2066$text\u2069';

/// `mm:ss`.
String _clock(int secs) => '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';

/// The provider's name: a brand, never translated.
String _providerName(LinkProvider p) => switch (p) { LinkProvider.google => 'Google', LinkProvider.apple => 'Apple' };

/// "Existing account found" (linking.jsx `LnFlow`): one route whose steps swap
/// in place. The flow's state lives in [accountLinkProvider]; this widget
/// watches it (keeping it alive for the route) and pops with the [LinkExit].
class AccountLinkFlow extends ConsumerWidget {
  const AccountLinkFlow({required this.offer, super.key, this.providerEmail});
  final AccountLinkOffer offer;
  final String? providerEmail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = accountLinkProvider(offer);
    final (step, problem) = ref.watch(provider.select((st) => (st.step, st.problem)));
    final s = AppScope.of(context);
    ref
      ..listen(provider.select((st) => st.exit), (_, exit) {
        if (exit != null && context.mounted) Navigator.of(context).pop(exit);
      })
      ..listen(provider.select((st) => st.step), (previous, next) {
        if (previous == next || !context.mounted) return;
        // The title takes focus with the new step; these say what happened.
        switch (next) {
          case LinkStep.verify:
            ScreenReader.announce(context, s.strings.link.a11y_check_email);
          case LinkStep.linked:
            unawaited(HapticFeedback.lightImpact());
            ScreenReader.announce(context, s.strings.link.linked_title(_providerName(offer.provider)));
          case LinkStep.found || LinkStep.appleAsk || LinkStep.appleEmail || LinkStep.separate || LinkStep.problem:
            break;
        }
      });
    final body = switch (step) {
      LinkStep.found => _FoundStep(offer: offer),
      LinkStep.appleAsk => _AppleAskStep(offer: offer),
      LinkStep.appleEmail => _AppleEmailStep(offer: offer),
      LinkStep.verify => _VerifyStep(offer: offer),
      LinkStep.linked => _LinkedStep(offer: offer, providerEmail: providerEmail),
      LinkStep.separate => _SeparateStep(offer: offer),
      LinkStep.problem => _ProblemStep(offer: offer, problem: problem ?? LinkProblem.network),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(provider.notifier).back();
      },
      child: Scaffold(
        backgroundColor: AppColors.cream50,
        body: Directionality(
          textDirection: s.dir,
          // A new step is a new screen to a screen reader: focus its title.
          child: FocusHeadingOnShow(key: ValueKey((step, problem)), child: body),
        ),
      ),
    );
  }
}

// ── Shared layout ───────────────────────────────────────────────────────────

/// A step: back button, scrolling content, and the actions under it. On a
/// tall phone the actions sit at the bottom; when the text is large they
/// scroll with the content instead of covering it.
class _StepFrame extends StatelessWidget {
  const _StepFrame({required this.children, required this.actions, this.onBack});
  final List<Widget> children;
  final List<Widget> actions;

  /// Null hides the back button (the Linked screen: there is nothing to undo).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return SafeArea(
      child: ContentColumn(
        maxWidth: 440,
        maxHeight: kContentBlockMaxHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 6, 20, 4),
              child: Row(
                children: [
                  if (onBack case final back?)
                    RoundBtn(icon: backArrow(context), semanticLabel: s.strings.common.a11y_back, onTap: back)
                  else
                    const SizedBox(height: BalsmWindow.touchTarget),
                ],
              ),
            ),
            Expanded(
              // Content and actions in one scroll: the actions sit at the
              // bottom while everything fits (minHeight + spaceBetween) and
              // follow the content when large text makes it longer.
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: (box.maxHeight - 32).clamp(0, double.infinity)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(top: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ...actions.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(height: 8), e.$2]),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The step's title: a heading that names the screen.
class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: RouteTitle(child: Text(text, style: Typo.title(ar: s.rtl))),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.text, {this.email});
  final String text;

  /// An address inside [text] (already isolated with [_ltr]), drawn bold.
  final String? email;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final style = Typo.body(ar: s.rtl).copyWith(height: 1.5);
    final plain = Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Text(text, style: style),
    );
    final bold = email;
    if (bold == null) return plain;
    final at = text.indexOf(bold);
    if (at < 0) return plain;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: text.substring(0, at)),
            TextSpan(
              text: bold,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
            ),
            TextSpan(text: text.substring(at + bold.length)),
          ],
        ),
        style: style,
      ),
    );
  }
}

/// The large icon at the top of a step. Decorative.
class _Hero extends StatelessWidget {
  const _Hero({required this.icon, this.bg, this.fg});
  final IconData icon;
  final Color? bg;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    final a = AppScope.of(context).accent;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 4, bottom: 18),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconSquare(icon, bg: bg ?? a.bg, fg: fg ?? a.d, size: 64, iconSize: 30, radius: AppRadii.xl),
        ),
      ),
    );
  }
}

/// The provider's mark (Google "G" on white, Apple on black). Decorative.
class _ProviderMark extends StatelessWidget {
  const _ProviderMark(this.provider, {this.size = 44});
  final LinkProvider provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final apple = provider == LinkProvider.apple;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: apple ? AppColors.nearBlack : AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: apple ? null : Border.all(color: AppColors.ink100),
      ),
      child: apple
          ? Icon(Icons.apple, size: size * 0.5, color: AppColors.white)
          : SvgPicture.string(kGoogleGSvg, width: size * 0.45, height: size * 0.45),
    );
  }
}

/// Provider ↔ Balsm, the picture on the first screen. Decorative.
class _Pair extends StatelessWidget {
  const _Pair(this.provider);
  final LinkProvider provider;

  @override
  Widget build(BuildContext context) {
    final a = AppScope.of(context).accent;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 4, bottom: 18),
        child: Row(
          children: [
            _ProviderMark(provider),
            const SizedBox(width: 10),
            const Icon(LucideIcons.link2, size: 20, color: AppColors.textTertiary),
            const SizedBox(width: 10),
            IconSquare(LucideIcons.flower2, bg: a.bg, fg: a.d, size: 44, iconSize: 24, radius: AppRadii.control),
          ],
        ),
      ),
    );
  }
}

/// A reassurance under the choices ("Nothing changes until you confirm").
class _Note extends StatelessWidget {
  const _Note({required this.text, this.icon = LucideIcons.shieldCheck});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.successBackground,
        borderRadius: BorderRadius.circular(AppRadii.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 18, color: AppColors.onSuccessBackground)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.onSuccessBackground, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// An error said as it appears (wrong code, no connection).
class _Alert extends StatelessWidget {
  const _Alert(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 12),
      child: LiveMessage(
        message: text,
        assertive: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(
              child: Padding(
                padding: EdgeInsetsDirectional.only(top: 2),
                child: Icon(LucideIcons.alertCircle, size: 16, color: AppColors.danger),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style:
                    Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.danger, fontWeight: FontWeight.w600, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A choice card (radio): the whole card is the target; selected is said in
/// words and drawn as a filled dot and a ring, never colour alone.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.selected,
    required this.onTap,
    required this.icon,
    required this.title,
    required this.description,
    this.badge,
  });
  final bool selected;
  final VoidCallback? onTap;
  final IconData icon;
  final String title;
  final String description;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final a = s.accent;
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: [title, if (badge case final b?) b, description].join('. '),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.base,
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? a.bg : AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.tile),
            border: Border.all(color: selected ? a.main : AppColors.borderStrong, width: selected ? 2 : 1.5),
          ),
          child: Row(
            children: [
              IconSquare(icon, bg: AppColors.ink50, fg: AppColors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        ),
                        if (badge case final badge?) _Badge(badge),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _RadioDot(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final a = AppScope.of(context).accent;
    return AnimatedContainer(
      duration: Motion.base,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: AppColors.white,
        shape: BoxShape.circle,
        border: Border.all(color: selected ? a.main : AppColors.textTertiary, width: selected ? 7 : 2),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.neutral = false});
  final String text;

  /// Grey instead of the accent (a way in that was removed).
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: neutral ? AppColors.neutralBackground : s.accent.bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        text,
        style: Typo.meta(ar: s.rtl)
            .copyWith(color: neutral ? AppColors.textSecondary : s.accent.d, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// A group of [_ChoiceCard]s, named for a screen reader.
class _ChoiceGroup extends StatelessWidget {
  const _ChoiceGroup({required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(height: 10), e.$2]),
          ],
        ),
      );
}

/// The primary action.
class _Primary extends StatelessWidget {
  const _Primary({required this.label, required this.onTap, this.busy = false, this.blockedReason});
  final String label;
  final VoidCallback? onTap;
  final bool busy;
  final String? blockedReason;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PButton(
      label,
      large: true,
      block: true,
      accent: s.accent,
      ar: s.rtl,
      loading: busy,
      blockedReason: blockedReason,
      onTap: onTap,
    );
  }
}

/// The way out or the alternative, under the primary action.
class _Secondary extends StatelessWidget {
  const _Secondary({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PButton(label, variant: BtnVariant.ghost, block: true, accent: s.accent, ar: s.rtl, onTap: onTap);
  }
}

// ── 1 · Account found ─────────────────────────────────────────────────────

class _FoundStep extends ConsumerWidget {
  const _FoundStep({required this.offer});
  final AccountLinkOffer offer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final provider = accountLinkProvider(offer);
    final (choice, busy) = ref.watch(provider.select((st) => (st.choice, st.busy)));
    final ctrl = ref.read(provider.notifier);
    final p = _providerName(offer.provider);
    final link = choice == LinkChoice.link;
    final reason = LinkReason.of(offer);
    final replace = reason == LinkReason.other;
    // The Google account that linking would replace, masked by the server.
    final old = switch (offer.linkedProviderEmail) { final e? => _ltr(e), null => null };
    final body = switch ((replace, old)) {
      (false, _) => t.found_body(p),
      (true, final e?) => t.found_body_other(e),
      (true, null) => t.found_body_other_plain,
    };
    final why = switch (reason) {
      LinkReason.unverified => t.why_unverified,
      LinkReason.apple => t.why_apple,
      LinkReason.other => t.why_other,
    };
    return _StepFrame(
      onBack: busy ? null : ctrl.back,
      actions: [
        _Primary(
          label: busy ? t.sending : s.strings.common.continue_,
          busy: busy,
          onTap: () => unawaited(ctrl.continueFound()),
        ),
        _Secondary(
          label: offer.provider == LinkProvider.google ? t.use_other_google : s.strings.common.cancel,
          onTap: busy
              ? null
              : () =>
                  Navigator.of(context).pop(offer.provider == LinkProvider.google ? LinkExit.restart : LinkExit.cancel),
        ),
      ],
      children: [
        _Pair(offer.provider),
        _Title(t.found_title),
        _Body(body, email: replace ? old : null),
        _AccountCard(offer: offer),
        const SizedBox(height: 16),
        _ChoiceGroup(
          label: t.choice_group,
          children: [
            _ChoiceCard(
              selected: link,
              onTap: busy ? null : () => ctrl.choose(LinkChoice.link),
              icon: replace ? LucideIcons.repeat : LucideIcons.link2,
              title: replace ? t.choice_replace_title : t.choice_link_title,
              badge: t.recommended,
              description: switch ((replace, old)) {
                (false, _) => t.choice_link_desc(p),
                (true, final e?) => t.choice_replace_desc(e),
                (true, null) => t.choice_replace_desc_plain,
              },
            ),
            _ChoiceCard(
              selected: !link,
              onTap: busy ? null : () => ctrl.choose(LinkChoice.separate),
              icon: LucideIcons.userPlus,
              title: t.choice_sep_title,
              description: t.choice_sep_desc(p),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _Note(text: link ? why : t.note_sep),
      ],
    );
  }
}

/// The account that was found: its email, its age and how it signs in. Read
/// as one node.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.offer});
  final AccountLinkOffer offer;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final since = switch (offer.accountSince) {
      final d? => t.since('${coreMessagesOf(context).calendar_months.split('|')[d.month - 1]} ${d.year}'),
      null => null,
    };
    final methods = offer.signInMethods
        .map(
          (m) => switch (m) {
            'email' => offer.hasPassword ? t.m_email_password : t.m_email,
            // The Google it has now, when linking would replace it.
            'google' => switch (offer.linkedProviderEmail) {
                final e? when offer.providerAlreadyLinked => t.m_google_as(_ltr(e)),
                _ => 'Google',
              },
            'apple' => 'Apple',
            _ => null,
          },
        )
        .nonNulls
        .join(t.m_sep);
    final email = offer.email ?? '';
    const meta = TextStyle(color: AppColors.textSecondary, height: 1.45, fontSize: FontSizes.bodySm);
    return MergeSemantics(
      child: PCard(
        flat: true,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const ExcludeSemantics(
              child: IconSquare(LucideIcons.userRound, bg: AppColors.ink50, fg: AppColors.textSecondary, size: 42),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label: t.a11y_account(email),
                    excludeSemantics: true,
                    child: _LtrText(
                      email,
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                  ),
                  if (since != null) Text(since, style: Typo.bodyFace(s.rtl).merge(meta)),
                  if (methods.isNotEmpty) Text(t.signs_in_with(methods), style: Typo.bodyFace(s.rtl).merge(meta)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An email or code on its own line: left to right, aligned to the layout's
/// start (CODING_STANDARDS §12's forced-LTR exception).
class _LtrText extends StatelessWidget {
  const _LtrText(this.text, {required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final rtl = AppScope.of(context).rtl;
    return Text(
      text,
      textDirection: TextDirection.ltr,
      textAlign: rtl ? TextAlign.right : TextAlign.left,
      style: style,
    );
  }
}

// ── 2 · Verify it's you ───────────────────────────────────────────────────

class _VerifyStep extends ConsumerStatefulWidget {
  const _VerifyStep({required this.offer});
  final AccountLinkOffer offer;

  @override
  ConsumerState<_VerifyStep> createState() => _VerifyStepState();
}

class _VerifyStepState extends ConsumerState<_VerifyStep> {
  // View state only: the typed digits and focus. Everything else is the flow's.
  final _code = TextEditingController();
  final _focus = FocusNode();

  AccountLinkController get _ctrl => ref.read(accountLinkProvider(widget.offer).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    ContextMenuController.removeAny();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _showKeyboard() {
    ContextMenuController.removeAny();
    reopenCodeKeyboard(_focus, mounted: () => mounted);
  }

  Future<void> _paste() async {
    final code = await clipboardCode();
    if (code == null || !mounted) return;
    _code.text = code;
    if (code.length == 6) unawaited(_verify());
  }

  Future<void> _verify() async {
    final code = _code.text;
    if (code.length != 6) return;
    final linked = await _ctrl.verify(code);
    if (!mounted || linked) return;
    unawaited(HapticFeedback.heavyImpact());
    // A wrong code empties the boxes for the next try.
    _code.clear();
  }

  Future<void> _resend() async {
    await _ctrl.resend();
    if (mounted && ref.read(accountLinkProvider(widget.offer)).resent) _code.clear();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final st = ref.watch(accountLinkProvider(widget.offer));
    final p = _providerName(widget.offer.provider);
    final email = _ltr(st.codeEmail ?? '');
    final error = switch (st) {
      AccountLinkState(inlineError: LinkInlineError.network) => t.network_inline,
      AccountLinkState(wrongCode: false) => null,
      AccountLinkState(attemptsLeft: 1) => t.wrong_code_last,
      AccountLinkState(:final attemptsLeft?) => t.wrong_code(attemptsLeft),
      _ => t.wrong_code_plain,
    };
    // The boxes and Verify follow the typed digits; the field is view state.
    return ListenableBuilder(
      listenable: _code,
      builder: (context, _) {
        final code = _code.text;
        final ready = code.length == 6 && !st.busy;
        return _StepFrame(
          onBack: st.busy ? null : _ctrl.back,
          actions: [
            _Primary(
              label: st.busy ? t.checking : t.verify_btn(p),
              busy: st.busy,
              blockedReason: t.a11y_need_code,
              onTap: ready ? () => unawaited(_verify()) : null,
            ),
          ],
          children: [
            const _Hero(
              icon: LucideIcons.mailCheck,
              bg: AppColors.controlledBackground,
              fg: AppColors.onControlledBackground,
            ),
            _Title(t.verify_title),
            _Body(widget.offer.hiddenEmail ? t.verify_body_hidden(email) : t.verify_body(email), email: email),
            const SizedBox(height: 6),
            // Six painted boxes, one field: the group carries the name and how many
            // digits have landed; the boxes are drawn only.
            Semantics(
              textField: true,
              label: s.strings.common.a11y_code_field,
              value: s.strings.common.a11y_code_progress('${code.length}'),
              onTap: _showKeyboard,
              onPaste: _paste,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showKeyboard,
                  onLongPressStart: (d) => showCodePasteMenu(context, d.globalPosition, _paste),
                  child: OtpBoxRow(code: code, accent: s.accent),
                ),
              ),
            ),
            Opacity(
              opacity: 0,
              child: SizedBox(
                height: 1,
                width: 1,
                child: TextField(
                  controller: _code,
                  focusNode: _focus,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  maxLength: 6,
                  inputFormatters: const [CodeInputFormatter()],
                  onChanged: (v) {
                    if (v.length == 6) unawaited(_verify());
                  },
                ),
              ),
            ),
            if (error != null) _Alert(error),
            const SizedBox(height: 22),
            _ResendLine(offer: widget.offer, onResend: () => unawaited(_resend())),
            // Hide My Email (6.3): the address may have no account, so offer a
            // way back to the email and a way to start new, whichever it is.
            if (widget.offer.hiddenEmail) ...[
              const SizedBox(height: 12),
              _Secondary(label: t.use_other_email, onTap: st.busy ? null : _ctrl.back),
              _Secondary(label: t.new_create, onTap: st.busy ? null : () => unawaited(_ctrl.createSeparate())),
            ],
          ],
        );
      },
    );
  }
}

/// The resend countdown, then Resend; "We sent a new code." once it went.
class _ResendLine extends ConsumerWidget {
  const _ResendLine({required this.offer, required this.onResend});
  final AccountLinkOffer offer;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final (secs, resent, busy) =
        ref.watch(accountLinkProvider(offer).select((st) => (st.resendSecs, st.resent, st.busy)));
    return Column(
      children: [
        if (secs > 0)
          Text(
            t.resend_in(_ltr(_clock(secs))),
            textAlign: TextAlign.center,
            style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary),
          )
        else
          PButton(
            t.resend,
            icon: LucideIcons.rotateCw,
            variant: BtnVariant.ghost,
            accent: s.accent,
            ar: s.rtl,
            onTap: busy ? null : onResend,
          ),
        if (resent)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 6),
            child: LiveMessage(
              message: offer.hiddenEmail ? t.resent_maybe : t.resent,
              child: Text(
                offer.hiddenEmail ? t.resent_maybe : t.resent,
                textAlign: TextAlign.center,
                style:
                    Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.onSuccessBackground, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}

// ── 3 · Linked ────────────────────────────────────────────────────────────

class _LinkedStep extends ConsumerWidget {
  const _LinkedStep({required this.offer, this.providerEmail});
  final AccountLinkOffer offer;
  final String? providerEmail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final codeEmail = ref.watch(accountLinkProvider(offer).select((st) => st.codeEmail));
    final p = _providerName(offer.provider);
    final providerWire = offer.provider.name;
    final existing = offer.signInMethods.where((m) => m != providerWire).map(
          (m) => _MethodRow(
            method: m,
            title: switch (m) {
              'email' => offer.hasPassword ? t.row_email_password : t.row_email,
              'google' => 'Google',
              _ => 'Apple',
            },
            detail: m == 'email' ? codeEmail ?? offer.email : null,
          ),
        );
    // A correct code replaced the account's other Google (design 3.2).
    final replaced = LinkReason.of(offer) == LinkReason.other;
    final rows = [
      // A hidden-email account linked by its typed address still signs in with email.
      if (offer.signInMethods.isEmpty) _MethodRow(method: 'email', title: t.row_email, detail: codeEmail),
      ...existing,
      _MethodRow(method: providerWire, title: p, detail: providerEmail, mark: _RowMark.added),
      if (replaced)
        _MethodRow(
          method: 'google',
          title: t.row_old_google,
          detail: offer.linkedProviderEmail,
          mark: _RowMark.removed,
        ),
    ];
    return _StepFrame(
      actions: [
        _Primary(label: t.continue_to, onTap: () => Navigator.of(context).pop(LinkExit.linked)),
      ],
      children: [
        Semantics(
          label: t.a11y_done,
          image: true,
          child:
              const _Hero(icon: LucideIcons.check, bg: AppColors.successBackground, fg: AppColors.onSuccessBackground),
        ),
        _Title(replaced ? t.replaced_title : t.linked_title(p)),
        _Body(t.linked_body(p)),
        Semantics(
          header: true,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(2, 0, 2, 8),
            child: Text(
              t.ways_heading,
              style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w700, color: AppColors.textSecondary),
            ),
          ),
        ),
        PCard(
          flat: true,
          child: Column(
            children: [
              ...rows.indexed.expand(
                (e) => [if (e.$1 > 0) const Divider(height: 1, thickness: 1, color: AppColors.ink100), e.$2],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Note(text: t.linked_note, icon: LucideIcons.mail),
      ],
    );
  }
}

/// How a way to sign in changed with this link.
enum _RowMark { current, added, removed }

/// One way to sign in, read as one node ("Google, new").
class _MethodRow extends StatelessWidget {
  const _MethodRow({required this.method, required this.title, this.detail, this.mark = _RowMark.current});

  /// `email`, `google` or `apple`.
  final String method;
  final String title;
  final String? detail;
  final _RowMark mark;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final logo = switch (method) {
      'google' => const _ProviderMark(LinkProvider.google, size: 40),
      'apple' => const _ProviderMark(LinkProvider.apple, size: 40),
      _ => const IconSquare(LucideIcons.mail, bg: AppColors.ink50, fg: AppColors.textSecondary, size: 40),
    };
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            ExcludeSemantics(child: logo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    label: switch (mark) {
                      _RowMark.current => title,
                      _RowMark.added => t.a11y_method_new(title),
                      _RowMark.removed => t.a11y_method_removed(title),
                    },
                    excludeSemantics: true,
                    child: Text(
                      title,
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ),
                  if (detail case final detail? when detail.isNotEmpty)
                    _LtrText(
                      detail,
                      style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: switch (mark) {
                _RowMark.added => _Badge(t.new_badge),
                _RowMark.removed => _Badge(t.removed_badge, neutral: true),
                _RowMark.current => const Icon(LucideIcons.checkCircle2, size: 18, color: AppColors.hueMintInk),
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── 4 · Separate account ──────────────────────────────────────────────────

class _SeparateStep extends ConsumerWidget {
  const _SeparateStep({required this.offer});
  final AccountLinkOffer offer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final provider = accountLinkProvider(offer);
    final (ack, busy, inline) = ref.watch(provider.select((st) => (st.ack, st.busy, st.inlineError)));
    final ctrl = ref.read(provider.notifier);
    final p = _providerName(offer.provider);
    final error = switch (inline) {
      LinkInlineError.unavailable => s.strings.auth.social_unavailable,
      LinkInlineError.network || LinkInlineError.invalidEmail => t.network_inline,
      null => null,
    };
    final items = [
      (LucideIcons.fileX2, t.sep_empty),
      (LucideIcons.logIn, t.sep_signin(p)),
      (LucideIcons.split, t.sep_apart),
      if (offer.email case final email?) (LucideIcons.mail, t.sep_mail(_ltr(email))),
    ];
    return _StepFrame(
      onBack: busy ? null : ctrl.back,
      actions: [
        _Primary(
          label: busy ? t.creating : t.sep_create,
          busy: busy,
          blockedReason: t.sep_blocked,
          onTap: ack ? () => unawaited(ctrl.createSeparate()) : null,
        ),
        _Secondary(label: t.sep_link_instead, onTap: busy ? null : () => unawaited(ctrl.linkInstead())),
      ],
      children: [
        const _Hero(
          icon: LucideIcons.userPlus,
          bg: AppColors.controlledBackground,
          fg: AppColors.onControlledBackground,
        ),
        _Title(t.sep_title),
        _Body(t.sep_intro),
        ...items.expand(
          (item) => [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 2),
                    child: Icon(item.$1, size: 18, color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.$2,
                    style: Typo.body(ar: s.rtl).copyWith(color: AppColors.textPrimary, height: 1.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ),
        const SizedBox(height: 6),
        BCheck(
          label: t.sep_ack,
          checked: ack,
          accent: s.accent,
          ar: s.rtl,
          onTap: () => ctrl.setAck(ack: !ack),
        ),
        if (error != null) _Alert(error),
      ],
    );
  }
}

// ── 5 · When linking can't go ahead ───────────────────────────────────────

class _ProblemStep extends ConsumerWidget {
  const _ProblemStep({required this.offer, required this.problem});
  final AccountLinkOffer offer;
  final LinkProblem problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final provider = accountLinkProvider(offer);
    final (busy, lockSecs) = ref.watch(provider.select((st) => (st.busy, st.lockSecs)));
    final ctrl = ref.read(provider.notifier);
    final p = _providerName(offer.provider);
    void exit(LinkExit e) => Navigator.of(context).pop(e);
    final cancel = _Secondary(label: s.strings.common.cancel, onTap: () => exit(LinkExit.cancel));
    final (icon, bg, fg, title, body, actions) = switch (problem) {
      LinkProblem.identityInUse => (
          LucideIcons.link2Off,
          AppColors.warningBackground,
          AppColors.onWarningBackground,
          t.p_inuse_title(p),
          t.p_inuse_body,
          [_Primary(label: t.p_expired_a(p), onTap: () => exit(LinkExit.restart)), cancel],
        ),
      LinkProblem.locked => (
          LucideIcons.lockKeyhole,
          AppColors.dangerBackground,
          AppColors.onDangerBackground,
          t.p_locked_title,
          t.p_locked_body,
          [_Primary(label: t.signin_email_pw, onTap: () => exit(LinkExit.passwordSignIn)), cancel],
        ),
      LinkProblem.expired => (
          LucideIcons.timerOff,
          AppColors.ink100,
          AppColors.textSecondary,
          t.p_expired_title,
          t.p_expired_body(p),
          [_Primary(label: t.p_expired_a(p), onTap: () => exit(LinkExit.restart)), cancel],
        ),
      LinkProblem.network => (
          LucideIcons.wifiOff,
          AppColors.ink100,
          AppColors.textSecondary,
          t.p_network_title,
          t.p_network_body,
          [_Primary(label: t.try_again, busy: busy, onTap: () => unawaited(ctrl.retry())), cancel],
        ),
    };
    return _StepFrame(
      onBack: busy ? null : ctrl.back,
      actions: actions,
      children: [
        _Hero(icon: icon, bg: bg, fg: fg),
        _Title(title),
        _Body(body),
        if (problem == LinkProblem.locked && lockSecs > 0) _LockTimer(secs: lockSecs),
        _Note(text: t.nothing_changed),
      ],
    );
  }
}

/// "Try linking again in 14:32". Not live: a reader is not interrupted every
/// second; it reads the current time when it reaches the line.
class _LockTimer extends StatelessWidget {
  const _LockTimer({required this.secs});
  final int secs;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: PCard(
        flat: true,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const ExcludeSemantics(child: Icon(LucideIcons.clock, size: 18, color: AppColors.textSecondary)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.strings.link.p_locked_timer(_ltr(_clock(secs))),
                style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 6 · Apple with Hide My Email ──────────────────────────────────────────

class _AppleAskStep extends ConsumerWidget {
  const _AppleAskStep({required this.offer});
  final AccountLinkOffer offer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final provider = accountLinkProvider(offer);
    final (answer, busy, inline) = ref.watch(provider.select((st) => (st.appleAnswer, st.busy, st.inlineError)));
    final ctrl = ref.read(provider.notifier);
    final error = switch (inline) {
      LinkInlineError.unavailable => s.strings.auth.social_unavailable,
      LinkInlineError.network || LinkInlineError.invalidEmail => t.network_inline,
      null => null,
    };
    return _StepFrame(
      onBack: busy ? null : ctrl.back,
      actions: [
        _Primary(
          label: busy ? t.creating : s.strings.common.continue_,
          busy: busy,
          blockedReason: t.ask_blocked,
          onTap: answer == null ? null : () => unawaited(ctrl.continueAsk()),
        ),
      ],
      children: [
        const _Pair(LinkProvider.apple),
        _Title(t.ask_title),
        _Body(t.ask_body),
        _ChoiceGroup(
          label: t.ask_group,
          children: [
            _ChoiceCard(
              selected: answer == LinkAppleAnswer.newHere,
              onTap: busy ? null : () => ctrl.answer(LinkAppleAnswer.newHere),
              icon: LucideIcons.sparkles,
              title: t.ask_new_title,
              description: t.ask_new_desc,
            ),
            _ChoiceCard(
              selected: answer == LinkAppleAnswer.hasAccount,
              onTap: busy ? null : () => ctrl.answer(LinkAppleAnswer.hasAccount),
              icon: LucideIcons.link2,
              title: t.ask_have_title,
              description: t.ask_have_desc,
            ),
          ],
        ),
        if (error != null) _Alert(error),
      ],
    );
  }
}

class _AppleEmailStep extends ConsumerStatefulWidget {
  const _AppleEmailStep({required this.offer});
  final AccountLinkOffer offer;

  @override
  ConsumerState<_AppleEmailStep> createState() => _AppleEmailStepState();
}

class _AppleEmailStepState extends ConsumerState<_AppleEmailStep> {
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final t = s.strings.link;
    final provider = accountLinkProvider(widget.offer);
    final (busy, inline) = ref.watch(provider.select((st) => (st.busy, st.inlineError)));
    final ctrl = ref.read(provider.notifier);
    // Send follows the typed address; the field is view state.
    return ListenableBuilder(
      listenable: _email,
      builder: (context, _) {
        final ok = isPlausibleEmail(_email.text);
        return _StepFrame(
          onBack: busy ? null : ctrl.back,
          actions: [
            _Primary(
              label: busy ? t.sending : t.send_code,
              busy: busy,
              blockedReason: s.strings.auth.a11y_need_email,
              onTap: ok ? () => unawaited(ctrl.sendCode(email: _email.text.trim().toLowerCase())) : null,
            ),
          ],
          children: [
            const _Hero(
              icon: LucideIcons.atSign,
              bg: AppColors.controlledBackground,
              fg: AppColors.onControlledBackground,
            ),
            _Title(t.email_title),
            _Body(t.email_body),
            ExcludeSemantics(
              child: Text(
                t.email_label,
                style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 8),
            AuthInput(
              controller: _email,
              id: 'linkEmailField',
              semanticsLabel: t.email_label,
              hint: s.strings.emergency.em_ph,
              keyboard: TextInputType.emailAddress,
              forceLtr: true,
              accent: s.accent,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) => ctrl.clearInlineError(),
            ),
            if (inline == LinkInlineError.invalidEmail) _Alert(t.email_invalid),
          ],
        );
      },
    );
  }
}
