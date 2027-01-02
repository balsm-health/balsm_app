import 'package:core/core.dart';
import 'package:core/own_sync.dart' show SyncKind;
import 'package:family/family.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pregnancy/pregnancy.dart';
import 'package:profile/profile.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_state.dart';
import '../../assets.dart';
import '../../kit.dart';
import '../../own_sync/ui/own_sync_deletion.dart';
import '../emergency_card_speech.dart';
import '../pregnancy/pregnancy_card_screen.dart';
import '../profile_subscreens.dart';
import 'family_kit.dart';
import 'member_medical_screen.dart';
import 'profile_bar.dart';

/// Opens member [id]'s emergency card (mother-child.jsx `MCCardScreen`).
Future<void> openMemberCard(BuildContext context, HealthProfileId id) =>
    pushFamilyScreen<void>(context, name: 'family/member_card', (_) => MemberCardScreen(id: id));

/// A member's emergency card, read from their own health profile, with their
/// medical details and contacts editable from here.
///
/// No scannable code: the emergency QR is minted for the signed-in account,
/// and a member has no account of their own, so this card is shown from the
/// phone. Neither save-as-image nor share is offered for the same reason.
class MemberCardScreen extends ConsumerWidget {
  const MemberCardScreen({required this.id, super.key});
  final HealthProfileId id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final m = (ref.watch(familyMembersProvider).value ?? const <FamilyMember>[]).where((x) => x.id == id).firstOrNull;
    final health = ref.watch(memberHealthProfileProvider(id)).value;
    final preg = ref.watch(activePregnancyOfProvider(id));
    if (m == null) return const Scaffold(backgroundColor: AppColors.white);
    final atMax = (health?.emergencyContacts.length ?? 0) >= AddEmergencyContactUseCase.maxContacts;
    return FamilyScaffold(
      title: f.tile_card,
      bar: const ProfileBar(),
      children: [
        MemberEmergencyCard(
          member: m,
          health: health,
          onRemoveContact: (c) => _removeContact(context, ref, m, c),
          // While she is pregnant her card says so, with her obstetrician.
          banner: preg == null ? null : PregnancyCardBanner(pregnancy: preg, bloodType: health?.bloodType),
          extraRows: [
            if (preg?.obName case final ob?) PregnancyObRow(name: ob, phone: preg!.obPhone),
          ],
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 4, 14),
          child: Text(f.card_note(s.gender), style: Typo.metaOf(context, ar: s.rtl).copyWith(height: 1.5)),
        ),
        // Stacked, full width: side by side on a phone both labels were cut
        // to "البيانات ال…" / "إضافة جه…".
        PButton(
          f.add_contact,
          icon: LucideIcons.userPlus,
          large: true,
          block: true,
          accent: s.accent,
          ar: s.rtl,
          onTap: atMax ? null : () => _addContact(context, ref, m),
        ),
        const SizedBox(height: 10),
        PButton(
          f.edit_medical,
          icon: LucideIcons.clipboardList,
          variant: BtnVariant.secondary,
          large: true,
          block: true,
          ar: s.rtl,
          onTap: () async {
            await openMemberMedical(context, m);
            ref.invalidate(memberHealthProfileProvider(id));
          },
        ),
      ],
    );
  }

  /// Asks, then removes [c] from the member's card; nothing changes on Cancel.
  Future<void> _removeContact(BuildContext context, WidgetRef ref, FamilyMember m, EmergencyContact c) async {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showFamilyConfirmSheet(
      context,
      name: 'family/remove_contact',
      title: f.contact_remove_t(c.name),
      body: [f.contact_remove_b, ref.alsoDeletedBySync(s, SyncKind.medical, m.id)].nonNulls.join(' '),
      confirmLabel: f.contact_remove,
    );
    if (!yes) return;
    final user = ref.read(currentUserIdProvider);
    if (user == null) return;
    final r =
        await ref.read(removeEmergencyContactUseCaseProvider).execute(userId: user, profileId: m.id, contactId: c.id);
    ref.invalidate(memberHealthProfileProvider(m.id));
    if (!r.isSuccess) messenger.showSnackBar(SnackBar(content: Text(f.save_failed(s.gender))));
  }

  Future<void> _addContact(BuildContext context, WidgetRef ref, FamilyMember m) async {
    final s = AppScope.of(context);
    final first = ref.read(memberHealthProfileProvider(m.id)).value?.emergencyContacts.isEmpty ?? true;
    final added = await showAppSheet<bool>(
      context,
      name: 'family/add_contact',
      textDirection: s.dir,
      builder: (_) => _ContactSheet(member: m, primary: first),
    );
    if (added == true) ref.invalidate(memberHealthProfileProvider(m.id));
  }
}

/// The card itself (`MCEmergencyCard`): name and age, blood type, allergies,
/// chronic conditions and emergency contacts.
///
/// **Stage 4 hook:** the pregnancy-mode card passes its status ("Pregnant ·
/// week N", due date) as [banner] and the obstetrician contact as
/// [extraRows]; both render where the design puts them.
class MemberEmergencyCard extends StatelessWidget {
  const MemberEmergencyCard({
    required this.member,
    required this.health,
    super.key,
    this.banner,
    this.extraRows = const [],
    this.onRemoveContact,
  });
  final FamilyMember member;
  final HealthProfile? health;
  final Widget? banner;
  final List<Widget> extraRows;

  /// When set, each contact row gets a remove button (mother-child.jsx
  /// MCEditMemberScreen, "Remove contact").
  final void Function(EmergencyContact contact)? onRemoveContact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final m = member;
    final age = m.ageOn(DateTime.now());
    final contacts = health?.emergencyContacts ?? const <EmergencyContact>[];
    final remove = onRemoveContact;
    return EmergencyCardBody(
      name: m.displayName,
      meta: [
        if (m.sex == Sex.female) f.sex_female else if (m.sex != null) f.sex_male,
        if (age != null) ageLabel(s, age),
        if (m.dateOfBirth case final dateOfBirth?) f.born(formatDay(dateOfBirth)),
      ].join(' · '),
      bloodType: (health?.bloodType ?? m.bloodType)?.code,
      allergies: (health?.allergies ?? const <Allergy>[]).map((a) => a.name).toList(),
      conditions: (health?.conditions ?? const <ChronicCondition>[]).map((c) => c.name).toList(),
      contacts: contacts.map((c) => (name: c.name, phone: c.phone, relation: c.relation)).toList(),
      onRemoveContact: remove == null ? null : (i) => remove(contacts[i]),
      banner: banner,
      extraRows: extraRows,
    );
  }
}

/// One emergency contact as the card shows it.
typedef CardContactRow = ({String name, String phone, String? relation});

/// The emergency card's layout over plain values, so a member's own profile
/// and a card shared over a family link render the same.
class EmergencyCardBody extends StatelessWidget {
  const EmergencyCardBody({
    required this.name,
    required this.meta,
    required this.bloodType,
    required this.allergies,
    required this.conditions,
    required this.contacts,
    super.key,
    this.banner,
    this.extraRows = const [],
    this.onRemoveContact,
  });
  final String name;
  final String meta;
  final String? bloodType;
  final List<String> allergies;
  final List<String> conditions;
  final List<CardContactRow> contacts;
  final Widget? banner;
  final List<Widget> extraRows;

  /// Removes the contact at the given index; null hides the remove buttons
  /// (a card shared over a family link is read-only).
  final void Function(int index)? onRemoveContact;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final e = s.strings.emergency;
    final blood = bloodType?.replaceAll('-', '−');
    final sep = s.lang.listSeparator;
    const line = BorderSide(color: AppColors.ink100);
    final allergiesCell = _Cell(
      s,
      f.card_allergies,
      allergies.isEmpty ? f.card_none : allergies.join(sep),
      spoken: allergiesSentence(e, allergies, sep),
    );
    final conditionsCell = _Cell(
      s,
      f.card_conditions,
      conditions.isEmpty ? f.card_none : conditions.join(sep),
      spoken: conditionsSentence(e, conditions, sep),
    );
    return PCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SvgPicture.asset(Assets.brand_icon, width: 16, height: 16),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        f.card_brand,
                        style: Typo.metaOf(context, ar: s.rtl).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Semantics(
                  container: true,
                  header: true,
                  child: Text(name, style: Typo.subhead(ar: s.rtl).copyWith(fontWeight: FontWeight.w700)),
                ),
                if (meta.isNotEmpty) Text(meta, style: Typo.metaOf(context, ar: s.rtl)),
                const SizedBox(height: 12),
                // "Blood type O positive." as one sentence, not "Blood type"
                // then "O plus".
                Semantics(
                  label: bloodSentence(e, bloodType),
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.f_blood, style: Typo.metaOf(context, ar: s.rtl)),
                      Text(
                        blood ?? '—',
                        textDirection: TextDirection.ltr,
                        style: Typo.num(size: 32, weight: FontWeight.w800)
                            .copyWith(height: 1.05, color: AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (banner != null) Padding(padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 12), child: banner),
          ...extraRows,
          Container(
            decoration: const BoxDecoration(border: Border(top: line)),
            // Allergies beside conditions; one above the other at large text,
            // so an allergy is never split mid-word.
            child: BalsmWindow.isLargeText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      allergiesCell,
                      const Divider(height: 1, thickness: 1, color: AppColors.ink100),
                      conditionsCell,
                    ],
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: allergiesCell),
                        const VerticalDivider(width: 1, thickness: 1, color: AppColors.ink100),
                        Expanded(child: conditionsCell),
                      ],
                    ),
                  ),
          ),
          Container(
            decoration: const BoxDecoration(border: Border(top: line)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(f.card_contacts, style: Typo.metaOf(context, ar: s.rtl))),
                if (contacts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      f.card_no_contacts,
                      style: Typo.body(ar: s.rtl).copyWith(color: ContrastPalette.of(context).textTertiary),
                    ),
                  ),
                ...contacts.indexed.map(
                  (e) => _ContactRow(
                    contact: e.$2,
                    onRemove: switch (onRemoveContact) {
                      final onRemoveContact? => () => onRemoveContact(e.$1),
                      _ => null
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, this.onRemove});
  final CardContactRow contact;

  /// The round ghost "Remove contact" button after Call, when set.
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = contact;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            // Name, relation and number as one line read aloud.
            child: Semantics(
              label: [c.name, if (c.relation case final relation?) relation, c.phone].join(s.lang.listSeparator),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: c.name),
                        if (c.relation != null)
                          TextSpan(
                            text: ' · ${c.relation}',
                            style:
                                TextStyle(fontWeight: FontWeight.w400, color: ContrastPalette.of(context).textTertiary),
                          ),
                      ],
                    ),
                    style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  Text(
                    c.phone,
                    textDirection: TextDirection.ltr,
                    style: Typo.num(size: FontSizes.bodySm, weight: FontWeight.w500)
                        .copyWith(color: ContrastPalette.of(context).textSecondary),
                  ),
                ],
              ),
            ),
          ),
          RoundBtn(
            icon: LucideIcons.phone,
            semanticLabel: s.strings.family.a11y_call(c.name),
            bg: s.accent.bg,
            fg: s.accent.d,
            outlined: false,
            iconSize: 18,
            onTap: () => launchUrl(Uri(scheme: 'tel', path: c.phone.replaceAll(' ', ''))),
          ),
          if (onRemove != null)
            RoundBtn(
              icon: LucideIcons.x,
              semanticLabel: s.strings.family.a11y_remove_contact(c.name),
              ghost: true,
              fg: ContrastPalette.of(context).textTertiary,
              iconSize: 16,
              onTap: onRemove,
            ),
        ],
      ),
    );
  }
}

/// Adds an emergency contact to the member's own profile.
class _ContactSheet extends ConsumerStatefulWidget {
  const _ContactSheet({required this.member, required this.primary});
  final FamilyMember member;

  /// The member's first contact becomes their primary one.
  final bool primary;
  @override
  ConsumerState<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends ConsumerState<_ContactSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null || _saving) return;
    setState(() => _saving = true);
    final result = await ref.read(addEmergencyContactUseCaseProvider).execute(
          userId: userId,
          profileId: widget.member.id,
          name: _name.text,
          phone: _phone.text,
          isPrimary: widget.primary,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isSuccess) {
      Navigator.pop(context, true);
    } else {
      final s = AppScope.of(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.strings.family.save_failed(s.gender))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final f = s.strings.family;
    final ok = _name.text.trim().isNotEmpty && _phone.text.trim().isNotEmpty;
    return FamilySheet(
      title: f.add_contact,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: f.contact_name),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: f.contact_phone),
        ),
        const SizedBox(height: 18),
        PButton(
          f.contact_add,
          large: true,
          block: true,
          accent: s.accent,
          ar: s.rtl,
          onTap: ok && !_saving ? _add : null,
        ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.s, this.label, this.value, {required this.spoken});
  final PatientAppState s;
  final String label;
  final String value;

  /// The cell as a sentence ("Allergies: penicillin."), read in place of the
  /// label and value.
  final String spoken;

  @override
  Widget build(BuildContext context) => Semantics(
        label: spoken,
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Typo.metaOf(context, ar: s.rtl)),
              Text(
                value,
                style: Typo.body(ar: s.rtl).copyWith(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ],
          ),
        ),
      );
}
