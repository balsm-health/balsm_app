import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/aggregates/record_document.dart';
import '../../domain/value_objects/ids.dart';
import '../../infrastructure/drift/records_data_source.dart';
import '../ports/records_data_source.dart';

/// Edits a record's own metadata in place: its `title`, `type`, the date and
/// time it was `takenAt`, and — when given — its `tags`.
///
/// Everything else — the attached file, source, result note and when
/// the entry was first created — is kept from the stored row, so an edit can
/// never orphan or swap the encrypted blob. When someone other than the
/// patient added, edited or shared the record, the edit is appended to its
/// [RecordDocument.history] as the patient's own. A blank title is a
/// [ValidationFailure]; a record that is gone (or filed under another
/// profile) is a [NotFoundFailure]; a storage error is a [StorageFailure].
class UpdateRecordDocumentUseCase {
  const UpdateRecordDocumentUseCase(this._records, {DateTime Function() clock = DateTime.now}) : _clock = clock;

  final RecordsDataSource _records;
  final DateTime Function() _clock;

  /// [profile] is the person the record is filed under (null = the active
  /// profile, which is whose records the caller is showing). [since] is the
  /// record as the form opened on it: what was not changed there is left as
  /// it is stored now, for it may have come from another phone meanwhile.
  Future<AppResult<RecordDocument>> call(
    RecordDocumentId id, {
    required String title,
    required RecordType type,
    required DateTime takenAt,
    List<String>? tags,
    HealthProfileId? profile,
    RecordDocument? since,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return AppResult.failure(const ValidationFailure('record title is empty'));
    try {
      final existing = await _records.find(id, scope: profile);
      if (existing == null) return AppResult.failure(const NotFoundFailure('record'));
      final from = since ?? existing;
      final given = tags?.map((t) => t.trim()).where((t) => t.isNotEmpty).toSet();
      final edited = existing.copyWith(
        title: editedSince(trimmed, since: from.title, stored: existing.title),
        type: editedSince(type, since: from.type, stored: existing.type),
        takenAt: takenAt.isAtSameMomentAs(from.takenAt) ? existing.takenAt : takenAt,
        tags: given == null || setEquals(given, from.tags.toSet()) ? null : List.unmodifiable(given),
        history: existing.history.stampSelfEdit(_clock()),
      );
      await _records.put(id, edited, scope: profile);
      return AppResult.success(edited);
    } on StorageException catch (e) {
      return AppResult.failure(StorageFailure(e.message));
    }
  }
}

final updateRecordDocumentUseCaseProvider = Provider<UpdateRecordDocumentUseCase>(
  (ref) => UpdateRecordDocumentUseCase(ref.watch(recordsDataSourceProvider)),
);
