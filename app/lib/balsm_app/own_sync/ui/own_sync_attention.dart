import 'dart:async';

import 'package:core/own_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../storage_target.dart';
import '../own_sync_controller.dart';
import 'own_sync_attention_card.dart';
import 'own_sync_now.dart';
import 'own_sync_only_there.dart';
import 'own_sync_people.dart';
import 'own_sync_review_card.dart';
import 'own_sync_setup_sheet.dart';
import 'own_sync_unlock_sheet.dart';
import 'own_sync_words.dart';

/// Everything about sync that waits for the patient, each with its answers:
/// the password, a copy that is gone or cannot be found, two accounts that became one, "Were
/// these deleted on purpose?", "Same person?" and "Changed on two phones".
/// Empty when nothing waits.
class OwnSyncAttention extends ConsumerWidget {
  const OwnSyncAttention({required this.s, super.key});
  final PatientAppState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(ownSyncProvider);
    final t = s.strings.own_sync;
    if (!sync.isAllowed) return const SizedBox.shrink();
    final controller = ref.read(ownSyncProvider.notifier);
    final people = ref.watch(ownSyncPeopleProvider);
    Future<void> syncNow() async => context.mounted ? await syncNowAsking(context, ref, s) : null;
    final stopped = sync.clouds.keys.map((c) => (cloud: c, state: sync.clouds[c]!.result?.state)).toList();
    Iterable<StorageTarget> having(OwnSyncState state) => stopped.where((c) => c.state == state).map((c) => c.cloud);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...having(OwnSyncState.needsPassword).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'password',
            title: t.at_open_title,
            answers: [(id: 'open', label: t.at_open, onTap: () => showOwnSyncUnlock(context, s, cloud))],
          ),
        ),
        ...having(OwnSyncState.signedOut).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'signedOut',
            title: t.st_signed_out(s.cloudName(cloud)),
            body: cloud == StorageTarget.icloud ? t.er_icloud_out : null,
            answers: [
              (
                id: 'connect',
                label: cloud == StorageTarget.icloud ? t.er_retry : t.ed_connect,
                onTap: () async => await controller.connect(cloud) ? await syncNow() : null,
              ),
            ],
          ),
        ),
        ...having(OwnSyncState.notAnswering).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'notAnswering',
            title: t.st_not_answering(s.cloudName(cloud)),
            body: s.cloudError(const SyncNotAnsweringException(), cloud),
            answers: [(id: 'retry', label: t.er_retry, onTap: syncNow)],
          ),
        ),
        if (having(OwnSyncState.phoneFull).isNotEmpty)
          OwnSyncAttentionCard(
            s: s,
            id: 'phoneFull',
            title: t.at_full_title,
            body: t.at_full_body,
            answers: [(id: 'retry', label: t.er_retry, onTap: syncNow)],
          ),
        ...having(OwnSyncState.otherAccount).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'otherAccount',
            title: t.st_other_account(s.cloudName(cloud)),
            body: cloud == StorageTarget.icloud ? t.at_other_icloud : t.at_other_body(s.cloudName(cloud)),
            answers: [
              (
                id: 'choose',
                label: cloud == StorageTarget.icloud ? t.er_retry : t.at_other_btn,
                onTap: () async => await controller.connect(cloud, otherAccount: true) ? await syncNow() : null,
              ),
            ],
          ),
        ),
        ...having(OwnSyncState.notFoundHere).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'notFound',
            title: t.st_not_found(s.cloudName(cloud)),
            body: t.at_not_found_body,
            answers: [
              (
                id: 'choose',
                label: cloud == StorageTarget.icloud ? t.er_retry : t.at_other_btn,
                onTap: () async => await controller.connect(cloud, otherAccount: true) ? await syncNow() : null,
              ),
              (
                id: 'again',
                label: t.at_gone_btn,
                onTap: () => startOwnSyncAgain(context, ref, s, cloud, isNewKey: false)
              ),
              (id: 'stop', label: t.at_gone_stop, onTap: () => _stop(context, controller, cloud)),
            ],
          ),
        ),
        ...having(OwnSyncState.copyGone).map(
          (cloud) => OwnSyncAttentionCard(
            s: s,
            cloud: cloud,
            id: 'gone',
            title: t.at_gone_title,
            body: t.at_gone_body(s.cloudName(cloud)),
            answers: [
              (
                id: 'again',
                label: t.at_gone_btn,
                onTap: () => startOwnSyncAgain(context, ref, s, cloud, isNewKey: false)
              ),
              (id: 'stop', label: t.at_gone_stop, onTap: () => _stop(context, controller, cloud)),
            ],
          ),
        ),
        ...sync.leftBehind.map(
          (copy) => OwnSyncAttentionCard(
            s: s,
            cloud: copy.cloud,
            id: 'left.${copy.setId}',
            title: t.at_left_title(s.cloudName(copy.cloud)),
            body: sync.mayDelete.contains(copy.setId) ? t.at_left_body : t.at_left_first,
            answers: [
              if (!sync.mayDelete.contains(copy.setId) && !sync.clouds.containsKey(copy.cloud))
                (id: 'look', label: t.at_left_look, onTap: () => showOwnSyncSetUp(context, s, copy.cloud)),
              (id: 'keep', label: t.ac_rm_keep, onTap: () => controller.answerLeftBehind(copy, deletes: false)),
              if (sync.mayDelete.contains(copy.setId))
                (id: 'delete', label: t.at_left_delete, onTap: () => controller.answerLeftBehind(copy, deletes: true)),
            ],
          ),
        ),
        if (having(OwnSyncState.pausedAccount).isNotEmpty)
          OwnSyncAttentionCard(
            s: s,
            id: 'account',
            title: t.at_account_title,
            body: t.at_account_body,
            answers: [(id: 'carryOn', label: t.at_account_btn, onTap: controller.carryOn)],
          ),
        ...sync.paused.map(
          (p) => OwnSyncAttentionCard(
            s: s,
            id: 'paused.${p.kind}.${p.profile}',
            title: t.at_paused_title,
            body: t.at_paused_body(p.missing, _kindName(p.kind), people.called(s, p.profile) ?? t.all_profiles),
            answers: [
              (id: 'bringBack', label: t.at_paused_no, onTap: () => controller.answerPaused(p, onPurpose: false)),
              (id: 'delete', label: t.at_paused_yes, onTap: () => controller.answerPaused(p, onPurpose: true)),
            ],
          ),
        ),
        ...sync.unknownProfiles.map((p) => _SamePerson(s: s, unknown: p, people: people)),
        ...[false, true].map((newer) => _SetAside(s: s, needsNewerApp: newer)),
        ...sync.reviews.map((r) => OwnSyncReviewCard(key: ValueKey((r.key, r.kind)), s: s, review: r)),
      ],
    );
  }

  Future<void> _stop(BuildContext context, OwnSyncController controller, StorageTarget cloud) => askingAboutFiles(
        context,
        s,
        cloud,
        ({required losesFiles}) => controller.stopHere(cloud, losesFiles: losesFiles),
        isCopyKept: true,
      );

  String _kindName(String kind) => s.syncKindName(kind);
}

/// What arrived and is not in the app: this phone could not store it, or only
/// a newer Balsm knows what it is. Named as far as that is known.
class _SetAside extends ConsumerWidget {
  const _SetAside({required this.s, required this.needsNewerApp});
  final PatientAppState s;
  final bool needsNewerApp;

  /// More than these are counted.
  static const _named = 5;

  /// Where an item says what it is called.
  static const _names = ['title', 'name', 'clinician'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = s.strings.own_sync;
    final items = ref.watch(ownSyncProvider.select((v) => v.setAside)).where((i) => i.needsNewerApp == needsNewerApp);
    if (items.isEmpty) return const SizedBox.shrink();
    final said = items.map((i) {
      final name = _names.map((n) => i.values[n]).whereType<String>().where((n) => n.isNotEmpty).firstOrNull;
      final kind = s.syncKindName(i.kind);
      return name == null ? kind : t.sa_item(kind, name);
    }).toSet();
    return OwnSyncAttentionCard(
      s: s,
      id: needsNewerApp ? 'newerApp' : 'setAside',
      title: needsNewerApp ? t.sa_newer_title : t.sa_title,
      body: [
        ...said.take(_named),
        if (said.length > _named) t.sa_more(said.length - _named),
        if (needsNewerApp) t.sa_newer_body else t.sa_body,
      ].join('\n'),
      answers: const [],
    );
  }
}

/// "Same person?" for a family member who came from the other phone.
class _SamePerson extends ConsumerStatefulWidget {
  const _SamePerson({required this.s, required this.unknown, required this.people});
  final PatientAppState s;
  final UnknownProfile unknown;
  final List<OwnSyncPerson> people;

  @override
  ConsumerState<_SamePerson> createState() => _SamePersonState();
}

class _SamePersonState extends ConsumerState<_SamePerson> {
  final ValueNotifier<bool> _isInUse = ValueNotifier(false);

  @override
  void dispose() {
    _isInUse.dispose();
    super.dispose();
  }

  Future<void> _answer(String? profile) async {
    try {
      await ref.read(ownSyncProvider.notifier).samePerson(widget.unknown.id, profile);
    } on OwnSyncProfileInUseException {
      if (mounted) _isInUse.value = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.s.strings.own_sync;
    final family = widget.people.where((p) => !p.isSelf);
    return ValueListenableBuilder(
      valueListenable: _isInUse,
      builder: (_, isInUse, __) => OwnSyncAttentionCard(
        s: widget.s,
        id: 'same.${widget.unknown.id}',
        icon: LucideIcons.userRound,
        title: t.at_same_title,
        body: isInUse ? t.at_same_in_use : t.at_same_body(widget.unknown.name),
        picksTitle: isInUse || family.isEmpty ? null : t.at_same_n(family.length),
        picks: isInUse
            ? const []
            : family
                .map((p) => (id: p.profile, label: t.at_same_pick(p.name), onTap: () => _answer(p.profile)))
                .toList(),
        answers: [
          (id: 'new', label: t.at_same_none, onTap: () => _answer(null)),
        ],
      ),
    );
  }
}
