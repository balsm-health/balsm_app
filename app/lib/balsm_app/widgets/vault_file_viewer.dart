import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../app_state.dart';
import '../kit.dart';
import '../own_sync/own_sync_files.dart';
import '../own_sync/ui/own_sync_file_note.dart';
import 'balsm_mark.dart';
import 'photo_attach.dart';

/// What a vault attachment turns out to be once decrypted.
enum VaultFileKind { image, pdf }

/// What [bytes] begin with counts: a picture may carry the name of a PDF, and
/// older rows have free-form names. The name of [path] decides only when that
/// says nothing.
VaultFileKind vaultFileKind(String path, Uint8List bytes) {
  bool has(String mark, {int at = 0}) =>
      bytes.length >= at + mark.length && String.fromCharCodes(bytes, at, at + mark.length) == mark;
  if (has('%PDF')) return VaultFileKind.pdf;
  final isPicture = has('\xFF\xD8\xFF') || // JPEG
      has('\x89PNG') ||
      has('GIF8') ||
      (has('RIFF') && has('WEBP', at: 8)) ||
      has('ftyp', at: 4); // HEIC, AVIF
  return !isPicture && isVaultPdf(path) ? VaultFileKind.pdf : VaultFileKind.image;
}

/// How wide, in pixels, the full-screen viewer decodes an image: twice what
/// the screen can show, so there is detail left to zoom into.
int vaultViewerCacheWidth(double logicalWidth, double devicePixelRatio) =>
    (logicalWidth * devicePixelRatio * 2).round();

/// What a screen reader says for one attachment: its kind, where it sits in
/// the set, and the record it belongs to — "Photo attachment, 2 of 5, from
/// Blood test, 3 December 2026". [index] is zero-based; a single file leaves
/// the position out, and an unknown [title] or [date] is left out too.
String attachmentSpokenLabel(
  PatientAppState s,
  String path, {
  int index = 0,
  int total = 1,
  String? title,
  DateTime? date,
}) {
  final r = s.strings.records;
  final kind = isVaultPdf(path) ? r.att_a11y_pdf : r.att_a11y_photo;
  final name = title?.trim() ?? '';
  final day = switch (date) { final d? => _spokenDate(d, s), _ => null };
  final owner = switch ((name.isEmpty, day)) {
    (false, final day?) => r.att_a11y_from_on(name, day),
    (false, null) => r.att_a11y_from(name),
    (true, final day?) => r.att_a11y_on(day),
    (true, null) => null,
  };
  return [kind, if (total > 1) r.att_a11y_of('${index + 1}', '$total'), if (owner != null) owner].join(', ');
}

/// "3 December 2026": the whole month name, which a screen reader says the
/// same way in both languages.
String _spokenDate(DateTime d, PatientAppState s) {
  final local = d.toLocal();
  final months = s.strings.settings.cal_months.split('|');
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

/// Full-screen viewer for encrypted vault attachments (records, prescriptions).
///
/// Decrypts through [vaultBlobProvider] (autoDispose — plaintext leaves memory
/// when the route closes) and renders in place: images in an
/// [InteractiveViewer], PDFs via pdfrx from the in-memory bytes. The decrypted
/// bytes NEVER touch disk — no temp files, no share/export — so the vault's
/// at-rest encryption holds for the whole preview path. Bytes are never logged.
class VaultFileViewer extends ConsumerStatefulWidget {
  const VaultFileViewer({required this.paths, super.key, this.index = 0, this.title, this.date});

  /// Every file in the set being viewed; the design pages a record's files in
  /// place rather than closing and reopening (`AttachmentViewer`).
  final List<String> paths;

  /// Where to start in [paths].
  final int index;

  /// The record the files belong to, shown on top and said with each file.
  final String? title;

  /// The record's date, said with each file so a screen reader can tell one
  /// record's photos from another's. Null when the files have no record date.
  final DateTime? date;

  /// Pushes the viewer as a full-screen route on one file.
  static Future<void> open(BuildContext context, {required String path, String? title, DateTime? date}) {
    return openAll(context, paths: [path], title: title, date: date);
  }

  /// Pushes the viewer on a whole set, starting at [index].
  static Future<void> openAll(
    BuildContext context, {
    required List<String> paths,
    int index = 0,
    String? title,
    DateTime? date,
  }) {
    if (paths.isEmpty) return Future<void>.value();
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'vault/file_viewer'),
        builder: (_) => VaultFileViewer(paths: paths, index: index, title: title, date: date),
      ),
    );
  }

  @override
  ConsumerState<VaultFileViewer> createState() => _VaultFileViewerState();
}

class _VaultFileViewerState extends ConsumerState<VaultFileViewer> {
  late int _i = widget.index.clamp(0, widget.paths.length - 1);

  String get path => widget.paths[_i];
  String? get title => widget.title;

  /// Wraps, like the design's `step`.
  void _step(int delta) {
    setState(() => _i = (_i + delta + widget.paths.length) % widget.paths.length);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final blob = ref.watch(vaultBlobProvider(path));
    final many = widget.paths.length > 1;
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        children: [
          // The stage is drawn first but read after the title and Close
          // above it: the sort keys give a screen reader the visual order —
          // title, Close, the file, previous, next, the strip.
          Positioned.fill(
            child: _ReadOrder(
              2,
              child: blob.when(
                loading: () => const Center(child: MarkSpinner(size: 44)),
                // The reason is not something to render over PHI — keep it generic.
                error: (_, __) => _CantOpen(s: s, path: path),
                data: (bytes) => bytes == null ? _CantOpen(s: s, path: path) : _content(context, bytes),
              ),
            ),
          ),
          PositionedDirectional(
            top: MediaQuery.paddingOf(context).top + 8,
            start: 12,
            child: _ReadOrder(
              1,
              child: RoundBtn(
                icon: LucideIcons.x,
                semanticLabel: s.strings.common.a11y_close,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          if (title case final titleValue? when title!.isNotEmpty)
            PositionedDirectional(
              top: MediaQuery.paddingOf(context).top + 10,
              start: 64,
              end: 64,
              child: _ReadOrder(
                0,
                child: Column(
                  children: [
                    RouteTitle(
                      child: Text(
                        titleValue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                    // Kind · size meta (design att-bar) — derived from the decrypted
                    // bytes; nothing else about the file is disclosed.
                    if (blob.value case final b?)
                      Text(
                        '${vaultFileKind(path, b) == VaultFileKind.pdf ? 'PDF' : s.strings.settings.add_photo} · ${_fmtSize(b.length)}'
                        '${many ? ' · ${_i + 1}/${widget.paths.length}' : ''}',
                        textAlign: TextAlign.center,
                        style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.white54, fontSize: FontSizes.meta),
                      ),
                  ],
                ),
              ),
            ),
          // `.att-nav` — 44px discs pinned to the stage's edges. Directional
          // insets so RTL puts "previous" on the right, as the design does.
          if (many) ...[
            PositionedDirectional(
              start: 10,
              top: 0,
              bottom: 0,
              // Chevrons, as `.att-nav` draws them — and they point toward the
              // edge they sit on, which RTL flips along with the position.
              child: Center(
                child: _ReadOrder(
                  3,
                  child: _NavDisc(
                    icon: backChevron(context),
                    label: s.strings.records.att_a11y_prev,
                    onTap: () => _step(-1),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              end: 10,
              top: 0,
              bottom: 0,
              child: Center(
                child: _ReadOrder(
                  4,
                  child: _NavDisc(
                    icon: forwardChevron(context),
                    label: s.strings.records.att_a11y_next,
                    onTap: () => _step(1),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              child: _ReadOrder(
                5,
                child: _ThumbStrip(
                  paths: widget.paths,
                  current: _i,
                  bottomInset: MediaQuery.paddingOf(context).bottom,
                  onPick: (n) => _step(n - _i),
                  title: title,
                  date: widget.date,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Uint8List bytes) {
    switch (vaultFileKind(path, bytes)) {
      case VaultFileKind.pdf:
        return PdfViewer.data(
          bytes,
          // Cache key only — the vault-relative path, never file content.
          sourceName: path,
          params: const PdfViewerParams(backgroundColor: AppColors.black),
        );
      case VaultFileKind.image:
        return InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Center(
            child: Image.memory(
              bytes,
              // The picture is the record; say what it is and whose, not nothing.
              semanticLabel: attachmentSpokenLabel(
                AppScope.of(context),
                path,
                index: _i,
                total: widget.paths.length,
                title: title,
                date: widget.date,
              ),
              fit: BoxFit.contain,
              width: double.infinity,
              // Decode for the screen, not for the sensor: a full camera frame
              // is ~48 MB decoded. Twice the screen's own pixel width leaves
              // detail to zoom into; a smaller image is never scaled up.
              cacheWidth:
                  vaultViewerCacheWidth(MediaQuery.sizeOf(context).width, MediaQuery.devicePixelRatioOf(context)),
            ),
          ),
        );
    }
  }
}

String _fmtSize(int b) =>
    b > 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).clamp(1, double.infinity).round()} KB';

/// In place of a file that cannot be shown, with the reason when it is that
/// the file is on another phone.
class _CantOpen extends ConsumerWidget {
  const _CantOpen({required this.s, required this.path});
  final PatientAppState s;
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standing = ref.watch(fileStandingProvider(path)).value;
    final away = standing == null || standing.isHere ? null : standing;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(away?.icon ?? LucideIcons.fileX, size: 40, color: AppColors.white38),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              away?.words(s) ?? s.strings.records.rec_preview_failed,
              textAlign: TextAlign.center,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.att-nav` — a 44px translucent disc over the stage.
///
/// A chevron says nothing to a screen reader, so the disc carries [label]
/// ("Next file"); its target is 48 around the drawn 44.
class _NavDisc extends StatelessWidget {
  const _NavDisc({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: MinTapTarget(
            child: Material(
              color: AppColors.scrimHeavy,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(icon, size: 24, color: AppColors.white),
                ),
              ),
            ),
          ),
        ),
      );
}

/// `.att-strip` — 54px chips, the current one ringed in white. Images preview
/// themselves; anything else shows its kind icon.
class _ThumbStrip extends StatelessWidget {
  const _ThumbStrip({
    required this.paths,
    required this.current,
    required this.onPick,
    required this.bottomInset,
    this.title,
    this.date,
  });

  final List<String> paths;
  final int current;
  final ValueChanged<int> onPick;
  final double bottomInset;
  final String? title;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsetsDirectional.fromSTEB(14, 12, 14, bottomInset + 18),
      child: Row(
        children: [
          ...paths.indexed.map((e) {
            final (n, p) = e;
            return Padding(
              padding: EdgeInsetsDirectional.only(end: n == paths.length - 1 ? 0 : 8),
              // "Photo attachment, 2 of 5, from Blood test, …", and which one
              // is on screen — the white ring is the only other sign.
              child: Semantics(
                button: true,
                selected: n == current,
                label: attachmentSpokenLabel(s, p, index: n, total: paths.length, title: title, date: date),
                onTap: () => onPick(n),
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => onPick(n),
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: AppColors.white12,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: n == current ? AppColors.white : Colors.transparent, width: 2),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: isVaultPdf(p)
                        ? const Icon(LucideIcons.fileText, size: 18, color: AppColors.white70)
                        : VaultImage(path: p, height: 54),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Puts [child] at [order] in a screen reader's reading order among the
/// viewer's layers, which are stacked in a different order than they are seen.
class _ReadOrder extends StatelessWidget {
  const _ReadOrder(this.order, {required this.child});
  final double order;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, sortKey: OrdinalSortKey(order), explicitChildNodes: true, child: child);
}
