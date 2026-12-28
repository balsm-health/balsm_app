import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../kit.dart';
import '../../widgets/storage_sheet_parts.dart';
import '../own_sync_controller.dart';
import 'own_sync_people.dart';
import 'own_sync_question.dart';

/// Asks once whether [person], an adult, agrees to syncing, and records it.
/// With [follows] they follow "All profiles" from then on.
Future<bool> askAgreement(
  BuildContext context,
  WidgetRef ref,
  PatientAppState s,
  OwnSyncPerson person, {
  bool follows = true,
}) async {
  final t = s.strings.own_sync;
  final controller = ref.read(ownSyncProvider.notifier);
  final agrees = await askOwnSync<bool>(
    context,
    s,
    title: t.ad_title(person.name),
    body: t.ad_body(person.name),
    answers: [(id: 'agree', label: t.ad_yes, value: true, variant: BtnVariant.primary)],
    cancel: t.ad_no,
  );
  if (agrees ?? false) await controller.agreeFor(person.profile, follows: follows);
  return agrees ?? false;
}

/// How many adults are left out until they agree, in one row. It opens the
/// list of them, or asks about the only one.
class OwnSyncLeftOut extends ConsumerWidget {
  const OwnSyncLeftOut({required this.s, super.key, this.picked = const []});
  final PatientAppState s;

  /// Whom the screen is about; nobody means everyone.
  final List<OwnSyncPerson> picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    if (!ref.watch(ownSyncProvider.select((v) => v.isOn))) return const SizedBox.shrink();
    final left = (picked.isEmpty ? ref.watch(ownSyncPeopleProvider) : picked).where((p) => p.needsAgreement).toList();
    return switch (left) {
      [] => const SizedBox.shrink(),
      [final only] => _PersonRow(
          s: s,
          id: 'ownSync.leftOut',
          text: t.ad_left_out(only.name),
          isBox: true,
          onTap: () => askAgreement(context, ref, s, only),
        ),
      _ => _PersonRow(
          s: s,
          id: 'ownSync.leftOut',
          text: t.ad_left_out_n(left.length),
          isBox: true,
          onTap: () => showAppSheet<void>(
            context,
            name: 'own_sync/agreement',
            textDirection: s.dir,
            accent: s.accent,
            builder: (_) => _PeopleSheet(s: s, profiles: left.cloudIds),
          ),
        ),
    };
  }
}

class _PeopleSheet extends ConsumerWidget {
  const _PeopleSheet({required this.s, required this.profiles});
  final PatientAppState s;

  /// Who was waited for when it was opened, by their id in the cloud.
  final Set<String> profiles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final left = ref.watch(ownSyncPeopleProvider).where((p) => p.needsAgreement && profiles.contains(p.cloudId));
    return StorageSheetChrome(
      s: s,
      icon: LucideIcons.users,
      title: t.ad_people,
      footer: Semantics(
        identifier: 'ownSync.leftOut.done',
        container: true,
        child: PButton(
          t.done,
          large: true,
          block: true,
          accent: s.accent,
          ar: s.rtl,
          onTap: () => Navigator.pop(context),
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
          child: Text(
            left.isEmpty ? t.ad_people_none : t.ad_people_body,
            style: Typo.bodySm(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.5),
          ),
        ),
        ...left.map(
          (p) => _PersonRow(
            s: s,
            id: 'ownSync.agree.${p.profile}',
            text: p.name,
            label: t.ad_ask_a11y(p.name),
            onTap: () => askAgreement(context, ref, s, p),
          ),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.s,
    required this.id,
    required this.text,
    required this.onTap,
    this.label,
    this.isBox = false,
  });
  final PatientAppState s;
  final String id;
  final String text;
  final VoidCallback onTap;

  /// What is spoken, when [text] alone does not say what a tap does.
  final String? label;
  final bool isBox;

  @override
  Widget build(BuildContext context) => Semantics(
        identifier: id,
        container: true,
        button: true,
        label: label ?? text,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          color: isBox ? AppColors.ink50 : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.md),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: BalsmWindow.touchTarget),
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      style: Typo.bodySm(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Chevron(),
                ],
              ),
            ),
          ),
        ),
      );
}
