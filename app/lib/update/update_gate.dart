import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../balsm_app/kit.dart';
import '../balsm_app/maintenance/maintenance_tokens.dart';
import 'update_gate_state.dart';

/// The words on the update sheet. A plain value so the sheet belongs to no
/// brand's string bundle: each app shell fills it from its own, with its own
/// product name.
@immutable
class UpdateCopy {
  const UpdateCopy({
    required this.eyebrowNew,
    required this.eyebrowRequired,
    required this.availableTitle,
    required this.availableBody,
    required this.requiredTitle,
    required this.requiredBody,
    required this.current,
    required this.newVersion,
    required this.whatsNew,
    required this.updateNow,
    required this.skip,
    required this.fullNotes,
    required this.close,
  });
  final String eyebrowNew;
  final String eyebrowRequired;
  final String availableTitle;
  final String availableBody;
  final String requiredTitle;
  final String requiredBody;
  final String current;
  final String newVersion;
  final String whatsNew;
  final String updateNow;
  final String skip;

  /// The link to the release-notes web page.
  final String fullNotes;

  /// Screen-reader label for the close button.
  final String close;
}

/// How the sheet is dressed for the app showing it: language direction,
/// accent, words, and the brand mark at the top.
@immutable
class UpdateLook {
  const UpdateLook({required this.rtl, required this.accent, required this.copy, required this.mark});
  final bool rtl;
  final Accent accent;
  final UpdateCopy copy;

  /// The brand's mark, sized by the caller (52px in the design).
  final Widget mark;
}

/// Checks for a newer app version on launch and on every return to the
/// foreground, and raises the design's update sheet (`update.jsx`) over the
/// app:
///
///  * [UpdateStatus.available] — skippable. Close hides it until the next
///    launch; "Skip this version" silences it until a newer release.
///  * [UpdateStatus.required] — blocking: no close, no skip, and the scrim does
///    not dismiss. A newer release is forced, or this build is below the
///    minimum.
///
/// Brand-neutral: it reads [brand]'s own manifest and takes its words, accent
/// and mark from [look], so every app shell (Balsm, Balsm Pro, …) mounts the
/// same gate with its own values and depends on no other shell's state.
///
/// Mount it in `MaterialApp.builder`, above the navigator, so no route or
/// sheet can cover a required update.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({
    required this.child,
    required this.brand,
    required this.lang,
    required this.look,
    super.key,
    this.prefs,
    this.cached,
    this.check,
  });
  final Widget child;

  /// Whose manifest to read.
  final AppBrand brand;

  /// The language release notes should be in (`en`, `ar`).
  final String lang;
  final UpdateLook look;

  /// Where the last manifest and the skipped version are kept. Null (tests,
  /// or before storage is up) runs no check unless [check] is given.
  final AppUpdatePrefs? prefs;

  /// Overrides for tests; default to [AppUpdateChecker] on [prefs].
  final Future<AppUpdateInfo> Function(String lang)? cached;
  final Future<AppUpdateInfo> Function(String lang)? check;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> with WidgetsBindingObserver {
  /// The version closed with X for this run only.
  String? _closed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_run(first: true));
  }

  @override
  void didUpdateWidget(UpdateGate old) {
    super.didUpdateWidget(old);
    // Notes are per language: re-read them when the app language changes.
    if (old.lang != widget.lang) unawaited(_run());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_run());
  }

  /// Runs the check in [updateGateProvider], which keeps the answer; the
  /// widget only shows it. Every change to it follows an await, so none lands
  /// while the tree is building.
  Future<void> _run({bool first = false}) => ref.read(updateGateProvider.notifier).refresh(
        (brand: widget.brand, prefs: widget.prefs, cached: widget.cached, check: widget.check),
        lang: widget.lang,
        first: first,
      );

  void _close() => setState(() => _closed = ref.read(updateGateProvider).info.latest);

  Future<void> _skip() => ref.read(updateGateProvider.notifier).skip(widget.prefs);

  Future<void> _update() =>
      launchUrl(Uri.parse(ref.read(updateGateProvider).info.url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(updateGateProvider);
    final info = gate.info;
    final required = info.status == UpdateStatus.required;
    final show =
        required || (info.status == UpdateStatus.available && gate.skipped != info.latest && _closed != info.latest);
    if (!show) return widget.child;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          // The sheet is modal: nothing beneath it is reachable, by touch or by
          // a screen reader.
          child: BlockSemantics(
            child: Directionality(
              textDirection: widget.look.rtl ? TextDirection.rtl : TextDirection.ltr,
              child: Material(
                type: MaterialType.transparency,
                child: UpdateSheet(
                  look: widget.look,
                  info: info,
                  onUpdate: _update,
                  onClose: required ? null : _close,
                  onSkip: required ? null : _skip,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `UpdateSheet` in the design's `update.jsx`: scrim, then a bottom sheet with
/// the mark, the headline, Current → New, what's new, and the action.
///
/// The design also plays a download bar and a "Restart now" step. A store
/// build cannot replace itself, so "Update now" hands over to the store and
/// those two phases are not ported.
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({
    required this.look,
    required this.info,
    required this.onUpdate,
    super.key,
    this.onClose,
    this.onSkip,
  });
  final UpdateLook look;
  final AppUpdateInfo info;
  final VoidCallback onUpdate;

  /// Null for a required update — there is no way to dismiss it.
  final VoidCallback? onClose;
  final VoidCallback? onSkip;

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> with SingleTickerProviderStateMixin {
  /// `upSlideUp 0.3s cubic-bezier(0.16,1,0.3,1)`.
  late final AnimationController _in = AnimationController(vsync: this, duration: Motion.transition)..forward();
  late final Animation<double> _curve = CurvedAnimation(parent: _in, curve: Motion.easeOut);

  /// The design's amber for "Required update" (`#8A6A10`).
  static const Color _requiredInk = MaintenanceTokens.ink2;

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final u = look.copy;
    final ar = look.rtl;
    final info = widget.info;
    final required = info.status == UpdateStatus.required;
    final dismissable = widget.onClose != null;
    final title = required ? u.requiredTitle : u.availableTitle;
    final mq = MediaQuery.of(context);

    return Stack(
      children: [
        Positioned.fill(
          child: FadeTransition(
            opacity: _curve,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onClose,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
                child: const ColoredBox(color: AppColors.scrim),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 1.1), end: Offset.zero).animate(_curve),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: mq.size.height * 0.9, maxWidth: 560),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Padding(padding: EdgeInsets.only(bottom: 12), child: SheetGrab()),
                            // The close button rides above the mark, as in the
                            // design (`minHeight: 36`, then `marginTop: -12`).
                            Stack(
                              children: [
                                Container(
                                  // Full width, so the close button lands in the corner
                                  // rather than at the edge of the centred text.
                                  width: double.infinity,
                                  padding: const EdgeInsets.only(top: 24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      look.mark,
                                      const SizedBox(height: 10),
                                      Text(
                                        (required ? u.eyebrowRequired : u.eyebrowNew).toUpperCase(),
                                        textAlign: TextAlign.center,
                                        style: Typo.meta(ar: ar).copyWith(
                                          fontSize: FontSizes.meta,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: ar ? 0 : 1.9,
                                          color: required ? _requiredInk : look.accent.main,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(title, textAlign: TextAlign.center, style: Typo.heading(ar: ar)),
                                      const SizedBox(height: 10),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 320),
                                        child: Text(
                                          required ? u.requiredBody : u.availableBody,
                                          textAlign: TextAlign.center,
                                          style: Typo.bodySm(ar: ar)
                                              .copyWith(color: ContrastPalette.of(context).textSecondary, height: 1.5),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (dismissable)
                                  PositionedDirectional(
                                    top: 0,
                                    end: 0,
                                    child: RoundBtn(
                                      icon: LucideIcons.x,
                                      semanticLabel: u.close,
                                      ghost: true,
                                      iconSize: 17,
                                      onTap: widget.onClose,
                                    ),
                                  ),
                              ],
                            ),
                            Container(
                              margin: const EdgeInsets.only(top: 16, bottom: 14),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              decoration: BoxDecoration(
                                color: AppColors.ink50,
                                borderRadius: BorderRadius.circular(AppRadii.lg),
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: _version(u.current, info.installed, on: false)),
                                  Icon(
                                    forwardArrow(context),
                                    size: 18,
                                    color: ContrastPalette.of(context).textTertiary,
                                  ),
                                  Expanded(child: _version(u.newVersion, info.latest, on: true)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (info.notes.isNotEmpty)
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _Notes(look: look, notes: info.notes),
                                // The whole release history as a web page. Opens
                                // in the browser, so it never stands between the
                                // user and the update when there is no connection.
                                if (info.notesUrl case final notesUrl?)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: PButton(
                                      u.fullNotes,
                                      icon: LucideIcons.externalLink,
                                      variant: BtnVariant.ghost,
                                      accent: look.accent,
                                      ar: ar,
                                      color: look.accent.main,
                                      onTap: () => launchUrl(Uri.parse(notesUrl), mode: LaunchMode.externalApplication),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.ink100))),
                        padding: EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24 + mq.padding.bottom),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PButton(
                              u.updateNow,
                              icon: LucideIcons.download,
                              large: true,
                              block: true,
                              accent: look.accent,
                              ar: ar,
                              onTap: widget.onUpdate,
                            ),
                            if (widget.onSkip != null) ...[
                              const SizedBox(height: 6),
                              PButton(
                                u.skip,
                                variant: BtnVariant.ghost,
                                block: true,
                                ar: ar,
                                color: ContrastPalette.of(context).textSecondary,
                                onTap: widget.onSkip,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _version(String label, String v, {required bool on}) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Typo.metaOf(context, ar: widget.look.rtl).copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          // Version numbers read left to right in Arabic too.
          Text(
            v.isEmpty ? '—' : 'v$v',
            textDirection: TextDirection.ltr,
            style: Typo.num(
              color: on
                  ? ContrastPalette.of(context).accent(widget.look.accent).main
                  : ContrastPalette.of(context).textSecondary,
            ),
          ),
        ],
      );
}

/// "What's new": every release the user is behind, newest first. The newest
/// carries the design's eyebrow; older ones are headed by their version.
class _Notes extends StatelessWidget {
  const _Notes({required this.look, required this.notes});
  final UpdateLook look;
  final List<ReleaseNote> notes;

  @override
  Widget build(BuildContext context) {
    final ar = look.rtl;
    final eyebrow = Typo.meta(ar: ar).copyWith(
      fontSize: FontSizes.meta,
      fontWeight: FontWeight.w700,
      letterSpacing: ar ? 0 : 1.9,
      color: ContrastPalette.of(context).textTertiary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...Iterable<int>.generate(notes.length).expand(
          (n) => [
            if (n > 0) const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: n == 0
                        ? Text(look.copy.whatsNew.toUpperCase(), style: eyebrow)
                        : Text(
                            'v${notes[n].version}',
                            textDirection: TextDirection.ltr,
                            textAlign: ar ? TextAlign.right : TextAlign.left,
                            style: Typo.num(
                              size: FontSizes.meta,
                              weight: FontWeight.w700,
                              color: ContrastPalette.of(context).textTertiary,
                            ),
                          ),
                  ),
                  if (notes[n].date != null)
                    Text(
                      formatReleaseDate(notes[n]),
                      textDirection: TextDirection.ltr,
                      style: Typo.metaOf(context, ar: ar),
                    ),
                ],
              ),
            ),
            ...notes[n].items.indexed.map((e) => _Item(e.$2, first: e.$1 == 0, ar: ar)),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// A title and, under it, its sentence. Plain text; a line break in the
/// manifest is a line break here.
class _Item extends StatelessWidget {
  const _Item(this.it, {required this.first, required this.ar});
  final ReleaseNoteItem it;
  final bool first;
  final bool ar;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: AppColors.ink100))),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              it.title,
              style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            if (it.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  it.body,
                  style: Typo.bodySm(ar: ar).copyWith(
                    fontSize: FontSizes.meta,
                    color: ContrastPalette.of(context).textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
          ],
        ),
      );
}
