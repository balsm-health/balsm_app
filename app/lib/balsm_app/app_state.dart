import 'dart:async';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Notifier;
import 'package:flutter_riverpod/legacy.dart';
import 'backup/app_backup_prefs.dart';
import 'care/care_entity.dart';
import 'prefs.dart';
import 'routes.dart';
import 'screens/map_screen.dart' show MapScreen;
import 'storage_target.dart';
import 'strings.dart';

/// Shared-kernel reference translations (localized country/language names) —
/// resolved via the `CountryCodeL10n`/`LanguageCodeL10n` extensions.
const kCatalog = TranslationCatalog();

/// Balsm's home market — drives the "home country" badge and the default
/// dial-code country.
const CountryCode kHomeCountry = CountryCode.egypt;

/// Global app context — mirrors the React `AppCtx`. Holds language, accent,
/// current tab/route, country, and the active backup target. The signed-in
/// user's identity/PHI is NOT held here — screens read it from real providers
/// (`accountSummaryProvider`, `profileDataSourceProvider`).
/// Which credential flow the auth screens run ('signup' vs 'signin' in the
/// design prototype).
/// Which Welcome button led to the credentials step: Create an account,
/// Sign in, or Use on this device only (design: auth.jsx `authIntent`).
enum AuthIntent { signIn, signUp, deviceOnly }

/// How the account was reached at the credentials step.
enum AuthMethod { phone, email }

/// Handle-availability check state shared by the profile-setup and personal-
/// details username fields.
enum UsernameStatus { idle, checking, available, taken, invalid, required }

class PatientAppState extends ChangeNotifier {
  /// A placeholder until [load] resolves the real one (saved choice, then the
  /// device language, then Arabic). Left as English so a state built directly,
  /// as the widget tests do, keeps rendering in English.
  LanguageCode lang = LanguageCode.en;

  /// Default accent — `TWEAK_DEFAULTS.accent` in the design's `app.jsx`.
  Accent accent = Accent.violet;

  /// Auth route: walkthrough | welcome | phone | otp | profile | app
  String route = AppRoutes.welcome;

  /// Whether this account has server credentials (see core `AccountMode`).
  AccountMode accountMode = AccountMode.online;

  /// Feature flags. Bare (every flag at its fallback) until [attachFlags].
  FeatureFlags flags = FeatureFlags();

  /// Binds the loaded flags, and rebuilds the app when one changes — a flag
  /// flipped remotely takes effect on screen without a restart.
  void attachFlags(FeatureFlags f) {
    flags.removeListener(_onFlagsChanged);
    flags = f..addListener(_onFlagsChanged);
    _onFlagsChanged();
  }

  void _onFlagsChanged() {
    backup.flagsChanged();
    notifyListeners();
  }

  /// The patient's cloud-backup choices (on/off, target, password). Shared
  /// with the backup screens through `backupPrefsProvider`.
  late final AppBackupPrefs backup = AppBackupPrefs(flags: () => flags)..addListener(notifyListeners);

  /// The patient's choice to mirror the care team to Balsm Cloud (on by
  /// default). Persisted in prefs, which is what the sync service reads.
  bool careCloudSync = true;

  /// Awaitable so a caller can start a sync only once the choice is stored.
  Future<void> setCareCloudSync(bool v) async {
    if (careCloudSync == v) return;
    careCloudSync = v;
    notifyListeners();
    await _prefs?.setCareCloudSync(v);
  }

  void setAccountMode(AccountMode m) {
    if (accountMode == m) return;
    accountMode = m;
    notifyListeners();
  }

  /// Active tab/sub-screen: home | map | meds | profile | trends | records | appts
  AppTab tab = AppTab.home;

  /// The shell screen on show, as product analytics names it: the top-level
  /// route (`welcome`, `phone`, `unlock`…), or `app/<tab>` inside the
  /// signed-in shell. A fixed name, never data.
  String get screenName => route == AppRoutes.app ? '${AppRoutes.app}/${tab.name}' : route;

  AuthMethod authMethod = AuthMethod.phone;
  String authEmail = '';

  /// Which Welcome button was tapped. Decides whether the email+password form
  /// registers (code → setPassword), signs in, or creates a device-only account.
  AuthIntent authIntent = AuthIntent.signIn;

  /// Transient — password captured on the password sign-up screen, applied via
  /// setPassword once OTP verify establishes the session. In-memory only (never
  /// persisted); cleared after use. Assigned directly: not UI-bound, so no notify.
  String? authPassword;

  /// One-shot name prefill from a social provider; see [setSocialName].
  String? socialGivenName;
  String? socialFamilyName;

  CountryCode country = kHomeCountry;

  /// User gender — drives grammatically-gendered copy (Arabic). Passed to i69n
  /// `_select` message methods, e.g. `s.strings.home.hero_q(s.gender)`.
  /// Defaults to [Gender.other] (masculine) until the profile loads.
  Gender gender = Gender.other;

  /// Active backup target. Closed catalog — see [StorageTarget].
  ///
  /// Read-only on purpose: there is no setter because no cloud can receive a
  /// copy yet (see `storage_sheet.dart`), and a persisted non-local target is
  /// downgraded on load. Add a setter alongside a working adapter, not before.
  StorageTarget storageProvider = StorageTarget.local;

  /// Session-only extra family members the patient added from the account
  /// sheet. Name + relation only — no DOB stored here (PHI stays in profile
  /// persistence when family accounts land in P002).
  final List<FamilyMemberPreview> extraFamily = [];

  /// Selected extra family member for greeting/avatar only. Null means the
  /// signed-in account. Never switches the health profile.
  String? activeFamilyId;

  PatientAppPrefs? _prefs;

  /// The app-shell preference group, once [load] has run. Null before that and
  /// in tests that build a bare state — callers must handle the null.
  PatientAppPrefs? get prefs => _prefs;

  /// Loads the persisted session + preferences from the app-shell preference
  /// group. Returns a ready state whose `route` is `app` when a session was
  /// saved **and** [hasSession] confirms real credentials survived, else
  /// `welcome`.
  ///
  /// [hasSession] is whether secure storage still holds `balsm.user_id`. The
  /// `signedIn` flag lives in plain prefs and the credentials live in the
  /// keychain, so the two can disagree — a restored-from-backup device, a
  /// cleared keychain, or a reinstall keeps the flag but loses the id. Routing
  /// on the flag alone then dropped the patient into the signed-in shell with
  /// a null user id, where every account and PHI read resolves to nothing and
  /// nothing ever recovers: no token means no refresh, so `SessionExpired`
  /// never fires. Trust the credentials, and clear the stale flag.
  static Future<PatientAppState> load(
    PatientAppPrefs prefs, {
    required bool hasSession,
    AccountMode accountMode = AccountMode.online,
    bool pendingMerge = false,
    bool hasOfflinePassword = false,
  }) async {
    final s = PatientAppState().._prefs = prefs;
    try {
      await s.backup.load(prefs);
      // `prefs.lang()` already resolves saved choice, then device language, then
      // Arabic; the fallback here only covers a value that cannot be parsed.
      s
        ..lang = LanguageCode.tryParseUi(await prefs.lang()) ?? LanguageCode.defaultUi
        // Accent is a design constant (`TWEAK_DEFAULTS.accent` in app.jsx), not a
        // user setting — nothing in the app calls [setAccent]. It is deliberately
        // NOT restored from prefs: `_save()` used to stamp the then-current
        // default into storage as a side effect of any lang/country/storage
        // write, which pinned existing installs to a stale accent and silently
        // overrode the design. Restore this read only alongside a real picker.
        // Persisted as the bare ISO code; malformed values fall back to home.
        ..country = CountryCode.tryFromCode(await prefs.country()) ?? kHomeCountry
        .._hasUnsavedLang = await prefs.hasUnsavedLang();
      // Cloud backup is disabled (see storage_sheet): only `local` is a real
      // target, so a target persisted before that change must not keep
      // claiming the record is backed up to a cloud that never received it.
      final storedTarget = await prefs.storage();
      s
        ..storageProvider = storedTarget.isLocal ? storedTarget : StorageTarget.local
        ..accountMode = accountMode
        ..careCloudSync = await prefs.careCloudSync();
      if (hasSession && pendingMerge) {
        // The merge screen moves or deletes the device's data, so while the
        // device password still guards it, Unlock comes first (Unlock then
        // continues to the merge screen).
        s.route = hasOfflinePassword ? AppRoutes.unlock : AppRoutes.mergeOrDiscard;
      } else if (hasSession && accountMode == AccountMode.deviceOnly) {
        s.route = AppRoutes.unlock;
      } else if (await prefs.signedIn() && hasSession) {
        s.route = AppRoutes.app;
      } else {
        // Stale flag without credentials — persist signed-out so the next
        // launch agrees with the keychain instead of re-entering the shell.
        if (!hasSession) await prefs.setSignedIn(false);
        s.route = await prefs.walkthroughSeen() ? AppRoutes.welcome : AppRoutes.walkthrough;
      }
    } on Object catch (_) {
      s.route = AppRoutes.welcome;
    }
    return s;
  }

  /// Fire-and-forget persistence (matches the previous SharedPreferences
  /// behavior — setters are not awaited on the UI path).
  void _save() {
    final p = _prefs;
    if (p == null) return;
    unawaited(p.setSignedIn(route == AppRoutes.app));
    unawaited(p.setLang(lang.value));
    unawaited(p.setCountry(country.value));
    unawaited(p.setStorage(storageProvider));
  }

  bool get rtl => lang.isRtl;
  TextDirection get dir => rtl ? TextDirection.rtl : TextDirection.ltr;

  /// An amount, a time or a reading, kept in one piece in an Arabic line.
  String isolate(String text) => isolated(text, dir);

  /// Stringly-typed lookup — keep only for keys computed at runtime
  /// (e.g. `t(rows[i].key)`). For static keys prefer [strings].
  String t(String key) => tr(key, lang.value);

  /// Why an edit was not saved: what was edited is gone by now, or [orElse].
  String saveFailed(AppFailure? failure, {required String orElse}) =>
      failure is NotFoundFailure ? strings.common.deleted_meanwhile : orElse;

  /// Locale-aware, compile-time-checked message bundle:
  /// `s.strings.meds.med_snooze15` fails to compile on a typo, whereas
  /// `s.t('meds.med_snooze15')` silently returns the key at runtime.
  Strings get strings => stringsFor(lang.value);

  bool get isHomeCountry => country == kHomeCountry;

  /// The calendar day changed while the app was open. Screens read
  /// `DateTime.now()` when they build, so one rebuild is enough to move
  /// "today" (check-in, days to the due date, doses) to the new day.
  void dayChanged() => notifyListeners();

  void setGender(Gender g) {
    if (g == gender) return;
    gender = g;
    notifyListeners();
  }

  void setLang(LanguageCode l) {
    lang = l;
    _save();
    notifyListeners();
  }

  /// Whether the language was chosen and no account has it yet
  /// (`AccountSettingsKeeper`). Outlives a restart.
  bool get hasUnsavedLang => _hasUnsavedLang;
  bool _hasUnsavedLang = false;
  set hasUnsavedLang(bool value) {
    if (value == _hasUnsavedLang) return;
    _hasUnsavedLang = value;
    final p = _prefs;
    if (p != null) unawaited(p.setHasUnsavedLang(value));
  }

  void setAccent(Accent a) {
    accent = a;
    _save();
    notifyListeners();
  }

  /// Records the verified sign-up contact (method + email) so the OTP step can
  /// display it and call the real verify use-case with the right address.
  void setAuthContact({required AuthMethod method, required String email}) {
    authMethod = method;
    authEmail = email;
    notifyListeners();
  }

  /// Fills the account email from a social provider after a successful sign-in
  /// (Google's verified address; Apple's real or private-relay address, sent
  /// on the first authorization only). Never replaces an email already set,
  /// and ignores a blank one. Display only — never log it.
  void adoptProviderEmail(String email) {
    final address = email.trim();
    if (authEmail.isNotEmpty || address.isEmpty) return;
    authEmail = address;
    notifyListeners();
  }

  /// Set the auth intent (called from the welcome screen before go('phone')).
  void setAuthIntent(AuthIntent intent) {
    authIntent = intent;
    notifyListeners();
  }

  /// Name parts handed over by a social provider, for prefilling profile setup.
  ///
  /// Apple returns the name **only on the first authorization** for an Apple ID
  /// and never again, so it is captured on the way through rather than fetched
  /// when the profile screen needs it. Transient — cleared once consumed.
  void setSocialName({String? givenName, String? familyName}) {
    socialGivenName = givenName;
    socialFamilyName = familyName;
  }

  void go(String r) {
    if (r == AppRoutes.app) tab = AppTab.home;
    // Leaving the first-run walkthrough (Skip or Get started) marks it seen so
    // it never shows again on this device, signed in or not.
    if (route == AppRoutes.walkthrough && r != AppRoutes.walkthrough) unawaited(_prefs?.setWalkthroughSeen(true));
    route = r;
    _save(); // persist signed-in / signed-out
    notifyListeners();
  }

  void setTab(AppTab tb) {
    tab = tb;
    notifyListeners();
  }

  /// The latest request to open the care map with a type filter (a deep link
  /// like `/map?type=pharmacy`). Null until one arrives; [MapScreen] applies it.
  MapFilterRequest? mapFilterRequest;
  int _mapFilterSerial = 0;

  /// Switches to the map tab with [types] selected (empty = "All").
  void openMap({Set<CareEntityType> types = const {}}) {
    mapFilterRequest = MapFilterRequest(types: types, serial: ++_mapFilterSerial);
    tab = AppTab.map;
    notifyListeners();
  }

  /// Clears every account-scoped piece of in-memory + preference state when
  /// the user signs out, so the NEXT account on this device never inherits
  /// the previous one (family members, gendered copy, completion state,
  /// transient auth fields). Language / country / storage target are device
  /// preferences and deliberately survive.
  void resetForSignOut() {
    extraFamily.clear();
    activeFamilyId = null;
    linkRequests.clear();
    gender = Gender.other;
    authEmail = '';
    authPassword = null;
    // The name a social provider handed over prefills the next sign-up's
    // profile form, and the tab would reopen wherever the last person left it.
    socialGivenName = null;
    socialFamilyName = null;
    tab = AppTab.home;
    notifyListeners();
  }

  /// Debug-only: ReportFlow registers this while the check-in is open.
  VoidCallback? qaCheckinAdvance;

  void setCountry(CountryCode c) {
    country = c;
    _save();
    notifyListeners();
  }

  void addFamilyMember({
    required String name,
    required String relation,
    DateTime? dob,
    String? linkJti,
    FamilyLinkStatus status = FamilyLinkStatus.linked,
  }) {
    const palette = [AppColors.hueAqua, AppColors.hueBlue, AppColors.hueViolet, AppColors.hueMint, AppColors.sun500];
    extraFamily.add(
      FamilyMemberPreview(
        id: 'fam_${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        relation: relation,
        color: palette[extraFamily.length % palette.length],
        dob: dob,
        linkJti: linkJti,
        status: status,
      ),
    );
    notifyListeners();
  }

  /// Withdraws an outgoing link request (design: pending row → Cancel).
  void cancelPendingLink(String id) {
    extraFamily.removeWhere((m) => m.id == id && m.status == FamilyLinkStatus.pending);
    if (activeFamilyId == id) activeFamilyId = null;
    notifyListeners();
  }

  /// Incoming link requests — someone asking to add THIS patient to their
  /// family account. Populated from the server when the link-request API
  /// lands (P002); never seeded with fabricated people.
  final List<FamilyLinkRequest> linkRequests = [];

  void approveLinkRequest(String requestId) {
    final i = linkRequests.indexWhere((r) => r.id == requestId);
    if (i < 0) return;
    final r = linkRequests.removeAt(i);
    addFamilyMember(name: r.name, relation: r.relation, dob: r.dob, linkJti: r.linkJti);
  }

  void declineLinkRequest(String requestId) {
    linkRequests.removeWhere((r) => r.id == requestId);
    notifyListeners();
  }

  /// Session-only visual switch. Does not change the signed-in health profile.
  void selectFamilyMember(String? id) {
    if (activeFamilyId == id) return;
    activeFamilyId = id;
    notifyListeners();
  }

  FamilyMemberPreview? get activeFamilyMember {
    final id = activeFamilyId;
    if (id == null) return null;
    return extraFamily.where((m) => m.id == id).firstOrNull;
  }
}

/// An incoming request to link accounts, shown in the account switcher.
/// Data comes from the server request row (P002 API); [linkJti] is the
/// requester's profile-QR jti.
class FamilyLinkRequest {
  const FamilyLinkRequest({
    required this.id,
    required this.name,
    required this.relation,
    this.dob,
    this.linkJti,
    this.when,
  });
  final String id;
  final String name;
  final String relation;
  final DateTime? dob;
  final String? linkJti;
  final String? when;
}

/// Local family-member row for the account switcher (user-entered, not sample PHI).
class FamilyMemberPreview {
  const FamilyMemberPreview({
    required this.id,
    required this.name,
    required this.relation,
    required this.color,
    this.dob,
    this.linkJti,
    this.status = FamilyLinkStatus.linked,
  });
  final String id;
  final String name;
  final String relation;
  final Color color;

  /// The scanned profile-QR jti this member was linked through (spec v2.0:
  /// every cross-account flow binds to the jti, never an account id).
  final String? linkJti;

  final FamilyLinkStatus status;
  bool get isPending => status == FamilyLinkStatus.pending;

  /// Date of birth, used only to show the member's age in the switcher.
  ///
  /// PHI: held in memory for this session only — never written to prefs, the
  /// database, logs or the network. Real family profiles land in P002, where
  /// DOB goes through the field-encrypted profile persistence instead.
  final DateTime? dob;

  /// Whole years since [dob], or null when no birth date was given.
  int? get age {
    final d = dob;
    if (d == null) return null;
    final now = DateTime.now();
    var years = now.year - d.year;
    final hadBirthday = now.month > d.month || (now.month == d.month && now.day >= d.day);
    if (!hadBirthday) years -= 1;
    return years < 0 ? 0 : years;
  }
}

/// Derives up-to-two-letter avatar initials from a display name. Returns an
/// empty string when the name is blank (loading / signed out) so the avatar
/// renders neutrally rather than showing fabricated initials.
String accountInitials(String displayName) {
  final parts = displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}

/// A one-shot instruction to the care map: select exactly [types].
///
/// [serial] makes each request distinct even when [types] repeat. Without it,
/// opening the same `/map?type=pharmacy` link twice would do nothing the second
/// time if the patient had changed the filter by hand in between — the map
/// would see an "unchanged" request and keep the patient's selection.
@immutable
class MapFilterRequest {
  const MapFilterRequest({required this.types, required this.serial});

  final Set<CareEntityType> types;
  final int serial;
}

/// InheritedNotifier exposing [PatientAppState] to the widget tree.
/// Riverpod owns the app-shell state: the bootstrap overrides this with the
/// loaded instance, the shell watches it, and providers (identity reader,
/// backup service, …) read it without a BuildContext.
///
/// ChangeNotifierProvider is the sanctioned migration bridge — state
/// transitions still live inside [PatientAppState]; converting it to an
/// immutable [Notifier] is a follow-up that must not block screens from
/// depending on Riverpod today.
final patientAppStateProvider = ChangeNotifierProvider<PatientAppState>(
  (ref) => throw UnimplementedError('patientAppStateProvider is overridden at bootstrap'),
);

/// Context bridge over [patientAppStateProvider] for widget code.
///
/// `AppScope.of(context)` subscribes the caller to state changes exactly like
/// `ref.watch(patientAppStateProvider)` — the InheritedNotifier is the
/// context-based view binding onto the SAME Riverpod-owned instance, kept so
/// non-Consumer widgets don't each need a WidgetRef. New code with a `ref` in
/// scope should prefer the provider directly.
class AppScope extends InheritedNotifier<PatientAppState> {
  const AppScope({required PatientAppState state, required super.child, super.key}) : super(notifier: state);

  static PatientAppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in context');
    return scope!.notifier!;
  }
}
