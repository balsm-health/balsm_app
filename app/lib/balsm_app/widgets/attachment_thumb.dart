import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/own_sync_files.dart';
import '../own_sync/ui/own_sync_away_file.dart';
import '../own_sync/ui/own_sync_file_note.dart';
import 'photo_attach.dart';
import 'vault_file_viewer.dart';

/// Design `attachments.jsx AttachmentThumb`: one tap target for every stored
/// attachment. Images render as a cover thumbnail with a centre affordance and
/// a name strip; PDFs render as a row card (icon tile · name · kind/size ·
/// eye). Tapping opens [VaultFileViewer] — decrypted bytes never touch disk.
class VaultAttachmentThumb extends ConsumerWidget {
  const VaultAttachmentThumb({
    required this.path,
    super.key,
    this.title,
    this.height = 140,
    this.compact = false,
    this.onOpen,
    this.semanticLabel,
    this.date,
    this.showsNote = true,
  });

  final String path;
  final String? title;
  final double height;

  /// The owning record's date, said with the thumb and carried into the
  /// viewer. Null when the file has no record date.
  final DateTime? date;

  /// What a screen reader says for the thumb. Defaults to its kind and the
  /// record it belongs to ("Photo attachment, from Lab report, 3 December
  /// 2026"); a strip passes the position too.
  final String? semanticLabel;

  /// Design `AttachmentThumb`'s `compact` prop: a square grid tile rather than
  /// a full-width card. Images still cover the tile; everything else becomes a
  /// centred icon over its kind, because the row card cannot fit in 96px.
  final bool compact;

  /// Design `AttachmentThumb`'s `onOpen` prop. Null opens this file alone; a
  /// strip passes one so the viewer opens on the whole set at that index.
  final VoidCallback? onOpen;

  /// Says under the thumb where the file is, when that is worth saying
  /// ([OwnSyncFileNote]). A set says it once for all its files.
  final bool showsNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final isPdf = isVaultPdf(path);
    final open = onOpen ?? () => VaultFileViewer.open(context, path: path, title: title, date: date);
    // One labelled button per thumb: the picture itself says nothing to a
    // screen reader, and "PDF" alone does not say it opens.
    final label = semanticLabel ?? attachmentSpokenLabel(s, path, title: title, date: date);
    final standing = ref.watch(fileStandingProvider(path)).value;
    if (standing != null && !standing.isHere && !compact) {
      return OwnSyncAwayFile(s: s, standing: standing, of: label, height: height);
    }
    Widget announce(Widget child) =>
        Semantics(button: true, image: !isPdf, label: label, onTap: open, excludeSemantics: true, child: child);
    if (compact) {
      return announce(
        GestureDetector(
          onTap: open,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: isPdf ? AppColors.cream50 : AppColors.ink800,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: ContrastPalette.of(context).boxBorder,
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: isPdf
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (standing != null && !standing.isHere)
                          Icon(standing.icon, size: 22, color: ContrastPalette.of(context).textSecondary)
                        else
                          const Icon(LucideIcons.fileText, size: 22, color: AppColors.hueViolet),
                        const SizedBox(height: 4),
                        Text(
                          'PDF',
                          style: Typo.bodySm(ar: s.rtl).copyWith(
                            fontSize: FontSizes.meta,
                            fontWeight: FontWeight.w600,
                            color: ContrastPalette.of(context).textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : standing?.isHere == false
                    ? Icon(standing!.icon, size: 22, color: AppColors.white)
                    : VaultImage(path: path, height: height),
          ),
        ),
      );
    }
    if (!isPdf) {
      return _WithNote(
        s: s,
        path: showsNote ? path : null,
        child: announce(
          GestureDetector(
            onTap: open,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.lg),
              child: Stack(
                children: [
                  VaultImage(path: path, height: height),
                  Positioned.fill(
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(color: AppColors.overPhoto, shape: BoxShape.circle),
                        child: const Icon(LucideIcons.maximize2, size: 18, color: AppColors.white),
                      ),
                    ),
                  ),
                  if (title case final titleValue? when title!.isNotEmpty)
                    PositionedDirectional(
                      start: 0,
                      end: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsetsDirectional.fromSTEB(12, 14, 12, 8),
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, AppColors.overPhoto],
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.image, size: 13, color: AppColors.white),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                titleValue,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Typo.bodySm(ar: s.rtl).copyWith(
                                  color: AppColors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: FontSizes.meta,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    // Non-visual kinds: row card.
    return _WithNote(
      s: s,
      path: showsNote ? path : null,
      child: announce(
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadii.lg),
            onTap: open,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.lg),
                border: ContrastPalette.of(context).boxBorder,
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration:
                        BoxDecoration(color: AppColors.hueViolet50, borderRadius: BorderRadius.circular(AppRadii.md)),
                    child: const Icon(LucideIcons.fileText, size: 20, color: AppColors.hueViolet),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title ?? vaultDisplayName(path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style:
                              Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PDF',
                          style: Typo.bodySm(ar: s.rtl)
                              .copyWith(color: ContrastPalette.of(context).textTertiary, fontSize: FontSizes.meta),
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.eye, size: 18, color: ContrastPalette.of(context).textHint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thumb, and under it where its file is.
class _WithNote extends StatelessWidget {
  const _WithNote({required this.s, required this.path, required this.child});
  final PatientAppState s;
  final String? path;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (path) {
        null => child,
        final path => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              child,
              OwnSyncFileNote(s: s, paths: [path]),
            ],
          ),
      };
}

/// Resolves a records-vault document by id and renders its attachment thumb.
/// Renders nothing while loading, when the record is gone, or when it carries
/// no file — a missing back-reference must never break the host screen.
/// [elsewhere] stands in for a file that this phone knows nothing more of than
/// that it exists, and with [mayBeElsewhere] for a record that is not here.
class RecordAttachmentThumb extends ConsumerWidget {
  const RecordAttachmentThumb({
    required this.recordId,
    super.key,
    this.height = 140,
    this.elsewhere,
    this.mayBeElsewhere = false,
  });

  final String recordId;
  final double height;
  final Widget? elsewhere;
  final bool mayBeElsewhere;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentUserIdProvider) == null) return const SizedBox.shrink();
    final records = ref.watch(_allRecordsProvider).value;
    final record = records?.where((r) => r.id.value == recordId).firstOrNull;
    final path = record?.filePath;
    if (record == null || path == null) {
      final isAway = record != null || (records != null && mayBeElsewhere);
      return (isAway ? elsewhere : null) ?? const SizedBox.shrink();
    }
    return VaultAttachmentThumb(path: path, title: record.title, date: record.takenAt, height: height);
  }
}

/// All vault rows including check-in photos — [RecordAttachmentThumb] resolves
/// back-references that the document-library list deliberately filters out.
final StreamProvider<List<RecordDocument>> _allRecordsProvider =
    StreamProvider.autoDispose<List<RecordDocument>>((ref) {
  final profileId = ref.watch(currentProfileIdProvider);
  if (profileId == null) return Stream.value(const []);
  return ref.watch(recordsDataSourceProvider).watchAll(scope: profileId);
});

/// Design `attachments.jsx AttachmentGallery`: a lead thumb, then the rest as
/// a tile grid, an optional dashed "add" tile, and a file count.
///
/// Every path is a vault-relative name; bytes are decrypted per tile and never
/// written to disk. Tapping any tile opens [VaultFileViewer] on the whole set
/// so the viewer can page in place, as the design does.
class VaultAttachmentGallery extends StatelessWidget {
  const VaultAttachmentGallery({
    required this.paths,
    super.key,
    this.height = 200,
    this.title,
    this.date,
    this.onRemove,
    this.onAdd,
    this.addLabel,
  });

  final List<String> paths;

  /// Height of the lead thumb (`AttachmentGallery` defaults to 200).
  final double height;

  /// Shown on the lead thumb and carried into the viewer.
  final String? title;

  /// The owning record's date, said with each file. Null when there is none.
  final DateTime? date;

  /// Index-based, matching the design's `onRemove(i)`. Null hides the affordance.
  final ValueChanged<int>? onRemove;

  final VoidCallback? onAdd;
  final String? addLabel;

  /// `minmax(108px, 1fr)` tracks at an 8px gap.
  static const _tileMin = 108.0;
  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final palette = ContrastPalette.of(context);
    final s = AppScope.of(context);
    if (paths.isEmpty && onAdd == null) return const SizedBox.shrink();

    final lead = paths.isEmpty ? null : paths.first;
    final rest = paths.length <= 1 ? const <String>[] : paths.sublist(1);
    final r = s.strings.records;

    /// "Photo attachment, 2 of 5, from Blood test, 3 December 2026" — the
    /// kind, where it sits in the set, and whose it is.
    String tileLabel(int i) =>
        attachmentSpokenLabel(s, paths[i], index: i, total: paths.length, title: title, date: date);

    /// The tile opens the viewer on the whole set at [i]; the thumb's own
    /// single-file action is replaced, for touch and for a screen reader.
    Widget tile(int i, Widget thumb) {
      void open() => VaultFileViewer.openAll(context, paths: paths, index: i, title: title, date: date);
      return Consumer(
        builder: (context, ref, child) {
          final standing = ref.watch(fileStandingProvider(paths[i])).value;
          return Semantics(
            button: true,
            label: [tileLabel(i), if (standing != null && !standing.isHere) standing.words(s)].join('. '),
            onTap: open,
            excludeSemantics: true,
            child: child,
          );
        },
        child: GestureDetector(onTap: open, child: AbsorbPointer(child: thumb)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lead != null)
          _Removable(
            label: '${r.att_a11y_remove}, ${tileLabel(0)}',
            onRemove: switch (onRemove) { final onRemove? => () => onRemove(0), _ => null },
            child: tile(0, VaultAttachmentThumb(path: lead, title: title, height: height, showsNote: false)),
          ),
        if (rest.isNotEmpty || onAdd != null) ...[
          if (lead != null) const SizedBox(height: _gap),
          LayoutBuilder(
            builder: (context, c) {
              // `repeat(auto-fill, minmax(108px, 1fr))`.
              final columns = math.max(1, ((c.maxWidth + _gap) / (_tileMin + _gap)).floor());
              final tileW = (c.maxWidth - _gap * (columns - 1)) / columns;
              // The add tile is shorter when it stands alone (design: 84 vs 96).
              final tileH = lead != null ? 96.0 : 84.0;
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  ...rest.indexed.map((e) {
                    final (i, p) = e;
                    return SizedBox(
                      width: tileW,
                      height: 96,
                      child: _Removable(
                        label: '${r.att_a11y_remove}, ${tileLabel(i + 1)}',
                        onRemove: switch (onRemove) { final onRemove? => () => onRemove(i + 1), _ => null },
                        child: tile(i + 1, VaultAttachmentThumb(path: p, height: 96, compact: true)),
                      ),
                    );
                  }),
                  if (onAdd case final onAdd?)
                    SizedBox(
                      width: tileW,
                      height: tileH,
                      child: Pressable(
                        onTap: onAdd,
                        button: true,
                        child: DashedBorder(
                          color: palette.borderStrong,
                          radius: AppRadii.lg,
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.cream50,
                              borderRadius: BorderRadius.circular(AppRadii.lg),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(LucideIcons.plus, size: 18, color: palette.textTertiary),
                                const SizedBox(height: 6),
                                Text(
                                  addLabel ?? s.strings.records.att_add,
                                  textAlign: TextAlign.center,
                                  style: Typo.bodySm(ar: s.rtl).copyWith(
                                    fontSize: FontSizes.meta,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (paths.isNotEmpty) ...[
          const SizedBox(height: _gap),
          Row(
            children: [
              Icon(LucideIcons.paperclip, size: 12, color: palette.textTertiary),
              const SizedBox(width: 5),
              Text(
                // Arabic marks the singular differently, so it gets its own key
                // rather than an interpolated count.
                s.strings.records.att_n_files(paths.length),
                style: Typo.metaOf(context, ar: s.rtl),
              ),
            ],
          ),
          OwnSyncFileNote(s: s, paths: paths),
        ],
      ],
    );
  }
}

/// Overlays the design's remove affordance on a tile.
class _Removable extends StatelessWidget {
  const _Removable({required this.child, required this.label, this.onRemove});
  final Widget child;

  /// "Remove attachment, 2 of 5" — the × alone is a glyph.
  final String label;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    if (onRemove == null) return child;
    // The thumb must stay a NON-positioned child: a Stack of only positioned
    // children has no intrinsic size, and a PDF row card would then be asked
    // to lay out at infinite width.
    return Stack(
      children: [
        child,
        // The 26 disc is drawn 8 in from the corner, as designed; the hit
        // area is the 48 square around it (CODING_STANDARDS §15).
        PositionedDirectional(
          top: 0,
          end: 0,
          child: Semantics(
            button: true,
            label: label,
            onTap: onRemove,
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: SizedBox.square(
                dimension: BalsmWindow.touchTarget,
                child: Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: Container(
                    width: 26,
                    height: 26,
                    margin: const EdgeInsetsDirectional.only(top: 8, end: 8),
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.overPhoto, shape: BoxShape.circle),
                    child: const Icon(LucideIcons.x, size: 14, color: AppColors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
