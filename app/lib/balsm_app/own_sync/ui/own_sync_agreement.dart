import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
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

/// The adults who are left out until they agree, each with a way to say so.
class OwnSyncLeftOut extends ConsumerWidget {
  const OwnSyncLeftOut({required this.s, super.key, this.picked = const []});
  final PatientAppState s;

  /// Whom the screen is about; nobody means everyone.
  final List<OwnSyncPerson> picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final isOn = ref.watch(ownSyncProvider.select((v) => v.isOn));
    final left = isOn
        ? (picked.isEmpty ? ref.watch(ownSyncPeopleProvider) : picked).where((p) => p.needsAgreement)
        : const <OwnSyncPerson>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: left
          .map(
            (p) => Padding(
              padding: const EdgeInsetsDirectional.only(top: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.ad_left_out(p.name),
                    style: Typo.meta(ar: s.rtl).copyWith(color: AppColors.textSecondary, height: 1.45),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    identifier: 'ownSync.agree.${p.profile}',
                    container: true,
                    button: true,
                    label: t.ad_ask_a11y(p.name),
                    onTap: () => askAgreement(context, ref, s, p),
                    excludeSemantics: true,
                    child: IntrinsicWidth(
                      child: PButton(
                        t.ad_ask,
                        variant: BtnVariant.secondary,
                        accent: s.accent,
                        ar: s.rtl,
                        onTap: () => askAgreement(context, ref, s, p),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
