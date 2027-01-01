import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:core/core.dart';
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:records/records.dart';
import 'package:self_report/self_report.dart';

import '../app_state.dart';
import '../flags.dart';
import '../kit.dart';
import '../maintenance/maintenance_guard.dart';
import '../vault/vault_blob.dart';
import 'family/family_kit.dart';
import 'metric_log.dart';
import 'quick_log_entry.dart';
import 'records_detail.dart';
import 'records_screen.dart';
import 'report_flow.dart';

/// Opens the quick-log sheet (quicklog.jsx `QuickLogSheet`) — what the "+"
/// action in the tab bar / nav rail resolves to. Search + grouped vitals /
/// wellbeing / per-symptom rows, plus the full check-in CTA.
void showQuickLog(BuildContext context, {String source = ProductSource.tabBar}) {
  if (maintenancePaused(context)) return;
  final s = AppScope.of(context);
  unawaited(
    showAppSheet<void>(
      context, name: 'quick_log',
      useRootNavigator: true,
      size: SheetSize.lg,
      // The sheet drags itself from its header: the route's own drag pops
      // past [PopScope] and would drop unsaved input without asking.
      enableDrag: false,
      textDirection: s.dir,
      builder: (sheetContext) => _QuickLogSheet(
        s: s,
        source: source,
        onFullCheckin: () {
          Navigator.pop(sheetContext);
          openCheckin(context);
        },
        onAddRecord: (type) {
          Navigator.pop(sheetContext);
          unawaited(showAddRecord(context, initialType: type));
        },
      ),
    ),
  );
}

/// Opens the one-metric form on a reading already logged in [checkIn], to
/// edit it (quicklog.jsx `QuickLogSheet` with `edit`): the same form as a new
/// quick log, prefilled with the stored values, time, note and [photoBytes].
/// [isPhotoElsewhere]: its photo is only on another phone, and the form says so.
/// [symptom] picks one symptom of the check-in to edit. Saving stores the
/// edit over the reading and resolves to the check-in as stored; closing
/// without saving resolves to null, and so does saving over one that was
/// deleted meanwhile, which is said. [onDelete] adds "Delete this entry",
/// which closes the form first.
Future<CheckIn?> showEditReading(
  BuildContext context, {
  required CheckIn checkIn,
  required CheckInMetric metric,
  SymptomId? symptom,
  Uint8List? photoBytes,
  bool isPhotoElsewhere = false,
  VoidCallback? onDelete,
}) {
  final s = AppScope.of(context);
  final edit = _QlEdit(
    checkIn: checkIn,
    metric: metric,
    symptom: symptom,
    onDelete: onDelete,
    initial: MetricLogCapture(
      note: checkIn.note,
      mood: checkIn.mood,
      painLevel: checkIn.painLevel,
      painSites: checkIn.painSites,
      symptoms: symptom == null ? checkIn.symptoms : {symptom},
      symptomDetails: checkIn.symptomDetails,
      vitals: checkIn.vitals,
      when: checkIn.recordedAt.toLocal(),
      photoBytes: photoBytes,
      isPhotoElsewhere: isPhotoElsewhere,
    ),
  );
  return showAppSheet<CheckIn>(
    context,
    name: 'quick_log/edit_reading',
    useRootNavigator: true,
    size: SheetSize.lg,
    enableDrag: false,
    textDirection: s.dir,
    builder: (_) => _QuickLogSheet(s: s, edit: edit),
  );
}

/// A logged reading opened in the form, and what it held when opened.
class _QlEdit {
  const _QlEdit({required this.checkIn, required this.metric, required this.initial, this.symptom, this.onDelete});
  final CheckIn checkIn;
  final CheckInMetric metric;
  final SymptomId? symptom;
  final MetricLogCapture initial;
  final VoidCallback? onDelete;
}

/// One-metric flows in the design's order (symptoms are their own rows).
enum _Metric { bp, glucose, o2, pulse, weight, mood, pain }

enum _QlKind { vital, wellbeing, symptom }

typedef _MetricStyle = ({IconData icon, Color color, Color bg, _QlKind kind});

const _metricStyles = <_Metric, _MetricStyle>{
  _Metric.bp: (icon: LucideIcons.activity, color: AppColors.hueViolet, bg: AppColors.hueViolet50, kind: _QlKind.vital),
  _Metric.glucose: (
    icon: LucideIcons.droplet,
    color: AppColors.hueMint600,
    bg: AppColors.hueMint50,
    kind: _QlKind.vital
  ),
  _Metric.o2: (icon: LucideIcons.wind, color: AppColors.hueAqua, bg: AppColors.hueAqua50, kind: _QlKind.vital),
  _Metric.pulse: (
    icon: LucideIcons.heartPulse,
    color: AppColors.hueViolet,
    bg: AppColors.hueViolet50,
    kind: _QlKind.vital
  ),
  _Metric.weight: (icon: LucideIcons.scale, color: AppColors.hueBlue, bg: AppColors.hueBlue50, kind: _QlKind.vital),
  _Metric.mood: (icon: LucideIcons.smile, color: AppColors.hueAqua, bg: AppColors.hueAqua50, kind: _QlKind.wellbeing),
  _Metric.pain: (
    icon: LucideIcons.zap,
    color: AppColors.danger,
    bg: AppColors.dangerBackground,
    kind: _QlKind.wellbeing
  ),
};

String _metricLabel(PatientAppState s, _Metric m) => switch (m) {
      _Metric.bp => s.strings.profile.m_bp,
      _Metric.glucose => s.strings.profile.m_glucose,
      _Metric.o2 => s.strings.profile.m_o2,
      _Metric.pulse => s.strings.profile.m_pulse,
      _Metric.mood => s.strings.profile.m_mood,
      _Metric.pain => s.strings.profile.m_pain,
      _Metric.weight => s.strings.profile.m_weight,
    };

CheckInMetric _catalogMetric(_Metric m) => switch (m) {
      _Metric.bp => CheckInMetric.bloodPressure,
      _Metric.glucose => CheckInMetric.glucose,
      _Metric.o2 => CheckInMetric.spo2,
      _Metric.pulse => CheckInMetric.heartRate,
      _Metric.mood => CheckInMetric.mood,
      _Metric.pain => CheckInMetric.pain,
      _Metric.weight => CheckInMetric.weight,
    };

class _QlItem {
  const _QlItem({
    required this.kind,
    required this.icon,
    required this.color,
    required this.bg,
    required this.label,
    this.metric,
    this.symptom,
  });
  final _QlKind kind;
  final IconData icon;
  final Color color;
  final Color bg;
  final String label;
  final _Metric? metric;
  final SymptomId? symptom;
}

class _QlGroup {
  _QlGroup({required this.kind, required this.items});
  final _QlKind kind;
  final List<_QlItem> items;
}

/// Consecutive items of the same kind collapse into one group — the list is
/// already in display order, so this is about what sits next to what.
List<_QlGroup> _groupItems(List<_QlItem> items) =>
    items.splitBetween((a, b) => a.kind != b.kind).map((run) => _QlGroup(kind: run.first.kind, items: run)).toList();

class _QuickLogSheet extends ConsumerStatefulWidget {
  const _QuickLogSheet({required this.s, this.source, this.onFullCheckin, this.onAddRecord, this.edit});
  final String? source;
  final PatientAppState s;
  final VoidCallback? onFullCheckin;
  final ValueChanged<RecordType>? onAddRecord;

  /// Set when the sheet opens straight on a logged reading to edit it.
  final _QlEdit? edit;
  @override
  ConsumerState<_QuickLogSheet> createState() => _QuickLogSheetState();
}

class _QuickLogSheetState extends ConsumerState<_QuickLogSheet> {
  late _Metric? active = _editMetric();
  late SymptomId? activeSymptom = widget.edit?.symptom;

  _Metric? _editMetric() {
    final e = widget.edit;
    if (e == null || e.symptom != null) return null;
    return _Metric.values.firstWhereOrNull((m) => _catalogMetric(m) == e.metric);
  }

  bool saving = false;

  /// The open flow's [quickLogEntryProvider] key: a new token per flow, so a
  /// flow opened again starts empty; null on the list. An edit opens straight
  /// on its flow.
  late Object? _entryKey = widget.edit == null ? null : Object();

  bool get _dirty => switch (_entryKey) {
        final flow? => ref.read(quickLogEntryProvider(flow)).dirty,
        null => false,
      };

  /// The header's Save: stores what the open flow holds, once it is complete.
  void _saveEntry() {
    final flow = _entryKey;
    if (flow == null) return;
    if (ref.read(quickLogEntryProvider(flow)).saveable case final capture?) unawaited(_save(capture));
  }

  /// Where the discard prompt leads once confirmed; null while it is hidden.
  _Leave? _confirm;

  /// How far the header has dragged the sheet down.
  double _dragDy = 0;
  bool _dragging = false;

  void _dragEnd(DragEndDetails d) {
    final dy = _dragDy;
    final fast = (d.primaryVelocity ?? 0) > 700;
    setState(() {
      _dragDy = 0;
      _dragging = false;
    });
    // quicklog.jsx: past 110px, or a flick past 30px, closes.
    if (dy > 110 || (fast && dy > 30)) _requestClose();
  }

  /// The last save's summary, shown in the "Saved" toast over the list.
  String? _toastValue;
  Timer? _toastTimer;
  late final TextEditingController searchCtrl;

  PatientAppState get s => widget.s;
  bool get ar => s.rtl;

  @override
  void initState() {
    super.initState();
    searchCtrl = TextEditingController()..addListener(_onSearch);
    if (widget.edit == null) _track(ProductEvent.quickLogOpened, {'source': widget.source});
  }

  // ── Product analytics (kinds of actions only — see ProductEvent) ──
  AnalyticsLogger get _analytics => ref.read(analyticsLoggerProvider);
  void _track(String event, [Map<String, Object?>? props]) => _analytics.logEvent(event, props: props);

  /// When the open entry was opened, for `duration_ms` on save.
  DateTime? _flowOpenedAt;

  /// The open entry's quick-log group, never which metric or symptom.
  String? get _category {
    if (activeSymptom != null) return ProductCategory.symptom;
    final m = active;
    if (m == null) return null;
    return _metricStyles[m]!.kind == _QlKind.wellbeing ? ProductCategory.wellbeing : ProductCategory.vital;
  }

  /// Reported once typing settles, so a search is one event, not one per key.
  Timer? _searchTimer;
  void _onSearch() {
    setState(() {});
    _searchTimer?.cancel();
    final q = searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return;
    _searchTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final rows = _allItems().where((it) => it.label.toLowerCase().contains(q)).length;
      _track(ProductEvent.quickLogSearched, {'result': rows == 0 ? 'empty' : 'hits', 'count': rows});
    });
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _toastTimer?.cancel();
    searchCtrl.dispose();
    super.dispose();
  }

  /// Persists the single metric as a check-in on-device, then returns to the
  /// list with a "Saved" toast, so the next reading is one tap away. PHI: the captured values are never logged.
  ///
  /// [currentProfileIdProvider] is a plain (non-async) read of whatever
  /// [activeProfileProvider] has resolved so far — on a cold session that
  /// FutureProvider may not have finished ensuring the self health profile
  /// yet, so a one-shot `ref.read` here could still be null even for a
  /// signed-in user, and the tap would silently do nothing. Await the
  /// provider's own future instead so the first save after launch waits for
  /// it rather than dropping the capture.
  Future<void> _save(MetricLogCapture capture) async {
    if (widget.edit case final edit?) return _saveEdit(edit, capture);
    if (saving) return;
    final savedCategory = _category;
    final openedAt = _flowOpenedAt;
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    setState(() => saving = true);
    final profileId = await ref.read(activeProfileProvider.future);
    if (profileId == null) {
      if (mounted) setState(() => saving = false);
      return;
    }
    if (!mounted) return;

    String? photoRecordId;
    if (capture.photoBytes case final photoBytes?) {
      photoRecordId = await persistPhotoRecord(
        ref,
        bytes: Uint8List.fromList(photoBytes),
        title: AppScope.of(context).strings.settings.add_photo,
      );
    }

    // A child's weight belongs in the growth log — the member Home's weight
    // tile and the growth chart read it from there, not from check-ins.
    // If the growth log refuses it, the reading still lands as a check-in.
    var growthKg = active == _Metric.weight && _forChild ? capture.vitals.weightKg : null;
    if (growthKg != null) {
      final grown = await ref.read(recordGrowthEntryUseCaseProvider)(
        measuredOn: capture.when ?? DateTime.now(),
        weightKg: growthKg,
        heightCm: null,
        now: DateTime.now(),
        profileId: profileId,
      );
      if (!mounted) return;
      if (grown.isFailure) growthKg = null;
    }

    final checkInId = CheckInId.uuid();
    if (growthKg == null || capture.note != null || photoRecordId != null) {
      await ref.read(saveCheckInUseCaseProvider).call(
            CheckIn(
              id: checkInId,
              healthProfileId: profileId,
              recordedAt: capture.when ?? DateTime.now(),
              mood: capture.mood,
              painLevel: capture.painLevel,
              painSites: capture.painSites,
              symptoms: capture.symptoms,
              symptomDetails: capture.symptomDetails,
              vitals: growthKg == null ? capture.vitals : Vitals.empty,
              note: capture.note,
              photoRecordId: photoRecordId,
            ),
          );
    }

    if (!mounted) return;
    setState(() {
      saving = false;
      _openList();
      _toastValue = capture.summary;
      _track(ProductEvent.quickLogSaved, {
        'category': savedCategory,
        if (openedAt != null) 'duration_ms': DateTime.now().difference(openedAt).inMilliseconds,
      });
    });
    _toastTimer?.cancel();
    _toastTimer = Timer(_toastFor, () {
      if (mounted) setState(() => _toastValue = null);
    });
  }

  /// Stores the edit over the reading, then closes with the stored check-in.
  /// A photo the patient replaced or removed leaves the vault only once the
  /// check-in no longer points at it. PHI: the captured values are never logged.
  Future<void> _saveEdit(_QlEdit edit, MetricLogCapture capture) async {
    if (saving) return;
    setState(() => saving = true);
    final original = edit.checkIn;
    // What the form gave before anything was touched: it shows some values
    // rounded, and those were not changed by it.
    final flow = _entryKey;
    final opened = flow == null ? null : ref.read(quickLogEntryProvider(flow)).initial;
    final oldPhoto = original.photoRecordId;
    var photo = oldPhoto;
    if (!identical(capture.photoBytes, edit.initial.photoBytes)) {
      photo = switch (capture.photoBytes) {
        final photoBytes? => await persistPhotoRecord(
            ref,
            bytes: Uint8List.fromList(photoBytes),
            title: s.strings.settings.add_photo,
          ),
        _ => null
      };
    }
    final stored = await ref.read(editCheckInReadingUseCaseProvider).call(
          original,
          edit.metric,
          capture == opened
              ? original
              : CheckIn(
                  id: original.id,
                  healthProfileId: original.healthProfileId,
                  recordedAt: capture.when == opened?.when ? original.recordedAt : capture.when ?? original.recordedAt,
                  mood: capture.mood,
                  painLevel: capture.painLevel,
                  painSites: capture.painSites,
                  symptoms: capture.symptoms,
                  symptomDetails: capture.symptomDetails,
                  vitals: capture.vitals == opened?.vitals ? original.vitals : capture.vitals,
                  note: capture.note == opened?.note ? original.note : capture.note,
                  photoRecordId: photo,
                ),
          symptom: edit.symptom,
        );
    // Of two photos the one that the stored check-in does not name goes; of
    // one that was deleted meanwhile, the one that was just added.
    final unused = stored == null ? photo : oldPhoto;
    if (unused != null && oldPhoto != photo) await _dropPhoto(unused);
    if (!mounted) return;
    if (stored == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.strings.common.deleted_meanwhile)));
    }
    Navigator.pop(context, stored);
  }

  Future<void> _dropPhoto(String recordId) async {
    final id = RecordDocumentId.fromString(recordId);
    final user = ref.read(currentUserIdProvider);
    final profile = ref.read(currentProfileIdProvider);
    if (id == null || user == null || profile == null) return;
    final photo = await ref.read(recordsDataSourceProvider).find(id, scope: profile);
    if (photo != null) await ref.read(deleteRecordDocumentUseCaseProvider)(photo, scope: user, profile: profile);
  }

  /// quicklog.jsx `qlToast` — 2.6s.
  static const _toastFor = Duration(milliseconds: 2600);

  /// Back to the list, forgetting the flow. Call inside `setState`.
  void _openList() {
    active = null;
    activeSymptom = null;
    // Unwatched, the flow's entry disposes, and the PHI in it with it.
    _entryKey = null;
    _confirm = null;
  }

  void _onChanged(MetricLogCapture capture, {required bool valid}) {
    if (_entryKey case final flow?) ref.read(quickLogEntryProvider(flow).notifier).report(capture, valid: valid);
  }

  /// An edit opens straight on its form, so stepping back out of it closes.
  void _requestBack() {
    if (widget.edit != null) return _requestClose();
    _dirty ? setState(() => _confirm = _Leave.back) : setState(_openList);
  }

  void _requestClose() => _dirty ? setState(() => _confirm = _Leave.close) : Navigator.pop(context);

  /// System back and Escape (quicklog.jsx): dismiss the prompt, else step
  /// back out of the flow, else close the sheet.
  void _onBlockedPop() {
    if (_confirm != null) {
      setState(() => _confirm = null);
    } else {
      _requestBack();
    }
  }

  void _discard() {
    final leave = _confirm;
    _track(ProductEvent.quickLogDiscarded, {
      'category': _category,
      'action': leave == _Leave.close ? 'close' : 'back',
    });
    setState(_openList);
    if (leave == _Leave.close) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final inFlow = active != null || activeSymptom != null;
    // Watching the flow's entry also keeps it alive while the flow is open.
    final valid = switch (_entryKey) {
      final flow? => ref.watch(quickLogEntryProvider(flow).select((e) => e.valid)),
      null => false,
    };
    final accent = s.accent.main;
    return PopScope(
      canPop: !inFlow && _confirm == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBlockedPop();
      },
      child: Padding(
        padding: EdgeInsetsDirectional.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: AnimatedContainer(
          duration: _dragging ? Duration.zero : Motion.base,
          curve: Motion.easeOut,
          transform: Matrix4.translationValues(0, _dragDy, 0),
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
          decoration: const BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
          ),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // Dragging the sheet down is a touch gesture only; a screen
                    // reader closes it with the Close button or Back.
                    excludeFromSemantics: true,
                    onVerticalDragStart: (_) => setState(() => _dragging = true),
                    onVerticalDragUpdate: (d) => setState(() => _dragDy = math.max(0, _dragDy + d.delta.dy)),
                    onVerticalDragEnd: _dragEnd,
                    onVerticalDragCancel: () => setState(() {
                      _dragDy = 0;
                      _dragging = false;
                    }),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 0),
                      child: Column(
                        children: [
                          const Padding(padding: EdgeInsetsDirectional.only(bottom: 10), child: SheetGrab()),
                          Container(
                            padding: const EdgeInsetsDirectional.only(bottom: 10),
                            decoration:
                                const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.ink100))),
                            child: Row(
                              children: [
                                if (inFlow && widget.edit == null) ...[
                                  RoundBtn(
                                    icon: backArrow(context),
                                    semanticLabel: s.strings.common.a11y_back,
                                    ghost: true,
                                    iconSize: 18,
                                    onTap: _requestBack,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Semantics(
                                    container: true,
                                    header: true,
                                    child: Text(
                                      _headerTitle(),
                                      style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                                if (inFlow)
                                  // quicklog.jsx: Save moves to the header — accent once
                                  // the entry is complete, greyed until then.
                                  RoundBtn(
                                    icon: LucideIcons.check,
                                    semanticLabel: s.strings.checkin.ql_save,
                                    bg: valid ? accent : AppColors.ink100,
                                    fg: valid ? AppColors.white : ContrastPalette.of(context).textHint,
                                    outlined: false,
                                    iconSize: 19,
                                    onTap: valid && !saving ? _saveEntry : null,
                                  )
                                else
                                  RoundBtn(
                                    icon: LucideIcons.x,
                                    semanticLabel: s.strings.common.a11y_close,
                                    ghost: true,
                                    iconSize: 18,
                                    onTap: () => Navigator.pop(context),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsetsDirectional.fromSTEB(20, 14, 20, sheetBottomInset(context)),
                      child: RiseIn(key: ValueKey('${active}_$activeSymptom'), child: _body()),
                    ),
                  ),
                ],
              ),
              // "Saved" with the reading.
              if (_toastValue case final toastValue? when !inFlow)
                PositionedDirectional(
                  start: 16,
                  end: 16,
                  bottom: sheetBottomInset(context, base: 24),
                  child: IgnorePointer(child: _SavedToast(s: s, value: toastValue)),
                ),
              if (_confirm != null)
                Positioned.fill(
                  // The sheet already stands on the keyboard; the prompt must not
                  // leave room for it again.
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: _DiscardPrompt(
                      s: s,
                      onDiscard: _discard,
                      onKeep: () => setState(() => _confirm = null),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _headerTitle() {
    final label = activeSymptom != null
        ? symptomLabel(s, activeSymptom!)
        : active != null
            ? _metricLabel(s, active!)
            : null;
    if (label == null) return s.strings.checkin.ql_title;
    return widget.edit == null ? label : s.strings.checkin.ql_edit_title(label);
  }

  Widget _body() {
    final onDelete = widget.edit?.onDelete;
    if (onDelete == null) return _flow();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _flow(),
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 4),
          child: PButton(
            s.strings.checkin.ql_delete_entry,
            icon: LucideIcons.trash2,
            variant: BtnVariant.ghost,
            block: true,
            color: AppColors.danger,
            accent: s.accent,
            ar: ar,
            onTap: () {
              Navigator.pop(context);
              onDelete();
            },
          ),
        ),
      ],
    );
  }

  Widget _flow() {
    final initial = widget.edit?.initial;
    if (activeSymptom != null) {
      return MetricLog(
        metric: CheckInMetric.symptoms,
        focusedSymptom: activeSymptom,
        s: s,
        host: MetricLogHost.standalone,
        subject: _subject,
        initial: initial,
        onChanged: _onChanged,
        onSave: _save,
        onCancel: _requestBack,
      );
    }
    if (active case final active?) {
      return MetricLog(
        metric: _catalogMetric(active),
        s: s,
        host: MetricLogHost.standalone,
        subject: _subject,
        initial: initial,
        onChanged: _onChanged,
        onSave: _save,
        onCancel: _requestBack,
      );
    }
    return _menu();
  }

  /// Gender of the active family member (null for you), for copy that
  /// describes them.
  Gender? get _subject {
    if (!s.flags.isOn(AppFlags.motherChild)) return null;
    final m = ref.read(activeFamilyMemberProvider);
    return m == null ? null : genderForSex(m.sex);
  }

  /// The active profile is a family member under 18 (`FamilyMember.isChildOn`,
  /// mother-child.jsx `mcIsChild`). Null-safe: you, or no Mother & Child.
  bool get _forChild {
    if (!s.flags.isOn(AppFlags.motherChild)) return false;
    return ref.read(activeFamilyMemberProvider)?.isChildOn(DateTime.now()) ?? false;
  }

  /// quicklog.jsx `FLAT_ITEMS`: a child's list drops blood pressure and
  /// glucose; every other reading and every symptom stays.
  static const Set<_Metric> _adultOnly = {_Metric.bp, _Metric.glucose};

  List<_QlItem> _allItems() {
    final child = _forChild;
    final metrics = _Metric.values.where((m) => !(child && _adultOnly.contains(m))).map((m) {
      final style = _metricStyles[m]!;
      return _QlItem(
        kind: style.kind,
        icon: style.icon,
        color: style.color,
        bg: style.bg,
        label: _metricLabel(s, m),
        metric: m,
      );
    });
    // A–Z by the label the patient reads, so the order follows the language.
    final symptoms = [...symptomIcons]
      ..sort((a, b) => symptomLabel(s, a.$1).toLowerCase().compareTo(symptomLabel(s, b.$1).toLowerCase()));
    return [
      ...metrics,
      ...symptoms.map(
        (e) => _QlItem(
          kind: _QlKind.symptom,
          icon: e.$2,
          color: AppColors.warningInk,
          bg: AppColors.warningBackground,
          label: symptomLabel(s, e.$1),
          symptom: e.$1,
        ),
      ),
    ];
  }

  Widget _menu() {
    final q = searchCtrl.text.trim().toLowerCase();
    final items = _allItems();
    final filtered = q.isEmpty ? items : items.where((it) => it.label.toLowerCase().contains(q)).toList();
    // The full check-in promises BP and glucose, which a child's log has no
    // place for (quicklog.jsx hides it for any member: `showCTA = !member`).
    final showCta = !_forChild && (q.isEmpty || s.strings.checkin.full_checkin.toLowerCase().contains(q));
    final records =
        RecordType.values.where((type) => q.isEmpty || recordTypeLabelOne(s, type).toLowerCase().contains(q)).toList();
    final empty = filtered.isEmpty && records.isEmpty;

    final member = s.flags.isOn(AppFlags.motherChild) ? ref.watch(activeFamilyMemberProvider) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (member != null) MemberLogBanner(s: s, member: member),
        _searchField(),
        if (showCta) ...[
          _fullCheckinCta(),
          if (filtered.isNotEmpty) _LabelledRule(s.strings.checkin.quick_log_or(s.gender), top: 0, bottom: 10),
        ],
        if (empty)
          _noResults()
        else ...[
          // quicklog.jsx: documents are their own group, right after Vitals —
          // or last, when a search leaves no vitals.
          ..._groupItems(filtered).expand(
            (g) => [
              _QlGroupCard(s: s, group: g, onOpen: _openItem),
              if (g.kind == _QlKind.vital && records.isNotEmpty) _documentsGroup(records),
            ],
          ),
          if (records.isNotEmpty && !filtered.any((it) => it.kind == _QlKind.vital)) _documentsGroup(records),
        ],
      ],
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        label: s.strings.checkin.ql_search,
        child: TextField(
          controller: searchCtrl,
          style: Typo.body(ar: ar).copyWith(color: AppColors.textPrimary, fontSize: FontSizes.subhead),
          decoration: InputDecoration(
            hintStyle:
                Typo.body(ar: ar).copyWith(color: ContrastPalette.of(context).textHint, fontSize: FontSizes.subhead),
            filled: true,
            fillColor: AppColors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            prefixIcon: Icon(LucideIcons.search, size: 16, color: ContrastPalette.of(context).textHint),
            prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 44),
            suffixIcon: searchCtrl.text.isEmpty
                ? null
                : IconButton(
                    icon: Icon(LucideIcons.x, size: 15, color: ContrastPalette.of(context).textHint),
                    tooltip: s.strings.care.map_clear,
                    onPressed: searchCtrl.clear,
                  ),
            border: _searchBorder(ContrastPalette.of(context).border),
            enabledBorder: _searchBorder(ContrastPalette.of(context).border),
            focusedBorder: _searchBorder(s.accent.main),
          ).withUnspokenHint(s.strings.checkin.ql_search),
        ),
      ),
    );
  }

  OutlineInputBorder _searchBorder(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: c, width: 1.5),
      );

  Widget _fullCheckinCta() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        button: true,
        child: Pressable(
          onTap: () {
            _track(ProductEvent.quickLogFullCheckInTapped);
            widget.onFullCheckin?.call();
          },
          scale: 0.985,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [s.accent.main, s.accent.d],
              ),
              borderRadius: BorderRadius.circular(AppRadii.lg),
              boxShadow: s.accent.boxShadow,
            ),
            child: Stack(
              children: [
                PositionedDirectional(
                  top: -14,
                  end: ar ? null : -12,
                  start: ar ? -12 : null,
                  child: Transform.rotate(
                    angle: 12 * math.pi / 180,
                    child: Icon(LucideIcons.sparkle, size: 64, color: AppColors.white.withValues(alpha: 0.14)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                  child: Row(
                    children: [
                      const IconSquare(
                        LucideIcons.clipboardList,
                        bg: AppColors.white20,
                        fg: AppColors.white,
                        size: 46,
                        iconSize: 23,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.strings.checkin.full_checkin,
                              style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.white),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              s.strings.checkin.ql_full_sub,
                              // The "·" separators are read aloud as "dot".
                              semanticsLabel: s.strings.checkin.a11y_ql_full_sub,
                              style: Typo.bodySm(ar: ar).copyWith(color: AppColors.white85),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(color: AppColors.white20, shape: BoxShape.circle),
                        child: Chevron(rtl: ar, size: 16, color: AppColors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _noResults() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
        child: Column(
          children: [
            Icon(LucideIcons.searchX, size: 26, color: ContrastPalette.of(context).textHint),
            const SizedBox(height: 8),
            Text(
              s.strings.checkin.ql_no_results,
              style: Typo.bodySm(ar: ar)
                  .copyWith(fontWeight: FontWeight.w600, color: ContrastPalette.of(context).textHint),
            ),
          ],
        ),
      );

  /// "Add a document" — lab, scan and report shortcuts as a group of their own.
  Widget _documentsGroup(List<RecordType> types) => Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _GroupLabel(s.strings.checkin.ql_add_document(s.gender)),
            _recordRow(types),
          ],
        ),
      );

  /// Opens [item]'s flow, with a fresh entry.
  void _openItem(_QlItem item) {
    setState(() {
      if (item.symptom != null) {
        activeSymptom = item.symptom;
      } else {
        active = item.metric;
      }
      _entryKey = Object();
      _flowOpenedAt = DateTime.now();
    });
    _track(ProductEvent.quickLogItemOpened, {'category': _category});
  }

  Widget _recordRow(List<RecordType> types) {
    // Two across at large text: four in a row leave a label a few letters.
    if (BalsmWindow.isLargeText(context)) {
      return LayoutBuilder(
        builder: (context, c) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: types.map((t) => SizedBox(width: (c.maxWidth - 8) / 2, child: _recordShortcut(t))).toList(),
        ),
      );
    }
    return Row(
      children: types.indexed.expand((e) {
        final tile = Expanded(child: _recordShortcut(e.$2));
        if (e.$1 == 0) return [tile];
        return [const SizedBox(width: 8), tile];
      }).toList(),
    );
  }

  /// Straight into the add-record sheet with the type already chosen.
  Widget _recordShortcut(RecordType type) {
    final style = recordTypeStyle(type);
    return Semantics(
      button: true,
      child: PressHighlight(
        onTap: () {
          _track(ProductEvent.quickLogDocumentTapped, {'type': type.name});
          widget.onAddRecord?.call(type);
        },
        radius: AppRadii.lg,
        color: AppColors.white,
        border: Border.all(color: ContrastPalette.of(context).border, width: ContrastPalette.of(context).outline(1.5)),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            children: [
              IconSquare(style.icon, bg: style.bg, fg: style.fg, size: 36, iconSize: 18),
              const SizedBox(height: 6),
              Text(
                recordTypeLabelOne(s, type),
                textAlign: TextAlign.center,
                style: Typo.bodySm(ar: ar).copyWith(
                  fontWeight: FontWeight.w600,
                  color: ContrastPalette.of(context).textSecondary,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Leave { back, close }

/// quicklog.jsx toast — dark, over the list after a save: a mint tick,
/// "Saved" and the reading. Status only; nothing in it is tappable.
/// quicklog.jsx `member` banner: whose profile a quick log lands in while a
/// family member is the active one, and how to log for yourself instead.
/// Shared with the full check-in (report_flow.dart).
class MemberLogBanner extends StatelessWidget {
  const MemberLogBanner({required this.s, required this.member, super.key});
  final PatientAppState s;
  final FamilyMember member;

  @override
  Widget build(BuildContext context) {
    final c = s.strings.checkin;
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 14),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: s.accent.bg, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Row(
        children: [
          MemberAvatar(member),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: c.ql_logging_for(s.gender)),
                      TextSpan(text: member.shortName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textPrimary),
                ),
                Text(
                  c.ql_self_hint(s.gender),
                  style: Typo.metaOf(context, ar: s.rtl).copyWith(fontSize: FontSizes.meta),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SavedToast extends StatelessWidget {
  const _SavedToast({required this.s, required this.value});
  final PatientAppState s;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ar = s.rtl;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: AppColors.wordmark,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        elevation: 8,
        shadowColor: AppColors.shadowStrong,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.hueMint, shape: BoxShape.circle),
                child: const Icon(LucideIcons.check, size: 16, color: AppColors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.strings.checkin.ql_saved,
                      style: Typo.bodySm(ar: ar).copyWith(fontWeight: FontWeight.w700, color: AppColors.white),
                    ),
                    if (value.isNotEmpty)
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Typo.meta(ar: ar).copyWith(color: AppColors.white.withValues(alpha: 0.85)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// quicklog.jsx discard prompt — slides over the sheet when leaving a flow
/// with unsaved input. Tapping the dimmed sheet keeps editing.
class _DiscardPrompt extends StatelessWidget {
  const _DiscardPrompt({required this.s, required this.onDiscard, required this.onKeep});
  final PatientAppState s;
  final VoidCallback onDiscard;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final ar = s.rtl;
    final c = s.strings.checkin;
    return GestureDetector(
      onTap: onKeep,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.scrim,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
        alignment: AlignmentDirectional.bottomCenter,
        child: GestureDetector(
          onTap: () {},
          child: Container(
            width: double.infinity,
            padding: EdgeInsetsDirectional.fromSTEB(20, 22, 20, sheetBottomInset(context, base: 32)),
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
              boxShadow: AppShadows.md,
            ),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: c.ql_discard_title,
              // Scrolls when the sheet is short (keyboard up, small phone), so
              // both answers can be reached.
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(c.ql_discard_title, style: Typo.subhead(ar: ar).copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(
                      c.ql_discard_body,
                      style:
                          Typo.bodySm(ar: ar).copyWith(color: ContrastPalette.of(context).textSecondary, height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    PButton(
                      c.ql_discard,
                      variant: BtnVariant.danger,
                      large: true,
                      block: true,
                      accent: s.accent,
                      ar: ar,
                      onTap: onDiscard,
                    ),
                    const SizedBox(height: 10),
                    PButton(
                      c.ql_keep_editing,
                      variant: BtnVariant.secondary,
                      large: true,
                      block: true,
                      accent: s.accent,
                      ar: ar,
                      onTap: onKeep,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `text-transform: uppercase` on the group header (quicklog.jsx). Applied
/// here, not baked into the bundle: `symptoms` is shared with rows and chips
/// that must stay sentence case.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final ar = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 12, 8),
      child: Semantics(
        header: true,
        // Read in sentence case: an all-caps word can be spelt out letter by letter.
        label: label,
        excludeSemantics: true,
        child: Text(
          label.toUpperCase(),
          style: Typo.eyebrow(ContrastPalette.of(context).textHint, ar: ar).copyWith(letterSpacing: ar ? 0 : 0.88),
        ),
      ),
    );
  }
}

/// A hairline with a caption sitting in the gap.
class _LabelledRule extends StatelessWidget {
  const _LabelledRule(this.label, {required this.top, required this.bottom});
  final String label;
  final double top;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final ar = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: Row(
        children: [
          const Expanded(child: Divider(height: 1, color: AppColors.ink100)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              softWrap: false,
              style: Typo.meta(ar: ar).copyWith(
                fontSize: FontSizes.meta,
                fontWeight: FontWeight.w600,
                color: ContrastPalette.of(context).textHint,
              ),
            ),
          ),
          const Expanded(child: Divider(height: 1, color: AppColors.ink100)),
        ],
      ),
    );
  }
}

/// One group of the quick-log list — Vitals, Wellbeing or Symptoms — as a card
/// of rows.
class _QlGroupCard extends StatelessWidget {
  const _QlGroupCard({required this.s, required this.group, required this.onOpen});
  final PatientAppState s;
  final _QlGroup group;
  final ValueChanged<_QlItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final label = switch (group.kind) {
      _QlKind.vital => s.strings.checkin.ql_vitals,
      _QlKind.wellbeing => s.strings.checkin.ql_wellbeing,
      _QlKind.symptom => s.strings.checkin.symptoms,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _GroupLabel(label),
          PCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: group.items.indexed
                  .map(
                    (e) => _QlItemRow(
                      s: s,
                      item: e.$2,
                      last: e.$1 == group.items.length - 1,
                      onTap: () => onOpen(e.$2),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _QlItemRow extends StatelessWidget {
  const _QlItemRow({required this.s, required this.item, required this.last, required this.onTap});
  final PatientAppState s;
  final _QlItem item;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ar = s.rtl;
    return Semantics(
      button: true,
      child: PressHighlight(
        onTap: onTap,
        radius: last ? AppRadii.lg : 0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            border: last ? null : const Border(bottom: BorderSide(color: AppColors.ink50)),
          ),
          child: Row(
            children: [
              IconSquare(item.icon, bg: item.bg, fg: item.color, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  item.label,
                  style: Typo.body(ar: ar).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ),
              Chevron(rtl: ar),
            ],
          ),
        ),
      ),
    );
  }
}
