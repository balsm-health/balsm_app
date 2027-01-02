import 'dart:async';
import 'package:core/core.dart';
import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prescriptions/prescriptions.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/own_sync_files.dart';
import '../own_sync/ui/own_sync_away_file.dart';
import '../own_sync/ui/own_sync_deletion.dart';
import '../responsive.dart';
import '../routes.dart';
import '../widgets/attachment_thumb.dart';
import '../widgets/delete_kit.dart';
import 'add_prescription_sheet.dart';

/// Prescriptions the patient holds — grouped active / expired.
///
/// Reached from the medications tab. Patient-entered on-device; the reference
/// code is rendered as a QR for a pharmacy to scan.
///
/// The patient's own prescriptions delete through the shared [DeleteKit]
/// (swipe, `⋮`, Select, or the detail page's bin). Clinic-issued ones are a
/// record of what a prescriber wrote and stay ([DeletePrescriptionUseCase]).
class PrescriptionsScreen extends ConsumerStatefulWidget {
  const PrescriptionsScreen({super.key});

  @override
  ConsumerState<PrescriptionsScreen> createState() => _PrescriptionsScreenState();
}

class _PrescriptionsScreenState extends ConsumerState<PrescriptionsScreen>
    with DeleteKit<PrescriptionsScreen, PrescriptionId> {
  /// Asks before deleting [rxs] (the patient's own); nothing changes on Cancel.
  void _askDelete(List<Prescription> rxs) {
    if (rxs.isEmpty) return;
    final s = AppScope.of(context);
    final m = s.strings.meds;
    final one = rxs.length == 1 ? rxs.single : null;
    final what = one != null ? _rxLabel(one) : m.rx_count(rxs.length);
    unawaited(
      confirmDelete(
        title: s.strings.common.del_title(what),
        body: [
          if (one != null) m.rx_del_body_one else m.rx_del_body_n,
          ref.alsoDeletedAll(s, [SyncKind.rx], ref.read(currentProfileIdProvider), count: rxs.length),
        ].nonNulls.join(' '),
        done: what,
        onConfirmed: () async {
          final delete = ref.read(deletePrescriptionUseCaseProvider);
          await Future.forEach(rxs, delete.call);
        },
      ),
    );
  }

  Future<void> _openDetail(Prescription rx) async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'prescriptions/detail'),
        builder: (_) => PrescriptionDetailScreen(rx: rx),
      ),
    );
    if (deleted == true && mounted) showDeleted(_rxLabel(rx));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final all = ref.watch(prescriptionListProvider).value ?? const <Prescription>[];
    final now = DateTime.now();
    final clinic = all.where((r) => !r.isSelf && r.isActive(now)).toList();
    final mine = all.where((r) => r.isSelf && r.isActive(now)).toList();
    final expired = all.where((r) => !r.isActive(now)).toList();
    final deletable = all.where((r) => r.isSelf).toList();
    final large = BalsmWindow.isLargeText(context);
    final actions = [
      if (deletable.isNotEmpty) kitSelectButton(),
      RoundBtn(
        icon: LucideIcons.plus,
        semanticLabel: s.strings.common.a11y_add,
        onTap: () => showAddPrescription(context),
      ),
    ];

    Widget card(Prescription rx, {required bool dim}) {
      final plain = _RxCard(
        rx: rx,
        dim: dim,
        lead: rx.isSelf ? kitCheck(rx.id) : null,
        trail: rx.isSelf ? kitMore(label: _rxLabel(rx), onDelete: () => _askDelete([rx])) : null,
        onTap: selecting ? null : () => _openDetail(rx),
      );
      if (!rx.isSelf) return plain;
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10),
        child: kitSwipe(
          item: rx.id,
          label: _rxLabel(rx),
          onDelete: () => _askDelete([rx]),
          radius: AppRadii.lg,
          child: plain,
        ),
      );
    }

    return PopScope(
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selecting) endSelect();
      },
      child: ContentColumn(
        maxWidth: 720,
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.zero,
              children: [
                const PadTop(),
                if (selecting)
                  kitSelectAppBar(deletable.map((r) => r.id))
                else
                  AppBarRow(
                    children: [
                      RoundBtn(
                        icon: backArrow(context),
                        semanticLabel: s.strings.common.a11y_back,
                        onTap: () => s.setTab(AppTab.meds),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RouteTitle(
                              child: Text(s.strings.records.prescriptions, style: Typo.heading(ar: s.rtl)),
                            ),
                            // Large text: the actions under the title, which
                            // keeps the row's width.
                            if (large) ...[
                              const SizedBox(height: 6),
                              Wrap(spacing: 8, runSpacing: 8, children: actions),
                            ],
                          ],
                        ),
                      ),
                      if (!large) ...actions.indexed.expand((e) => [if (e.$1 > 0) const SizedBox(width: 8), e.$2]),
                    ],
                  ),
                if (all.isEmpty)
                  PCard(
                    margin: const EdgeInsets.symmetric(horizontal: 20),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    child: Column(
                      children: [
                        ExcludeSemantics(
                          child: Icon(LucideIcons.fileText, size: 36, color: ContrastPalette.of(context).textHint),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          s.strings.meds.rx_empty,
                          textAlign: TextAlign.center,
                          style: Typo.body(ar: s.rtl)
                              .copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.strings.meds.rx_empty_h(s.gender),
                          textAlign: TextAlign.center,
                          style: Typo.metaOf(context, ar: s.rtl),
                        ),
                      ],
                    ),
                  ),
                if (clinic.isNotEmpty) ...[
                  _SectionHead(s.strings.meds.rx_active),
                  ...clinic.map((rx) => card(rx, dim: false)),
                ],
                if (mine.isNotEmpty) ...[
                  _SectionHead(s.strings.meds.rx_my_prescriptions),
                  ...mine.map((rx) => card(rx, dim: false)),
                ],
                if (expired.isNotEmpty) ...[
                  _SectionHead(s.strings.meds.rx_expired),
                  ...expired.map((rx) => card(rx, dim: true)),
                ],
                SizedBox(height: kitBottomRoom),
              ],
            ),
            ...deleteKitOverlays(
              count: s.strings.meds.rx_count,
              onDeleteSelected: () => _askDelete(deletable.where((r) => selected.contains(r.id)).toList()),
            ),
          ],
        ),
      ),
    );
  }
}

/// A section title ([RowHead]) announced as a heading.
class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title);
  final String title;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, container: true, child: RowHead(title, ar: AppScope.of(context).rtl));
}

/// What a prescription is called in a delete prompt: its title, else the
/// prescriber's name.
String _rxLabel(Prescription rx) => rx.title ?? rx.clinician;

class _RxCard extends StatelessWidget {
  const _RxCard({required this.rx, required this.dim, this.lead, this.trail, this.onTap});
  final Prescription rx;
  final bool dim;

  /// Select's tick box and the `⋮`, on the patient's own prescriptions;
  /// those cards sit in a swipe row, which owns their margin.
  final Widget? lead;
  final Widget? trail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final active = !dim;
    // Large text: the status pill moves under the name, which then has the
    // card's width to wrap in rather than a few letters.
    final large = BalsmWindow.isLargeText(context);
    final status = Pill(
      rx.isSelf ? s.strings.meds.rx_self_added : (active ? s.strings.meds.rx_active : s.strings.meds.rx_expired),
      kind: !rx.isSelf && active ? PillKind.success : PillKind.neutral,
      ar: s.rtl,
    );
    return Opacity(
      opacity: dim ? 0.7 : 1,
      child: Semantics(
        button: onTap != null,
        child: PCard(
          margin: lead == null ? const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 10) : null,
          padding: EdgeInsetsDirectional.fromSTEB(14, 14, trail == null ? 14 : 4, 14),
          onTap: onTap,
          child: Row(
            children: [
              if (lead case final lead?) lead,
              if (rx.isSelf)
                ExcludeSemantics(
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.hueBlue50, shape: BoxShape.circle),
                    child: Icon(
                      rx.attachmentPath != null ? LucideIcons.fileText : LucideIcons.pill,
                      size: 21,
                      color: AppColors.hueBlue,
                    ),
                  ),
                )
              else
                // The prescriber's initials; their name is read next to it.
                ExcludeSemantics(
                  child: Avatar(
                    initials: _initials(rx.clinician),
                    color: AppColors.hueAqua,
                    fontSize: FontSizes.body,
                    ar: s.rtl,
                  ),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rx.isSelf ? (rx.title ?? rx.clinician) : rx.clinician,
                      maxLines: large ? null : 1,
                      overflow: large ? null : TextOverflow.ellipsis,
                      style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_itemCount(s, rx.items.length)} · ${_formatShortDate(rx.issuedAt, s)}',
                      style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                    ),
                    if (large) ...[const SizedBox(height: 6), status],
                  ],
                ),
              ),
              if (!large) ...[const SizedBox(width: 8), status],
              const SizedBox(width: 6),
              trail ?? Chevron(rtl: s.rtl),
            ],
          ),
        ),
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
  }
}

/// One prescription in full, with the scannable reference.
class PrescriptionDetailScreen extends ConsumerWidget {
  const PrescriptionDetailScreen({required this.rx, super.key});
  final Prescription rx;

  /// Deletion is domain policy (patient-entered rows only), so it goes through
  /// the use case rather than the data source. Reaching for the container off
  /// the BuildContext bypassed both the widget's own `ref` and that policy.
  /// Asks first (design delete-kit); pops `true` so the list confirms it.
  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final s = AppScope.of(context);
    final also = ref.alsoDeletedBySync(s, SyncKind.rx, ref.read(currentProfileIdProvider));
    final ok = await showDialog<bool>(
      routeSettings: const RouteSettings(name: 'prescriptions/delete'),
      context: context,
      barrierColor: AppColors.scrim,
      builder: (_) => ConfirmDeleteDialog(
        title: s.strings.common.del_title(_rxLabel(rx)),
        body: [s.strings.meds.rx_del_body_one, also].nonNulls.join(' '),
      ),
    );
    if (ok != true) return;
    await ref.read(deletePrescriptionUseCaseProvider)(rx);
    if (context.mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final active = rx.isActive();
    return Scaffold(
      backgroundColor: AppColors.white,
      body: ContentColumn(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PadTop(),
            AppBarRow(
              children: [
                RoundBtn(
                  icon: backArrow(context),
                  semanticLabel: s.strings.common.a11y_back,
                  onTap: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                if (rx.isSelf)
                  RoundBtn(
                    icon: LucideIcons.trash2,
                    semanticLabel: s.strings.common.a11y_delete,
                    ghost: true,
                    iconSize: 18,
                    fg: AppColors.danger,
                    onTap: () => _delete(context, ref),
                  )
                else
                  Pill(
                    active ? s.strings.meds.rx_active : s.strings.meds.rx_expired,
                    kind: active ? PillKind.success : PillKind.neutral,
                    ar: s.rtl,
                  ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (rx.isSelf)
                              ExcludeSemantics(
                                child: Container(
                                  width: 50,
                                  height: 50,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(color: AppColors.hueBlue50, shape: BoxShape.circle),
                                  child: const Icon(LucideIcons.user, size: 22, color: AppColors.hueBlue),
                                ),
                              )
                            else
                              ExcludeSemantics(
                                child: Avatar(
                                  initials: _RxCard._initials(rx.clinician),
                                  color: AppColors.hueAqua,
                                  size: 50,
                                  fontSize: FontSizes.subhead,
                                  ar: s.rtl,
                                ),
                              ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      rx.isSelf ? (rx.title ?? rx.clinician) : rx.clinician,
                                      style: Typo.body(ar: s.rtl)
                                          .copyWith(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                    ),
                                  ),
                                  if (rx.isSelf && rx.clinician != rx.title && rx.clinician.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        '${s.strings.meds.rx_prescribed_by} ${rx.clinician}',
                                        style: Typo.bodySm(ar: s.rtl)
                                            .copyWith(color: ContrastPalette.of(context).textTertiary),
                                      ),
                                    ),
                                  if (!rx.isSelf && rx.specialty != null && rx.specialty!.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        rx.specialty!,
                                        style: Typo.bodySm(ar: s.rtl)
                                            .copyWith(color: ContrastPalette.of(context).textTertiary),
                                      ),
                                    ),
                                  if (rx.isSelf)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Pill(s.strings.meds.rx_self_added, ar: s.rtl),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        // Wraps rather than overflowing with long month names
                        // or large text.
                        Wrap(
                          spacing: 24,
                          runSpacing: 10,
                          children: [
                            _Fact(label: s.strings.meds.rx_issued, value: _formatShortDate(rx.issuedAt, s)),
                            if (rx.validUntil case final validUntil?)
                              _Fact(
                                label: s.strings.meds.rx_valid_until,
                                value: _formatShortDate(validUntil, s),
                                color: active ? AppColors.textPrimary : AppColors.danger,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (rx.isSelf)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 18),
                      child: Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
                        decoration:
                            BoxDecoration(color: AppColors.cream100, borderRadius: BorderRadius.circular(AppRadii.md)),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(LucideIcons.info, size: 16, color: ContrastPalette.of(context).textTertiary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                s.strings.meds.rx_self_note,
                                style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (rx.isSelf && rx.attachmentPath != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
                      child: const {'image', 'pdf'}.contains(rx.attachmentKind)
                          ? VaultAttachmentThumb(
                              path: rx.attachmentPath!,
                              title: rx.title,
                              date: rx.issuedAt,
                              height: 240,
                            )
                          : _LinkAttach(
                              path: rx.attachmentPath!,
                            ),
                    )
                  // It came without its file.
                  else if (rx.isSelf && rx.attachmentKind != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
                      child: Consumer(
                        builder: (context, ref, _) =>
                            OwnSyncAwayFile(s: s, standing: ref.watch(fileToComeProvider), of: rx.title),
                      ),
                    ),
                  if (active && !rx.isSelf && (rx.reference ?? '').isNotEmpty) _QrBlock(reference: rx.reference!),
                  if (rx.items.isNotEmpty) ...[
                    _SectionHead(s.strings.meds.medications),
                    PCard(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          ...rx.items.indexed.map((e) => _ItemRow(item: e.$2, first: e.$1 == 0)),
                        ],
                      ),
                    ),
                  ],
                  if (active && !rx.isSelf && (rx.reference ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 0),
                      child: PButton(
                        s.strings.meds.rx_show,
                        icon: LucideIcons.qrCode,
                        large: true,
                        block: true,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: () => _showFullScreenQr(context, s, rx.reference!),
                      ),
                    ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blows the dispensing code up to fill the screen so a pharmacy scanner can
/// read it across a counter. Nothing leaves the device — same local reference.
void _showFullScreenQr(BuildContext context, PatientAppState s, String reference) {
  showDialog<void>(
    routeSettings: const RouteSettings(name: 'prescriptions/qr_fullscreen'),
    context: context,
    barrierColor: AppColors.white94,
    builder: (ctx) => Directionality(
      textDirection: s.dir,
      child: GestureDetector(
        onTap: () => Navigator.pop(ctx),
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.strings.meds.rx_scan.toUpperCase(),
                style: Typo.eyebrow(ContrastPalette.of(context).textTertiary, ar: s.rtl),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(AppRadii.xl),
                  boxShadow: AppShadows.md,
                ),
                child: QrImageView(
                  data: reference,
                  size: 260,
                  semanticsLabel: s.strings.common.a11y_qr,
                  backgroundColor: AppColors.white,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink900),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.ink900,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                reference,
                textDirection: TextDirection.ltr,
                style: Typo.num(color: ContrastPalette.of(context).textSecondary).copyWith(letterSpacing: 0.8),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// `{n} medications` / `1 medication`, per the design's list subtitle.
String _itemCount(PatientAppState s, int n) => s.strings.meds.med_count(n);

/// `.card` on cream with the QR and its reference underneath.
class _QrBlock extends StatelessWidget {
  const _QrBlock({required this.reference});
  final String reference;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(color: AppColors.cream100, borderRadius: BorderRadius.circular(AppRadii.xl)),
      child: Column(
        children: [
          Text(
            s.strings.meds.rx_scan.toUpperCase(),
            style: Typo.eyebrow(ContrastPalette.of(context).textTertiary, ar: s.rtl),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              boxShadow: AppShadows.sm,
            ),
            child: QrImageView(
              data: reference,
              size: 148,
              semanticsLabel: s.strings.common.a11y_qr,
              backgroundColor: AppColors.white,
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.ink900),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.ink900,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            reference,
            textDirection: TextDirection.ltr,
            style: Typo.num(size: FontSizes.bodySm, color: ContrastPalette.of(context).textTertiary)
                .copyWith(letterSpacing: 0.8),
          ),
        ],
      ),
    );
  }
}

class _LinkAttach extends StatelessWidget {
  const _LinkAttach({required this.path});
  final String path;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return Semantics(
      button: true,
      link: true,
      child: Pressable(
        onTap: () => unawaited(launchUrl(Uri.parse(path), mode: LaunchMode.externalApplication)),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: ContrastPalette.of(context).boxBorder,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration:
                    BoxDecoration(color: AppColors.hueViolet50, borderRadius: BorderRadius.circular(AppRadii.md)),
                child: const Icon(LucideIcons.link, size: 20, color: AppColors.hueViolet),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    Text('Link', style: Typo.metaOf(context, ar: s.rtl)),
                  ],
                ),
              ),
              Icon(
                LucideIcons.externalLink,
                size: 16,
                color: ContrastPalette.of(context).textHint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // "Valid until, 01 Jan 2027" as one stop, in the label's own case.
    return Semantics(
      container: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: Typo.eyebrow(ContrastPalette.of(context).textHint, ar: s.rtl)),
          const SizedBox(height: 3),
          Text(
            value,
            style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: color ?? AppColors.textPrimary),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.first});
  final PrescribedItem item;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return MergeSemantics(
      child: Container(
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: AppColors.ink100))),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.hueBlue50, borderRadius: BorderRadius.circular(AppRadii.md)),
                child: const Icon(LucideIcons.pill, size: 20, color: AppColors.hueBlue),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  if (item.dose case final dose? when item.dose!.isNotEmpty)
                    Text(isolatedParts(dose, s.dir), style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary)),
                  if (item.notes case final notes? when item.notes!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        notes,
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `dd MMM yyyy` in the active locale, via the i69n `settings.cal_months`
/// bundle the date pickers already use (CODING_STANDARDS: no inline bilingual
/// ternaries). Moved here when the appointments screen was removed — this is
/// the only remaining caller.
String _formatShortDate(DateTime d, PatientAppState s) {
  final months = s.strings.settings.cal_months.split('|');
  final l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')} ${months[l.month - 1]} ${l.year}';
}
