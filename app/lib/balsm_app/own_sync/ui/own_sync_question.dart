import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../widgets/storage_sheet_parts.dart';

/// One answer of [askOwnSync].
typedef OwnSyncAnswer<T> = ({String id, String label, T value, BtnVariant variant});

/// Asks one question about sync. Null when the patient cancelled.
Future<T?> askOwnSync<T>(
  BuildContext context,
  PatientAppState s, {
  required String title,
  required String body,
  required List<OwnSyncAnswer<T>> answers,
  required String cancel,
  Map<T, String> hints = const {},
}) =>
    showAppSheet<T>(
      context,
      name: 'own_sync/question',
      textDirection: s.dir,
      accent: s.accent,
      builder: (context) => StorageSheetChrome(
        s: s,
        title: title,
        footer: Semantics(
          identifier: 'ownSync.cancel',
          container: true,
          child: PButton(
            cancel,
            block: true,
            variant: BtnVariant.ghost,
            accent: s.accent,
            ar: s.rtl,
            onTap: () => Navigator.pop(context),
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 14),
            child: Text(
              body,
              style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
            ),
          ),
          ...answers.map(
            (a) => Padding(
              padding: const EdgeInsetsDirectional.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    identifier: 'ownSync.answer.${a.id}',
                    container: true,
                    hint: hints[a.value],
                    child: PButton(
                      a.label,
                      large: true,
                      block: true,
                      variant: a.variant,
                      accent: s.accent,
                      ar: s.rtl,
                      onTap: () => Navigator.pop(context, a.value),
                    ),
                  ),
                  if (hints[a.value] case final hint?)
                    ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(top: 6),
                        child: Text(
                          hint,
                          textAlign: TextAlign.center,
                          style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
