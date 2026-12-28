import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../own_sync_controller.dart';
import 'own_sync_question.dart';
import 'own_sync_words.dart';

/// Does [body]. When that would lose files that only [cloud] can still give
/// ([OwnSyncOnlyThereException]), says how many and does it only when the
/// patient accepts that. False when they did not.
///
/// [isCopyKept]: the copy stays in the cloud, and only this phone cannot use
/// it any more. [canGetFirst]: "Sync now" may still bring them.
Future<bool> askingAboutFiles(
  BuildContext context,
  PatientAppState s,
  StorageTarget cloud,
  Future<void> Function({required bool losesFiles}) body, {
  bool isCopyKept = false,
  bool canGetFirst = false,
}) async {
  try {
    await body(losesFiles: false);
    return true;
  } on OwnSyncOnlyThereException catch (e) {
    if (!context.mounted) return false;
    final t = s.strings.own_sync;
    final name = s.cloudName(cloud);
    final goesOn = await askOwnSync<bool>(
      context,
      s,
      title: t.lo_title,
      body: [
        if (e.files > 0) t.lo_files(e.files, name),
        if (!e.isAllRead) t.lo_unread(name),
        if (isCopyKept) t.lo_kept(name) else t.lo_lost,
        if (canGetFirst) t.lo_first,
      ].join(' '),
      answers: [(id: 'lose', label: t.lo_go, value: true, variant: BtnVariant.danger)],
      cancel: t.cl_cancel,
    );
    if (goesOn != true) return false;
    await body(losesFiles: true);
    return true;
  }
}
