// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'strings.i69n.dart';
import 'package:core/core.dart';

String get _languageCode => 'ar';
String get _localeName => 'ar';

String _plural(int count, {String? zero, String? one, String? two, String? few, String? many, String? other}) =>
    i69n.plural(count, _languageCode, zero: zero, one: one, two: two, few: few, many: many, other: other);
String _select(Object? value, Map<String, String> cases) => i69n.select(value, cases);

class Strings_ar extends Strings {
  const Strings_ar();
  AuthStrings_ar get auth => AuthStrings_ar(this);
  LinkStrings_ar get link => LinkStrings_ar(this);
  BootStrings_ar get boot => BootStrings_ar(this);
  CareStrings_ar get care => CareStrings_ar(this);
  CheckinStrings_ar get checkin => CheckinStrings_ar(this);
  CommonStrings_ar get common => CommonStrings_ar(this);
  EmergencyStrings_ar get emergency => EmergencyStrings_ar(this);
  HomeStrings_ar get home => HomeStrings_ar(this);
  MedsStrings_ar get meds => MedsStrings_ar(this);
  NavStrings_ar get nav => NavStrings_ar(this);
  OnboardingStrings_ar get onboarding => OnboardingStrings_ar(this);
  WalkthroughStrings_ar get walkthrough => WalkthroughStrings_ar(this);
  PrivacyStrings_ar get privacy => PrivacyStrings_ar(this);
  ProfileStrings_ar get profile => ProfileStrings_ar(this);
  EcosystemStrings_ar get ecosystem => EcosystemStrings_ar(this);
  FeedbackStrings_ar get feedback => FeedbackStrings_ar(this);
  RecordsStrings_ar get records => RecordsStrings_ar(this);
  SettingsStrings_ar get settings => SettingsStrings_ar(this);
  StorageStrings_ar get storage => StorageStrings_ar(this);
  RestoreStrings_ar get restore => RestoreStrings_ar(this);
  MapPacksStrings_ar get map_packs => MapPacksStrings_ar(this);
  OfflineStrings_ar get offline => OfflineStrings_ar(this);
  UpdateStrings_ar get update => UpdateStrings_ar(this);
  WebStrings_ar get web => WebStrings_ar(this);
  VaccStrings_ar get vacc => VaccStrings_ar(this);
  GrowthStrings_ar get growth => GrowthStrings_ar(this);
  PregnancyStrings_ar get pregnancy => PregnancyStrings_ar(this);
  FamilyStrings_ar get family => FamilyStrings_ar(this);
  AttributionStrings_ar get attribution => AttributionStrings_ar(this);
  MaintenanceStrings_ar get maintenance => MaintenanceStrings_ar(this);
  OwnSyncStrings_ar get own_sync => OwnSyncStrings_ar(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'auth':
        return auth;
      case 'link':
        return link;
      case 'boot':
        return boot;
      case 'care':
        return care;
      case 'checkin':
        return checkin;
      case 'common':
        return common;
      case 'emergency':
        return emergency;
      case 'home':
        return home;
      case 'meds':
        return meds;
      case 'nav':
        return nav;
      case 'onboarding':
        return onboarding;
      case 'walkthrough':
        return walkthrough;
      case 'privacy':
        return privacy;
      case 'profile':
        return profile;
      case 'ecosystem':
        return ecosystem;
      case 'feedback':
        return feedback;
      case 'records':
        return records;
      case 'settings':
        return settings;
      case 'storage':
        return storage;
      case 'restore':
        return restore;
      case 'map_packs':
        return map_packs;
      case 'offline':
        return offline;
      case 'update':
        return update;
      case 'web':
        return web;
      case 'vacc':
        return vacc;
      case 'growth':
        return growth;
      case 'pregnancy':
        return pregnancy;
      case 'family':
        return family;
      case 'attribution':
        return attribution;
      case 'maintenance':
        return maintenance;
      case 'own_sync':
        return own_sync;
      default:
        return super[key];
    }
  }
}

class AuthStrings_ar extends AuthStrings {
  final Strings_ar _parent;
  const AuthStrings_ar(this._parent) : super(_parent);
  String get un_label => "اسم المستخدم";
  String get un_ph => "مثال: layla_hassan";
  String get un_avail => "متاح";
  String un_taken(Gender gender) => "غير متاح. جرّب${_select(gender, {'female': 'ي', 'other': ''})} غيره.";
  String get un_checking => "جارٍ التحقق…";
  String un_invalid(Gender gender) =>
      "استخدم${_select(gender, {'female': 'ي', 'other': ''})} من 3 إلى 30 حرفًا إنجليزيًا أو رقمًا أو _ فقط.";
  String un_required(Gender gender) => "اختر${_select(gender, {'female': 'ي', 'other': ''})} اسم مستخدم للمتابعة.";
  String get ph_terms_pre => "بالمتابعة فإنك توافق على";
  String get ph_terms_link => "شروط بلسم";
  String get ph_terms_and => "و";
  String get ph_priv_link => "سياسة الخصوصية";
  String get legal_terms_t => "شروط الاستخدام";
  String get legal_priv_t => "سياسة الخصوصية";
  String get legal_updated => "الإصدار";
  String get otp_resend => "إعادة إرسال الرمز";
  String get link_used_or_expired => "هذا الرابط مستخدم من قبل أو انتهت صلاحيته. اطلب رمزًا جديدًا.";
  String get link_switch_title => "تسجيل الدخول بهذا الرابط؟";
  String get link_switch_body => "سيتم تسجيل خروجك من حسابك الحالي أولًا.";
  String get link_device_only => "هذا الحساب على الجهاز فقط. لاستخدام بريدك: الملف الشخصي، ثم «الاتصال بالإنترنت».";
  String get otp_in => "إعادة الإرسال خلال";
  String get verify => "تأكيد";
  String get pw_label => "كلمة المرور";
  String get pw_ph => "أدخل كلمة المرور";
  String get forgot_pw => "نسيت كلمة المرور؟";
  String get pw_signin => "تسجيل الدخول";
  String get pw_signing_in => "جارٍ تسجيل الدخول…";
  String get otp_verifying => "جارٍ التحقق…";
  String get pw_invalid_creds => "البريد الإلكتروني أو كلمة المرور غير صحيحة. راجعهما وحاول مرة أخرى.";
  String get pw_min_hint => "8 أحرف على الأقل";
  String get a11y_need_email => "أدخل بريدًا إلكترونيًا صحيحًا للمتابعة.";
  String a11y_need_password(String n) => "تحتاج كلمة المرور إلى $n أحرف على الأقل.";
  String get mode_online => "متصل";
  String get mode_device => "على الجهاز فقط";
  String get device_title => "حساب على هذا الجهاز";
  String get device_help =>
      "بدون إنترنت وبدون رمز تحقق. تبقى بياناتك على هذا الجهاز فقط. يمكنك الاتصال بالإنترنت لاحقًا من الإعدادات.";
  String get device_help_backup =>
      "بدون إنترنت وبدون رمز تحقق. تبقى بياناتك على هذا الجهاز، وفي سحابتك الخاصة إن اخترت ذلك. يمكنك الاتصال بالإنترنت لاحقًا من الإعدادات.";
  String get device_pw_label => "كلمة مرور لقفل التطبيق";
  String get device_warning =>
      "بريدك غير مؤكَّد بعد. لا يمكنك استعادة كلمة المرور قبل الاتصال بالإنترنت. إذا فقدت هذا الجهاز قبل ذلك، تضيع بياناتك.";
  String get device_create => "إنشاء الحساب على الجهاز";
  String get device_create_failed => "تعذّر إنشاء الحساب على هذا الجهاز. حاول مرة أخرى.";
  String get signup_title => "إنشاء حساب";
  String get signup_help => "أدخل بريدك واختر كلمة مرور، وسنرسل رمزًا من 6 أرقام لتأكيد بريدك.";
  String get signup_send => "إرسال الرمز";
  String get signin_title => "تسجيل الدخول";
  String get signin_help => "أدخل بريدك وكلمة المرور.";
  String get have_account => "لديك حساب؟";
  String get new_here => "جديد في بلسم؟";
  String get create_account => "إنشاء حساب";
  String get otp_confirm_title => "أكّد بريدك";
  String get otp_sent_to => "أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى";
  String get otp_your_email => "بريدك الإلكتروني";
  String get otp_existing_note => "إذا كان لهذا البريد حساب بالفعل، فسنسجّل دخولك إليه.";
  String get signup_email_registered => "هذا البريد مسجَّل بالفعل. سجّل الدخول إلى حسابك.";
  String get fp_title => "إعادة تعيين كلمة المرور";
  String get fp_help => "أدخل بريدك الإلكتروني — سنرسل رمزًا لإعادة تعيين كلمة المرور.";
  String get fp_send => "إرسال الرمز";
  String get fp_code_label => "رمز إعادة التعيين";
  String get fp_new_pw => "كلمة المرور الجديدة";
  String get fp_reset => "إعادة تعيين كلمة المرور";
  String get fp_sent_help => "أرسلنا رمز إعادة التعيين إلى";
  String get fp_done => "تم";
  String get fp_success => "تم تحديث كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.";
  String get social_failed => "تعذّر تسجيل الدخول. حاول مرة أخرى.";
  String get social_unavailable => "طريقة الدخول هذه غير متاحة حاليًا. استخدم بريدك الإلكتروني.";
  String auth_locked_retry(String secs) => "الحساب مقفل مؤقتًا. حاول بعد $secs ثانية.";
  String get unlock_title => "افتح بلسم";
  String get unlock_help => "أدخل كلمة المرور التي عيّنتها على هذا الجهاز.";
  String get unlock_wrong => "كلمة مرور غير صحيحة.";
  String unlock_locked(String secs) => "محاولات كثيرة. حاول بعد $secs ثانية.";
  String get unlock_btn => "فتح";
  String get unlock_failed => "تعذّر فتح التطبيق الآن. حاول مرة أخرى.";
  String get remove_device_account => "إزالة هذا الحساب من هذا الجهاز";
  String get remove_device_confirm_title => "إزالة هذا الحساب وبياناته؟";
  String get remove_device_confirm_body => "هذا الحساب موجود على هذا الهاتف فقط. سيُحذف كل ما فيه ولا يمكن استعادته.";
  String get remove_device_confirm_btn => "إزالة";
  String get unlock_forgot => "نسيت كلمة المرور؟ ابدأ من جديد";
  String get unlock_forgot_confirm_body =>
      "بدون كلمة المرور لا يمكن فتح البيانات الموجودة على هذا الهاتف. البدء من جديد يحذفها نهائيًا.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'un_label':
        return un_label;
      case 'un_ph':
        return un_ph;
      case 'un_avail':
        return un_avail;
      case 'un_taken':
        return un_taken;
      case 'un_checking':
        return un_checking;
      case 'un_invalid':
        return un_invalid;
      case 'un_required':
        return un_required;
      case 'ph_terms_pre':
        return ph_terms_pre;
      case 'ph_terms_link':
        return ph_terms_link;
      case 'ph_terms_and':
        return ph_terms_and;
      case 'ph_priv_link':
        return ph_priv_link;
      case 'legal_terms_t':
        return legal_terms_t;
      case 'legal_priv_t':
        return legal_priv_t;
      case 'legal_updated':
        return legal_updated;
      case 'otp_resend':
        return otp_resend;
      case 'link_used_or_expired':
        return link_used_or_expired;
      case 'link_switch_title':
        return link_switch_title;
      case 'link_switch_body':
        return link_switch_body;
      case 'link_device_only':
        return link_device_only;
      case 'otp_in':
        return otp_in;
      case 'verify':
        return verify;
      case 'pw_label':
        return pw_label;
      case 'pw_ph':
        return pw_ph;
      case 'forgot_pw':
        return forgot_pw;
      case 'pw_signin':
        return pw_signin;
      case 'pw_signing_in':
        return pw_signing_in;
      case 'otp_verifying':
        return otp_verifying;
      case 'pw_invalid_creds':
        return pw_invalid_creds;
      case 'pw_min_hint':
        return pw_min_hint;
      case 'a11y_need_email':
        return a11y_need_email;
      case 'a11y_need_password':
        return a11y_need_password;
      case 'mode_online':
        return mode_online;
      case 'mode_device':
        return mode_device;
      case 'device_title':
        return device_title;
      case 'device_help':
        return device_help;
      case 'device_help_backup':
        return device_help_backup;
      case 'device_pw_label':
        return device_pw_label;
      case 'device_warning':
        return device_warning;
      case 'device_create':
        return device_create;
      case 'device_create_failed':
        return device_create_failed;
      case 'signup_title':
        return signup_title;
      case 'signup_help':
        return signup_help;
      case 'signup_send':
        return signup_send;
      case 'signin_title':
        return signin_title;
      case 'signin_help':
        return signin_help;
      case 'have_account':
        return have_account;
      case 'new_here':
        return new_here;
      case 'create_account':
        return create_account;
      case 'otp_confirm_title':
        return otp_confirm_title;
      case 'otp_sent_to':
        return otp_sent_to;
      case 'otp_your_email':
        return otp_your_email;
      case 'otp_existing_note':
        return otp_existing_note;
      case 'signup_email_registered':
        return signup_email_registered;
      case 'fp_title':
        return fp_title;
      case 'fp_help':
        return fp_help;
      case 'fp_send':
        return fp_send;
      case 'fp_code_label':
        return fp_code_label;
      case 'fp_new_pw':
        return fp_new_pw;
      case 'fp_reset':
        return fp_reset;
      case 'fp_sent_help':
        return fp_sent_help;
      case 'fp_done':
        return fp_done;
      case 'fp_success':
        return fp_success;
      case 'social_failed':
        return social_failed;
      case 'social_unavailable':
        return social_unavailable;
      case 'auth_locked_retry':
        return auth_locked_retry;
      case 'unlock_title':
        return unlock_title;
      case 'unlock_help':
        return unlock_help;
      case 'unlock_wrong':
        return unlock_wrong;
      case 'unlock_locked':
        return unlock_locked;
      case 'unlock_btn':
        return unlock_btn;
      case 'unlock_failed':
        return unlock_failed;
      case 'remove_device_account':
        return remove_device_account;
      case 'remove_device_confirm_title':
        return remove_device_confirm_title;
      case 'remove_device_confirm_body':
        return remove_device_confirm_body;
      case 'remove_device_confirm_btn':
        return remove_device_confirm_btn;
      case 'unlock_forgot':
        return unlock_forgot;
      case 'unlock_forgot_confirm_body':
        return unlock_forgot_confirm_body;
      default:
        return super[key];
    }
  }
}

class LinkStrings_ar extends LinkStrings {
  final Strings_ar _parent;
  const LinkStrings_ar(this._parent) : super(_parent);
  String get found_title => "لديك حساب في بلسم بالفعل";
  String found_body(String p) => "هذا البريد مستخدم في حساب بلسم. اربط $p به لتصل إلى يومياتك، أو أنشئ حسابًا منفصلًا.";
  String since(String monthYear) => "حساب في بلسم منذ $monthYear";
  String signs_in_with(String methods) => "طريقة الدخول الحالية: $methods";
  String get m_email_password => "البريد وكلمة المرور";
  String get m_email => "البريد";
  String get m_sep => "، ";
  String a11y_account(String email) => "الحساب $email";
  String get choice_group => "ماذا تريد أن تفعل؟";
  String get choice_link_title => "الربط بهذا الحساب";
  String choice_link_desc(String p) => "سجّل الدخول بـ $p من الآن. تبقى يومياتك كما هي.";
  String get recommended => "مُوصى به";
  String get choice_sep_title => "إنشاء حساب منفصل";
  String choice_sep_desc(String p) => "حساب جديد فارغ يسجّل الدخول بـ $p فقط. لا يتغير حسابك الحالي.";
  String get note_sep => "لا يتغير شيء قبل أن تؤكد في الخطوة التالية.";
  String get sending => "جارٍ إرسال الرمز…";
  String get use_other_google => "استخدام حساب Google آخر";
  String get verify_title => "تحقق من بريدك";
  String verify_body(String email) => "أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى $email. ينتهي خلال 10 دقائق.";
  String verify_body_hidden(String email) =>
      "إذا كان لـ $email حساب في بلسم، فقد أرسلنا إليه رمزًا من 6 أرقام. ينتهي خلال 10 دقائق.";
  String get a11y_check_email => "ابحث في بريدك عن الرمز المكوّن من 6 أرقام.";
  String verify_btn(String p) => "تأكيد وربط $p";
  String get checking => "جارٍ التحقق…";
  String get a11y_need_code => "أدخل الأرقام الستة للرمز.";
  String wrong_code(int n) =>
      "هذا الرمز غير صحيح. ${_plural(n, one: 'بقيت محاولة واحدة.', two: 'بقيت محاولتان.', few: 'بقيت $n محاولات.', many: 'بقيت $n محاولة.', other: 'بقيت $n محاولة.')}";
  String get wrong_code_last => "هذا الرمز غير صحيح. بقيت محاولة واحدة قبل إيقاف الربط مؤقتًا.";
  String get wrong_code_plain => "هذا الرمز غير صحيح. تحقق منه وحاول مرة أخرى.";
  String resend_in(String time) => "لم يصلك؟ تحقق من البريد غير المرغوب. إعادة الإرسال بعد $time";
  String get resend => "إعادة إرسال الرمز";
  String get resent => "أرسلنا رمزًا جديدًا.";
  String get network_inline => "تعذّر الاتصال. تحقق من الإنترنت ثم حاول مرة أخرى.";
  String linked_title(String p) => "تم ربط $p";
  String linked_body(String p) => "يمكنك الآن الدخول إلى بلسم بـ $p أيضًا. يومياتك كما تركتها.";
  String get a11y_done => "تم";
  String get row_email_password => "البريد وكلمة المرور";
  String get row_email => "البريد";
  String found_body_other(String email) =>
      "لهذا البريد حساب في بلسم بالفعل. يسجّل الدخول بحساب Google آخر ($email). استخدم حساب Google هذا بدلًا منه، أو أنشئ حسابًا منفصلًا.";
  String get found_body_other_plain =>
      "لهذا البريد حساب في بلسم بالفعل. يسجّل الدخول بحساب Google آخر. استخدم حساب Google هذا بدلًا منه، أو أنشئ حسابًا منفصلًا.";
  String m_google_as(String email) => "Google: $email";
  String get choice_replace_title => "استخدام حساب Google هذا بدلًا منه";
  String choice_replace_desc(String email) => "يحل محل $email في تسجيل الدخول. تبقى يومياتك كما هي.";
  String get choice_replace_desc_plain => "يحل محل حساب Google الآخر في تسجيل الدخول. تبقى يومياتك كما هي.";
  String get why_unverified =>
      "هذا العنوان ليس من Gmail ولا من Google Workspace. لذلك لا تستطيع Google تأكيد صاحبه. نرسل إليه رمزًا قبل الربط. لا يتغير شيء قبل التأكيد.";
  String get why_apple =>
      "لحماية سجلاتك الصحية، نرسل رمزًا إلى هذا البريد قبل إضافة طريقة دخول جديدة. لا يتغير شيء قبل التأكيد.";
  String get why_other =>
      "لأن هذا يغيّر طريقة دخولك، نرسل رمزًا إلى بريد حسابك في بلسم أولًا. لا يتغير شيء قبل التأكيد.";
  String get replaced_title => "تم تغيير حساب Google";
  String get row_old_google => "Google · لم يعد يُستخدم";
  String get removed_badge => "أُزيل";
  String a11y_method_removed(String method) => "$method، أُزيل";
  String get resent_maybe => "إن كان للبريد حساب، أرسلنا رمزًا جديدًا.";
  String get use_other_email => "استخدام بريد آخر";
  String get new_create => "أنا جديد: إنشاء حساب";
  String get dialog_title => "سجّلت الدخول إلى حسابك الحالي في بلسم";
  String dialog_linked(String p) => "تم ربط $p.";
  String dialog_body(String p, String email) => "يمكنك الدخول بـ $p أو ببريدك. أرسلنا رسالة تنبيه إلى $email.";
  String dialog_body_plain(String p) => "يمكنك الدخول بـ $p أو ببريدك. أرسلنا رسالة تنبيه إلى بريد حسابك.";
  String get ways_heading => "طرق الدخول";
  String get new_badge => "جديد";
  String a11y_method_new(String method) => "$method، جديد";
  String get linked_note =>
      "أرسلنا رسالة إلى بريدك لإعلامك بالربط. إن لم تكن أنت، ألغِ الربط من الملف الشخصي › بيانات الحساب › الحسابات المرتبطة.";
  String get continue_to => "متابعة إلى بلسم";
  String get sep_title => "إنشاء حساب منفصل؟";
  String get sep_intro => "قبل أن نبدأ، هذا ما يعنيه:";
  String get sep_empty => "يبدأ فارغًا: لا ملفات شخصية ولا سجلات ولا أدوية ولا مرفقات.";
  String sep_signin(String p) => "يسجّل الدخول بـ $p فقط. حسابك الحالي لا يتغير.";
  String get sep_apart => "يبقى الحسابان منفصلين. لا ننقل شيئًا بينهما.";
  String sep_mail(String email) => "رسائل الحسابين تصل إلى $email.";
  String get sep_ack => "أفهم أن الحساب الجديد يبدأ فارغًا";
  String get sep_blocked => "أكّد أولًا أنك تفهم أن الحساب الجديد يبدأ فارغًا.";
  String get sep_create => "إنشاء حساب فارغ";
  String get creating => "جارٍ إنشاء الحساب…";
  String get sep_link_instead => "الربط بحسابي الحالي";
  String p_inuse_title(String p) => "حساب $p هذا مستخدم";
  String get p_inuse_body => "هذا الحساب يسجّل الدخول إلى حساب آخر في بلسم، فلا يمكن ربطه هنا.";
  String get p_locked_title => "أوقفنا الربط مؤقتًا";
  String get p_locked_body =>
      "محاولات كثيرة برمز خاطئ. أوقفنا الربط 15 دقيقة لحماية حسابك. يمكنك الدخول بالبريد وكلمة المرور في هذه الأثناء.";
  String p_locked_timer(String time) => "يمكنك المحاولة بعد $time";
  String get signin_email_pw => "الدخول بالبريد وكلمة المرور";
  String get p_expired_title => "توقف الربط";
  String p_expired_body(String p) => "لحمايتك، يتوقف الربط بعد 10 دقائق. سجّل الدخول بـ $p لتبدأ من جديد.";
  String p_expired_a(String p) => "تسجيل الدخول بـ $p مجددًا";
  String get p_network_title => "تعذّر الاتصال";
  String get p_network_body => "تحقق من الإنترنت ثم حاول مرة أخرى. لم نرسل رمزًا بعد.";
  String get try_again => "حاول مرة أخرى";
  String get nothing_changed => "لم يُربط شيء ولم يتغير شيء في حسابك.";
  String get ask_title => "هل استخدمت بلسم من قبل؟";
  String get ask_body => "اخترت إخفاء بريدك، فأعطتنا Apple عنوانًا خاصًا. لذلك لا نعرف إن كان لديك حساب في بلسم.";
  String get ask_group => "هل لديك حساب؟";
  String get ask_new_title => "أنا جديد في بلسم";
  String get ask_new_desc => "ننشئ حسابًا جديدًا يسجّل الدخول بـ Apple.";
  String get ask_have_title => "لدي حساب في بلسم";
  String get ask_have_desc => "اربط Apple به لتصل إلى يومياتك. يبقى بريدك مخفيًا.";
  String get ask_blocked => "اختر إجابة للمتابعة.";
  String get email_title => "ما البريد الذي يستخدمه حسابك في بلسم؟";
  String get email_body =>
      "إن كان له حساب في بلسم، نرسل إليه رمزًا لنتأكد أنه أنت. يبقى عنوان Apple الخاص مخفيًا عن الجميع.";
  String get email_label => "البريد الإلكتروني";
  String get email_invalid => "لا يبدو هذا بريدًا إلكترونيًا. تحقق منه وحاول مرة أخرى.";
  String get send_code => "إرسال الرمز";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'found_title':
        return found_title;
      case 'found_body':
        return found_body;
      case 'since':
        return since;
      case 'signs_in_with':
        return signs_in_with;
      case 'm_email_password':
        return m_email_password;
      case 'm_email':
        return m_email;
      case 'm_sep':
        return m_sep;
      case 'a11y_account':
        return a11y_account;
      case 'choice_group':
        return choice_group;
      case 'choice_link_title':
        return choice_link_title;
      case 'choice_link_desc':
        return choice_link_desc;
      case 'recommended':
        return recommended;
      case 'choice_sep_title':
        return choice_sep_title;
      case 'choice_sep_desc':
        return choice_sep_desc;
      case 'note_sep':
        return note_sep;
      case 'sending':
        return sending;
      case 'use_other_google':
        return use_other_google;
      case 'verify_title':
        return verify_title;
      case 'verify_body':
        return verify_body;
      case 'verify_body_hidden':
        return verify_body_hidden;
      case 'a11y_check_email':
        return a11y_check_email;
      case 'verify_btn':
        return verify_btn;
      case 'checking':
        return checking;
      case 'a11y_need_code':
        return a11y_need_code;
      case 'wrong_code':
        return wrong_code;
      case 'wrong_code_last':
        return wrong_code_last;
      case 'wrong_code_plain':
        return wrong_code_plain;
      case 'resend_in':
        return resend_in;
      case 'resend':
        return resend;
      case 'resent':
        return resent;
      case 'network_inline':
        return network_inline;
      case 'linked_title':
        return linked_title;
      case 'linked_body':
        return linked_body;
      case 'a11y_done':
        return a11y_done;
      case 'row_email_password':
        return row_email_password;
      case 'row_email':
        return row_email;
      case 'found_body_other':
        return found_body_other;
      case 'found_body_other_plain':
        return found_body_other_plain;
      case 'm_google_as':
        return m_google_as;
      case 'choice_replace_title':
        return choice_replace_title;
      case 'choice_replace_desc':
        return choice_replace_desc;
      case 'choice_replace_desc_plain':
        return choice_replace_desc_plain;
      case 'why_unverified':
        return why_unverified;
      case 'why_apple':
        return why_apple;
      case 'why_other':
        return why_other;
      case 'replaced_title':
        return replaced_title;
      case 'row_old_google':
        return row_old_google;
      case 'removed_badge':
        return removed_badge;
      case 'a11y_method_removed':
        return a11y_method_removed;
      case 'resent_maybe':
        return resent_maybe;
      case 'use_other_email':
        return use_other_email;
      case 'new_create':
        return new_create;
      case 'dialog_title':
        return dialog_title;
      case 'dialog_linked':
        return dialog_linked;
      case 'dialog_body':
        return dialog_body;
      case 'dialog_body_plain':
        return dialog_body_plain;
      case 'ways_heading':
        return ways_heading;
      case 'new_badge':
        return new_badge;
      case 'a11y_method_new':
        return a11y_method_new;
      case 'linked_note':
        return linked_note;
      case 'continue_to':
        return continue_to;
      case 'sep_title':
        return sep_title;
      case 'sep_intro':
        return sep_intro;
      case 'sep_empty':
        return sep_empty;
      case 'sep_signin':
        return sep_signin;
      case 'sep_apart':
        return sep_apart;
      case 'sep_mail':
        return sep_mail;
      case 'sep_ack':
        return sep_ack;
      case 'sep_blocked':
        return sep_blocked;
      case 'sep_create':
        return sep_create;
      case 'creating':
        return creating;
      case 'sep_link_instead':
        return sep_link_instead;
      case 'p_inuse_title':
        return p_inuse_title;
      case 'p_inuse_body':
        return p_inuse_body;
      case 'p_locked_title':
        return p_locked_title;
      case 'p_locked_body':
        return p_locked_body;
      case 'p_locked_timer':
        return p_locked_timer;
      case 'signin_email_pw':
        return signin_email_pw;
      case 'p_expired_title':
        return p_expired_title;
      case 'p_expired_body':
        return p_expired_body;
      case 'p_expired_a':
        return p_expired_a;
      case 'p_network_title':
        return p_network_title;
      case 'p_network_body':
        return p_network_body;
      case 'try_again':
        return try_again;
      case 'nothing_changed':
        return nothing_changed;
      case 'ask_title':
        return ask_title;
      case 'ask_body':
        return ask_body;
      case 'ask_group':
        return ask_group;
      case 'ask_new_title':
        return ask_new_title;
      case 'ask_new_desc':
        return ask_new_desc;
      case 'ask_have_title':
        return ask_have_title;
      case 'ask_have_desc':
        return ask_have_desc;
      case 'ask_blocked':
        return ask_blocked;
      case 'email_title':
        return email_title;
      case 'email_body':
        return email_body;
      case 'email_label':
        return email_label;
      case 'email_invalid':
        return email_invalid;
      case 'send_code':
        return send_code;
      default:
        return super[key];
    }
  }
}

class BootStrings_ar extends BootStrings {
  final Strings_ar _parent;
  const BootStrings_ar(this._parent) : super(_parent);
  String get boot_preparing => "نُجهّز سجلّك الصحي";
  String get lost_t => "لا يمكن فتح بياناتك السابقة";
  String lost_b(String app) =>
      "لا يستطيع هذا الإصدار من $app فتح البيانات المحفوظة على هذا الهاتف. لم نحذف أي شيء. حسابك لم يتأثر، ويمكنك تسجيل الدخول مرة أخرى وبدء سجل صحي جديد.";
  String get lost_start => "البدء من جديد";
  String get lost_confirm_t => "البدء من جديد؟";
  String lost_confirm_b(String app) => "سيبدأ $app فارغًا على هذا الهاتف. لن نحذف بياناتك القديمة، لكن لا يمكن فتحها.";
  String get lost_confirm_yes => "نعم، ابدأ من جديد";
  String get lost_cancel => "إلغاء";
  String get lost_unavailable => "تعذّر فتح سجلك الصحي على هذا الهاتف. أغلق التطبيق وافتحه مجددًا.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'boot_preparing':
        return boot_preparing;
      case 'lost_t':
        return lost_t;
      case 'lost_b':
        return lost_b;
      case 'lost_start':
        return lost_start;
      case 'lost_confirm_t':
        return lost_confirm_t;
      case 'lost_confirm_b':
        return lost_confirm_b;
      case 'lost_confirm_yes':
        return lost_confirm_yes;
      case 'lost_cancel':
        return lost_cancel;
      case 'lost_unavailable':
        return lost_unavailable;
      default:
        return super[key];
    }
  }
}

class CareStrings_ar extends CareStrings {
  final Strings_ar _parent;
  const CareStrings_ar(this._parent) : super(_parent);
  String get loc_off => "خدمة الموقع متوقفة على هذا الهاتف.";
  String get loc_denied => "يحتاج بلسم إلى إذن لاستخدام موقعك.";
  String loc_unavailable(Gender gender) =>
      "تعذّر تحديد موقعك. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى في مكان مفتوح.";
  String get loc_settings => "الإعدادات";
  String get to_home => "العودة للرئيسية";
  String get care_intro => "الأشخاص والأماكن التي ترعاك — أطباء وممرضون وصيدليات ومن يعتني بك وغيرهم.";
  String get care_find => "ابحث عن رعاية قريبة";
  String get map_nearby => "رعاية قريبة";
  String get map_search_ph => "ابحث عن عيادة أو صيدلية…";
  String get map_all => "الكل";
  String get map_type_a11y => "نوع المكان";
  String get map_download_a11y => "تنزيل الخريطة للاستخدام دون اتصال";
  String get map_credits_a11y => "مصادر الخريطة";
  String get map_distance => "منك";
  String map_a11y_place(String name, String type) => "$name، $type";
  String map_a11y_place_far(String name, String type, String distance) => "$name، $type، على بُعد $distance";
  String get map_call => "اتصال";
  String get map_directions => "اتجاهات";
  String get map_list => "قائمة";
  String get map_map => "خريطة";
  String get map_no_results => "لا توجد أماكن";
  String get map_no_res_h => "جرّب بحثًا أو تصنيفًا آخر.";
  String get map_search_area => "ابحث في هذه المنطقة";
  String get map_zoomed_out => "قرّب لعرض الأماكن";
  String get map_zoomed_out_h => "نبحث في المنطقة التي تراها على الخريطة.";
  String map_n_types(String n) => "$n أنواع";
  String get map_clear => "مسح البحث";
  String get care_empty => "لا يوجد فريق رعاية بعد";
  String care_add_help(Gender gender) => "${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} الأطباء والصيدليات ومقدّمي الرعاية الذين تتعامل${_select(gender, {
            'female': 'ين',
            'other': ''
          })} معهم. كل ما ${_select(gender, {'female': 'تضيفينه', 'other': 'تضيفه'})} يبقى على هذا الجهاز.";
  String care_add_help_backup(Gender gender) => "${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} الأطباء والصيدليات ومقدّمي الرعاية الذين تتعامل${_select(gender, {
            'female': 'ين',
            'other': ''
          })} معهم. كل ما ${_select(gender, {
            'female': 'تضيفينه',
            'other': 'تضيفه'
          })} يبقى على هذا الجهاز، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get care_search_ph => "ابحث بالاسم أو التخصص أو العيادة";
  String get care_all => "الكل";
  String get care_no_match => "لا توجد نتائج";
  String care_no_match_h(Gender gender) => "جرّب${_select(gender, {
            'female': 'ي',
            'other': ''
          })} اسمًا آخر، أو ${_select(gender, {'female': 'أضيفيه', 'other': 'أضفه'})} بنفسك.";
  String get care_import => "من جهات الاتصال";
  String get care_import_title => "مراجعة جهات الاتصال";
  String care_import_note(Gender gender) =>
      "راجع${_select(gender, {'female': 'ي', 'other': ''})} نوع كل جهة اتصال، ثم ${_select(gender, {
            'female': 'أضيفيها',
            'other': 'أضفها'
          })}. نحفظ سجلات فريق الرعاية في حسابك في بلسم، فتبقى لديك إذا فقدت${_select(gender, {
            'female': 'ِ',
            'other': ''
          })} هذا الهاتف.";
  String care_import_note_backup(Gender gender) =>
      "راجع${_select(gender, {'female': 'ي', 'other': ''})} نوع كل جهة اتصال، ثم ${_select(gender, {
            'female': 'أضيفيها',
            'other': 'أضفها'
          })}. تبقى على جهازك، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get care_import_pick => "الاختيار من جهات الاتصال";
  String get care_import_more => "اختيار المزيد من جهات الاتصال";
  String get care_import_empty => "لم تختر جهات اتصال بعد.";
  String care_import_empty_h(Gender gender) =>
      "افتح${_select(gender, {'female': 'ي', 'other': ''})} جهات اتصال هاتفك لاختيار الأشخاص والأماكن التي ترعاك.";
  String get care_import_search => "ابحث في جهات الاتصال";
  String care_import_count(String n) => "جهات الاتصال · $n";
  String get care_import_select_all => "تحديد الكل";
  String get care_import_clear => "إلغاء التحديد";
  String get care_import_no_match => "لا توجد جهات اتصال مطابقة.";
  String get care_import_on_team => "في فريقك";
  String care_import_fab(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} من جهات الاتصال";
  String care_import_banner(String n, Gender gender) =>
      "أُضيف $n إلى فريق الرعاية. اضغط${_select(gender, {'female': 'ي', 'other': ''})} تعديل لإضافة التخصص والعنوان.";
  String care_import_manual(Gender gender) =>
      "ليس في جهات الاتصال؟ ${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} يدويًا";
  String care_import_none(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} جهات اتصال";
  String get care_import_unavailable => "جهات الاتصال غير متاحة هنا. يمكنك كتابة البيانات بنفسك.";
  String care_import_cta(String n) => "إضافة $n إلى فريق الرعاية";
  String care_add(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} لفريق الرعاية";
  String get care_call => "اتصال";
  String get care_remove => "حذف";
  String get care_t_doctor => "طبيب";
  String get care_t_nurse => "ممرض/ة";
  String get care_t_carer => "مقدّم رعاية";
  String get care_t_pharmacy => "صيدلية";
  String get care_t_lab => "مختبر";
  String get care_t_physio => "علاج طبيعي";
  String get care_t_clinic => "عيادة";
  String get care_t_other => "أخرى";
  String get care_add_title => "إضافة مقدّم رعاية";
  String get care_add_note => "الاسم فقط مطلوب. ما تضيفه يبقى على جهازك.";
  String get care_add_note_backup =>
      "الاسم فقط مطلوب. ما تضيفه يبقى على جهازك، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get care_f_type => "النوع";
  String get care_f_name => "الاسم";
  String get care_ph_name_person => "د. سارة كمال";
  String get care_ph_name_place => "صيدلية الشفاء";
  String get care_f_specialty => "التخصص";
  String get care_f_services => "الخدمات";
  String get care_ph_specialty => "طب باطني";
  String get care_ph_services => "توصيل، قياس ضغط";
  String get care_s_contact => "التواصل";
  String get care_f_phone => "رقم الهاتف";
  String get care_f_phone2 => "رقم آخر (اختياري)";
  String get care_ph_phone2 => "هاتف العيادة";
  String get care_f_email => "البريد الإلكتروني";
  String get care_s_clinic => "العيادة";
  String get care_s_location => "الموقع";
  String get care_f_clinic => "العيادة أو المستشفى";
  String get care_f_branch => "الفرع أو المجموعة";
  String get care_ph_clinic => "مركز بلسم الطبي";
  String get care_f_address => "العنوان";
  String get care_ph_address => "12 شارع 9، المعادي، القاهرة";
  String get care_f_notes => "ملاحظات";
  String get care_ph_notes => "مواعيد العمل، من أرسلك إليه…";
  String get care_save => "حفظ";
  String get care_saved => "أُضيف إلى فريق الرعاية";
  String get care_removed => "حُذف من فريق الرعاية";
  String care_save_failed(Gender gender) =>
      "تعذّر الحفظ. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get care_edit_title => "تعديل البيانات";
  String get care_save_changes => "حفظ التغييرات";
  String get care_edit => "تعديل";
  String get care_f_map => "رابط الموقع (اختياري)";
  String get care_ph_map => "https://maps.app.goo.gl/…";
  String get care_map_help => "في الخرائط: مشاركة ← نسخ الرابط.";
  String get care_map_bad => "الرابط غير صحيح. انسخه من خرائط Google أو Apple.";
  String get care_paste => "لصق";
  String get care_directions => "الاتجاهات";
  String get care_delete => "حذف من فريق الرعاية";
  String care_delete_q(String name) => "حذف $name من فريق رعايتك؟";
  String get care_delete_h => "سنحذف البيانات والملفات المرفقة من جهازك.";
  String get care_keep => "إبقاء";
  String get care_attach_file => "إرفاق ملف";
  String get care_manage_files => "إدارة الملفات";
  String get care_files_done => "تم";
  String get care_files_head => "بطاقة العمل والملفات";
  String get care_attach => "إرفاق";
  String get care_attach_empty => "أرفق بطاقة العمل أو صورة";
  String get care_attach_empty_h => "صور أو فيديو أو PDF";
  String care_link_opens(Gender gender) => "افتح${_select(gender, {'female': 'ي', 'other': ''})} الرابط على";
  String get care_link_remove => "إزالة الرابط إلى";
  String get care_attach_add => "إضافة";
  String map_found_count(int n) =>
      "${_plural(n, zero: 'لا أماكن قريبة', one: 'مكان واحد بالقرب منك', two: 'مكانان بالقرب منك', few: '$n أماكن بالقرب منك', many: '$n مكانًا بالقرب منك', other: '$n مكان بالقرب منك')}";
  String get type_hospital => "مستشفيات";
  String get type_clinic => "عيادات";
  String get type_dentist => "أطباء أسنان";
  String get type_pharmacy => "صيدليات";
  String get type_lab => "مختبرات";
  String get type_scan => "مراكز أشعة";
  String get type_store => "أدوات طبية";
  String get type_store_a11y => "متاجر الأدوات الطبية";
  String map_a11y_cluster(int n) =>
      "${_plural(n, one: 'مكان واحد هنا', two: 'مكانان هنا', few: '$n أماكن هنا', many: '$n مكانًا هنا', other: '$n مكان هنا')}";
  String get map_a11y_zoom => "التكبير";
  String map_a11y_pin(String type) => "علامة على الخريطة: $type";
  String get map_a11y_canvas => "خريطة الرعاية القريبة. تعرض القائمة الأماكن نفسها بأسمائها.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'loc_off':
        return loc_off;
      case 'loc_denied':
        return loc_denied;
      case 'loc_unavailable':
        return loc_unavailable;
      case 'loc_settings':
        return loc_settings;
      case 'to_home':
        return to_home;
      case 'care_intro':
        return care_intro;
      case 'care_find':
        return care_find;
      case 'map_nearby':
        return map_nearby;
      case 'map_search_ph':
        return map_search_ph;
      case 'map_all':
        return map_all;
      case 'map_type_a11y':
        return map_type_a11y;
      case 'map_download_a11y':
        return map_download_a11y;
      case 'map_credits_a11y':
        return map_credits_a11y;
      case 'map_distance':
        return map_distance;
      case 'map_a11y_place':
        return map_a11y_place;
      case 'map_a11y_place_far':
        return map_a11y_place_far;
      case 'map_call':
        return map_call;
      case 'map_directions':
        return map_directions;
      case 'map_list':
        return map_list;
      case 'map_map':
        return map_map;
      case 'map_no_results':
        return map_no_results;
      case 'map_no_res_h':
        return map_no_res_h;
      case 'map_search_area':
        return map_search_area;
      case 'map_zoomed_out':
        return map_zoomed_out;
      case 'map_zoomed_out_h':
        return map_zoomed_out_h;
      case 'map_n_types':
        return map_n_types;
      case 'map_clear':
        return map_clear;
      case 'care_empty':
        return care_empty;
      case 'care_add_help':
        return care_add_help;
      case 'care_add_help_backup':
        return care_add_help_backup;
      case 'care_search_ph':
        return care_search_ph;
      case 'care_all':
        return care_all;
      case 'care_no_match':
        return care_no_match;
      case 'care_no_match_h':
        return care_no_match_h;
      case 'care_import':
        return care_import;
      case 'care_import_title':
        return care_import_title;
      case 'care_import_note':
        return care_import_note;
      case 'care_import_note_backup':
        return care_import_note_backup;
      case 'care_import_pick':
        return care_import_pick;
      case 'care_import_more':
        return care_import_more;
      case 'care_import_empty':
        return care_import_empty;
      case 'care_import_empty_h':
        return care_import_empty_h;
      case 'care_import_search':
        return care_import_search;
      case 'care_import_count':
        return care_import_count;
      case 'care_import_select_all':
        return care_import_select_all;
      case 'care_import_clear':
        return care_import_clear;
      case 'care_import_no_match':
        return care_import_no_match;
      case 'care_import_on_team':
        return care_import_on_team;
      case 'care_import_fab':
        return care_import_fab;
      case 'care_import_banner':
        return care_import_banner;
      case 'care_import_manual':
        return care_import_manual;
      case 'care_import_none':
        return care_import_none;
      case 'care_import_unavailable':
        return care_import_unavailable;
      case 'care_import_cta':
        return care_import_cta;
      case 'care_add':
        return care_add;
      case 'care_call':
        return care_call;
      case 'care_remove':
        return care_remove;
      case 'care_t_doctor':
        return care_t_doctor;
      case 'care_t_nurse':
        return care_t_nurse;
      case 'care_t_carer':
        return care_t_carer;
      case 'care_t_pharmacy':
        return care_t_pharmacy;
      case 'care_t_lab':
        return care_t_lab;
      case 'care_t_physio':
        return care_t_physio;
      case 'care_t_clinic':
        return care_t_clinic;
      case 'care_t_other':
        return care_t_other;
      case 'care_add_title':
        return care_add_title;
      case 'care_add_note':
        return care_add_note;
      case 'care_add_note_backup':
        return care_add_note_backup;
      case 'care_f_type':
        return care_f_type;
      case 'care_f_name':
        return care_f_name;
      case 'care_ph_name_person':
        return care_ph_name_person;
      case 'care_ph_name_place':
        return care_ph_name_place;
      case 'care_f_specialty':
        return care_f_specialty;
      case 'care_f_services':
        return care_f_services;
      case 'care_ph_specialty':
        return care_ph_specialty;
      case 'care_ph_services':
        return care_ph_services;
      case 'care_s_contact':
        return care_s_contact;
      case 'care_f_phone':
        return care_f_phone;
      case 'care_f_phone2':
        return care_f_phone2;
      case 'care_ph_phone2':
        return care_ph_phone2;
      case 'care_f_email':
        return care_f_email;
      case 'care_s_clinic':
        return care_s_clinic;
      case 'care_s_location':
        return care_s_location;
      case 'care_f_clinic':
        return care_f_clinic;
      case 'care_f_branch':
        return care_f_branch;
      case 'care_ph_clinic':
        return care_ph_clinic;
      case 'care_f_address':
        return care_f_address;
      case 'care_ph_address':
        return care_ph_address;
      case 'care_f_notes':
        return care_f_notes;
      case 'care_ph_notes':
        return care_ph_notes;
      case 'care_save':
        return care_save;
      case 'care_saved':
        return care_saved;
      case 'care_removed':
        return care_removed;
      case 'care_save_failed':
        return care_save_failed;
      case 'care_edit_title':
        return care_edit_title;
      case 'care_save_changes':
        return care_save_changes;
      case 'care_edit':
        return care_edit;
      case 'care_f_map':
        return care_f_map;
      case 'care_ph_map':
        return care_ph_map;
      case 'care_map_help':
        return care_map_help;
      case 'care_map_bad':
        return care_map_bad;
      case 'care_paste':
        return care_paste;
      case 'care_directions':
        return care_directions;
      case 'care_delete':
        return care_delete;
      case 'care_delete_q':
        return care_delete_q;
      case 'care_delete_h':
        return care_delete_h;
      case 'care_keep':
        return care_keep;
      case 'care_attach_file':
        return care_attach_file;
      case 'care_manage_files':
        return care_manage_files;
      case 'care_files_done':
        return care_files_done;
      case 'care_files_head':
        return care_files_head;
      case 'care_attach':
        return care_attach;
      case 'care_attach_empty':
        return care_attach_empty;
      case 'care_attach_empty_h':
        return care_attach_empty_h;
      case 'care_link_opens':
        return care_link_opens;
      case 'care_link_remove':
        return care_link_remove;
      case 'care_attach_add':
        return care_attach_add;
      case 'map_found_count':
        return map_found_count;
      case 'type_hospital':
        return type_hospital;
      case 'type_clinic':
        return type_clinic;
      case 'type_dentist':
        return type_dentist;
      case 'type_pharmacy':
        return type_pharmacy;
      case 'type_lab':
        return type_lab;
      case 'type_scan':
        return type_scan;
      case 'type_store':
        return type_store;
      case 'type_store_a11y':
        return type_store_a11y;
      case 'map_a11y_cluster':
        return map_a11y_cluster;
      case 'map_a11y_zoom':
        return map_a11y_zoom;
      case 'map_a11y_pin':
        return map_a11y_pin;
      case 'map_a11y_canvas':
        return map_a11y_canvas;
      default:
        return super[key];
    }
  }
}

class CheckinStrings_ar extends CheckinStrings {
  final Strings_ar _parent;
  const CheckinStrings_ar(this._parent) : super(_parent);
  String get latest => "آخر القراءات";
  String get unit_bp => "ملم زئبق";
  String get unit_glu => "مجم/دل";
  String get unit_kg => "كجم";
  String get bp_normal => "ضمن المعدل";
  String get bp_high => "مرتفع قليلًا";
  String q_mood_h(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} الوجه الأقرب لحالتك.";
  String mood_1(Gender gender) => "سيئ${_select(gender, {'female': 'ة', 'other': ''})} جدًا";
  String mood_2(Gender gender) => "ضعيف${_select(gender, {'female': 'ة', 'other': ''})}";
  String mood_3(Gender gender) => "عادي${_select(gender, {'female': 'ة', 'other': ''})}";
  String mood_4(Gender gender) => "جيد${_select(gender, {'female': 'ة', 'other': ''})}";
  String mood_5(Gender gender) => "ممتاز${_select(gender, {'female': 'ة', 'other': ''})}";
  String get q_bp_t => "كم ضغط دمك؟";
  String q_bp_h(Gender gender) => "اضغط${_select(gender, {
            'female': 'ي',
            'other': ''
          })} على الرقم ثم استخدم${_select(gender, {'female': 'ي', 'other': ''})} لوحة الأرقام.";
  String get sys => "الانقباضي";
  String get dia => "الانبساطي";
  String get q_glu_t => "وكم نسبة السكر؟";
  String q_glu_h(Gender gender) => "أدخل${_select(gender, {'female': 'ي', 'other': ''})} القراءة من جهاز قياس السكر.";
  String get glu_fast => "على الريق";
  String get glu_meal => "بعد الأكل";
  String get glu_random => "عشوائي";
  String q_med_t(Gender gender) => "هل أخذت${_select(gender, {'female': 'ِ', 'other': ''})} أدويتك؟";
  String q_med_h(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على كل دواء ${_select(gender, {
            'female': 'أخذتِه',
            'other': 'أخذته'
          })} اليوم.";
  String get q_sym_t => "هل لديك ألم أو أعراض؟";
  String get pain_0 => "لا ألم";
  String get pain_mild => "خفيف";
  String get pain_mod => "متوسط";
  String get pain_sev => "شديد";
  String get pain_worst => "الأسوأ";
  String get note_lbl => "أي شيء آخر؟ (اختياري)";
  String note_ph(Gender gender) => "اكتب${_select(gender, {'female': 'ي', 'other': ''})} ملاحظة لطبيبك…";
  String get s_none => "لا شيء";
  String get view_trends => "عرض الرسوم";
  String get trends => "الرسوم البيانية";
  String get range_w => "أسبوع";
  String get range_m => "شهر";
  String get range_3m => "3 أشهر";
  String get trend_all_metrics => "الكل";
  String trend_n_metrics(String n) => "تم اختيار $n";
  String get avg => "متوسط";
  String get no_checkins => "لا توجد متابعات بعد";
  String get no_readings => "لا توجد قراءات في هذه الفترة";
  String get symptoms => "الأعراض";
  String symptoms_n(String n) => "أعراض: $n";
  String get ql_title => "لنبدأ المتابعة";
  String get ql_search => "بحث";
  String ql_logging_for(Gender gender) => "${_select(gender, {'female': 'تسجّلين', 'other': 'تسجّل'})} لـ";
  String ql_self_hint(Gender gender) => "لتسجّل${_select(gender, {
            'female': 'ي',
            'other': ''
          })} لنفسك، ${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} ملفك من أعلى الشاشة الرئيسية.";
  String get ql_no_results => "لا توجد نتائج";
  String get ql_vitals => "العلامات الحيوية";
  String get ql_wellbeing => "الحالة العامة";
  String ql_add_document(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} مستندًا";
  String get full_checkin => "المتابعة الكاملة";
  String get ql_full_sub => "المزاج · ضغط الدم · السكر · الأدوية";
  String get a11y_ql_full_sub => "المزاج وضغط الدم والسكر والأدوية";
  String quick_log_or(Gender gender) => "أو سجّل${_select(gender, {'female': 'ي', 'other': ''})} قراءة واحدة";
  String get ql_save => "حفظ";
  String get ql_saved => "تم الحفظ";
  String ql_save_hint(Gender gender) => "أكمل${_select(gender, {'female': 'ي', 'other': ''})} البيانات الناقصة للحفظ.";
  String continue_blocked(Gender gender) => "أكمل${_select(gender, {'female': 'ي', 'other': ''})} هذه الخطوة للمتابعة.";
  String err_sys(int min, int max, Gender gender) =>
      "الانقباضي (الرقم العلوي): أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max.";
  String err_dia(int min, int max, Gender gender) =>
      "الانبساطي (الرقم السفلي): أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max.";
  String get err_bp_order => "يجب أن يكون الانقباضي (الرقم العلوي) أكبر من الانبساطي (الرقم السفلي).";
  String err_glucose(int min, int max, Gender gender) =>
      "مستوى السكر: أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max.";
  String err_weight(String min, String max, Gender gender) =>
      "الوزن: أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max كجم.";
  String err_spo2(int min, int max, Gender gender) =>
      "نسبة الأكسجين: أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max.";
  String err_pulse(int min, int max, Gender gender) =>
      "معدل النبض: أدخل${_select(gender, {'female': 'ي', 'other': ''})} من $min إلى $max.";
  String get ql_discard_title => "تجاهل هذا التسجيل؟";
  String get ql_discard_body => "لن يُحفظ ما أدخلته.";
  String get ql_discard => "تجاهل";
  String get ql_keep_editing => "متابعة التعديل";
  String ql_edit_title(String what) => "تعديل · $what";
  String get ql_delete_entry => "حذف هذا التسجيل";
  String get body_location => "أين يؤلمك؟";
  String get body_view_front => "أمامي";
  String get body_view_back => "خلفي";
  String body_tap(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على مكان الألم";
  String get body_layer => "الطبقة";
  String body_layer_locked(Gender gender) => "امسح${_select(gender, {'female': 'ي', 'other': ''})} الكل لتغيير الطبقة";
  String body_remove(String label) => "إزالة $label";
  String get body_clear_all => "مسح الكل";
  String get body_map_a11y => "رسم توضيحي للجسم. اختر المناطق من القائمة.";
  String get body_marked => "المناطق المحددة";
  String get rec_delete => "حذف السجل";
  String rec_del_body_one(String day, String time) => "سيُحذف هذا السجل من $day، $time. لا يمكن التراجع عن ذلك.";
  String rec_del_body_n(String day) => "ستُحذف هذه السجلات من $day. لا يمكن التراجع عن ذلك.";
  String rec_count(int n) =>
      "${_plural(n, zero: 'لا سجلات', one: 'سجل واحد', two: 'سجلين', few: '$n سجلات', many: '$n سجلًا', other: '$n سجل')}";
  String get rec_select_title => "تحديد السجلات";
  String get day_empty => "لا توجد سجلات في هذا اليوم.";
  String get list_sep => "، ";
  String get list_mid => " · ";
  String pain_n(String n) => "$n/10";
  String pain_n_where(String n, String where) => "$n/10 · $where";
  String labeled_where(String label, String where) => "$label · $where";
  String reading_unit(String n, String unit) => "$n $unit";
  String reading_unit_ctx(String n, String unit, String ctx) => "$n $unit · $ctx";
  String bp_pair(String sys, String dia) => "$sys/$dia";
  String get cond_icd10_hint => "رمز ICD-10 (اختياري)";
  String get cond_onset_hint => "سنة البداية";
  String get q_vitals_t => "علاماتك الحيوية";
  String q_vitals_h(Gender gender) => "أدخل${_select(gender, {
            'female': 'ي',
            'other': ''
          })} أي قراءات ${_select(gender, {'female': 'أخذتِها', 'other': 'أخذتها'})} اليوم — كلها اختيارية.";
  String get unit_spo2 => "%";
  String get unit_bpm => "نبضة/د";
  String get pulse_count => "عُدّ نبضك معي";
  String pulse_how(Gender gender) =>
      "ضع${_select(gender, {'female': 'ي', 'other': ''})} إصبعين على معصمك أو جانب رقبتك. اضغط${_select(gender, {
            'female': 'ي',
            'other': ''
          })} على الدائرة مع كل نبضة. يبدأ عدّ 15 ثانية عند أول ضغطة.";
  String get pulse_keep => "استمر في الضغط على الدائرة مع كل نبضة.";
  String get pulse_beat => "نبضة";
  String pulse_left(String n) => "$n ث متبقية";
  String pulse_start(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} للبدء";
  String get pulse_type => "إدخال الرقم يدويًا";
  String get sym_headache => "صداع";
  String get sym_dizzy => "دوخة";
  String get sym_fatigue => "إرهاق";
  String get sym_blurred_vision => "تشوش الرؤية";
  String get sym_swelling => "تورّم";
  String get sym_chest_tightness => "ضيق بالصدر";
  String get sym_nausea => "غثيان";
  String get sym_thirst => "عطش زائد";
  String q_mood_t(Gender gender) => "كيف تشعر${_select(gender, {'female': 'ين', 'other': ''})} اليوم؟";
  String q_sym_h(Gender gender) =>
      "حرّك${_select(gender, {'female': 'ي', 'other': ''})} المؤشر لمستوى الألم، ثم ${_select(gender, {
            'female': 'اختاري',
            'other': 'اختر'
          })} ما تشعر${_select(gender, {'female': 'ين', 'other': ''})} به.";
  String m_q_mood_t(String name) => "كيف حال $name اليوم؟";
  String m_q_mood_h(Gender gender, String name) =>
      "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} الوجه الأقرب لحال $name.";
  String m_q_bp_t(String name) => "كم ضغط دم $name؟";
  String m_q_glu_t(String name) => "وكم نسبة السكر لدى $name؟";
  String m_q_glu_h(Gender gender) => "أدخل${_select(gender, {'female': 'ي', 'other': ''})} القراءة من جهاز قياس السكر.";
  String m_q_med_t(String name) => "هل تم أخذ أدوية $name؟";
  String m_q_med_h(Gender gender, String name) =>
      "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على كل دواء تم أخذه اليوم لـ$name.";
  String m_q_sym_t(String name) => "هل لدى $name ألم أو أعراض؟";
  String m_q_sym_h(Gender gender, String name) => "حرّك${_select(gender, {
            'female': 'ي',
            'other': ''
          })} المؤشر لمستوى ألم $name، ثم ${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} أي أعراض.";
  String m_q_vitals_t(String name) => "العلامات الحيوية لـ$name";
  String m_saved_t(String name) => "تم حفظ متابعة $name";
  String get sd_color => "اللون";
  String get sd_quantity => "الكمية";
  String get sd_ml => "مل";
  String get sd_blood => "دم";
  String get sd_u_pale => "فاتح";
  String get sd_u_yellow => "أصفر";
  String get sd_u_dark => "داكن";
  String get sd_u_red => "أحمر/وردي";
  String get sd_u_brown => "بني";
  String get sym_tingling => "تنميل أو خدر";
  String get sym_itching => "حكة";
  String get sym_vomiting => "استفراغ";
  String get sym_urine => "البول";
  String get sym_stool => "البراز";
  String get st_mood => "المزاج";
  String get st_bp => "الضغط";
  String get st_glucose => "السكر";
  String get st_heart_rate => "النبض";
  String get st_temperature => "الحرارة";
  String get st_weight => "الوزن";
  String get st_spo2 => "الأكسجين";
  String get st_pain => "الألم";
  String get st_symptoms => "الأعراض";
  String get st_meds => "الأدوية";
  String a11y_step(String n, String total, String name) => "الخطوة $n من $total: $name";
  String get a11y_empty_field => "فارغ";
  String get a11y_no_reading => "لا توجد قراءة بعد";
  String get a11y_pain_level => "مستوى الألم";
  String a11y_pain_value(String n, String band) => "$n من 10، $band";
  String a11y_bp_value(String sys, String dia) => "$sys على $dia";
  String get a11y_range_w => "آخر 7 أيام";
  String get a11y_range_m => "آخر 30 يومًا";
  String get a11y_range_3m => "آخر 3 أشهر";
  String a11y_trend(String metric, String range, String from, String to) => "$metric، $range: من $from إلى $to";
  String a11y_trend_one(String metric, String range, String value) => "$metric، $range: قراءة واحدة، $value";
  String a11y_metrics_shown(String which) => "المعروض: $which";
  String get a11y_qty_less => "تقليل الكمية";
  String get a11y_qty_more => "زيادة الكمية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'latest':
        return latest;
      case 'unit_bp':
        return unit_bp;
      case 'unit_glu':
        return unit_glu;
      case 'unit_kg':
        return unit_kg;
      case 'bp_normal':
        return bp_normal;
      case 'bp_high':
        return bp_high;
      case 'q_mood_h':
        return q_mood_h;
      case 'mood_1':
        return mood_1;
      case 'mood_2':
        return mood_2;
      case 'mood_3':
        return mood_3;
      case 'mood_4':
        return mood_4;
      case 'mood_5':
        return mood_5;
      case 'q_bp_t':
        return q_bp_t;
      case 'q_bp_h':
        return q_bp_h;
      case 'sys':
        return sys;
      case 'dia':
        return dia;
      case 'q_glu_t':
        return q_glu_t;
      case 'q_glu_h':
        return q_glu_h;
      case 'glu_fast':
        return glu_fast;
      case 'glu_meal':
        return glu_meal;
      case 'glu_random':
        return glu_random;
      case 'q_med_t':
        return q_med_t;
      case 'q_med_h':
        return q_med_h;
      case 'q_sym_t':
        return q_sym_t;
      case 'pain_0':
        return pain_0;
      case 'pain_mild':
        return pain_mild;
      case 'pain_mod':
        return pain_mod;
      case 'pain_sev':
        return pain_sev;
      case 'pain_worst':
        return pain_worst;
      case 'note_lbl':
        return note_lbl;
      case 'note_ph':
        return note_ph;
      case 's_none':
        return s_none;
      case 'view_trends':
        return view_trends;
      case 'trends':
        return trends;
      case 'range_w':
        return range_w;
      case 'range_m':
        return range_m;
      case 'range_3m':
        return range_3m;
      case 'trend_all_metrics':
        return trend_all_metrics;
      case 'trend_n_metrics':
        return trend_n_metrics;
      case 'avg':
        return avg;
      case 'no_checkins':
        return no_checkins;
      case 'no_readings':
        return no_readings;
      case 'symptoms':
        return symptoms;
      case 'symptoms_n':
        return symptoms_n;
      case 'ql_title':
        return ql_title;
      case 'ql_search':
        return ql_search;
      case 'ql_logging_for':
        return ql_logging_for;
      case 'ql_self_hint':
        return ql_self_hint;
      case 'ql_no_results':
        return ql_no_results;
      case 'ql_vitals':
        return ql_vitals;
      case 'ql_wellbeing':
        return ql_wellbeing;
      case 'ql_add_document':
        return ql_add_document;
      case 'full_checkin':
        return full_checkin;
      case 'ql_full_sub':
        return ql_full_sub;
      case 'a11y_ql_full_sub':
        return a11y_ql_full_sub;
      case 'quick_log_or':
        return quick_log_or;
      case 'ql_save':
        return ql_save;
      case 'ql_saved':
        return ql_saved;
      case 'ql_save_hint':
        return ql_save_hint;
      case 'continue_blocked':
        return continue_blocked;
      case 'err_sys':
        return err_sys;
      case 'err_dia':
        return err_dia;
      case 'err_bp_order':
        return err_bp_order;
      case 'err_glucose':
        return err_glucose;
      case 'err_weight':
        return err_weight;
      case 'err_spo2':
        return err_spo2;
      case 'err_pulse':
        return err_pulse;
      case 'ql_discard_title':
        return ql_discard_title;
      case 'ql_discard_body':
        return ql_discard_body;
      case 'ql_discard':
        return ql_discard;
      case 'ql_keep_editing':
        return ql_keep_editing;
      case 'ql_edit_title':
        return ql_edit_title;
      case 'ql_delete_entry':
        return ql_delete_entry;
      case 'body_location':
        return body_location;
      case 'body_view_front':
        return body_view_front;
      case 'body_view_back':
        return body_view_back;
      case 'body_tap':
        return body_tap;
      case 'body_layer':
        return body_layer;
      case 'body_layer_locked':
        return body_layer_locked;
      case 'body_remove':
        return body_remove;
      case 'body_clear_all':
        return body_clear_all;
      case 'body_map_a11y':
        return body_map_a11y;
      case 'body_marked':
        return body_marked;
      case 'rec_delete':
        return rec_delete;
      case 'rec_del_body_one':
        return rec_del_body_one;
      case 'rec_del_body_n':
        return rec_del_body_n;
      case 'rec_count':
        return rec_count;
      case 'rec_select_title':
        return rec_select_title;
      case 'day_empty':
        return day_empty;
      case 'list_sep':
        return list_sep;
      case 'list_mid':
        return list_mid;
      case 'pain_n':
        return pain_n;
      case 'pain_n_where':
        return pain_n_where;
      case 'labeled_where':
        return labeled_where;
      case 'reading_unit':
        return reading_unit;
      case 'reading_unit_ctx':
        return reading_unit_ctx;
      case 'bp_pair':
        return bp_pair;
      case 'cond_icd10_hint':
        return cond_icd10_hint;
      case 'cond_onset_hint':
        return cond_onset_hint;
      case 'q_vitals_t':
        return q_vitals_t;
      case 'q_vitals_h':
        return q_vitals_h;
      case 'unit_spo2':
        return unit_spo2;
      case 'unit_bpm':
        return unit_bpm;
      case 'pulse_count':
        return pulse_count;
      case 'pulse_how':
        return pulse_how;
      case 'pulse_keep':
        return pulse_keep;
      case 'pulse_beat':
        return pulse_beat;
      case 'pulse_left':
        return pulse_left;
      case 'pulse_start':
        return pulse_start;
      case 'pulse_type':
        return pulse_type;
      case 'sym_headache':
        return sym_headache;
      case 'sym_dizzy':
        return sym_dizzy;
      case 'sym_fatigue':
        return sym_fatigue;
      case 'sym_blurred_vision':
        return sym_blurred_vision;
      case 'sym_swelling':
        return sym_swelling;
      case 'sym_chest_tightness':
        return sym_chest_tightness;
      case 'sym_nausea':
        return sym_nausea;
      case 'sym_thirst':
        return sym_thirst;
      case 'q_mood_t':
        return q_mood_t;
      case 'q_sym_h':
        return q_sym_h;
      case 'm_q_mood_t':
        return m_q_mood_t;
      case 'm_q_mood_h':
        return m_q_mood_h;
      case 'm_q_bp_t':
        return m_q_bp_t;
      case 'm_q_glu_t':
        return m_q_glu_t;
      case 'm_q_glu_h':
        return m_q_glu_h;
      case 'm_q_med_t':
        return m_q_med_t;
      case 'm_q_med_h':
        return m_q_med_h;
      case 'm_q_sym_t':
        return m_q_sym_t;
      case 'm_q_sym_h':
        return m_q_sym_h;
      case 'm_q_vitals_t':
        return m_q_vitals_t;
      case 'm_saved_t':
        return m_saved_t;
      case 'sd_color':
        return sd_color;
      case 'sd_quantity':
        return sd_quantity;
      case 'sd_ml':
        return sd_ml;
      case 'sd_blood':
        return sd_blood;
      case 'sd_u_pale':
        return sd_u_pale;
      case 'sd_u_yellow':
        return sd_u_yellow;
      case 'sd_u_dark':
        return sd_u_dark;
      case 'sd_u_red':
        return sd_u_red;
      case 'sd_u_brown':
        return sd_u_brown;
      case 'sym_tingling':
        return sym_tingling;
      case 'sym_itching':
        return sym_itching;
      case 'sym_vomiting':
        return sym_vomiting;
      case 'sym_urine':
        return sym_urine;
      case 'sym_stool':
        return sym_stool;
      case 'st_mood':
        return st_mood;
      case 'st_bp':
        return st_bp;
      case 'st_glucose':
        return st_glucose;
      case 'st_heart_rate':
        return st_heart_rate;
      case 'st_temperature':
        return st_temperature;
      case 'st_weight':
        return st_weight;
      case 'st_spo2':
        return st_spo2;
      case 'st_pain':
        return st_pain;
      case 'st_symptoms':
        return st_symptoms;
      case 'st_meds':
        return st_meds;
      case 'a11y_step':
        return a11y_step;
      case 'a11y_empty_field':
        return a11y_empty_field;
      case 'a11y_no_reading':
        return a11y_no_reading;
      case 'a11y_pain_level':
        return a11y_pain_level;
      case 'a11y_pain_value':
        return a11y_pain_value;
      case 'a11y_bp_value':
        return a11y_bp_value;
      case 'a11y_range_w':
        return a11y_range_w;
      case 'a11y_range_m':
        return a11y_range_m;
      case 'a11y_range_3m':
        return a11y_range_3m;
      case 'a11y_trend':
        return a11y_trend;
      case 'a11y_trend_one':
        return a11y_trend_one;
      case 'a11y_metrics_shown':
        return a11y_metrics_shown;
      case 'a11y_qty_less':
        return a11y_qty_less;
      case 'a11y_qty_more':
        return a11y_qty_more;
      default:
        return super[key];
    }
  }
}

class CommonStrings_ar extends CommonStrings {
  final Strings_ar _parent;
  const CommonStrings_ar(this._parent) : super(_parent);
  String get continue_ => "متابعة";
  String get today_lbl => "متابعة اليوم";
  String get done_lbl => "انتهيت لليوم";
  String get done_q => "اكتملت المتابعة";
  String get recent => "آخر التقارير";
  String get see_all => "عرض الكل";
  String get step_of => "من";
  String get back => "رجوع";
  String get exit_t => "الخروج من بلسم؟";
  String get exit_b => "سيُغلق التطبيق.";
  String get exit_cta => "خروج";
  String get finish => "إنهاء المتابعة";
  String get saved_t => "تم حفظ المتابعة";
  String get saved_local => "حُفظ محليًا — ستتم المزامنة عند الاتصال.";
  String get saved_local_backup => "حُفظ على هذا الجهاز.";
  String get profile => "الملف الشخصي";
  String get your_accounts => "حساباتك";
  String get pages => "صفحات";
  String get a11y_show_pw => "إظهار كلمة المرور";
  String get a11y_hide_pw => "إخفاء كلمة المرور";
  String get a11y_code_field => "رمز التحقق";
  String a11y_code_progress(String n) => "أُدخل $n من 6 أرقام";
  String ph_country(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} الدولة";
  String get ph_country_search => "ابحث بالاسم أو الرمز";
  String get ph_no_match => "لا توجد نتائج";
  String ph_country_of(String dial) => "رمز الدولة الحالي: $dial";
  String get deleted_meanwhile => "حُذف هذا أثناء التعديل، ربما على هاتف آخر. لم يُحفظ التغيير.";
  String get a11y_close => "إغلاق";
  String get a11y_back => "رجوع";
  String get a11y_next => "التالي";
  String get a11y_delete => "حذف";
  String del_options(String label) => "خيارات $label";
  String get del_select => "تحديد";
  String get del_select_items => "حدد العناصر";
  String get del_select_done => "إنهاء التحديد";
  String del_selected(int n) => "تم تحديد $n";
  String get del_select_all => "تحديد الكل";
  String get del_clear_all => "إلغاء تحديد الكل";
  String get del => "حذف";
  String del_n(String what) => "حذف $what";
  String del_title(String what) => "حذف $what؟";
  String del_done(String what) => "تم حذف $what";
  String get a11y_add => "إضافة";
  String a11y_named(String name, String value) => "$name، $value";
  String get a11y_not_set => "غير محدد";
  String get a11y_locate => "تحديد موقعي";
  String get a11y_qr => "رمز QR";
  String get a11y_edit => "تعديل";
  String get a11y_decimal => "فاصلة عشرية";
  String get a11y_delete_digit => "حذف رقم";
  String get cancel => "إلغاء";
  String get acc_active => "الحساب النشط";
  String get acc_not_signed_in => "لم يتم تسجيل الدخول";
  String get loading => "جارٍ التحميل";
  String get today => "اليوم";
  String get date => "التاريخ";
  String get time => "الوقت";
  String get details => "التفاصيل";
  String select_date(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} تاريخًا";
  String get roadmap => "قريبًا";
  String get member_name => "الاسم";
  String get member_name_ph => "اسم فرد العائلة";
  String get relation => "صلة القرابة";
  String select_relation(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} صلة القرابة";
  String fam_scan_qr(Gender gender) => "امسح${_select(gender, {'female': 'ي', 'other': ''})} رمز QR الخاص بهم";
  String get fam_scan_qr_sub => "اربط حسابًا موجودًا على بلسم في ثوانٍ.";
  String get fam_manual => "الإدخال يدويًا";
  String get fam_manual_sub => "لمن لا يملك حسابًا بعد.";
  String get fam_scan_title => "مسح رمز QR";
  String get fam_confirm_title => "تأكيد الإضافة";
  String get fam_point_camera => "توجيه الكاميرا إلى رمز بلسم الخاص بهم";
  String get fam_code_found => "تم التعرّف على الرمز";
  String get fam_code_hint => "يجد كل فرد رمزه في الملف الشخصي ← رمز QR الخاص بي.";
  String get fam_manual_instead => "الإدخال يدويًا بدلًا من ذلك";
  String get fam_scan_instead => "مسح رمز QR بدلًا من ذلك";
  String get fam_scan_other => "مسح رمز آخر";
  String get fam_approval_note => "سيرى الطلب في تطبيقه ويوافق عليه مرة واحدة. لن تظهر أي بيانات صحية قبل موافقته.";
  String get fam_send_request => "إرسال طلب الربط";
  String get fam_pending => "بانتظار الموافقة";
  String get fam_cancel_request => "إلغاء";
  String get fam_link_requests => "طلبات الربط";
  String get fam_decline => "رفض";
  String get fam_approve => "موافقة";
  String get fam_self_add => "لا يمكنك إضافة نفسك — هذا رمزك أنت";
  String get fam_self_add_manual => "هذا اسمك أنت — أفراد العائلة أشخاص آخرون";
  String get fam_scan_invalid => "هذا ليس رمز ملف بلسم";
  String fam_scan_a11y_start(Gender gender) =>
      "وجّه${_select(gender, {'female': 'ي', 'other': ''})} الكاميرا نحو رمز QR. يهتز الهاتف عند قراءة الرمز.";
  String fam_scan_a11y_hint(Gender gender) => "لم تتم قراءة أي رمز بعد. أبعد${_select(gender, {
            'female': 'ي',
            'other': ''
          })} الهاتف عن الرمز ببطء و${_select(gender, {'female': 'أبقيه', 'other': 'أبقِه'})} ثابتًا.";
  String fam_scan_failed(Gender gender) =>
      "تعذّرت قراءة الرمز — حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى";
  String get perm_camera_denied => "يحتاج بلسم إلى إذن استخدام الكاميرا.";
  String get perm_photos_denied => "يحتاج بلسم إلى إذن الوصول إلى صورك.";
  String get perm_settings => "الإعدادات";
  String get rel_default => "فرد من العائلة";
  String get member_dob => "تاريخ الميلاد";
  String get member_dob_ph => "يوم / شهر / سنة";
  String get yrs => "سنة";
  String get add_member_cta => "إضافة";
  String get rel_spouse => "الزوج/الزوجة";
  String get rel_son => "الابن";
  String get rel_daughter => "الابنة";
  String get rel_father => "الأب";
  String get rel_mother => "الأم";
  String get rel_sibling => "الأخ/الأخت";
  String get rel_grandparent => "الجد/الجدة";
  String get rel_other => "أخرى";
  String get offline_banner => "لا يوجد اتصال — نعرض بيانات محفوظة";
  String get beta_banner => "نسخة تجريبية";
  String get offline_stale_places => "قد تكون هذه الأماكن غير محدّثة";
  String get offline_write => "لا يوجد اتصال. هذا يحتاج إلى إنترنت.";
  String get offline_badge => "دون اتصال";
  String a11y_remove(String what) => "إزالة $what";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'continue_':
        return continue_;
      case 'today_lbl':
        return today_lbl;
      case 'done_lbl':
        return done_lbl;
      case 'done_q':
        return done_q;
      case 'recent':
        return recent;
      case 'see_all':
        return see_all;
      case 'step_of':
        return step_of;
      case 'back':
        return back;
      case 'exit_t':
        return exit_t;
      case 'exit_b':
        return exit_b;
      case 'exit_cta':
        return exit_cta;
      case 'finish':
        return finish;
      case 'saved_t':
        return saved_t;
      case 'saved_local':
        return saved_local;
      case 'saved_local_backup':
        return saved_local_backup;
      case 'profile':
        return profile;
      case 'your_accounts':
        return your_accounts;
      case 'pages':
        return pages;
      case 'a11y_show_pw':
        return a11y_show_pw;
      case 'a11y_hide_pw':
        return a11y_hide_pw;
      case 'a11y_code_field':
        return a11y_code_field;
      case 'a11y_code_progress':
        return a11y_code_progress;
      case 'ph_country':
        return ph_country;
      case 'ph_country_search':
        return ph_country_search;
      case 'ph_no_match':
        return ph_no_match;
      case 'ph_country_of':
        return ph_country_of;
      case 'deleted_meanwhile':
        return deleted_meanwhile;
      case 'a11y_close':
        return a11y_close;
      case 'a11y_back':
        return a11y_back;
      case 'a11y_next':
        return a11y_next;
      case 'a11y_delete':
        return a11y_delete;
      case 'del_options':
        return del_options;
      case 'del_select':
        return del_select;
      case 'del_select_items':
        return del_select_items;
      case 'del_select_done':
        return del_select_done;
      case 'del_selected':
        return del_selected;
      case 'del_select_all':
        return del_select_all;
      case 'del_clear_all':
        return del_clear_all;
      case 'del':
        return del;
      case 'del_n':
        return del_n;
      case 'del_title':
        return del_title;
      case 'del_done':
        return del_done;
      case 'a11y_add':
        return a11y_add;
      case 'a11y_named':
        return a11y_named;
      case 'a11y_not_set':
        return a11y_not_set;
      case 'a11y_locate':
        return a11y_locate;
      case 'a11y_qr':
        return a11y_qr;
      case 'a11y_edit':
        return a11y_edit;
      case 'a11y_decimal':
        return a11y_decimal;
      case 'a11y_delete_digit':
        return a11y_delete_digit;
      case 'cancel':
        return cancel;
      case 'acc_active':
        return acc_active;
      case 'acc_not_signed_in':
        return acc_not_signed_in;
      case 'loading':
        return loading;
      case 'today':
        return today;
      case 'date':
        return date;
      case 'time':
        return time;
      case 'details':
        return details;
      case 'select_date':
        return select_date;
      case 'roadmap':
        return roadmap;
      case 'member_name':
        return member_name;
      case 'member_name_ph':
        return member_name_ph;
      case 'relation':
        return relation;
      case 'select_relation':
        return select_relation;
      case 'fam_scan_qr':
        return fam_scan_qr;
      case 'fam_scan_qr_sub':
        return fam_scan_qr_sub;
      case 'fam_manual':
        return fam_manual;
      case 'fam_manual_sub':
        return fam_manual_sub;
      case 'fam_scan_title':
        return fam_scan_title;
      case 'fam_confirm_title':
        return fam_confirm_title;
      case 'fam_point_camera':
        return fam_point_camera;
      case 'fam_code_found':
        return fam_code_found;
      case 'fam_code_hint':
        return fam_code_hint;
      case 'fam_manual_instead':
        return fam_manual_instead;
      case 'fam_scan_instead':
        return fam_scan_instead;
      case 'fam_scan_other':
        return fam_scan_other;
      case 'fam_approval_note':
        return fam_approval_note;
      case 'fam_send_request':
        return fam_send_request;
      case 'fam_pending':
        return fam_pending;
      case 'fam_cancel_request':
        return fam_cancel_request;
      case 'fam_link_requests':
        return fam_link_requests;
      case 'fam_decline':
        return fam_decline;
      case 'fam_approve':
        return fam_approve;
      case 'fam_self_add':
        return fam_self_add;
      case 'fam_self_add_manual':
        return fam_self_add_manual;
      case 'fam_scan_invalid':
        return fam_scan_invalid;
      case 'fam_scan_a11y_start':
        return fam_scan_a11y_start;
      case 'fam_scan_a11y_hint':
        return fam_scan_a11y_hint;
      case 'fam_scan_failed':
        return fam_scan_failed;
      case 'perm_camera_denied':
        return perm_camera_denied;
      case 'perm_photos_denied':
        return perm_photos_denied;
      case 'perm_settings':
        return perm_settings;
      case 'rel_default':
        return rel_default;
      case 'member_dob':
        return member_dob;
      case 'member_dob_ph':
        return member_dob_ph;
      case 'yrs':
        return yrs;
      case 'add_member_cta':
        return add_member_cta;
      case 'rel_spouse':
        return rel_spouse;
      case 'rel_son':
        return rel_son;
      case 'rel_daughter':
        return rel_daughter;
      case 'rel_father':
        return rel_father;
      case 'rel_mother':
        return rel_mother;
      case 'rel_sibling':
        return rel_sibling;
      case 'rel_grandparent':
        return rel_grandparent;
      case 'rel_other':
        return rel_other;
      case 'offline_banner':
        return offline_banner;
      case 'beta_banner':
        return beta_banner;
      case 'offline_stale_places':
        return offline_stale_places;
      case 'offline_write':
        return offline_write;
      case 'offline_badge':
        return offline_badge;
      case 'a11y_remove':
        return a11y_remove;
      default:
        return super[key];
    }
  }
}

class EmergencyStrings_ar extends EmergencyStrings {
  final Strings_ar _parent;
  const EmergencyStrings_ar(this._parent) : super(_parent);
  String get em_label => "البريد الإلكتروني";
  String get em_ph => "you@example.com";
  String em_intro(String country, Gender gender) =>
      "أرقام الطوارئ في $country. اضغط${_select(gender, {'female': 'ي', 'other': ''})} أي رقم للاتصال.";
  String get em_national => "رقم الطوارئ";
  String em_none(String country, Gender gender) => "لا يوجد رقم طوارئ للدولة ($country) بعد. اتصل${_select(gender, {
            'female': 'ي',
            'other': ''
          })} بالطوارئ في منطقتك.";
  String em_tap_call(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} للاتصال";
  String get em_ambulance => "إسعاف";
  String get em_police => "شرطة";
  String get em_fire => "الإطفاء والإنقاذ";
  String get em_tourist => "شرطة السياحة";
  String get emergency => "الطوارئ";
  String get em_adopt_title => "نستخدم كلمة المرور هذه من الآن؟";
  String get em_adopt_help => "سجّلت الدخول برمز. يمكنك حفظ كلمة المرور التي كتبتها لتدخل بها لاحقًا.";
  String get em_adopt_yes => "حفظ كلمة المرور";
  String get em_adopt_no => "إبقاء الحالية";
  String get em_adopt_failed => "تعذّر حفظ كلمة المرور. يمكنك تعيينها من الإعدادات.";
  String get em_pw_set_failed => "حسابك جاهز، لكن لم تُحفظ كلمة المرور. عيّنها من الإعدادات.";
  String get eqr_title => "رمز الطوارئ";
  String eqr_help_empty(Gender gender) => "هذا الرمز هو هويّتك في بلسم. ${_select(gender, {
            'female': 'استخدميه',
            'other': 'استخدمه'
          })} في الطوارئ والحجوزات، أو ليضيفك أحد أفراد عائلتك. ${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} فصيلة الدم أو الحساسيات أو جهة اتصال للطوارئ لتظهر في البطاقة.";
  String eqr_help_active(Gender gender) =>
      "اعرض${_select(gender, {'female': 'ي', 'other': ''})} هذا الرمز لطاقم الطوارئ. يتوقف عن العمل تلقائيًا بعد فترة.";
  String get eqr_help_signin => "سجّل الدخول لمشاركة بطاقة الطوارئ الصحية.";
  String eqr_help_create(Gender gender) =>
      "أنشئ${_select(gender, {'female': 'ي', 'other': ''})} رمز QR خاصًا ببياناتك للطوارئ. يمسحه الطاقم ليراها.";
  String get eqr_expired => "منتهي";
  String eqr_expires_in(String t) => "ينتهي خلال $t";
  String get eqr_copy => "نسخ";
  String get eqr_share => "مشاركة";
  String get eqr_save => "حفظ";
  String get eqr_save_failed => "تعذّر الحفظ في الصور.";
  String get eqr_save_denied => "يحتاج بلسم إلى إذن الحفظ في صورك.";
  String get eqr_saved_toast => "تم حفظ الصورة";
  String get eqr_link_copied => "تم نسخ الرابط";
  String get eqr_revoke => "حذف الرمز";
  String get eqr_revoked_toast => "تم حذف الرمز";
  String get eqr_rotate => "استبدال الرمز";
  String eqr_rotate_confirm(Gender gender) => "هل تريد${_select(gender, {
            'female': 'ين',
            'other': ''
          })} استبدال هذا الرمز؟ ستتوقف النسخ المطبوعة أو المشاركة عن العمل فورًا.";
  String get eqr_rotate_yes => "استبدال";
  String get eqr_rotated_toast => "الرمز الجديد جاهز";
  String eqr_rotate_failed(Gender gender) => "تعذّر إنشاء رمز جديد. تحقق${_select(gender, {
            'female': 'ي',
            'other': ''
          })} من الإنترنت وحاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get eqr_scan_history => "سجلّ المسح";
  String get eqr_scans_empty => "لم يُقرأ الرمز بعد";
  String get eqr_scan_client_web => "متصفح ويب";
  String get eqr_scan_client_app => "تطبيق بلسم";
  String get eqr_scan_client_unknown => "جهاز غير معروف";
  String get eqr_generate => "إنشاء رمز QR";
  String get eqr_generate_new => "إنشاء رمز جديد";
  String get eqr_signin_required => "يلزم تسجيل الدخول";
  String get eqr_no_data => "لا توجد بيانات صحية بعد";
  String get a11y_qr => "رمز QR للطوارئ.";
  String a11y_qr_expires(String t) => "رمز QR للطوارئ. يتوقف عن العمل بعد $t.";
  String get a11y_qr_expired => "رمز QR للطوارئ. انتهت صلاحيته.";
  String get a11y_qr_hint => "اضغط مرتين لسماع التفاصيل.";
  String a11y_days(int n) =>
      "${_plural(n, one: 'يوم واحد', two: 'يومين', few: '$n أيام', many: '$n يومًا', other: '$n يوم')}";
  String a11y_hours(int n) =>
      "${_plural(n, one: 'ساعة واحدة', two: 'ساعتين', few: '$n ساعات', many: '$n ساعة', other: '$n ساعة')}";
  String a11y_minutes(int n) =>
      "${_plural(n, one: 'دقيقة واحدة', two: 'دقيقتين', few: '$n دقائق', many: '$n دقيقة', other: '$n دقيقة')}";
  String a11y_seconds(int n) =>
      "${_plural(n, one: 'ثانية واحدة', two: 'ثانيتين', few: '$n ثوانٍ', many: '$n ثانية', other: '$n ثانية')}";
  String a11y_blood(String type) => "فصيلة الدم $type.";
  String get a11y_blood_unknown => "فصيلة الدم غير مسجّلة.";
  String a11y_blood_pos(String group) => "$group موجب";
  String a11y_blood_neg(String group) => "$group سالب";
  String a11y_allergies(String list) => "الحساسية: $list.";
  String get a11y_no_allergies => "لا توجد حساسية معروفة.";
  String a11y_conditions(String list) => "الحالات المزمنة: $list.";
  String get a11y_no_conditions => "لا توجد حالات مزمنة.";
  String a11y_contact(String name, String phone) => "جهة اتصال الطوارئ: $name، $phone.";
  String get a11y_no_contact => "لا توجد جهة اتصال للطوارئ.";
  String a11y_number(String service, String number) => "$service، $number";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'em_label':
        return em_label;
      case 'em_ph':
        return em_ph;
      case 'em_intro':
        return em_intro;
      case 'em_national':
        return em_national;
      case 'em_none':
        return em_none;
      case 'em_tap_call':
        return em_tap_call;
      case 'em_ambulance':
        return em_ambulance;
      case 'em_police':
        return em_police;
      case 'em_fire':
        return em_fire;
      case 'em_tourist':
        return em_tourist;
      case 'emergency':
        return emergency;
      case 'em_adopt_title':
        return em_adopt_title;
      case 'em_adopt_help':
        return em_adopt_help;
      case 'em_adopt_yes':
        return em_adopt_yes;
      case 'em_adopt_no':
        return em_adopt_no;
      case 'em_adopt_failed':
        return em_adopt_failed;
      case 'em_pw_set_failed':
        return em_pw_set_failed;
      case 'eqr_title':
        return eqr_title;
      case 'eqr_help_empty':
        return eqr_help_empty;
      case 'eqr_help_active':
        return eqr_help_active;
      case 'eqr_help_signin':
        return eqr_help_signin;
      case 'eqr_help_create':
        return eqr_help_create;
      case 'eqr_expired':
        return eqr_expired;
      case 'eqr_expires_in':
        return eqr_expires_in;
      case 'eqr_copy':
        return eqr_copy;
      case 'eqr_share':
        return eqr_share;
      case 'eqr_save':
        return eqr_save;
      case 'eqr_save_failed':
        return eqr_save_failed;
      case 'eqr_save_denied':
        return eqr_save_denied;
      case 'eqr_saved_toast':
        return eqr_saved_toast;
      case 'eqr_link_copied':
        return eqr_link_copied;
      case 'eqr_revoke':
        return eqr_revoke;
      case 'eqr_revoked_toast':
        return eqr_revoked_toast;
      case 'eqr_rotate':
        return eqr_rotate;
      case 'eqr_rotate_confirm':
        return eqr_rotate_confirm;
      case 'eqr_rotate_yes':
        return eqr_rotate_yes;
      case 'eqr_rotated_toast':
        return eqr_rotated_toast;
      case 'eqr_rotate_failed':
        return eqr_rotate_failed;
      case 'eqr_scan_history':
        return eqr_scan_history;
      case 'eqr_scans_empty':
        return eqr_scans_empty;
      case 'eqr_scan_client_web':
        return eqr_scan_client_web;
      case 'eqr_scan_client_app':
        return eqr_scan_client_app;
      case 'eqr_scan_client_unknown':
        return eqr_scan_client_unknown;
      case 'eqr_generate':
        return eqr_generate;
      case 'eqr_generate_new':
        return eqr_generate_new;
      case 'eqr_signin_required':
        return eqr_signin_required;
      case 'eqr_no_data':
        return eqr_no_data;
      case 'a11y_qr':
        return a11y_qr;
      case 'a11y_qr_expires':
        return a11y_qr_expires;
      case 'a11y_qr_expired':
        return a11y_qr_expired;
      case 'a11y_qr_hint':
        return a11y_qr_hint;
      case 'a11y_days':
        return a11y_days;
      case 'a11y_hours':
        return a11y_hours;
      case 'a11y_minutes':
        return a11y_minutes;
      case 'a11y_seconds':
        return a11y_seconds;
      case 'a11y_blood':
        return a11y_blood;
      case 'a11y_blood_unknown':
        return a11y_blood_unknown;
      case 'a11y_blood_pos':
        return a11y_blood_pos;
      case 'a11y_blood_neg':
        return a11y_blood_neg;
      case 'a11y_allergies':
        return a11y_allergies;
      case 'a11y_no_allergies':
        return a11y_no_allergies;
      case 'a11y_conditions':
        return a11y_conditions;
      case 'a11y_no_conditions':
        return a11y_no_conditions;
      case 'a11y_contact':
        return a11y_contact;
      case 'a11y_no_contact':
        return a11y_no_contact;
      case 'a11y_number':
        return a11y_number;
      default:
        return super[key];
    }
  }
}

class HomeStrings_ar extends HomeStrings {
  final Strings_ar _parent;
  const HomeStrings_ar(this._parent) : super(_parent);
  String get nudge_handle => "احجز اسم المستخدم";
  String nudge_handle_sub(Gender gender) => "${_select(gender, {'female': 'ابدئي', 'other': 'ابدأ'})} الإعداد";
  String nudge_ec(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} بطاقة الطوارئ";
  String nudge_ec_sub(Gender gender) => "${_select(gender, {'female': 'كوني', 'other': 'كن'})} ${_select(gender, {
            'female': 'مستعدة',
            'other': 'مستعدًا'
          })}";
  String nudge_med(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} دواءً";
  String get nudge_med_sub => "واظب على المتابعة";
  String get greet_morning => "صباح الخير";
  String get greet_afternoon => "مساء الخير";
  String get greet_evening => "مساء الخير";
  String get a11y_accounts => "حساباتك";
  String get a11y_self_avatar => "حسابك";
  String get hero_time => "حوالي دقيقتين";
  String get streak => "أيام متتالية";
  String streak_help(Gender gender, int checked) =>
      "${_select(gender, {'male': 'تابعت', 'female': 'تابعتِ', 'other': 'تابعت'})} ${checked} من آخر 7 أيام";
  String get on_track => "جيد";
  String get away_banner => "أنت خارج بلدك";
  String hero_q(Gender gender) =>
      "${_select(gender, {'male': 'كيف تشعر اليوم؟', 'female': 'كيف تشعرين اليوم؟', 'other': 'كيف تشعر اليوم؟'})}";
  String hero_cta(Gender gender) =>
      "${_select(gender, {'male': 'ابدأ المتابعة', 'female': 'ابدئي المتابعة', 'other': 'ابدأ المتابعة'})}";
  String get hero_disclaimer => "تقييمك الخاص — لا يعتمد على قياس طبي";
  String get sc_records => "السجلات";
  String sc_providers_n(int n) =>
      "${_plural(n, zero: 'مقدّمي رعاية', one: 'مقدّم رعاية', two: 'مقدّما رعاية', few: 'مقدّمي رعاية', many: 'مقدّم رعاية', other: 'مقدّم رعاية')}";
  String sc_places_n(int n) =>
      "${_plural(n, zero: 'أماكن قريبة', one: 'مكان قريب', two: 'مكانان قريبان', few: 'أماكن قريبة', many: 'مكانًا قريبًا', other: 'مكان قريب')}";
  String sc_documents_n(int n) =>
      "${_plural(n, zero: 'مستندات', one: 'مستند', two: 'مستندان', few: 'مستندات', many: 'مستندًا', other: 'مستند')}";
  String viewing_member(String name) => "تم تحديد $name";
  String member_ci_q(String name) => "كيف حال $name اليوم؟";
  String member_ci_note(Gender gender, String name) =>
      "سجّل${_select(gender, {'female': 'ي', 'other': ''})} قياسًا أو أعراضًا لـ$name";
  String member_ci_note_child(Gender gender) =>
      "سجّل${_select(gender, {'female': 'ي', 'other': ''})} الحرارة أو الوزن أو أي أعراض";
  String member_ci_cta(Gender gender, String name) => "سجّل${_select(gender, {'female': 'ي', 'other': ''})} لـ$name";
  String member_ci_done(String name) => "سُجّل لـ$name اليوم";
  String member_recent_empty(String name) => "لا شيء مسجّل لـ$name بعد.";
  String get m_height => "الطول";
  String get unit_cm => "سم";
  String get sc_blood => "فصيلة الدم";
  String sc_allergies(int n) =>
      "${_plural(n, one: 'حساسية واحدة', two: 'حساسيتان', few: '$n حساسيات', many: '$n حساسية', other: '$n حساسية')}";
  String get sc_conditions => "حالات مزمنة";
  String get sc_meds => "أدوية";
  String get sc_measures => "مؤشرات";
  String get sc_entries => "قياسات";
  String get sc_recorded => "مسجّلة";
  String sc_next(String date) => "القادمة $date";
  String get sc_full_profile => "الملف الكامل";
  String viewing_own_data(Gender gender) => "سجلّ هذا الشخص ليس على هذا الجهاز بعد. ما ${_select(gender, {
            'female': 'ترينه',
            'other': 'تراه'
          })} هو سجلّك أنت${_select(gender, {'female': 'ِ', 'other': ''})}.";
  String get viewing_switch_back => "العودة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'nudge_handle':
        return nudge_handle;
      case 'nudge_handle_sub':
        return nudge_handle_sub;
      case 'nudge_ec':
        return nudge_ec;
      case 'nudge_ec_sub':
        return nudge_ec_sub;
      case 'nudge_med':
        return nudge_med;
      case 'nudge_med_sub':
        return nudge_med_sub;
      case 'greet_morning':
        return greet_morning;
      case 'greet_afternoon':
        return greet_afternoon;
      case 'greet_evening':
        return greet_evening;
      case 'a11y_accounts':
        return a11y_accounts;
      case 'a11y_self_avatar':
        return a11y_self_avatar;
      case 'hero_time':
        return hero_time;
      case 'streak':
        return streak;
      case 'streak_help':
        return streak_help;
      case 'on_track':
        return on_track;
      case 'away_banner':
        return away_banner;
      case 'hero_q':
        return hero_q;
      case 'hero_cta':
        return hero_cta;
      case 'hero_disclaimer':
        return hero_disclaimer;
      case 'sc_records':
        return sc_records;
      case 'sc_providers_n':
        return sc_providers_n;
      case 'sc_places_n':
        return sc_places_n;
      case 'sc_documents_n':
        return sc_documents_n;
      case 'viewing_member':
        return viewing_member;
      case 'member_ci_q':
        return member_ci_q;
      case 'member_ci_note':
        return member_ci_note;
      case 'member_ci_note_child':
        return member_ci_note_child;
      case 'member_ci_cta':
        return member_ci_cta;
      case 'member_ci_done':
        return member_ci_done;
      case 'member_recent_empty':
        return member_recent_empty;
      case 'm_height':
        return m_height;
      case 'unit_cm':
        return unit_cm;
      case 'sc_blood':
        return sc_blood;
      case 'sc_allergies':
        return sc_allergies;
      case 'sc_conditions':
        return sc_conditions;
      case 'sc_meds':
        return sc_meds;
      case 'sc_measures':
        return sc_measures;
      case 'sc_entries':
        return sc_entries;
      case 'sc_recorded':
        return sc_recorded;
      case 'sc_next':
        return sc_next;
      case 'sc_full_profile':
        return sc_full_profile;
      case 'viewing_own_data':
        return viewing_own_data;
      case 'viewing_switch_back':
        return viewing_switch_back;
      default:
        return super[key];
    }
  }
}

class MedsStrings_ar extends MedsStrings {
  final Strings_ar _parent;
  const MedsStrings_ar(this._parent) : super(_parent);
  String get meds_today => "أدوية اليوم";
  String get taken => "مأخوذ";
  String get due => "حان موعدها";
  String get take => "أخذ";
  String get skip_q => "لم أقِس هذا اليوم";
  String get skipped => "تم التخطّي";
  String get mark_skip => "لم آخذه";
  String get meds_taken => "مأخوذة";
  String get medications => "الأدوية";
  String get morning => "الصباح";
  String get evening => "المساء";
  String get sec_pm => "بعد الظهر";
  String get adherence => "الجرعات المأخوذة";
  String get regimen => "أدويتك اليومية";
  String get last_7d => "آخر 7 أيام";
  String get rx_manage => "إدارة وصفاتك";
  String get rx_empty => "لا توجد وصفات بعد";
  String rx_empty_h(Gender gender) =>
      "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} وصفة للاحتفاظ بوصفاتك في مكان واحد.";
  String get rx_active => "حالية";
  String get rx_expired => "منتهية";
  String get rx_valid_until => "صالحة حتى";
  String get rx_issued => "تاريخ الإصدار";
  String get rx_show => "أظهر للصيدلاني";
  String get rx_scan => "امسح للصرف";
  String get rx_add => "إضافة وصفة";
  String get rx_name => "الاسم";
  String get rx_name_ph => "مثال: وصفة د. سارة";
  String get rx_doctor_name => "اسم الطبيب";
  String get rx_doctor_name_ph => "اختياري";
  String get rx_date => "تاريخ الإصدار";
  String get rx_expiry => "تاريخ الانتهاء";
  String get rx_added => "تمت إضافة الوصفة";
  String get rx_upload => "إرفاق ملف";
  String get rx_manual => "كتابتها يدويًا";
  String rx_or_paste_url(Gender gender) => "أو ${_select(gender, {'female': 'ألصقي', 'other': 'ألصق'})} رابطًا";
  String get rx_url_ph => "https://…";
  String get rx_a11y_need_content => "يلزم إرفاق صورة أو رابط أو إدخال اسم دواء للحفظ.";
  String get rx_med_name_ph => "اسم الدواء";
  String get rx_med_dose_ph => "الجرعة (مثال: 500 مجم)";
  String get rx_med_desc_ph => "ملاحظات (اختياري)";
  String get rx_frequency => "كم مرة";
  String get freq_once => "مرة واحدة";
  String get freq_per_day => "مرات في اليوم";
  String get freq_every_x => "كل فترة";
  String get freq_other => "أخرى";
  String get freq_every => "كل";
  String get unit_hours => "ساعات";
  String get unit_days => "أيام";
  String freq_other_ph(Gender gender) => "اكتب${_select(gender, {'female': 'ي', 'other': ''})} كم مرة";
  String freq_n_per_day(String n) => "$n يوميًا";
  String get rx_duration => "المدة";
  String get unit_weeks => "أسابيع";
  String get unit_months => "أشهر";
  String get dur_until_empty => "حتى انتهاء العلبة";
  String get dur_ongoing => "مستمر";
  String get dur_other => "أخرى";
  String dur_other_ph(Gender gender) => "اكتب${_select(gender, {'female': 'ي', 'other': ''})} المدة";
  String get rx_add_med => "إضافة دواء آخر";
  String get rx_self_added => "أضفتها أنت";
  String med_count(int n) =>
      "${_plural(n, one: 'دواء واحد', two: 'دواءين', few: '$n أدوية', many: '$n دواءً', other: '$n دواء')}";
  String get med_del_body_one => "سيُزال من جدولك اليومي. لا يمكن التراجع عن ذلك.";
  String get med_del_body_n => "ستُزال من جدولك اليومي. لا يمكن التراجع عن ذلك.";
  String rx_count(int n) =>
      "${_plural(n, one: 'وصفة واحدة', two: 'وصفتين', few: '$n وصفات', many: '$n وصفة', other: '$n وصفة')}";
  String get rx_del_body_one => "ستُحذف من هذا الجهاز. لا يمكن التراجع عن ذلك.";
  String get rx_del_body_n => "ستُحذف من هذا الجهاز. لا يمكن التراجع عن ذلك.";
  String get rx_self_note => "أضفتها أنت — لم تتأكد منها صيدلية.";
  String get rx_my_prescriptions => "وصفاتي";
  String get rx_take_photo => "التقاط صورة";
  String get rx_from_gallery => "الصور";
  String get rx_from_files => "اختيار ملف";
  String get rx_prescribed_by => "بواسطة";
  String get rx_default_title => "وصفة";
  String get dose_skipped => "تم التخطّي";
  String get dose_snoozed => "مؤجل";
  String get dose_missed => "فائت";
  String get med_scheduled => "الموعد";
  String get med_snooze15 => "تأجيل 15 دقيقة";
  String get med_skip => "تخطّي";
  String get med_add_title => "إضافة دواء";
  String get med_add_btn => "إضافة الدواء";
  String get med_a11y_need_name => "يلزم إدخال اسم الدواء للحفظ.";
  String get med_self_note => "لأدوية بدون وصفة طبية، مثل المسكنات والفيتامينات. تُحفظ على أنك أضفتها بنفسك.";
  String get med_when => "موعد الجرعة";
  String get med_dose_times => "مواعيد الجرعات";
  String get med_first_dose => "الجرعة الأولى";
  String get med_added => "تمت إضافة الدواء";
  String get dur_period => "لفترة محددة";
  String get meds_signin_help => "سجّل الدخول لعرض أدويتك.";
  String meds_empty_help(Gender gender) =>
      "لا توجد أدوية بعد. ${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} دواءً للبدء.";
  String get meds_none_today => "لا جرعات مجدولة اليوم.";
  String regimen_of(String name) => "أدوية $name اليومية";
  String member_meds_empty(String name) => "لا أدوية لـ$name بعد";
  String member_meds_empty_h(Gender gender, String name) => "${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} أدوية $name ومواعيدها لتظهر جرعات كل يوم هنا، حتى دون إنترنت.";
  String get med_edit_title => "تعديل الدواء";
  String get med_save_changes => "حفظ التعديلات";
  String get med_changes_saved => "تم حفظ التعديلات";
  String med_edit_hint(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على دواء لتعديله.";
  String get controlled => "دواء خاضع للرقابة";
  String med_dose_hint(Gender gender) =>
      "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على جرعة لتسجيلها أو لتعديل الدواء.";
  String dose_count(int n) =>
      "${_plural(n, one: 'جرعة واحدة', two: 'جرعتين', few: '$n جرعات', many: '$n جرعة', other: '$n جرعة')}";
  String adherence_a11y(int taken, String doses) => "أُخذت $taken من $doses خلال آخر 7 أيام";
  String get adherence_none => "لا توجد جرعات مجدولة خلال آخر 7 أيام";
  String get med_changed_t => "تغيّر هذا الدواء";
  String med_changed_b(String name) => "تغيّر «$name» أثناء التعديل، ربما على هاتف آخر. أيهما الصحيح؟";
  String get med_stopped_t => "تم إيقاف هذا الدواء";
  String med_stopped_b(String name) => "تم إيقاف «$name» أو حذفه أثناء التعديل، ربما على هاتف آخر. ما الصحيح؟";
  String get med_leave_stopped => "يبقى متوقفًا";
  String get med_still_taken => "ما زال مستمرًا، هكذا:";
  String get med_as_stored => "المحفوظ الآن";
  String get med_as_typed => "ما أدخلته";
  String dose_twice(String times) => "مسجلة كمأخوذة أكثر من مرة: $times";
  String dose_differs(String entries) => "مسجلة بشكل مختلف: $entries";
  String get dose_differs_q => "سُجلت هذه الجرعة بشكل مختلف، ربما على هاتفين. ماذا حدث؟";
  String get dose_off_plan => "مسجلة خارج مواعيدها";
  String dose_also(String times) => "مسجل كمأخوذ اليوم أيضًا: $times";
  String dose_logged_at(String what, String time) => "$what، سُجل الساعة $time";
  String dose_check(String times) => "يلزم التحقق: مسجل الساعة $times";
  String dose_same(String what, String times) => "$what مسجل كمأخوذ اليوم: $times";
  String dose_done(String times) => "مسجل كمأخوذ الساعة $times";
  String get dose_another => "جرعة أخرى؟";
  String dose_now_called(String name) => "اسمه الآن: $name";
  String get dose_one => "كانت جرعة واحدة";
  String get dose_undo_both => "التراجع عن الاثنتين";
  String get dose_undo_both_t => "التراجع عن التسجيلين؟";
  String get dose_undo_all => "التراجع عن الكل";
  String get dose_undo_all_t => "التراجع عن كل التسجيلات؟";
  String get dose_undo_both_b => "ستظهر هذه الجرعة غير مأخوذة، ويحين موعدها من جديد.";
  String get dose_no_ring => "لا يصدر بلسم تنبيهًا، ولن يذكّرك بهذه الجرعة.";
  String get dose_undo => "تراجع، الجرعة غير مسجلة";
  String get dose_undone => "لم تعد مسجلة";
  String get dose_history => "سجل الجرعات";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'meds_today':
        return meds_today;
      case 'taken':
        return taken;
      case 'due':
        return due;
      case 'take':
        return take;
      case 'skip_q':
        return skip_q;
      case 'skipped':
        return skipped;
      case 'mark_skip':
        return mark_skip;
      case 'meds_taken':
        return meds_taken;
      case 'medications':
        return medications;
      case 'morning':
        return morning;
      case 'evening':
        return evening;
      case 'sec_pm':
        return sec_pm;
      case 'adherence':
        return adherence;
      case 'regimen':
        return regimen;
      case 'last_7d':
        return last_7d;
      case 'rx_manage':
        return rx_manage;
      case 'rx_empty':
        return rx_empty;
      case 'rx_empty_h':
        return rx_empty_h;
      case 'rx_active':
        return rx_active;
      case 'rx_expired':
        return rx_expired;
      case 'rx_valid_until':
        return rx_valid_until;
      case 'rx_issued':
        return rx_issued;
      case 'rx_show':
        return rx_show;
      case 'rx_scan':
        return rx_scan;
      case 'rx_add':
        return rx_add;
      case 'rx_name':
        return rx_name;
      case 'rx_name_ph':
        return rx_name_ph;
      case 'rx_doctor_name':
        return rx_doctor_name;
      case 'rx_doctor_name_ph':
        return rx_doctor_name_ph;
      case 'rx_date':
        return rx_date;
      case 'rx_expiry':
        return rx_expiry;
      case 'rx_added':
        return rx_added;
      case 'rx_upload':
        return rx_upload;
      case 'rx_manual':
        return rx_manual;
      case 'rx_or_paste_url':
        return rx_or_paste_url;
      case 'rx_url_ph':
        return rx_url_ph;
      case 'rx_a11y_need_content':
        return rx_a11y_need_content;
      case 'rx_med_name_ph':
        return rx_med_name_ph;
      case 'rx_med_dose_ph':
        return rx_med_dose_ph;
      case 'rx_med_desc_ph':
        return rx_med_desc_ph;
      case 'rx_frequency':
        return rx_frequency;
      case 'freq_once':
        return freq_once;
      case 'freq_per_day':
        return freq_per_day;
      case 'freq_every_x':
        return freq_every_x;
      case 'freq_other':
        return freq_other;
      case 'freq_every':
        return freq_every;
      case 'unit_hours':
        return unit_hours;
      case 'unit_days':
        return unit_days;
      case 'freq_other_ph':
        return freq_other_ph;
      case 'freq_n_per_day':
        return freq_n_per_day;
      case 'rx_duration':
        return rx_duration;
      case 'unit_weeks':
        return unit_weeks;
      case 'unit_months':
        return unit_months;
      case 'dur_until_empty':
        return dur_until_empty;
      case 'dur_ongoing':
        return dur_ongoing;
      case 'dur_other':
        return dur_other;
      case 'dur_other_ph':
        return dur_other_ph;
      case 'rx_add_med':
        return rx_add_med;
      case 'rx_self_added':
        return rx_self_added;
      case 'med_count':
        return med_count;
      case 'med_del_body_one':
        return med_del_body_one;
      case 'med_del_body_n':
        return med_del_body_n;
      case 'rx_count':
        return rx_count;
      case 'rx_del_body_one':
        return rx_del_body_one;
      case 'rx_del_body_n':
        return rx_del_body_n;
      case 'rx_self_note':
        return rx_self_note;
      case 'rx_my_prescriptions':
        return rx_my_prescriptions;
      case 'rx_take_photo':
        return rx_take_photo;
      case 'rx_from_gallery':
        return rx_from_gallery;
      case 'rx_from_files':
        return rx_from_files;
      case 'rx_prescribed_by':
        return rx_prescribed_by;
      case 'rx_default_title':
        return rx_default_title;
      case 'dose_skipped':
        return dose_skipped;
      case 'dose_snoozed':
        return dose_snoozed;
      case 'dose_missed':
        return dose_missed;
      case 'med_scheduled':
        return med_scheduled;
      case 'med_snooze15':
        return med_snooze15;
      case 'med_skip':
        return med_skip;
      case 'med_add_title':
        return med_add_title;
      case 'med_add_btn':
        return med_add_btn;
      case 'med_a11y_need_name':
        return med_a11y_need_name;
      case 'med_self_note':
        return med_self_note;
      case 'med_when':
        return med_when;
      case 'med_dose_times':
        return med_dose_times;
      case 'med_first_dose':
        return med_first_dose;
      case 'med_added':
        return med_added;
      case 'dur_period':
        return dur_period;
      case 'meds_signin_help':
        return meds_signin_help;
      case 'meds_empty_help':
        return meds_empty_help;
      case 'meds_none_today':
        return meds_none_today;
      case 'regimen_of':
        return regimen_of;
      case 'member_meds_empty':
        return member_meds_empty;
      case 'member_meds_empty_h':
        return member_meds_empty_h;
      case 'med_edit_title':
        return med_edit_title;
      case 'med_save_changes':
        return med_save_changes;
      case 'med_changes_saved':
        return med_changes_saved;
      case 'med_edit_hint':
        return med_edit_hint;
      case 'controlled':
        return controlled;
      case 'med_dose_hint':
        return med_dose_hint;
      case 'dose_count':
        return dose_count;
      case 'adherence_a11y':
        return adherence_a11y;
      case 'adherence_none':
        return adherence_none;
      case 'med_changed_t':
        return med_changed_t;
      case 'med_changed_b':
        return med_changed_b;
      case 'med_stopped_t':
        return med_stopped_t;
      case 'med_stopped_b':
        return med_stopped_b;
      case 'med_leave_stopped':
        return med_leave_stopped;
      case 'med_still_taken':
        return med_still_taken;
      case 'med_as_stored':
        return med_as_stored;
      case 'med_as_typed':
        return med_as_typed;
      case 'dose_twice':
        return dose_twice;
      case 'dose_differs':
        return dose_differs;
      case 'dose_differs_q':
        return dose_differs_q;
      case 'dose_off_plan':
        return dose_off_plan;
      case 'dose_also':
        return dose_also;
      case 'dose_logged_at':
        return dose_logged_at;
      case 'dose_check':
        return dose_check;
      case 'dose_same':
        return dose_same;
      case 'dose_done':
        return dose_done;
      case 'dose_another':
        return dose_another;
      case 'dose_now_called':
        return dose_now_called;
      case 'dose_one':
        return dose_one;
      case 'dose_undo_both':
        return dose_undo_both;
      case 'dose_undo_both_t':
        return dose_undo_both_t;
      case 'dose_undo_all':
        return dose_undo_all;
      case 'dose_undo_all_t':
        return dose_undo_all_t;
      case 'dose_undo_both_b':
        return dose_undo_both_b;
      case 'dose_no_ring':
        return dose_no_ring;
      case 'dose_undo':
        return dose_undo;
      case 'dose_undone':
        return dose_undone;
      case 'dose_history':
        return dose_history;
      default:
        return super[key];
    }
  }
}

class NavStrings_ar extends NavStrings {
  final Strings_ar _parent;
  const NavStrings_ar(this._parent) : super(_parent);
  String get tab_home => "الرئيسية";
  String get tab_map => "قريب منك";
  String get tab_meds => "الأدوية";
  String get tab_profile => "الملف";
  String get menu_actions => "إجراءات";
  String get menu_go => "انتقال";
  String get menu_checkin => "متابعة جديدة";
  String get menu_quicklog => "تسجيل سريع";
  String get menu_emergency => "الطوارئ";
  String get menu_screenshot => "حفظ لقطة الشاشة…";
  String get menu_logs => "السجلّات";
  String get menu_devconfig => "إعدادات المطوّر";
  String get menu_prescriptions => "الوصفات";
  String get menu_records => "السجلات الصحية";
  String get menu_trends => "المؤشرات";
  String get gov_status => "حالة الخدمة";
  String get gov_delete => "حذف الحساب";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'tab_home':
        return tab_home;
      case 'tab_map':
        return tab_map;
      case 'tab_meds':
        return tab_meds;
      case 'tab_profile':
        return tab_profile;
      case 'menu_actions':
        return menu_actions;
      case 'menu_go':
        return menu_go;
      case 'menu_checkin':
        return menu_checkin;
      case 'menu_quicklog':
        return menu_quicklog;
      case 'menu_emergency':
        return menu_emergency;
      case 'menu_screenshot':
        return menu_screenshot;
      case 'menu_logs':
        return menu_logs;
      case 'menu_devconfig':
        return menu_devconfig;
      case 'menu_prescriptions':
        return menu_prescriptions;
      case 'menu_records':
        return menu_records;
      case 'menu_trends':
        return menu_trends;
      case 'gov_status':
        return gov_status;
      case 'gov_delete':
        return gov_delete;
      default:
        return super[key];
    }
  }
}

class OnboardingStrings_ar extends OnboardingStrings {
  final Strings_ar _parent;
  const OnboardingStrings_ar(this._parent) : super(_parent);
  String get w_title => "صحتك، دائمًا قريبة.";
  String get w_sub => "متابعة يومية، مواعيد الأدوية، ورسوم بيانية — محفوظة على هاتفك، وتُزامَن عند رغبتك.";
  String get w_create => "إنشاء حساب";
  String get w_device => "استخدمه على هذا الجهاز فقط";
  String get w_signin => "تسجيل الدخول";
  String get w_or_email => "أو بالبريد الإلكتروني";
  String get w_apple => "المتابعة باستخدام Apple";
  String get w_google => "المتابعة باستخدام Google";
  String get lang_to_en => "التبديل إلى الإنجليزية";
  String get lang_to_ar => "التبديل إلى العربية";
  String get pf_title => "عرّفنا بنفسك";
  String get pf_help => "هذا يساعد فريق الرعاية على قراءة تقاريرك بدقة.";
  String get pf_fname => "الاسم الأول";
  String get pf_lname => "اسم العائلة";
  String get pf_fname_ph => "مثال: ليلى";
  String get pf_lname_ph => "مثال: حسن";
  String get pf_dob => "تاريخ الميلاد";
  String get pf_dob_ph => "اضغط لاختيار التاريخ";
  String pf_name_bad(Gender gender) =>
      "استخدم${_select(gender, {'female': 'ي', 'other': ''})} حروفًا فقط. المسافات و - و ' مسموحة.";
  String pf_name_long(Gender gender) => "استخدم${_select(gender, {'female': 'ي', 'other': ''})} حتى 50 حرفًا.";
  String get pf_gender => "الجنس";
  String get pf_female => "أنثى";
  String get pf_male => "ذكر";
  String get pf_create => "إنشاء ملفّي";
  String get pf_creating => "جارٍ إنشاء حسابك…";
  String get pf_secure => "تبقى بياناتك على هذا الجهاز.";
  String get pf_secure_backup => "تبقى بياناتك على هذا الجهاز، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get dob_title => "تاريخ الميلاد";
  String get dob_confirm => "تأكيد";
  String get age_gate_body =>
      "بلسم متاح حاليًا لمن هم في سن 18 وأكثر. نعمل على إصدار للمستخدمين الأصغر سنًا بموافقة ولي الأمر.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'w_title':
        return w_title;
      case 'w_sub':
        return w_sub;
      case 'w_create':
        return w_create;
      case 'w_device':
        return w_device;
      case 'w_signin':
        return w_signin;
      case 'w_or_email':
        return w_or_email;
      case 'w_apple':
        return w_apple;
      case 'w_google':
        return w_google;
      case 'lang_to_en':
        return lang_to_en;
      case 'lang_to_ar':
        return lang_to_ar;
      case 'pf_title':
        return pf_title;
      case 'pf_help':
        return pf_help;
      case 'pf_fname':
        return pf_fname;
      case 'pf_lname':
        return pf_lname;
      case 'pf_fname_ph':
        return pf_fname_ph;
      case 'pf_lname_ph':
        return pf_lname_ph;
      case 'pf_dob':
        return pf_dob;
      case 'pf_dob_ph':
        return pf_dob_ph;
      case 'pf_name_bad':
        return pf_name_bad;
      case 'pf_name_long':
        return pf_name_long;
      case 'pf_gender':
        return pf_gender;
      case 'pf_female':
        return pf_female;
      case 'pf_male':
        return pf_male;
      case 'pf_create':
        return pf_create;
      case 'pf_creating':
        return pf_creating;
      case 'pf_secure':
        return pf_secure;
      case 'pf_secure_backup':
        return pf_secure_backup;
      case 'dob_title':
        return dob_title;
      case 'dob_confirm':
        return dob_confirm;
      case 'age_gate_body':
        return age_gate_body;
      default:
        return super[key];
    }
  }
}

class WalkthroughStrings_ar extends WalkthroughStrings {
  final Strings_ar _parent;
  const WalkthroughStrings_ar(this._parent) : super(_parent);
  String get wt_eyebrow_1 => "مفتوح · عربي · موثوق";
  String get wt_title_1 => "رعاية صحية تخصّنا أخيرًا.";
  String get wt_body_1 =>
      "بلسم أول وأكبر منصة صحية مفتوحة المصدر بُنيت في مصر والعالم العربي — بالعربية أولًا، ويملكها من يستخدمها.";
  String get wt_eyebrow_2 => "يوم مع بلسم";
  String get wt_title_2 => "من قياس هذا الصباح إلى الصيدلية الليلة.";
  String get wt_body_2 =>
      "سجلّ واحد، ومتابعة يومية واحدة، وخريطة واحدة للرعاية القريبة منك. جرّبها في الأسفل كما تظهر في التطبيق.";
  String get wt_eyebrow_3 => "ملكك دائمًا";
  String get wt_title_3 => "بياناتك تبقى ملكك.";
  String get wt_body_3 => "محفوظة على هاتفك وتعمل دون إنترنت. أنت تختار ما تشاركه، ومع من.";
  String get wt_skip => "تخطّي";
  String get wt_next => "التالي";
  String get wt_start => "ابدأ الآن";
  String get wt_demo_record => "السجلّ";
  String get wt_demo_checkin => "المتابعة";
  String get wt_demo_nearby => "قريب منك";
  String get wt_demo_rec1_t => "تحليل دم (CBC)";
  String get wt_demo_rec1_d => "قبل يومين";
  String get wt_demo_rec2_t => "تحويل إلى طبيب قلب";
  String get wt_demo_rec2_d => "قبل أسبوعين";
  String get wt_demo_mood_low => "منخفض";
  String get wt_demo_mood_okay => "عادي";
  String get wt_demo_mood_good => "جيد";
  String get wt_demo_mood_great => "ممتاز";
  String get wt_demo_pin1 => "صيدلية زهران";
  String get wt_demo_pin2 => "عيادة نور";
  String get wt_demo_pin3 => "مختبر المدينة";
  String get wt_analytics_note =>
      "نجمع أيضًا بيانات استخدام مجهولة لتحسين بلسم — لا تشمل سجلاتك الصحية أبدًا. يمكنك إيقافها في أي وقت من الملف ← الخصوصية والبيانات.";
  String a11y_step(int n, int total) => "الخطوة $n من $total";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'wt_eyebrow_1':
        return wt_eyebrow_1;
      case 'wt_title_1':
        return wt_title_1;
      case 'wt_body_1':
        return wt_body_1;
      case 'wt_eyebrow_2':
        return wt_eyebrow_2;
      case 'wt_title_2':
        return wt_title_2;
      case 'wt_body_2':
        return wt_body_2;
      case 'wt_eyebrow_3':
        return wt_eyebrow_3;
      case 'wt_title_3':
        return wt_title_3;
      case 'wt_body_3':
        return wt_body_3;
      case 'wt_skip':
        return wt_skip;
      case 'wt_next':
        return wt_next;
      case 'wt_start':
        return wt_start;
      case 'wt_demo_record':
        return wt_demo_record;
      case 'wt_demo_checkin':
        return wt_demo_checkin;
      case 'wt_demo_nearby':
        return wt_demo_nearby;
      case 'wt_demo_rec1_t':
        return wt_demo_rec1_t;
      case 'wt_demo_rec1_d':
        return wt_demo_rec1_d;
      case 'wt_demo_rec2_t':
        return wt_demo_rec2_t;
      case 'wt_demo_rec2_d':
        return wt_demo_rec2_d;
      case 'wt_demo_mood_low':
        return wt_demo_mood_low;
      case 'wt_demo_mood_okay':
        return wt_demo_mood_okay;
      case 'wt_demo_mood_good':
        return wt_demo_mood_good;
      case 'wt_demo_mood_great':
        return wt_demo_mood_great;
      case 'wt_demo_pin1':
        return wt_demo_pin1;
      case 'wt_demo_pin2':
        return wt_demo_pin2;
      case 'wt_demo_pin3':
        return wt_demo_pin3;
      case 'wt_analytics_note':
        return wt_analytics_note;
      case 'a11y_step':
        return a11y_step;
      default:
        return super[key];
    }
  }
}

class PrivacyStrings_ar extends PrivacyStrings {
  final Strings_ar _parent;
  const PrivacyStrings_ar(this._parent) : super(_parent);
  String get pv_sharing => "مشاركة البيانات";
  String get pv_share_team => "مشاركة التقارير مع فريق الرعاية";
  String get pv_share_team_h => "يرى أطباؤك قراءاتك اليومية";
  String get pv_analytics => "إحصاءات بلا هوية";
  String get pv_analytics_h => "ساعدنا على تحسين التطبيق";
  String get pv_replay => "مشاركة تسجيلات الشاشة";
  String get pv_replay_h =>
      "فقط عندما يطلب منك دعم بلسم ذلك. يُسجِّل شاشة التطبيق مع إخفاء كل النصوص والصور، ويتوقف تلقائيًا بعد 7 أيام.";
  String get pv_replay_on_h => "التسجيل يعمل الآن مع إخفاء كل النصوص والصور. يتوقف تلقائيًا بعد 7 أيام.";
  String pv_replay_restart_h(Gender gender) =>
      "أعِد${_select(gender, {'female': 'ي', 'other': ''})} تشغيل بلسم لبدء التسجيل. يتوقف تلقائيًا بعد 7 أيام.";
  String get pv_replay_code => "رمز الدعم";
  String pv_replay_code_h(Gender gender) =>
      "أرسل${_select(gender, {'female': 'ي', 'other': ''})} هذا الرمز إلى دعم بلسم ليجدوا تسجيلك.";
  String get pv_replay_code_copy => "نسخ رمز الدعم";
  String get pv_replay_code_copied => "تم نسخ رمز الدعم";
  String get pv_research => "المساهمة في الأبحاث";
  String get pv_research_h => "بيانات مجهولة للأبحاث الطبية";
  String pv_signin_disconnect_title(String provider) => "إلغاء ربط $provider؟";
  String pv_signin_disconnect_body(String provider) =>
      "لن تتمكن من تسجيل الدخول باستخدام $provider بعد الآن. يمكنك ربطه مرة أخرى لاحقًا.";
  String pv_signin_connect_a11y(String provider) => "ربط $provider";
  String pv_signin_disconnect_a11y(String provider) => "إلغاء ربط $provider";
  String pv_signin_busy(String provider) => "جارٍ تحديث $provider…";
  String get pv_signin_last => "هذه طريقتك الوحيدة لتسجيل الدخول. اربط طريقة أخرى قبل إلغاء ربطها.";
  String get pv_signin_load_failed => "تعذّر تحميل طرق تسجيل الدخول. اضغط للمحاولة مرة أخرى.";
  String get pv_signin_email_password => "البريد الإلكتروني وكلمة المرور";
  String get pv_signin_add => "إضافة";
  String get pv_signin_add_a11y => "إضافة بريد إلكتروني وكلمة مرور";
  String get pv_email_add_title => "إضافة بريد إلكتروني وكلمة مرور";
  String get pv_email_add_help => "سجّل الدخول ببريد إلكتروني وكلمة مرور أيضًا. سنرسل رمزًا لتأكيد أن البريد لك.";
  String get pv_email_add_send => "إرسال الرمز";
  String get pv_email_add_code_help => "أدخل الرمز المكوّن من 6 أرقام الذي أرسلناه إلى";
  String get pv_email_add_next => "متابعة";
  String get pv_email_add_resend => "إرسال رمز جديد";
  String get pv_email_add_change => "تغيير البريد الإلكتروني";
  String get pv_email_add_pw_help => "اختر كلمة مرور لتسجيل الدخول بها";
  String get pv_email_add_pw_label => "كلمة المرور";
  String get pv_email_add_save => "إضافة البريد الإلكتروني وكلمة المرور";
  String get pv_email_add_failed => "تعذّرت إضافة بريدك الإلكتروني. حاول مرة أخرى.";
  String get pv_signin_set_pw => "تعيين كلمة مرور";
  String get pv_signin_set_pw_a11y => "تعيين كلمة مرور لتسجيل الدخول بالبريد الإلكتروني";
  String get pv_set_pw_title => "تعيين كلمة مرور";
  String get pv_set_pw_help => "حسابك يستخدم هذا البريد الإلكتروني بالفعل. اختر كلمة مرور لتسجيل الدخول به أيضًا.";
  String get pv_set_pw_confirm_label => "تأكيد كلمة المرور";
  String get pv_set_pw_mismatch => "كلمتا المرور غير متطابقتين";
  String get pv_set_pw_save => "تعيين كلمة المرور";
  String get pv_set_pw_done => "تم تعيين كلمة المرور. يمكنك الآن تسجيل الدخول ببريدك الإلكتروني.";
  String get pv_set_pw_failed => "تعذّر تعيين كلمة المرور. حاول مرة أخرى.";
  String get pv_set_pw_no_email =>
      "لا يوجد تسجيل دخول بالبريد الإلكتروني لهذا الحساب بعد. أغلق هذه النافذة ثم افتح الحسابات المرتبطة.";
  String get pv_set_pw_signed_out => "تم تسجيل خروجك. سجّل الدخول مرة أخرى، ثم عيّن كلمة المرور.";
  String get pv_security => "الأمان";
  String get pv_bio => "قفل بالبصمة / الوجه";
  String pv_bio_h(Gender gender) => "افتح${_select(gender, {'female': 'ي', 'other': ''})} التطبيق ببصمة وجهك أو إصبعك";
  String get pv_pin => "طلب رمز PIN عند الفتح";
  String get pv_pin_h => "حماية إضافية";
  String get pv_yourdata => "بياناتك";
  String get pv_export => "تصدير بياناتي";
  String get pv_export_h => "ملف PDF أو جدول";
  String get pv_download => "تحميل السجلات الصحية";
  String get pv_download_h => "جميع التحاليل والأشعة";
  String get pv_connected => "التطبيقات المتصلة";
  String get pv_connected_h => "اختر التطبيقات الأخرى التي يمكنها الوصول إلى بياناتك";
  String get pv_danger => "منطقة الخطر";
  String get pv_delete => "حذف حسابي";
  String get pv_delete_h => "حذف دائم لكل بياناتك";
  String get pv_encrypted => "بياناتك مشفّرة ومحمية";
  String get pv_title => "خصوصيتك وبياناتك";
  String get pv_collect => "ما الذي نجمعه";
  String get pv_protect => "كيف نحميها";
  String get pv_rights => "حقوقك";
  String get pv_authority => "جهة حماية البيانات";
  String get pv_sharing2 => "المشاركة";
  String get pv_deletion => "الحذف";
  String get pv_saving => "جارٍ الحفظ…";
  String get pv_agree => "أوافق وأتابع";
  String get pv_intro_body => "قبل المتابعة، راجع كيف نتعامل مع بياناتك. تبقى بياناتك الصحية على جهازك.";
  String get pv_notice_collect_backup =>
      "يُحفظ ملفك الصحي وأدويتك وسجل الجرعات على هذا الجهاز، وفي آي كلاود أو جوجل درايف الخاص بك إن اخترت ذلك. هذه النسخة مشفّرة: لا يستطيع بلسم ولا أبل ولا جوجل قراءتها. لا تخزّن سحابة بلسم سوى هوية حسابك، وليس بياناتك الطبية أبدًا.";
  String get pv_intro_body_backup =>
      "قبل المتابعة، راجع كيف نتعامل مع بياناتك. تبقى بياناتك الصحية على جهازك، إلا إذا اخترت نسخها احتياطيًا إلى سحابتك الخاصة. وعندها تُشفَّر أولًا.";
  String get pv_collect_body =>
      "بيانات حسابك الأساسية فقط: البريد والدولة واللغة. تبقى سجلاتك الصحية مشفّرة على جهازك.";
  String get pv_collect_body_backup =>
      "بيانات حسابك الأساسية فقط: البريد والدولة واللغة. تُحفظ سجلاتك الصحية على جهازك. وعند تشغيل النسخ الاحتياطي، تذهب نسخة مشفّرة إلى آي كلاود أو جوجل درايف الخاص بك. لا يستطيع بلسم ولا أبل ولا جوجل قراءتها.";
  String get pv_protect_body => "بياناتك مشفّرة على جهازك، وتنتقل بأمان، ولا يراها إلا من يحتاج إليها.";
  String get pv_rights_body => "يمكنك الوصول إلى بياناتك أو تصحيحها أو حذفها في أي وقت من إعدادات الحساب.";
  String pv_authority_body(String authority) => "الجهة المشرفة على حماية بياناتك في بلدك: $authority.";
  String get pv_sharing_body => "لا نبيع بياناتك. لا نشاركها إلا بموافقتك الواضحة، أو إذا كان القانون يلزمنا بذلك.";
  String get pv_deletion_body => "حذف حسابك يمسح بياناتك من نظامنا ومن جهازك.";
  String get pv_scroll_hint => "مرّر للأسفل للمتابعة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'pv_sharing':
        return pv_sharing;
      case 'pv_share_team':
        return pv_share_team;
      case 'pv_share_team_h':
        return pv_share_team_h;
      case 'pv_analytics':
        return pv_analytics;
      case 'pv_analytics_h':
        return pv_analytics_h;
      case 'pv_replay':
        return pv_replay;
      case 'pv_replay_h':
        return pv_replay_h;
      case 'pv_replay_on_h':
        return pv_replay_on_h;
      case 'pv_replay_restart_h':
        return pv_replay_restart_h;
      case 'pv_replay_code':
        return pv_replay_code;
      case 'pv_replay_code_h':
        return pv_replay_code_h;
      case 'pv_replay_code_copy':
        return pv_replay_code_copy;
      case 'pv_replay_code_copied':
        return pv_replay_code_copied;
      case 'pv_research':
        return pv_research;
      case 'pv_research_h':
        return pv_research_h;
      case 'pv_signin_disconnect_title':
        return pv_signin_disconnect_title;
      case 'pv_signin_disconnect_body':
        return pv_signin_disconnect_body;
      case 'pv_signin_connect_a11y':
        return pv_signin_connect_a11y;
      case 'pv_signin_disconnect_a11y':
        return pv_signin_disconnect_a11y;
      case 'pv_signin_busy':
        return pv_signin_busy;
      case 'pv_signin_last':
        return pv_signin_last;
      case 'pv_signin_load_failed':
        return pv_signin_load_failed;
      case 'pv_signin_email_password':
        return pv_signin_email_password;
      case 'pv_signin_add':
        return pv_signin_add;
      case 'pv_signin_add_a11y':
        return pv_signin_add_a11y;
      case 'pv_email_add_title':
        return pv_email_add_title;
      case 'pv_email_add_help':
        return pv_email_add_help;
      case 'pv_email_add_send':
        return pv_email_add_send;
      case 'pv_email_add_code_help':
        return pv_email_add_code_help;
      case 'pv_email_add_next':
        return pv_email_add_next;
      case 'pv_email_add_resend':
        return pv_email_add_resend;
      case 'pv_email_add_change':
        return pv_email_add_change;
      case 'pv_email_add_pw_help':
        return pv_email_add_pw_help;
      case 'pv_email_add_pw_label':
        return pv_email_add_pw_label;
      case 'pv_email_add_save':
        return pv_email_add_save;
      case 'pv_email_add_failed':
        return pv_email_add_failed;
      case 'pv_signin_set_pw':
        return pv_signin_set_pw;
      case 'pv_signin_set_pw_a11y':
        return pv_signin_set_pw_a11y;
      case 'pv_set_pw_title':
        return pv_set_pw_title;
      case 'pv_set_pw_help':
        return pv_set_pw_help;
      case 'pv_set_pw_confirm_label':
        return pv_set_pw_confirm_label;
      case 'pv_set_pw_mismatch':
        return pv_set_pw_mismatch;
      case 'pv_set_pw_save':
        return pv_set_pw_save;
      case 'pv_set_pw_done':
        return pv_set_pw_done;
      case 'pv_set_pw_failed':
        return pv_set_pw_failed;
      case 'pv_set_pw_no_email':
        return pv_set_pw_no_email;
      case 'pv_set_pw_signed_out':
        return pv_set_pw_signed_out;
      case 'pv_security':
        return pv_security;
      case 'pv_bio':
        return pv_bio;
      case 'pv_bio_h':
        return pv_bio_h;
      case 'pv_pin':
        return pv_pin;
      case 'pv_pin_h':
        return pv_pin_h;
      case 'pv_yourdata':
        return pv_yourdata;
      case 'pv_export':
        return pv_export;
      case 'pv_export_h':
        return pv_export_h;
      case 'pv_download':
        return pv_download;
      case 'pv_download_h':
        return pv_download_h;
      case 'pv_connected':
        return pv_connected;
      case 'pv_connected_h':
        return pv_connected_h;
      case 'pv_danger':
        return pv_danger;
      case 'pv_delete':
        return pv_delete;
      case 'pv_delete_h':
        return pv_delete_h;
      case 'pv_encrypted':
        return pv_encrypted;
      case 'pv_title':
        return pv_title;
      case 'pv_collect':
        return pv_collect;
      case 'pv_protect':
        return pv_protect;
      case 'pv_rights':
        return pv_rights;
      case 'pv_authority':
        return pv_authority;
      case 'pv_sharing2':
        return pv_sharing2;
      case 'pv_deletion':
        return pv_deletion;
      case 'pv_saving':
        return pv_saving;
      case 'pv_agree':
        return pv_agree;
      case 'pv_intro_body':
        return pv_intro_body;
      case 'pv_notice_collect_backup':
        return pv_notice_collect_backup;
      case 'pv_intro_body_backup':
        return pv_intro_body_backup;
      case 'pv_collect_body':
        return pv_collect_body;
      case 'pv_collect_body_backup':
        return pv_collect_body_backup;
      case 'pv_protect_body':
        return pv_protect_body;
      case 'pv_rights_body':
        return pv_rights_body;
      case 'pv_authority_body':
        return pv_authority_body;
      case 'pv_sharing_body':
        return pv_sharing_body;
      case 'pv_deletion_body':
        return pv_deletion_body;
      case 'pv_scroll_hint':
        return pv_scroll_hint;
      default:
        return super[key];
    }
  }
}

class ProfileStrings_ar extends ProfileStrings {
  final Strings_ar _parent;
  const ProfileStrings_ar(this._parent) : super(_parent);
  String get m_bp => "ضغط الدم";
  String get m_glucose => "سكر الدم";
  String get m_mood => "المزاج";
  String get m_pain => "الألم";
  String get m_weight => "الوزن";
  String get m_o2 => "الأكسجين";
  String get m_pulse => "النبض";
  String pc_title(Gender gender) => "أكمل${_select(gender, {'female': 'ي', 'other': ''})} ملفك الشخصي";
  String pc_missing(String fields) => "الناقص: $fields";
  String get pc_f_name => "الاسم";
  String get pc_f_dob => "تاريخ الميلاد";
  String get pc_f_gender => "الجنس";
  String get pc_f_blood => "فصيلة الدم";
  String get p_personal => "تفاصيل الحساب";
  String get pd_account => "الحساب";
  String get pd_handle_hint => "اسم مستخدمك الفريد على بلسم";
  String get pd_share_qr => "رمز QR للطوارئ";
  String get pd_nationality => "الجنسية";
  String get pd_blood => "فصيلة الدم";
  String get pd_weight => "الوزن";
  String get pd_height => "الطول";
  String get pd_phone => "رقم الهاتف";
  String get pd_nid => "الرقم القومي";
  String get pd_emergency => "جهة اتصال الطوارئ";
  String get pd_em_name => "الاسم";
  String get pd_em_rel => "صلة القرابة";
  String get pd_em_phone => "الهاتف";
  String get pd_save => "حفظ التعديلات";
  String get pd_saved => "تم الحفظ";
  String get pd_saving => "جارٍ الحفظ…";
  String pd_number_invalid(Gender gender) => "أدخل${_select(gender, {'female': 'ي', 'other': ''})} رقمًا صالحًا";
  String get hc_title => "تغيير اسم المستخدم؟";
  String get hc_body =>
      "يتوقف رابطك القديم عن العمل فورًا. من لديه الرابط، مثل الطبيب أو أحد أفراد العائلة، سيحتاج إلى الرابط الجديد.";
  String get hc_from => "من";
  String get hc_to => "إلى";
  String get hc_confirm => "تغيير اسم المستخدم";
  String get hc_cancel => "إبقاء الاسم الحالي";
  String get conn_accounts => "الحسابات المرتبطة";
  String get conn_apple => "Apple ID";
  String get conn_google => "حساب Google";
  String get conn_primary => "مرتبط";
  String get conn_remove => "إزالة";
  String get conn_connect => "ربط";
  String get p_cond => "الملف الطبي";
  String get p_care => "فريق الرعاية";
  String get p_lang => "اللغة";
  String get p_privacy => "الخصوصية والبيانات";
  String get p_help => "المساعدة والدعم";
  String get acct_load_failed => "تعذّر تحميل حسابك.";
  String get acct_retry => "إعادة المحاولة";
  String get p_signout => "تسجيل الخروج";
  String get p_emergency => "الطوارئ";
  String get pd_kg => "كجم";
  String get pd_cm => "سم";
  String get pd_conditions => "الحالات المزمنة";
  String get pd_allergies => "الحساسية";
  String get pd_measurements => "القياسات";
  String pd_add_cond(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} حالة…";
  String pd_add_alg(Gender gender) => "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} حساسية…";
  String get bmi_label => "مؤشر كتلة الجسم";
  String get bmi_under => "نقص وزن";
  String get bmi_normal => "صحي";
  String get bmi_over => "زيادة وزن";
  String get bmi_obese => "سمنة";
  String get p_country => "الدولة";
  String get pd_primary => "أساسي";
  String get pd_basic_info => "المعلومات الأساسية";
  String get pd_contact_section => "معلومات الاتصال";
  String get pd_add_contact => "إضافة جهة اتصال";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'm_bp':
        return m_bp;
      case 'm_glucose':
        return m_glucose;
      case 'm_mood':
        return m_mood;
      case 'm_pain':
        return m_pain;
      case 'm_weight':
        return m_weight;
      case 'm_o2':
        return m_o2;
      case 'm_pulse':
        return m_pulse;
      case 'pc_title':
        return pc_title;
      case 'pc_missing':
        return pc_missing;
      case 'pc_f_name':
        return pc_f_name;
      case 'pc_f_dob':
        return pc_f_dob;
      case 'pc_f_gender':
        return pc_f_gender;
      case 'pc_f_blood':
        return pc_f_blood;
      case 'p_personal':
        return p_personal;
      case 'pd_account':
        return pd_account;
      case 'pd_handle_hint':
        return pd_handle_hint;
      case 'pd_share_qr':
        return pd_share_qr;
      case 'pd_nationality':
        return pd_nationality;
      case 'pd_blood':
        return pd_blood;
      case 'pd_weight':
        return pd_weight;
      case 'pd_height':
        return pd_height;
      case 'pd_phone':
        return pd_phone;
      case 'pd_nid':
        return pd_nid;
      case 'pd_emergency':
        return pd_emergency;
      case 'pd_em_name':
        return pd_em_name;
      case 'pd_em_rel':
        return pd_em_rel;
      case 'pd_em_phone':
        return pd_em_phone;
      case 'pd_save':
        return pd_save;
      case 'pd_saved':
        return pd_saved;
      case 'pd_saving':
        return pd_saving;
      case 'pd_number_invalid':
        return pd_number_invalid;
      case 'hc_title':
        return hc_title;
      case 'hc_body':
        return hc_body;
      case 'hc_from':
        return hc_from;
      case 'hc_to':
        return hc_to;
      case 'hc_confirm':
        return hc_confirm;
      case 'hc_cancel':
        return hc_cancel;
      case 'conn_accounts':
        return conn_accounts;
      case 'conn_apple':
        return conn_apple;
      case 'conn_google':
        return conn_google;
      case 'conn_primary':
        return conn_primary;
      case 'conn_remove':
        return conn_remove;
      case 'conn_connect':
        return conn_connect;
      case 'p_cond':
        return p_cond;
      case 'p_care':
        return p_care;
      case 'p_lang':
        return p_lang;
      case 'p_privacy':
        return p_privacy;
      case 'p_help':
        return p_help;
      case 'acct_load_failed':
        return acct_load_failed;
      case 'acct_retry':
        return acct_retry;
      case 'p_signout':
        return p_signout;
      case 'p_emergency':
        return p_emergency;
      case 'pd_kg':
        return pd_kg;
      case 'pd_cm':
        return pd_cm;
      case 'pd_conditions':
        return pd_conditions;
      case 'pd_allergies':
        return pd_allergies;
      case 'pd_measurements':
        return pd_measurements;
      case 'pd_add_cond':
        return pd_add_cond;
      case 'pd_add_alg':
        return pd_add_alg;
      case 'bmi_label':
        return bmi_label;
      case 'bmi_under':
        return bmi_under;
      case 'bmi_normal':
        return bmi_normal;
      case 'bmi_over':
        return bmi_over;
      case 'bmi_obese':
        return bmi_obese;
      case 'p_country':
        return p_country;
      case 'pd_primary':
        return pd_primary;
      case 'pd_basic_info':
        return pd_basic_info;
      case 'pd_contact_section':
        return pd_contact_section;
      case 'pd_add_contact':
        return pd_add_contact;
      default:
        return super[key];
    }
  }
}

class EcosystemStrings_ar extends EcosystemStrings {
  final Strings_ar _parent;
  const EcosystemStrings_ar(this._parent) : super(_parent);
  String get eco_row => "عن بلسم والمجتمع";
  String get eco_title => "عن بلسم";
  String get eco_hero => "بلسم أكبر من هذا التطبيق";
  String get eco_sub => "نظام صحي يملكه المجتمع في العالم العربي. يمكن لأي شخص معرفة كيف يعمل. وبياناتك تبقى ملكك.";
  String get eco_p1h => "هذا التطبيق — لك";
  String get eco_p1b => "سجلاتك وأدويتك ومواعيدك، كاملة وبلغتك.";
  String get eco_p2h => "بلسم برو — للصيدليات والعيادات";
  String get eco_p2b => "الوصفات والمخزون والزيارات في نظام واحد مفتوح. يعمل بلا إنترنت. سيتوفر لاحقًا.";
  String get eco_help_t => "ساعد بلسم على الانتشار";
  String get eco_help_sub => "بلسم ملك لمن يستخدمه. وكل خطوة مما يلي تجعله أقوى.";
  String get eco_tagline => "مفتوح · عربي · موثوق";
  String eco_a1h(Gender gender) => "أخبر${_select(gender, {'female': 'ي', 'other': ''})} شخصًا تثق${_select(gender, {
            'female': 'ين',
            'other': ''
          })} به";
  String get eco_a1b => "ينتشر بلسم بين العائلة والجيران — توصية واحدة في كل مرة.";
  String eco_a2h(Gender gender) => "شارك${_select(gender, {'female': 'ي', 'other': ''})} ملاحظاتك";
  String get eco_a2b => "قيّم التطبيق وأخبرنا بما يجب تحسينه. الفريق يقرأ كل ملاحظة.";
  String get eco_a3h => "اسأل صيدليتك أو عيادتك";
  String get eco_a3b => "تنضم الصيدليات والعيادات عندما يسأل المرضى. يمكنك ذكر بلسم في زيارتك القادمة. وهو مجاني لهم.";
  String get eco_a4h => "ساهم في المشروع";
  String get eco_a4b => "مطوّرون ومترجمون وأطباء — الشيفرة المصدرية وخططنا مفتوحة للجميع.";
  String get eco_share_text => "أستخدم بلسم لمتابعة صحتي — مجاني، ومفتوح، وبياناتك على جهازك. حمّله من هنا:";
  String get eco_share_text_backup =>
      "أستخدم بلسم لمتابعة صحتي، مجاني ومفتوح. بياناتي على جهازي، وفي سحابتي الخاصة إن اخترت ذلك. حمّله من هنا:";
  String get eco_link_copied => "تم نسخ الرابط";
  String get eco_follow_t => "تابع بلسم";
  String get eco_follow_sub => "أخبار المشروع، والشيفرة المفتوحة، وطرق دعمه.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'eco_row':
        return eco_row;
      case 'eco_title':
        return eco_title;
      case 'eco_hero':
        return eco_hero;
      case 'eco_sub':
        return eco_sub;
      case 'eco_p1h':
        return eco_p1h;
      case 'eco_p1b':
        return eco_p1b;
      case 'eco_p2h':
        return eco_p2h;
      case 'eco_p2b':
        return eco_p2b;
      case 'eco_help_t':
        return eco_help_t;
      case 'eco_help_sub':
        return eco_help_sub;
      case 'eco_tagline':
        return eco_tagline;
      case 'eco_a1h':
        return eco_a1h;
      case 'eco_a1b':
        return eco_a1b;
      case 'eco_a2h':
        return eco_a2h;
      case 'eco_a2b':
        return eco_a2b;
      case 'eco_a3h':
        return eco_a3h;
      case 'eco_a3b':
        return eco_a3b;
      case 'eco_a4h':
        return eco_a4h;
      case 'eco_a4b':
        return eco_a4b;
      case 'eco_share_text':
        return eco_share_text;
      case 'eco_share_text_backup':
        return eco_share_text_backup;
      case 'eco_link_copied':
        return eco_link_copied;
      case 'eco_follow_t':
        return eco_follow_t;
      case 'eco_follow_sub':
        return eco_follow_sub;
      default:
        return super[key];
    }
  }
}

class FeedbackStrings_ar extends FeedbackStrings {
  final Strings_ar _parent;
  const FeedbackStrings_ar(this._parent) : super(_parent);
  String get fb_row => "التقييم والملاحظات";
  String get fb_title => "رأيك في بلسم؟";
  String fb_rate_q(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على زهرة للتقييم";
  String get fb_r1 => "يحتاج تحسينًا";
  String get fb_r2 => "يمكن أن يكون أفضل";
  String get fb_r3 => "مقبول";
  String get fb_r4 => "جيد";
  String get fb_r5 => "ممتاز";
  String get fb_last => "آخر مشاركة";
  String get fb_about => "ما موضوع ملاحظتك؟";
  String get fb_note_lbl => "أخبرنا المزيد";
  String get fb_optional => "اختياري";
  String get fb_ph => "ما الذي أعجبك؟ وما الذي لم يعجبك؟";
  String get fb_privacy =>
      "تُرسل إلى فريق بلسم، وليس إلى متجر التطبيقات. من فضلك لا تكتب تفاصيل صحية — بياناتك الصحية تبقى على جهازك.";
  String get fb_privacy_backup =>
      "تُرسل إلى فريق بلسم، وليس إلى متجر التطبيقات. من فضلك لا تكتب تفاصيل صحية. لا يستطيع بلسم قراءة بياناتك الصحية.";
  String fb_failed(Gender gender) =>
      "تعذّر إرسال ملاحظتك. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get fb_send => "إرسال الملاحظات";
  String get fb_thanks => "وصلتنا. شكرًا لك.";
  String get fb_thanks_sub => "فريق بلسم يقرأ كل ملاحظة، وملاحظتك تجعل بلسم أفضل للجميع.";
  String get fb_done => "تم";
  String get fb_t_general => "عام";
  String get fb_t_ease => "سهولة الاستخدام";
  String get fb_t_records => "السجلات";
  String get fb_t_meds => "الأدوية";
  String get fb_t_arabic => "العربية واللغة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'fb_row':
        return fb_row;
      case 'fb_title':
        return fb_title;
      case 'fb_rate_q':
        return fb_rate_q;
      case 'fb_r1':
        return fb_r1;
      case 'fb_r2':
        return fb_r2;
      case 'fb_r3':
        return fb_r3;
      case 'fb_r4':
        return fb_r4;
      case 'fb_r5':
        return fb_r5;
      case 'fb_last':
        return fb_last;
      case 'fb_about':
        return fb_about;
      case 'fb_note_lbl':
        return fb_note_lbl;
      case 'fb_optional':
        return fb_optional;
      case 'fb_ph':
        return fb_ph;
      case 'fb_privacy':
        return fb_privacy;
      case 'fb_privacy_backup':
        return fb_privacy_backup;
      case 'fb_failed':
        return fb_failed;
      case 'fb_send':
        return fb_send;
      case 'fb_thanks':
        return fb_thanks;
      case 'fb_thanks_sub':
        return fb_thanks_sub;
      case 'fb_done':
        return fb_done;
      case 'fb_t_general':
        return fb_t_general;
      case 'fb_t_ease':
        return fb_t_ease;
      case 'fb_t_records':
        return fb_t_records;
      case 'fb_t_meds':
        return fb_t_meds;
      case 'fb_t_arabic':
        return fb_t_arabic;
      default:
        return super[key];
    }
  }
}

class RecordsStrings_ar extends RecordsStrings {
  final Strings_ar _parent;
  const RecordsStrings_ar(this._parent) : super(_parent);
  String get reports => "التقارير السابقة";
  String get rec_search_ph => "ابحث في السجلات والوسوم والنتائج…";
  String get rec_tags => "الوسوم";
  String rec_tags_ph(Gender gender) => "${_select(gender, {
            'female': 'اكتبي',
            'other': 'اكتب'
          })} وسمًا ثم اضغط${_select(gender, {'female': 'ي', 'other': ''})} تم";
  String get rec_no_results => "لا سجلات مطابقة";
  String get rec_no_results_h => "لا سجلات تطابق";
  String get rec_no_results_h2 => "لا شيء في هذه الفئة بعد.";
  String get rec_clear_filters => "مسح التصفية";
  String get prescriptions => "الوصفات الطبية";
  String get records => "السجلات الصحية";
  String get all_records => "الكل";
  String get rec_lab => "تحاليل";
  String get rec_scan => "أشعة";
  String get rec_report => "تقارير";
  String get rec_lab_one => "تحليل";
  String get rec_scan_one => "أشعة";
  String get rec_report_one => "تقرير";
  String get rec_self => "رفعته بنفسك";
  String get rec_empty => "لا توجد سجلات بعد";
  String get rec_source => "المصدر";
  String get rec_view => "عرض المستند";
  String get rec_kind_image => "صورة";
  String get rec_preview => "معاينة المستند";
  String get rec_preview_failed => "تعذّر فتح هذا الملف.";
  String get rec_share => "مشاركة مع الطبيب";
  String rec_empty_h(Gender gender) =>
      "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} تحليلًا أو أشعة أو تقريرًا لتحتفظ${_select(gender, {
            'female': 'ي',
            'other': ''
          })} بتاريخك كاملًا في مكان واحد.";
  String get rec_pick_type => "ما نوع السجل؟";
  String get rec_title => "العنوان";
  String get rec_title_ph => "مثال: تحليل السكر التراكمي";
  String get rec_attach => "إرفاق ملف أو صورة";
  String get rec_attach_h => "ملف PDF أو صورة لتقرير ورقي أو صورة أشعة.";
  String get rec_take_photo => "التقاط صورة";
  String get rec_from_files => "اختيار ملف";
  String get rec_added => "تمت إضافة السجل";
  String get rec_added_h => "محفوظ على جهازك. وهو ملكك وحدك.";
  String get tag_diabetes => "السكري";
  String get tag_cholesterol => "الكولسترول";
  String get tag_kidney => "الكلى";
  String get tag_thyroid => "الغدة الدرقية";
  String get tag_chest => "الصدر";
  String get tag_abdomen => "البطن";
  String get tag_bone => "العظام";
  String get tag_follow_up => "متابعة";
  String get tag_cardiology => "القلب";
  String get tag_surgery => "جراحة";
  String get tag_referral => "تحويل";
  String get att_add => "إضافة ملف";
  String get att_source_title => "إضافة ملف";
  String get att_src_files => "الملفات";
  String get att_src_files_h => "ملف PDF أو صورة محفوظة على هذا الجهاز";
  String get att_src_gallery => "الصور";
  String att_src_gallery_h(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} من مكتبة الصور";
  String get att_src_paste => "لصق";
  String get att_src_paste_h => "صورة أو رابط نسخته";
  String get att_src_url => "رابط";
  String att_src_url_h(Gender gender) => "${_select(gender, {
            'female': 'اكتبي',
            'other': 'اكتب'
          })} أو ${_select(gender, {'female': 'الصقي', 'other': 'الصق'})} رابطًا";
  String get att_url_title => "إضافة رابط";
  String get att_url_hint => "https://…";
  String get att_url_bad => "يجب أن يبدأ الرابط بـ https://";
  String get att_url_note => "يحفظ بلسم الرابط فقط ولا يحمّل شيئًا. يفتح الرابط في متصفحك.";
  String att_n_files(int n) =>
      "${_plural(n, one: 'ملف واحد', two: 'ملفان', few: '$n ملفات', many: '$n ملفًا', other: '$n ملف')}";
  String get att_a11y_photo => "مرفق صورة";
  String get att_a11y_pdf => "مرفق PDF";
  String att_a11y_of(String n, String total) => "$n من $total";
  String get att_a11y_remove => "إزالة المرفق";
  String get att_a11y_prev => "الملف السابق";
  String get att_a11y_next => "الملف التالي";
  String att_a11y_from(String title) => "من $title";
  String att_a11y_from_on(String title, String date) => "من $title، $date";
  String att_a11y_on(String date) => "بتاريخ $date";
  String rec_n_selected(String n) => "تم تحديد $n";
  String rec_delete_n_title(String n) => "حذف $n من السجلات؟";
  String get rec_delete_n_body => "تُحذف السجلات وملفاتها من هذا الجهاز. لا يمكن التراجع.";
  String get rec_delete_confirm => "حذف";
  String get rec_delete_1_title => "حذف هذا السجل؟";
  String rec_edit_title(String type) => "تعديل · $type";
  String get rec_changes_saved => "تم حفظ التعديلات";
  String get rec_save_changes => "حفظ التعديلات";
  String rec_save_failed(Gender gender) =>
      "تعذّر الحفظ. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'reports':
        return reports;
      case 'rec_search_ph':
        return rec_search_ph;
      case 'rec_tags':
        return rec_tags;
      case 'rec_tags_ph':
        return rec_tags_ph;
      case 'rec_no_results':
        return rec_no_results;
      case 'rec_no_results_h':
        return rec_no_results_h;
      case 'rec_no_results_h2':
        return rec_no_results_h2;
      case 'rec_clear_filters':
        return rec_clear_filters;
      case 'prescriptions':
        return prescriptions;
      case 'records':
        return records;
      case 'all_records':
        return all_records;
      case 'rec_lab':
        return rec_lab;
      case 'rec_scan':
        return rec_scan;
      case 'rec_report':
        return rec_report;
      case 'rec_lab_one':
        return rec_lab_one;
      case 'rec_scan_one':
        return rec_scan_one;
      case 'rec_report_one':
        return rec_report_one;
      case 'rec_self':
        return rec_self;
      case 'rec_empty':
        return rec_empty;
      case 'rec_source':
        return rec_source;
      case 'rec_view':
        return rec_view;
      case 'rec_kind_image':
        return rec_kind_image;
      case 'rec_preview':
        return rec_preview;
      case 'rec_preview_failed':
        return rec_preview_failed;
      case 'rec_share':
        return rec_share;
      case 'rec_empty_h':
        return rec_empty_h;
      case 'rec_pick_type':
        return rec_pick_type;
      case 'rec_title':
        return rec_title;
      case 'rec_title_ph':
        return rec_title_ph;
      case 'rec_attach':
        return rec_attach;
      case 'rec_attach_h':
        return rec_attach_h;
      case 'rec_take_photo':
        return rec_take_photo;
      case 'rec_from_files':
        return rec_from_files;
      case 'rec_added':
        return rec_added;
      case 'rec_added_h':
        return rec_added_h;
      case 'tag_diabetes':
        return tag_diabetes;
      case 'tag_cholesterol':
        return tag_cholesterol;
      case 'tag_kidney':
        return tag_kidney;
      case 'tag_thyroid':
        return tag_thyroid;
      case 'tag_chest':
        return tag_chest;
      case 'tag_abdomen':
        return tag_abdomen;
      case 'tag_bone':
        return tag_bone;
      case 'tag_follow_up':
        return tag_follow_up;
      case 'tag_cardiology':
        return tag_cardiology;
      case 'tag_surgery':
        return tag_surgery;
      case 'tag_referral':
        return tag_referral;
      case 'att_add':
        return att_add;
      case 'att_source_title':
        return att_source_title;
      case 'att_src_files':
        return att_src_files;
      case 'att_src_files_h':
        return att_src_files_h;
      case 'att_src_gallery':
        return att_src_gallery;
      case 'att_src_gallery_h':
        return att_src_gallery_h;
      case 'att_src_paste':
        return att_src_paste;
      case 'att_src_paste_h':
        return att_src_paste_h;
      case 'att_src_url':
        return att_src_url;
      case 'att_src_url_h':
        return att_src_url_h;
      case 'att_url_title':
        return att_url_title;
      case 'att_url_hint':
        return att_url_hint;
      case 'att_url_bad':
        return att_url_bad;
      case 'att_url_note':
        return att_url_note;
      case 'att_n_files':
        return att_n_files;
      case 'att_a11y_photo':
        return att_a11y_photo;
      case 'att_a11y_pdf':
        return att_a11y_pdf;
      case 'att_a11y_of':
        return att_a11y_of;
      case 'att_a11y_remove':
        return att_a11y_remove;
      case 'att_a11y_prev':
        return att_a11y_prev;
      case 'att_a11y_next':
        return att_a11y_next;
      case 'att_a11y_from':
        return att_a11y_from;
      case 'att_a11y_from_on':
        return att_a11y_from_on;
      case 'att_a11y_on':
        return att_a11y_on;
      case 'rec_n_selected':
        return rec_n_selected;
      case 'rec_delete_n_title':
        return rec_delete_n_title;
      case 'rec_delete_n_body':
        return rec_delete_n_body;
      case 'rec_delete_confirm':
        return rec_delete_confirm;
      case 'rec_delete_1_title':
        return rec_delete_1_title;
      case 'rec_edit_title':
        return rec_edit_title;
      case 'rec_changes_saved':
        return rec_changes_saved;
      case 'rec_save_changes':
        return rec_save_changes;
      case 'rec_save_failed':
        return rec_save_failed;
      default:
        return super[key];
    }
  }
}

class SettingsStrings_ar extends SettingsStrings {
  final Strings_ar _parent;
  const SettingsStrings_ar(this._parent) : super(_parent);
  String get trust_private => "خصوصية تلقائية";
  String get trust_offline => "يعمل دون إنترنت";
  String get trust_device => "ملكك دائمًا";
  String get add_photo => "إضافة صورة";
  String get add_member => "إضافة فرد من العائلة";
  String choose_lang(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} اللغة";
  String get choose_country => "أين أنت الآن؟";
  String get travel_help => "عند تحديد موقعك، يعرض بلسم أرقام الطوارئ ومعلومات الرعاية المحلية أثناء سفرك.";
  String get lang_full => "دعم كامل";
  String get lang_beta => "تجريبي";
  String get home_country => "بلدك";
  String get add_record => "إضافة سجل";
  String get na_not_available => "غير متاح بعد";
  String get na_notify_me => "أبلغني عند التوفر";
  String get na_status_support => "حالة الخدمة والدعم";
  String get cal_months => "يناير|فبراير|مارس|أبريل|مايو|يونيو|يوليو|أغسطس|سبتمبر|أكتوبر|نوفمبر|ديسمبر";
  String get cal_months_short => "ينا|فبر|مار|أبر|ماي|يون|يول|أغس|سبت|أكت|نوف|ديس";
  String get cal_weekdays => "أحد|إثن|ثلا|أرب|خمي|جمع|سبت";
  String get cal_months_abbr => "يناير|فبراير|مارس|أبريل|مايو|يونيو|يوليو|أغسطس|سبتمبر|أكتوبر|نوفمبر|ديسمبر";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'trust_private':
        return trust_private;
      case 'trust_offline':
        return trust_offline;
      case 'trust_device':
        return trust_device;
      case 'add_photo':
        return add_photo;
      case 'add_member':
        return add_member;
      case 'choose_lang':
        return choose_lang;
      case 'choose_country':
        return choose_country;
      case 'travel_help':
        return travel_help;
      case 'lang_full':
        return lang_full;
      case 'lang_beta':
        return lang_beta;
      case 'home_country':
        return home_country;
      case 'add_record':
        return add_record;
      case 'na_not_available':
        return na_not_available;
      case 'na_notify_me':
        return na_notify_me;
      case 'na_status_support':
        return na_status_support;
      case 'cal_months':
        return cal_months;
      case 'cal_months_short':
        return cal_months_short;
      case 'cal_weekdays':
        return cal_weekdays;
      case 'cal_months_abbr':
        return cal_months_abbr;
      default:
        return super[key];
    }
  }
}

class StorageStrings_ar extends StorageStrings {
  final Strings_ar _parent;
  const StorageStrings_ar(this._parent) : super(_parent);
  String get store_delete_rec => "حذف السجل";
  String get store_delete_rec_h => "سيُحذف السجل ومرفقه نهائيًا من هذا الجهاز. لا يمكن التراجع عن ذلك.";
  String get store_deleted_rec => "تم حذف السجل";
  String get store_manage => "إدارة التخزين";
  String get storage => "التخزين والسحابة";
  String get cat_records => "السجلات الطبية";
  String get cat_labs => "التحاليل";
  String get cat_scans => "الأشعة";
  String get cat_reports => "التقارير وملاحظات الزيارات";
  String get cat_rx => "الروشتات";
  String get cat_meds => "الأدوية وسجل الجرعات";
  String get cat_vitals => "المؤشرات والقياسات";
  String get cat_checkins => "المتابعة اليومية والأعراض";
  String get cat_home => "السحابة الرئيسية";
  String get cat_medical => "الملف الطبي";
  String get cat_care => "فريق الرعاية";
  String get cat_appts => "المواعيد";
  String get store_all_data => "كل بياناتك";
  String get store_all_applies => "ينطبق على كل الفئات";
  String get store_all_data_back => "كل البيانات";
  String get store_intro => "تبقى يومياتك على هذا الجهاز.";
  String get store_accounts => "حسابات السحابة";
  String get store_your_data => "بياناتك";
  String get store_this_device_sub => "محفوظة هنا دائمًا، وتعمل بلا إنترنت.";
  String get store_this_device => "هذا الجهاز";
  String get store_backed_here => "منسوخة هنا مع كل بياناتك";
  String get store_pending_here => "تُنسخ هنا في النسخة التالية مع كل بياناتك";
  String get store_stopped_here => "توقف النسخ هنا";
  String store_backed_when(String when) => "آخر نسخة: $when";
  String get store_stored_in => "محفوظ في";
  String get store_connect => "ربط";
  String get store_disconnect => "إلغاء الربط";
  String get store_not_connected => "غير مرتبط";
  String get store_device => "الجهاز";
  String get store_device_only_sum => "على هذا الجهاز فقط";
  String store_device_plus(String target) => "الجهاز و$target";
  String store_device_backup_in(String target) => "الجهاز · نسخة في $target";
  String store_device_plus_n(int n) =>
      "الجهاز + ${_plural(n, one: 'سحابة واحدة', two: 'سحابتان', few: '$n سحابات', many: '$n سحابة', other: '$n سحابة')}";
  String store_places(int n) =>
      "${_plural(n, one: 'مكان واحد', two: 'مكانان', few: '$n أماكن', many: '$n مكانًا', other: '$n مكان')}";
  String get store_where => "مكان الحفظ";
  String get store_loc_label => "مكان الحفظ";
  String get store_encrypted_note => "كل ما يخرج من هذا الجهاز يُشفَّر أولًا. وأنت تختار أين يذهب.";
  String get usage_lab => "تحاليل";
  String get usage_scans => "أشعة";
  String get usage_reports => "تقارير";
  String get usage_rx => "الروشتات";
  String get usage_care => "ملفات فريق الرعاية";
  String get usage_checkin => "صور المتابعة";
  String get usage_health => "البيانات الصحية";
  String get usage_other => "أخرى";
  String usage_kb(String n) => "$n ك.ب";
  String usage_mb(String n) => "$n م.ب";
  String usage_gb(String n) => "$n ج.ب";
  String usage_tb(String n) => "$n ت.ب";
  String get store_whole_journal =>
      "ينسخ النسخ الاحتياطي سجلك كله كملف مشفّر واحد، فتكون السحابة مُفعّلة أو متوقفة لكل شيء، لا لكل فئة.";
  String get store_local => "على هذا الجهاز";
  String get store_icloud => "آي كلاود";
  String get store_gdrive => "جوجل درايف";
  String get store_balsm_cloud => "بلسم كلاود";
  String get store_local_only => "محلي فقط";
  String get store_backed => "محفوظ احتياطيًا";
  String get store_choose_help => "يتوفر التخزين على الجهاز فقط حاليًا. آي كلاود وجوجل درايف وسحابة بلسم قادمة لاحقًا.";
  String get store_coming_soon => "قريبًا";
  String get store_available_soon => "متوفر قريبًا";
  String get store_care_cloud_on => "مفعّلة — فريق رعايتك محفوظ في سحابة بلسم أيضًا";
  String get store_care_cloud_off => "غير مفعّلة — فريق رعايتك يبقى على هذا الجهاز";
  String get store_care_cloud_note =>
      "فريق رعايتك محفوظ في سحابة بلسم، فلا تفقده إذا ضاع جهازك. إذا أوقفت هذا الخيار، تبقى التغييرات الجديدة على هذا الجهاز. وما في السحابة الآن يبقى فيها.";
  String store_connecting(String target) => "جارٍ الربط بـ $target…";
  String get store_migrating => "جارٍ النقل";
  String get store_synced_done => "تم حفظ كل شيء";
  String get store_sync_now => "الآن";
  String get store_backup_intro =>
      "تُنسخ يومياتك احتياطيًا كنسخة واحدة مشفّرة من طرف إلى طرف في سحابتك الخاصة. لا يمكن لبلسم قراءتها أبدًا.";
  String get store_connecting_sub => "سيبدأ النسخ الاحتياطي تلقائيًا.";
  String get store_restore => "استعادة";
  String store_kept(String target) => "نسختك الاحتياطية في $target محفوظة";
  String get store_settings_row => "إعدادات النسخ الاحتياطي";
  String get store_care_cloud_title => "فريق الرعاية في سحابة بلسم";
  String get ov_phone => "المساحة على هذا الجهاز";
  String get ov_by_profile => "عرض حسب الملف";
  String get ov_profile_note => "الملفات فقط. البيانات الصحية محفوظة معاً لكل الملفات.";
  String get ov_used_by_balsm => "يستخدمها بلسم";
  String ov_in(String cloud) => "في $cloud";
  String get ov_backup_caption => "نسخة بلسم الاحتياطية";
  String ov_backup_note(String date) => "آخر نسخة: $date. مضغوطة ومقفلة، لذا أصغر قليلًا مما على الجهاز.";
  String get ov_backup_note_nodate => "مضغوطة ومقفلة، لذا أصغر قليلًا مما على الجهاز.";
  String get ov_icloud_note => "يدير آي كلاود مساحته بنفسه. لمعرفة المساحة المتبقية، افتح الإعدادات › اسمك › آي كلاود.";
  String ov_quota_of(String cloud, String used, String total) => "مساحة $cloud: $used من $total مستخدمة";
  String ov_quota_used(String cloud, String used) => "مساحة $cloud: $used مستخدمة";
  String ov_legend_backup(String size) => "نسخة بلسم · $size";
  String get ov_legend_other => "ملفات أخرى في Drive";
  String ov_legend_free(String size) => "متاح · $size";
  String get ov_from_google => "أرقام المساحة من Google مباشرة.";
  String get sync_what => "ما يُنسخ احتياطيًا";
  String get pd_title => "الملفات والبيانات";
  String get pd_intro => "نسختك الاحتياطية تضم دائماً كل الملفات وكل بياناتها.";
  String get pd_intro_next => "ستضم النسخة التالية كل الملفات وكل بياناتها.";
  String get pd_save_location => "مكان الحفظ";
  String get pd_done => "تم";
  String pd_row_backed(int n) =>
      "${_plural(n, one: 'ملفك في النسخة', two: 'الملفان في النسخة', few: 'كل الملفات ($n) في النسخة', many: 'كل الملفات ($n) في النسخة', other: 'كل الملفات ($n) في النسخة')}";
  String pd_row_next(int n) =>
      "${_plural(n, one: 'ملفك في النسخة التالية', two: 'الملفان في النسخة التالية', few: 'كل الملفات ($n) في النسخة التالية', many: 'كل الملفات ($n) في النسخة التالية', other: 'كل الملفات ($n) في النسخة التالية')}";
  String pd_row_device(int n) =>
      "${_plural(n, one: 'ملفك على هذا الجهاز فقط', two: 'الملفان على هذا الجهاز فقط', few: 'كل الملفات ($n) على هذا الجهاز فقط', many: 'كل الملفات ($n) على هذا الجهاز فقط', other: 'كل الملفات ($n) على هذا الجهاز فقط')}";
  String get loc_backed => "محفوظ ومنسوخ";
  String get loc_pending => "في النسخة التالية";
  String get loc_phone => "على هذا الجهاز فقط";
  String loc_a11y(String state) => "مكان البيانات: $state";
  String get loc_off_sub => "النسخ الاحتياطي متوقف. إن ضاع الجهاز، يضيع هذا معه.";
  String get loc_paused_sub => "النسخ متوقف مؤقتًا، فلا يُنسخ شيء من هنا. إن ضاع الجهاز، يضيع هذا معه.";
  String get loc_other_sub =>
      "أنشأ النسخة الموجودة جهاز آخر، أو هذا الجهاز قبل إعادة تثبيت بلسم، فلا يُنسخ شيء من هنا. إن ضاع الجهاز، يضيع هذا معه.";
  String loc_signedout_sub(String cloud) =>
      "الجهاز غير مسجّل في $cloud، فلا يُنسخ شيء من هنا. إن ضاع الجهاز، يضيع هذا معه.";
  String loc_signedout_kept_sub(String cloud, String when) =>
      "الجهاز غير مسجّل في $cloud، فلا يُنسخ شيء جديد. تبقى نسختك الأخيرة ($when) في حسابك.";
  String get loc_care_sub => "يُزامَن فريق رعايتك هنا أيضًا حتى لا تفقده إن ضاع جهازك.";
  String get loc_settings => "إعدادات النسخ الاحتياطي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'store_delete_rec':
        return store_delete_rec;
      case 'store_delete_rec_h':
        return store_delete_rec_h;
      case 'store_deleted_rec':
        return store_deleted_rec;
      case 'store_manage':
        return store_manage;
      case 'storage':
        return storage;
      case 'cat_records':
        return cat_records;
      case 'cat_labs':
        return cat_labs;
      case 'cat_scans':
        return cat_scans;
      case 'cat_reports':
        return cat_reports;
      case 'cat_rx':
        return cat_rx;
      case 'cat_meds':
        return cat_meds;
      case 'cat_vitals':
        return cat_vitals;
      case 'cat_checkins':
        return cat_checkins;
      case 'cat_home':
        return cat_home;
      case 'cat_medical':
        return cat_medical;
      case 'cat_care':
        return cat_care;
      case 'cat_appts':
        return cat_appts;
      case 'store_all_data':
        return store_all_data;
      case 'store_all_applies':
        return store_all_applies;
      case 'store_all_data_back':
        return store_all_data_back;
      case 'store_intro':
        return store_intro;
      case 'store_accounts':
        return store_accounts;
      case 'store_your_data':
        return store_your_data;
      case 'store_this_device_sub':
        return store_this_device_sub;
      case 'store_this_device':
        return store_this_device;
      case 'store_backed_here':
        return store_backed_here;
      case 'store_pending_here':
        return store_pending_here;
      case 'store_stopped_here':
        return store_stopped_here;
      case 'store_backed_when':
        return store_backed_when;
      case 'store_stored_in':
        return store_stored_in;
      case 'store_connect':
        return store_connect;
      case 'store_disconnect':
        return store_disconnect;
      case 'store_not_connected':
        return store_not_connected;
      case 'store_device':
        return store_device;
      case 'store_device_only_sum':
        return store_device_only_sum;
      case 'store_device_plus':
        return store_device_plus;
      case 'store_device_backup_in':
        return store_device_backup_in;
      case 'store_device_plus_n':
        return store_device_plus_n;
      case 'store_places':
        return store_places;
      case 'store_where':
        return store_where;
      case 'store_loc_label':
        return store_loc_label;
      case 'store_encrypted_note':
        return store_encrypted_note;
      case 'usage_lab':
        return usage_lab;
      case 'usage_scans':
        return usage_scans;
      case 'usage_reports':
        return usage_reports;
      case 'usage_rx':
        return usage_rx;
      case 'usage_care':
        return usage_care;
      case 'usage_checkin':
        return usage_checkin;
      case 'usage_health':
        return usage_health;
      case 'usage_other':
        return usage_other;
      case 'usage_kb':
        return usage_kb;
      case 'usage_mb':
        return usage_mb;
      case 'usage_gb':
        return usage_gb;
      case 'usage_tb':
        return usage_tb;
      case 'store_whole_journal':
        return store_whole_journal;
      case 'store_local':
        return store_local;
      case 'store_icloud':
        return store_icloud;
      case 'store_gdrive':
        return store_gdrive;
      case 'store_balsm_cloud':
        return store_balsm_cloud;
      case 'store_local_only':
        return store_local_only;
      case 'store_backed':
        return store_backed;
      case 'store_choose_help':
        return store_choose_help;
      case 'store_coming_soon':
        return store_coming_soon;
      case 'store_available_soon':
        return store_available_soon;
      case 'store_care_cloud_on':
        return store_care_cloud_on;
      case 'store_care_cloud_off':
        return store_care_cloud_off;
      case 'store_care_cloud_note':
        return store_care_cloud_note;
      case 'store_connecting':
        return store_connecting;
      case 'store_migrating':
        return store_migrating;
      case 'store_synced_done':
        return store_synced_done;
      case 'store_sync_now':
        return store_sync_now;
      case 'store_backup_intro':
        return store_backup_intro;
      case 'store_connecting_sub':
        return store_connecting_sub;
      case 'store_restore':
        return store_restore;
      case 'store_kept':
        return store_kept;
      case 'store_settings_row':
        return store_settings_row;
      case 'store_care_cloud_title':
        return store_care_cloud_title;
      case 'ov_phone':
        return ov_phone;
      case 'ov_by_profile':
        return ov_by_profile;
      case 'ov_profile_note':
        return ov_profile_note;
      case 'ov_used_by_balsm':
        return ov_used_by_balsm;
      case 'ov_in':
        return ov_in;
      case 'ov_backup_caption':
        return ov_backup_caption;
      case 'ov_backup_note':
        return ov_backup_note;
      case 'ov_backup_note_nodate':
        return ov_backup_note_nodate;
      case 'ov_icloud_note':
        return ov_icloud_note;
      case 'ov_quota_of':
        return ov_quota_of;
      case 'ov_quota_used':
        return ov_quota_used;
      case 'ov_legend_backup':
        return ov_legend_backup;
      case 'ov_legend_other':
        return ov_legend_other;
      case 'ov_legend_free':
        return ov_legend_free;
      case 'ov_from_google':
        return ov_from_google;
      case 'sync_what':
        return sync_what;
      case 'pd_title':
        return pd_title;
      case 'pd_intro':
        return pd_intro;
      case 'pd_intro_next':
        return pd_intro_next;
      case 'pd_save_location':
        return pd_save_location;
      case 'pd_done':
        return pd_done;
      case 'pd_row_backed':
        return pd_row_backed;
      case 'pd_row_next':
        return pd_row_next;
      case 'pd_row_device':
        return pd_row_device;
      case 'loc_backed':
        return loc_backed;
      case 'loc_pending':
        return loc_pending;
      case 'loc_phone':
        return loc_phone;
      case 'loc_a11y':
        return loc_a11y;
      case 'loc_off_sub':
        return loc_off_sub;
      case 'loc_paused_sub':
        return loc_paused_sub;
      case 'loc_other_sub':
        return loc_other_sub;
      case 'loc_signedout_sub':
        return loc_signedout_sub;
      case 'loc_signedout_kept_sub':
        return loc_signedout_kept_sub;
      case 'loc_care_sub':
        return loc_care_sub;
      case 'loc_settings':
        return loc_settings;
      default:
        return super[key];
    }
  }
}

class RestoreStrings_ar extends RestoreStrings {
  final Strings_ar _parent;
  const RestoreStrings_ar(this._parent) : super(_parent);
  String get consent_body =>
      "بلسم يحفظ كل شيء على هذا الجهاز فقط. إن ضاع الجهاز أو تغيّر، تضيع معه سجلاتك، إلا إن كانت لديك نسخة احتياطية.";
  String get consent_accept => "تشغيل النسخ الاحتياطي";
  String get consent_decline => "ليس الآن";
  String get entry_restore => "الاستعادة من نسخة احتياطية";
  String get entry_finish => "إكمال الاسترجاع";
  String get title => "الاستعادة من نسخة احتياطية";
  String get from_drive => "الاستعادة من Google Drive";
  String get choose => "وجدنا أكثر من نسخة احتياطية. اختر النسخة التي تريد استرجاعها.";
  String get pw_title => "أدخل كلمة مرور النسخة";
  String get pw_body => "هي الكلمة التي اخترتها عند تشغيل النسخ الاحتياطي، وليست كلمة مرور حسابك.";
  String get pw_label => "كلمة مرور النسخة الاحتياطية";
  String get pw_wrong => "كلمة المرور غير صحيحة. حاول مرة أخرى.";
  String get go_on => "متابعة";
  String get unrecoverable_title => "لا يمكن فتح هذه النسخة";
  String get unrecoverable_body =>
      "مفتاحها ليس في سلسلة مفاتيح هذا الجهاز وليست لها كلمة مرور، لذا لا يستطيع أحد فتحها، ولا حتى بلسم.";
  String get start_fresh => "البدء من جديد";
  String get newer_title => "حدّث بلسم أولًا";
  String get newer_body => "هذه النسخة من إصدار أحدث من بلسم. حدّث التطبيق ثم عد لاسترجاعها. لن يضيع شيء.";
  String space(String size) => "أفرغ $size على هذا الجهاز ثم حاول مجددًا. لم يضع شيء من هذا الجهاز.";
  String get busy => "يجري نسخ احتياطي الآن — حاول مرة أخرى بعد دقيقة";
  String get blocked_title => "لا يمكن متابعة الاستعادة — يُرجى التواصل مع الدعم";
  String get blocked_body =>
      "لم تكتمل استعادة سابقة، والبيانات التي جنّبتها محفوظة بأمان على هذا الجهاز. يستطيع فريق الدعم مساعدتك على المتابعة.";
  String get failed => "لم تكتمل الاستعادة. لم يُفقد شيء من هذا الجهاز. حاول مرة أخرى.";
  String get try_again => "حاول مرة أخرى";
  String get stage_manifest => "جارٍ فتح النسخة الاحتياطية…";
  String get stage_database => "جارٍ استعادة يومياتك…";
  String get stage_files => "جارٍ استعادة ملفاتك…";
  String get done_title => "عاد كل شيء";
  String get signin_title => "خطوة أخيرة: ادخل إلى حسابك";
  String signin_body(String email) =>
      "هذه النسخة لحساب $email. سجّل الدخول بالطريقة نفسها التي استخدمتها من قبل، حتى تبقى بياناتك مربوطة بك ويعمل النسخ الاحتياطي من جديد.";
  String get signin => "تسجيل الدخول";
  String get cant_signin => "لا أستطيع تسجيل الدخول";
  String get keep_title => "الاحتفاظ بالبيانات المستعادة؟";
  String get keep_body => "احتفظ بها هنا كحساب على الجهاز فقط، أو احذفها.";
  String get keep_device => "الاحتفاظ بها على هذا الجهاز فقط";
  String get discard => "حذف";
  String get lock_title => "قفل بلسم على هذا الجهاز";
  String get lock_body => "عادت يومياتك. قفل التطبيق لا ينتقل من جهازك القديم، فاختر كلمة مرور لقفله هنا.";
  String get email_label => "البريد الإلكتروني";
  String get pw_new => "كلمة المرور";
  String pw_short(String n) => "$n أحرف على الأقل";
  String get lock_failed => "تعذّر إعداد الحساب على هذا الجهاز. حاول مرة أخرى.";
  String get mm_title => "هذه النسخة لشخص آخر";
  String get mm_body => "لم نسترجع شيئًا بعد. اختر ما يناسب، حتى لا تذهب سجلات أحد إلى ملف شخص آخر.";
  String get mm_body_restored => "لم يُضَف شيء إلى حسابك بعد. اختر ما يناسب، حتى لا تذهب سجلات أحد إلى ملف شخص آخر.";
  String get mm_owner => "صاحب النسخة";
  String get mm_me => "أنت الآن";
  String get mm_group => "ماذا تريد أن تفعل؟";
  String mm_signin(String name) => "تسجيل الدخول باسم $name";
  String get mm_signin_body => "الخيار المعتاد: تعود البيانات إلى حساب صاحبها.";
  String mm_family(String name) => "إضافة $name كملف عائلي هنا";
  String get mm_family_body => "فقط إن كنت تتابع رعايته. تبقى السجلات منفصلة وباسم صاحبها.";
  String get mm_cancel => "عدم الاسترجاع";
  String get mm_cancel_body => "تبقى النسخة في السحابة كما هي.";
  String get mm_cancel_body_restored => "تُحذف من هذا الجهاز، وتبقى النسخة في السحابة كما هي.";
  String mm_family_warn(String name) =>
      "ستتمكن من رؤية سجلات $name وإدارتها. لا نضيف شيئًا إلى ملفك أنت، ولا ندمج البيانات.";
  String family_done_title(String name) => "أصبح $name ملفًا منفصلًا";
  String get family_done_body => "سجلاته في ملف خاص به، ولم يُضف شيء إلى ملفك.";
  String get family_done_note => "انتقل إليه من شريط «تعرض» في الرئيسية.";
  String get settle_failed => "تعذّر نقل بياناتك المستعادة. حاول مرة أخرى.";
  String get guard_body => "ستُحذف سجلاته وملفاته من هذا الجهاز. لديك نسخة احتياطية، لكن ما تغيّر بعدها ليس فيها.";
  String get guard_remove => "الإزالة دون نسخ";
  String get consent_title => "احتفظ بنسخة آمنة من ملفك الصحي";
  String get consent_p1_t => "كل شيء في مكان واحد";
  String get consent_p1_b => "سجلاتك وتحاليلك وأشعتك ووصفاتك، وكل ملف أرفقته.";
  String get consent_p2_t => "لا يفتحها أحد غيرك";
  String get consent_p2_b => "حتى Apple وGoogle وبلسم لا يستطيعون قراءتها.";
  String get consent_p3_t => "جهاز جديد؟ كل شيء يعود";
  String get consent_p3_b => "سجّل الدخول واسترجع النسخة في دقائق.";
  String get consent_foot => "يمكنك إيقافه أو حذف النسخة في أي وقت.";
  String get consent_pw_failed =>
      "تعذّر حفظ كلمة مرور النسخة، لذا بقي النسخ الاحتياطي متوقفًا. حاول مجددًا من الملف الشخصي › التخزين والسحابة.";
  String get where_title => "أين نحفظ النسخة؟";
  String get where_body => "تُحفظ في حسابك أنت.";
  String get where_label => "مكان النسخة الاحتياطية";
  String get where_icloud => "في حساب Apple الخاص بك.";
  String get where_drive => "في حساب Google الخاص بك.";
  String get where_balsm => "قريبًا: نسخة على خوادم بلسم، مقفلة بالطريقة نفسها.";
  String get where_android =>
      "على أندرويد تُحفظ النسخة في Google Drive. احتفظ بكلمة مرور النسخة: ستحتاجها للاستعادة إذا أعدت تثبيت بلسم على هذا الجهاز. لا يتخطاها إلا جهاز جديد أُعدّ من نسخة Google الاحتياطية.";
  String get offer_title => "أهلًا بعودتك";
  String get offer_fresh => "البدء من جديد بدونها";
  String get offer_restore => "استرجاع";
  String get offer_note =>
      "إن بدأت من جديد، تبقى النسخة في حسابك ويمكنك استرجاعها لاحقًا من الملف الشخصي › التخزين والسحابة.";
  String get card_title => "نسختك الاحتياطية";
  String card_from(String device) => "من $device";
  String get card_locked => "مقفلة بكلمة مرور";
  String get card_this_phone => "هذا الجهاز";
  String get search_title => "نبحث عن نسختك…";
  String search_in(String target) => "في $target";
  String get pw_hint =>
      "جرّب كلمات المرور التي تستخدمها عادة، وانتبه للأحرف الكبيرة. يمكنك المحاولة بلا حد، ولا يضيع شيء.";
  String get unlock => "فتح النسخة";
  String get forgot => "نسيت كلمة المرور؟";
  String get wrongpw_title => "كلمة المرور لا تفتح هذه النسخة";
  String wrongpw_body(String n) =>
      "جرّبت $n مرات. يمكنك المحاولة مجددًا، أو البدء من جديد وتبقى النسخة في حسابك كما هي.";
  String get wrongpw_forgot_body =>
      "بلسم لا يرى كلمة المرور، لذا لا يمكن إعادة ضبطها. يمكنك المحاولة مجددًا، أو البدء من جديد وتبقى النسخة في حسابك كما هي.";
  String get progress_title => "نسترجع بياناتك…";
  String get progress_body => "أبقِ بلسم مفتوحًا والجهاز متصلًا. إن انقطع شيء، نكمل من حيث توقفنا.";
  String get progress_records => "السجلات والبيانات الصحية";
  String get progress_files => "التحاليل والأشعة والملفات الأخرى";
  String get stop => "إيقاف";
  String get stop_title => "إيقاف الاسترجاع؟";
  String get stop_body =>
      "لا يمكن إيقاف الاسترجاع في منتصفه: نضع بياناتك في مكانها، وسيكتمل وحده. إن انقطع شيء، نكمل من حيث توقفنا.";
  String get stop_note => "لن نحذف شيئًا دون أن نسألك.";
  String get stop_keep => "متابعة الاسترجاع";
  String done_body(String date) => "استرجعنا نسختك من $date.";
  String get none_title => "لا توجد نسخة احتياطية";
  String none_body(String target) => "بحثنا في $target ولم نجد نسخة لبلسم. ربما حُفظت في حساب آخر.";
  String get none_note => "«لا توجد نسخة» تعني أننا بحثنا فعلًا ولم نجد شيئًا.";
  String get search_other => "البحث في حساب آخر";
  String get nosearch_title => "تعذّر البحث عن نسختك";
  String get nosearch_body =>
      "تعذّر الوصول إلى سحابتك، لذا لا نعرف بعد إن كانت لديك نسخة. تحقّق من اتصالك وحاول مجددًا قبل أن تبدأ من جديد.";
  String get nosearch_note => "هذا يختلف عن «لا توجد نسخة»: لم نتمكن من البحث أصلًا.";
  String get fresh_anyway => "البدء من جديد على أي حال";
  String get later => "لاحقًا";
  String get update_app => "تحديث بلسم";
  String get damaged_title => "لا يمكن فتح هذه النسخة";
  String get damaged_body =>
      "يبدو أن جزءًا منها لم يُحفظ كاملًا. لم نغيّر شيئًا على هذا الجهاز. إن كان جهازك القديم معك، انسخ منه من جديد ثم حاول.";
  String get contact_support => "التواصل مع الدعم";
  String get space_title => "لا توجد مساحة كافية على هذا الجهاز";
  String get resume_title => "لم يكتمل الاسترجاع";
  String get resume_body => "ما عاد حتى الآن محفوظ؛ لنكمل الباقي.";
  String get signin_note => "إن دخلت بحساب مختلف، نسألك قبل أن نضع البيانات فيه.";
  String get guard_title => "قبل إزالة هذا الحساب من هذا الجهاز";
  String get guard_backup_first => "نسخ احتياطي الآن، ثم الإزالة";
  String get guard_backing_up => "جارٍ النسخ…";
  String guard_stays(String target) => "النسخة تبقى في $target بعد الإزالة، ويمكن استرجاعها لاحقًا.";
  String get guard_backup_failed => "لم يكتمل النسخ، لذا لم نُزل شيئًا. حاول مجددًا.";
  String get guard_pause_failed => "تعذّر إيقاف النسخ الاحتياطي مؤقتًا، لذا لم نحذف شيئًا. حاول مجددًا.";
  String get forgot_title => "نسيت كلمة مرور بلسم؟";
  String get forgot_body =>
      "لحماية بياناتك، يجب مسح بلسم من هذا الجهاز لإعادة ضبطها. لكن لديك نسخة احتياطية: استرجعها بعد المسح ولن تفقد شيئًا حتى آخر نسخة.";
  String get forgot_restore => "مسح بلسم ثم الاسترجاع من النسخة";
  String get forgot_erase => "مسح بلسم من هذا الجهاز والبدء من جديد";
  String get setup_restore_link => "الاسترجاع من نسخة احتياطية";
  String get pick_title => "أين نسختك الاحتياطية؟";
  String get pick_body => "يطلب Google Drive الوصول إلى نسخة بلسم في Drive فقط. لا تحتاج إلى حساب في بلسم.";
  String get pick_icloud => "حساب Apple على هذا الجهاز";
  String get pick_drive => "حساب Google الخاص بك";
  String get detect_card_title => "وجدنا نسخة احتياطية لبلسم";
  String detect_card_from(String device, String date) => "من $device، $date";
  String get detect_card_restore => "استرجاع يومياتي";
  String get detect_card_note => "سنعرض لمن هي بعد فتحها، قبل أن يُكتب أي شيء.";
  String get setup_drive_link => "نسختك في Google Drive؟";
  String get drive_ask_title => "قد تكون لديك نسخة احتياطية لبلسم في Google Drive";
  String get drive_ask_body =>
      "للتحقق، ستطلب Google موافقتك مرة واحدة ليفتح بلسم مجلد نسخه فقط. لا يرى بلسم ملفاتك الأخرى في Drive.";
  String get drive_ask_look => "البحث في Google Drive";
  String get skip_now => "تخطَّ الآن";
  String found_many(int n) =>
      "${_plural(n, zero: 'لم نجد نسخًا احتياطية لبلسم', one: 'وجدنا نسخة احتياطية لبلسم', two: 'وجدنا نسختين احتياطيتين لبلسم', few: 'وجدنا $n نسخ احتياطية لبلسم', many: 'وجدنا $n نسخة احتياطية لبلسم', other: 'وجدنا $n نسخة احتياطية لبلسم')}";
  String get found_in_icloud => "في حسابك على آي كلاود. استرجعها لتعود يومياتك إلى هذا الجهاز. سنعرض لمن هي بعد فتحها.";
  String get found_in_drive => "في Google Drive. استرجعها لتعود يومياتك إلى هذا الجهاز. سنعرض لمن هي بعد فتحها.";
  String get found_newest => "الأحدث";
  String get found_skip_note =>
      "التخطي لا يحذف شيئًا. تبقى النسخة مكانها، ويمكنك استرجاعها لاحقًا من الملف الشخصي › التخزين والسحابة.";
  String get declined_title => "لم يتمكن بلسم من البحث في Google Drive";
  String get declined_body =>
      "بدون موافقتك لا يمكننا البحث هناك. لم يضع شيء: إن كانت لديك نسخة، فهي باقية في Google Drive.";
  String get declined_note => "يمكنك المحاولة لاحقًا من «الاسترجاع من نسخة احتياطية» في شاشة الحساب على هذا الجهاز.";
  String get continue_without => "المتابعة بدون استرجاع";
  String get offline_title => "أنت غير متصل بالإنترنت";
  String get offline_body => "لم نتمكن من التحقق من وجود نسخة احتياطية. اتصل وحاول مجددًا، أو تابع بدون استرجاع.";
  String unreached_title(String target) => "لم نتمكن من الوصول إلى $target";
  String unreached_body(String target) => "لم يستجب $target الآن. حاول مجددًا، أو تابع بدون استرجاع.";
  String get check_note => "هذا لا يعني أنه لا توجد نسخة. لم نتمكن من البحث فقط.";
  String get unlocking_title => "نفتح نسختك…";
  String get unlocking_icloud => "باستخدام مفتاح جهازك من سلسلة مفاتيح آي كلاود.";
  String get unlocking_google => "باستخدام مفتاح جهازك المحفوظ مع حساب Google.";
  String whose_title(String name) => "استرجاع يوميات $name؟";
  String get whose_body => "هذه يوميات حُفظت على جهاز بدون حساب في بلسم. تأكد أنها لك قبل استرجاعها.";
  String get whose_on_phone => "على الجهاز فقط";
  String get whose_note => "لا يوجد شيء في بلسم على هذا الجهاز بعد، لذا لن يُستبدل أي شيء.";
  String get whose_restore => "استرجاع هذه اليوميات";
  String get whose_fresh => "البدء من جديد بدلًا من ذلك";
  String get choose_another => "اختيار نسخة أخرى";
  String get owned_title => "هذه النسخة لحساب في بلسم";
  String get owned_body =>
      "أُنشئت من حساب يسجّل الدخول إلى بلسم. لحماية سجلات صاحبه، لا تُسترجع إلا بعد تسجيل الدخول إلى ذلك الحساب.";
  String get owned_account => "حساب في بلسم";
  String get owned_note => "لم يُسترجع شيء ولم يتغير شيء على هذا الجهاز.";
  String get owned_signin => "تسجيل الدخول إلى هذا الحساب";
  String get lock_from => "من النسخة · على هذا الجهاز فقط";
  String get lock_pw_label => "كلمة مرور لقفل التطبيق";
  String get lock_note => "ليست كلمة مرور النسخة. هذه تقفل التطبيق على هذا الجهاز فقط.";
  String get lock_open => "فتح بلسم";
  String get card_title_other => "نسخة احتياطية";
  String get si_title_one => "هل تريد استرجاع نسختك الاحتياطية؟";
  String get si_title_many => "اختر نسخة لاسترجاعها";
  String si_body_one(String email) => "وجدنا نسخة لحساب $email. استرجعها لتعود يومياتك وملفاتك كما كانت.";
  String get si_body_one_plain => "وجدنا نسخة لحسابك. استرجعها لتعود يومياتك وملفاتك كما كانت.";
  String get si_body_many => "وجدنا أكثر من نسخة لحسابك. اخترنا الأحدث.";
  String get si_hidden_others => "توجد نسخة أخرى في السحابة نفسها لحساب شخص آخر، لذا لا نعرضها هنا.";
  String get si_drive_link => "نسختك في Google Drive؟ ابحث هناك";
  String get si_drive_title => "قد تكون نسختك في Google Drive";
  String get si_declined_note => "يمكنك البحث لاحقًا من الملف الشخصي › التخزين والسحابة › الاسترجاع من نسخة احتياطية.";
  String get si_slow => "يستغرق هذا وقتًا أطول من المعتاد.";
  String get si_continue_waiting => "المتابعة دون انتظار";
  String get si_keep_looking => "سنواصل البحث ونخبرك في الرئيسية إن وجدنا نسخة.";
  String get si_offline_body =>
      "لم نتمكن من التحقق من وجود نسخة احتياطية. اتصل وحاول مجددًا، أو تابع: سنتحقق عند عودة الاتصال ونخبرك إن وجدنا شيئًا.";
  String si_unreached_body(String target) => "لم يستجب $target الآن. حاول مجددًا، أو تابع وسنواصل المحاولة في الخلفية.";
  String get later_title => "وجدنا نسختك الاحتياطية";
  String later_body(String device, String date) => "من $device، $date. استرجعها لتعود يومياتك.";
  String later_body_date(String date) => "من $date. استرجعها لتعود يومياتك.";
  String get not_now => "ليس الآن";
  String get list_title => "الاسترجاع من نسخة احتياطية";
  String list_yours(String target) => "نسخك في $target";
  String get list_others => "نسخ أخرى في السحابة نفسها";
  String get list_other_title => "نسخة حساب آخر";
  String list_other_body(String what) => "$what. تُفتح كملف منفصل فقط، ولا تُدمج في ملفك.";
  String get list_elsewhere => "مكان آخر";
  String get list_look_drive => "البحث في Google Drive";
  String get list_look_drive_body => "لنسخ أُنشئت على جهاز استخدم Google Drive";
  String get list_drive_none => "لا توجد نسخ في Google Drive";
  String get list_drive_none_body => "بحثنا في Google Drive الخاص بك";
  String get list_safe => "الاسترجاع لا يحذف شيئًا دون أن يسألك";
  String get onto_title => "على هذا الجهاز يومياتك بالفعل";
  String get onto_body => "اختر كيف نسترجع النسخة. لن يتغير شيء قبل أن تختار.";
  String get onto_replace => "استبدال يوميات هذا الجهاز";
  String onto_replace_body(String date) => "تحل نسخة $date محل ما على الجهاز. يُزال ما أضفته بعد ذلك.";
  String onto_ack(String date) => "أفهم أن ما أُضيف بعد $date سيُزال من هذا الجهاز";
  String sep_title(String name) => "هذه نسخة $name";
  String get sep_body =>
      "تخص حسابًا آخر في بلسم. يمكنك إضافتها كملف عائلي منفصل، بعيدًا عن يومياتك. لا تُدمج في ملفك أبدًا.";
  String get sep_tag => "ملف منفصل";
  String get sep_add => "إضافة كملف منفصل";
  String get slow_note => "الاتصال بطيء. الاتصال بشبكة Wi-Fi يسرّع ذلك. أبقِ بلسم مفتوحًا ونكمل.";
  String get paused_title => "في انتظار الإنترنت…";
  String get paused_body => "توقف الاسترجاع لأن الاتصال انقطع. سيكمل وحده عند عودته، ولم يضع شيء على هذا الجهاز.";
  String get try_now => "المحاولة الآن";
  String get stop_later => "الإيقاف والإكمال لاحقًا";
  String get stop_paused_body => "لم يضع شيء على هذا الجهاز. يمكنك الإكمال لاحقًا من الملف الشخصي › التخزين والسحابة.";
  String done_list(String date) => "استرجعنا نسختك من $date. هذا ما عاد:";
  String get done_list_plain => "هذا ما عاد:";
  String done_profiles(int n, int family) =>
      "${_plural(family, zero: 'ملفك', one: 'ملفان: لك وفرد من العائلة', two: '3 ملفات: لك وفردان من العائلة', few: '$n ملفات: لك و$family أفراد من العائلة', many: '$n ملفًا: لك و$family فردًا من العائلة', other: '$n ملف: لك و$family فرد من العائلة')}";
  String done_records(int n) =>
      "${_plural(n, one: 'سجل واحد', two: 'سجلان', few: '$n سجلات', many: '$n سجلًا', other: '$n سجل')}";
  String done_files(int n) =>
      "${_plural(n, one: 'ملف مرفق واحد', two: 'ملفان مرفقان', few: '$n ملفات مرفقة', many: '$n ملفًا مرفقًا', other: '$n ملف مرفق')}";
  String done_meds(int n) =>
      "${_plural(n, one: 'دواء واحد مع سجل جرعاته', two: 'دواءان مع سجل الجرعات', few: '$n أدوية مع سجل الجرعات', many: '$n دواءً مع سجل الجرعات', other: '$n دواء مع سجل الجرعات')}";
  String get done_rest => "نجهّز الباقي";
  String done_backup_on(String target) => "النسخ مستمر إلى $target";
  String get done_backup_on_body => "من هذا الجهاز، من الآن";
  String get launch_title => "لنكمل استرجاع نسختك";
  String get launch_body => "توقف الاسترجاع آخر مرة قبل أن يكتمل. كل ما عاد محفوظ على هذا الجهاز.";
  String get launch_continue => "متابعة الاسترجاع";
  String get onto_how => "طريقة الاسترجاع";
  String get onto_add => "إضافة ما ينقص (مُوصى به)";
  String get onto_add_body => "يبقى كل ما على هذا الجهاز، ويعود ما في النسخة فقط.";
  String get onto_saved_note =>
      "قبل الاستبدال، نحفظ نسخة من هذا الجهاز كما هو الآن في سجل النسخ، حتى تتمكن من التراجع.";
  String get onto_unsaved_note =>
      "النسخ الاحتياطي متوقف على هذا الجهاز، لذا لا تُحفظ نسخة منه أولًا. لا يمكن التراجع عن الاستبدال.";
  String get saving_first => "نحفظ نسخة من هذا الجهاز أولًا…";
  String get saving_first_body => "حتى تتمكن من التراجع عن الاستبدال من سجل النسخ.";
  String get save_failed_title => "تعذّر حفظ نسخة من هذا الجهاز أولًا";
  String get save_failed_body => "بدون هذه النسخة لا يمكن التراجع عن الاستبدال. حاول مجددًا، أو استبدل دون نسخة.";
  String get replace_without_copy => "الاستبدال دون نسخة";
  String get forgotpw_title => "نسيت كلمة مرور النسخة؟";
  String get forgotpw_body => "لا تعرف بلسم هذه الكلمة، لذا لا نستطيع إعادة ضبطها أو فتح النسخة نيابةً عنك.";
  String get use_key => "استخدام مفتاح الاسترداد";
  String get use_key_sub => "إن حفظت واحدًا عند تشغيل النسخ";
  String get try_pw => "محاولة كلمة المرور مجددًا";
  String get try_pw_sub => "لا حد للمحاولات، ولا يضيع شيء";
  String forgotpw_note_key(String target) =>
      "بدون كلمة المرور أو مفتاح الاسترداد، لا يستطيع أحد فتح هذه النسخة، ولا بلسم. تبقى في $target حتى تحذفها.";
  String forgotpw_note(String target) =>
      "بدون كلمة المرور، لا يستطيع أحد فتح هذه النسخة، ولا بلسم. تبقى في $target حتى تحذفها.";
  String get fresh_note => "البدء من جديد لا يحذف النسخة القديمة. سنسألك قبل أن تحل محلها أي نسخة جديدة.";
  String get key_title => "أدخل مفتاح الاسترداد";
  String get key_body =>
      "مفتاح جهازك القديم لم يصل إلى هذا الجهاز، كأن تنتقل بين آيفون وأندرويد. أدخل مفتاح الاسترداد المكوّن من 24 حرفًا ورقمًا الذي حفظته.";
  String get key_label => "مفتاح الاسترداد";
  String get key_hint => "الشرطات والمسافات والأحرف الصغيرة لا تهم.";
  String get key_unlock => "فتح النسخة";
  String get key_wrong => "هذا المفتاح لا يفتح النسخة. تحقق من كل مجموعة.";
  String get version_gone => "لم تعد هذه النسخة موجودة في النسخ الاحتياطي";
  String get version_missing => "تعذّر العثور على نسخة هذا الجهاز. حاول مجددًا بعد قليل.";
  String get launch_note => "«لاحقًا» يُبقي ما عاد. سنذكّرك في الرئيسية.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'consent_body':
        return consent_body;
      case 'consent_accept':
        return consent_accept;
      case 'consent_decline':
        return consent_decline;
      case 'entry_restore':
        return entry_restore;
      case 'entry_finish':
        return entry_finish;
      case 'title':
        return title;
      case 'from_drive':
        return from_drive;
      case 'choose':
        return choose;
      case 'pw_title':
        return pw_title;
      case 'pw_body':
        return pw_body;
      case 'pw_label':
        return pw_label;
      case 'pw_wrong':
        return pw_wrong;
      case 'go_on':
        return go_on;
      case 'unrecoverable_title':
        return unrecoverable_title;
      case 'unrecoverable_body':
        return unrecoverable_body;
      case 'start_fresh':
        return start_fresh;
      case 'newer_title':
        return newer_title;
      case 'newer_body':
        return newer_body;
      case 'space':
        return space;
      case 'busy':
        return busy;
      case 'blocked_title':
        return blocked_title;
      case 'blocked_body':
        return blocked_body;
      case 'failed':
        return failed;
      case 'try_again':
        return try_again;
      case 'stage_manifest':
        return stage_manifest;
      case 'stage_database':
        return stage_database;
      case 'stage_files':
        return stage_files;
      case 'done_title':
        return done_title;
      case 'signin_title':
        return signin_title;
      case 'signin_body':
        return signin_body;
      case 'signin':
        return signin;
      case 'cant_signin':
        return cant_signin;
      case 'keep_title':
        return keep_title;
      case 'keep_body':
        return keep_body;
      case 'keep_device':
        return keep_device;
      case 'discard':
        return discard;
      case 'lock_title':
        return lock_title;
      case 'lock_body':
        return lock_body;
      case 'email_label':
        return email_label;
      case 'pw_new':
        return pw_new;
      case 'pw_short':
        return pw_short;
      case 'lock_failed':
        return lock_failed;
      case 'mm_title':
        return mm_title;
      case 'mm_body':
        return mm_body;
      case 'mm_body_restored':
        return mm_body_restored;
      case 'mm_owner':
        return mm_owner;
      case 'mm_me':
        return mm_me;
      case 'mm_group':
        return mm_group;
      case 'mm_signin':
        return mm_signin;
      case 'mm_signin_body':
        return mm_signin_body;
      case 'mm_family':
        return mm_family;
      case 'mm_family_body':
        return mm_family_body;
      case 'mm_cancel':
        return mm_cancel;
      case 'mm_cancel_body':
        return mm_cancel_body;
      case 'mm_cancel_body_restored':
        return mm_cancel_body_restored;
      case 'mm_family_warn':
        return mm_family_warn;
      case 'family_done_title':
        return family_done_title;
      case 'family_done_body':
        return family_done_body;
      case 'family_done_note':
        return family_done_note;
      case 'settle_failed':
        return settle_failed;
      case 'guard_body':
        return guard_body;
      case 'guard_remove':
        return guard_remove;
      case 'consent_title':
        return consent_title;
      case 'consent_p1_t':
        return consent_p1_t;
      case 'consent_p1_b':
        return consent_p1_b;
      case 'consent_p2_t':
        return consent_p2_t;
      case 'consent_p2_b':
        return consent_p2_b;
      case 'consent_p3_t':
        return consent_p3_t;
      case 'consent_p3_b':
        return consent_p3_b;
      case 'consent_foot':
        return consent_foot;
      case 'consent_pw_failed':
        return consent_pw_failed;
      case 'where_title':
        return where_title;
      case 'where_body':
        return where_body;
      case 'where_label':
        return where_label;
      case 'where_icloud':
        return where_icloud;
      case 'where_drive':
        return where_drive;
      case 'where_balsm':
        return where_balsm;
      case 'where_android':
        return where_android;
      case 'offer_title':
        return offer_title;
      case 'offer_fresh':
        return offer_fresh;
      case 'offer_restore':
        return offer_restore;
      case 'offer_note':
        return offer_note;
      case 'card_title':
        return card_title;
      case 'card_from':
        return card_from;
      case 'card_locked':
        return card_locked;
      case 'card_this_phone':
        return card_this_phone;
      case 'search_title':
        return search_title;
      case 'search_in':
        return search_in;
      case 'pw_hint':
        return pw_hint;
      case 'unlock':
        return unlock;
      case 'forgot':
        return forgot;
      case 'wrongpw_title':
        return wrongpw_title;
      case 'wrongpw_body':
        return wrongpw_body;
      case 'wrongpw_forgot_body':
        return wrongpw_forgot_body;
      case 'progress_title':
        return progress_title;
      case 'progress_body':
        return progress_body;
      case 'progress_records':
        return progress_records;
      case 'progress_files':
        return progress_files;
      case 'stop':
        return stop;
      case 'stop_title':
        return stop_title;
      case 'stop_body':
        return stop_body;
      case 'stop_note':
        return stop_note;
      case 'stop_keep':
        return stop_keep;
      case 'done_body':
        return done_body;
      case 'none_title':
        return none_title;
      case 'none_body':
        return none_body;
      case 'none_note':
        return none_note;
      case 'search_other':
        return search_other;
      case 'nosearch_title':
        return nosearch_title;
      case 'nosearch_body':
        return nosearch_body;
      case 'nosearch_note':
        return nosearch_note;
      case 'fresh_anyway':
        return fresh_anyway;
      case 'later':
        return later;
      case 'update_app':
        return update_app;
      case 'damaged_title':
        return damaged_title;
      case 'damaged_body':
        return damaged_body;
      case 'contact_support':
        return contact_support;
      case 'space_title':
        return space_title;
      case 'resume_title':
        return resume_title;
      case 'resume_body':
        return resume_body;
      case 'signin_note':
        return signin_note;
      case 'guard_title':
        return guard_title;
      case 'guard_backup_first':
        return guard_backup_first;
      case 'guard_backing_up':
        return guard_backing_up;
      case 'guard_stays':
        return guard_stays;
      case 'guard_backup_failed':
        return guard_backup_failed;
      case 'guard_pause_failed':
        return guard_pause_failed;
      case 'forgot_title':
        return forgot_title;
      case 'forgot_body':
        return forgot_body;
      case 'forgot_restore':
        return forgot_restore;
      case 'forgot_erase':
        return forgot_erase;
      case 'setup_restore_link':
        return setup_restore_link;
      case 'pick_title':
        return pick_title;
      case 'pick_body':
        return pick_body;
      case 'pick_icloud':
        return pick_icloud;
      case 'pick_drive':
        return pick_drive;
      case 'detect_card_title':
        return detect_card_title;
      case 'detect_card_from':
        return detect_card_from;
      case 'detect_card_restore':
        return detect_card_restore;
      case 'detect_card_note':
        return detect_card_note;
      case 'setup_drive_link':
        return setup_drive_link;
      case 'drive_ask_title':
        return drive_ask_title;
      case 'drive_ask_body':
        return drive_ask_body;
      case 'drive_ask_look':
        return drive_ask_look;
      case 'skip_now':
        return skip_now;
      case 'found_many':
        return found_many;
      case 'found_in_icloud':
        return found_in_icloud;
      case 'found_in_drive':
        return found_in_drive;
      case 'found_newest':
        return found_newest;
      case 'found_skip_note':
        return found_skip_note;
      case 'declined_title':
        return declined_title;
      case 'declined_body':
        return declined_body;
      case 'declined_note':
        return declined_note;
      case 'continue_without':
        return continue_without;
      case 'offline_title':
        return offline_title;
      case 'offline_body':
        return offline_body;
      case 'unreached_title':
        return unreached_title;
      case 'unreached_body':
        return unreached_body;
      case 'check_note':
        return check_note;
      case 'unlocking_title':
        return unlocking_title;
      case 'unlocking_icloud':
        return unlocking_icloud;
      case 'unlocking_google':
        return unlocking_google;
      case 'whose_title':
        return whose_title;
      case 'whose_body':
        return whose_body;
      case 'whose_on_phone':
        return whose_on_phone;
      case 'whose_note':
        return whose_note;
      case 'whose_restore':
        return whose_restore;
      case 'whose_fresh':
        return whose_fresh;
      case 'choose_another':
        return choose_another;
      case 'owned_title':
        return owned_title;
      case 'owned_body':
        return owned_body;
      case 'owned_account':
        return owned_account;
      case 'owned_note':
        return owned_note;
      case 'owned_signin':
        return owned_signin;
      case 'lock_from':
        return lock_from;
      case 'lock_pw_label':
        return lock_pw_label;
      case 'lock_note':
        return lock_note;
      case 'lock_open':
        return lock_open;
      case 'card_title_other':
        return card_title_other;
      case 'si_title_one':
        return si_title_one;
      case 'si_title_many':
        return si_title_many;
      case 'si_body_one':
        return si_body_one;
      case 'si_body_one_plain':
        return si_body_one_plain;
      case 'si_body_many':
        return si_body_many;
      case 'si_hidden_others':
        return si_hidden_others;
      case 'si_drive_link':
        return si_drive_link;
      case 'si_drive_title':
        return si_drive_title;
      case 'si_declined_note':
        return si_declined_note;
      case 'si_slow':
        return si_slow;
      case 'si_continue_waiting':
        return si_continue_waiting;
      case 'si_keep_looking':
        return si_keep_looking;
      case 'si_offline_body':
        return si_offline_body;
      case 'si_unreached_body':
        return si_unreached_body;
      case 'later_title':
        return later_title;
      case 'later_body':
        return later_body;
      case 'later_body_date':
        return later_body_date;
      case 'not_now':
        return not_now;
      case 'list_title':
        return list_title;
      case 'list_yours':
        return list_yours;
      case 'list_others':
        return list_others;
      case 'list_other_title':
        return list_other_title;
      case 'list_other_body':
        return list_other_body;
      case 'list_elsewhere':
        return list_elsewhere;
      case 'list_look_drive':
        return list_look_drive;
      case 'list_look_drive_body':
        return list_look_drive_body;
      case 'list_drive_none':
        return list_drive_none;
      case 'list_drive_none_body':
        return list_drive_none_body;
      case 'list_safe':
        return list_safe;
      case 'onto_title':
        return onto_title;
      case 'onto_body':
        return onto_body;
      case 'onto_replace':
        return onto_replace;
      case 'onto_replace_body':
        return onto_replace_body;
      case 'onto_ack':
        return onto_ack;
      case 'sep_title':
        return sep_title;
      case 'sep_body':
        return sep_body;
      case 'sep_tag':
        return sep_tag;
      case 'sep_add':
        return sep_add;
      case 'slow_note':
        return slow_note;
      case 'paused_title':
        return paused_title;
      case 'paused_body':
        return paused_body;
      case 'try_now':
        return try_now;
      case 'stop_later':
        return stop_later;
      case 'stop_paused_body':
        return stop_paused_body;
      case 'done_list':
        return done_list;
      case 'done_list_plain':
        return done_list_plain;
      case 'done_profiles':
        return done_profiles;
      case 'done_records':
        return done_records;
      case 'done_files':
        return done_files;
      case 'done_meds':
        return done_meds;
      case 'done_rest':
        return done_rest;
      case 'done_backup_on':
        return done_backup_on;
      case 'done_backup_on_body':
        return done_backup_on_body;
      case 'launch_title':
        return launch_title;
      case 'launch_body':
        return launch_body;
      case 'launch_continue':
        return launch_continue;
      case 'onto_how':
        return onto_how;
      case 'onto_add':
        return onto_add;
      case 'onto_add_body':
        return onto_add_body;
      case 'onto_saved_note':
        return onto_saved_note;
      case 'onto_unsaved_note':
        return onto_unsaved_note;
      case 'saving_first':
        return saving_first;
      case 'saving_first_body':
        return saving_first_body;
      case 'save_failed_title':
        return save_failed_title;
      case 'save_failed_body':
        return save_failed_body;
      case 'replace_without_copy':
        return replace_without_copy;
      case 'forgotpw_title':
        return forgotpw_title;
      case 'forgotpw_body':
        return forgotpw_body;
      case 'use_key':
        return use_key;
      case 'use_key_sub':
        return use_key_sub;
      case 'try_pw':
        return try_pw;
      case 'try_pw_sub':
        return try_pw_sub;
      case 'forgotpw_note_key':
        return forgotpw_note_key;
      case 'forgotpw_note':
        return forgotpw_note;
      case 'fresh_note':
        return fresh_note;
      case 'key_title':
        return key_title;
      case 'key_body':
        return key_body;
      case 'key_label':
        return key_label;
      case 'key_hint':
        return key_hint;
      case 'key_unlock':
        return key_unlock;
      case 'key_wrong':
        return key_wrong;
      case 'version_gone':
        return version_gone;
      case 'version_missing':
        return version_missing;
      case 'launch_note':
        return launch_note;
      default:
        return super[key];
    }
  }
}

class MapPacksStrings_ar extends MapPacksStrings {
  final Strings_ar _parent;
  const MapPacksStrings_ar(this._parent) : super(_parent);
  String get title => "الخرائط دون اتصال";
  String get not_downloaded => "غير مُنزّلة";
  String get downloaded => "تم التنزيل";
  String get update_available => "يتوفر تحديث";
  String failed(Gender gender) => "تعذّر التنزيل. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get download => "تنزيل";
  String get update => "تحديث";
  String get retry => "إعادة المحاولة";
  String get delete => "حذف";
  String get cancel => "إلغاء";
  String get offline_notice => "تعذّر البحث عن تحديثات — نعرض ما نزّلته من قبل.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'not_downloaded':
        return not_downloaded;
      case 'downloaded':
        return downloaded;
      case 'update_available':
        return update_available;
      case 'failed':
        return failed;
      case 'download':
        return download;
      case 'update':
        return update;
      case 'retry':
        return retry;
      case 'delete':
        return delete;
      case 'cancel':
        return cancel;
      case 'offline_notice':
        return offline_notice;
      default:
        return super[key];
    }
  }
}

class OfflineStrings_ar extends OfflineStrings {
  final Strings_ar _parent;
  const OfflineStrings_ar(this._parent) : super(_parent);
  String get go_title => "الاتصال بالإنترنت";
  String get go_help => "نرسل رمزًا إلى بريدك للتحقق منه. تبقى بياناتك على هذا الجهاز.";
  String get go_help_backup =>
      "نرسل رمزًا إلى بريدك للتحقق منه. تبقى بياناتك على هذا الجهاز، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get go_send => "إرسال الرمز";
  String go_code_help(Gender gender) =>
      "أدخل${_select(gender, {'female': 'ي', 'other': ''})} الرمز المكوّن من 6 أرقام الذي أرسلناه إلى";
  String go_verify(Gender gender) =>
      "تحقق${_select(gender, {'female': 'ي', 'other': ''})} واتصل${_select(gender, {'female': 'ي', 'other': ''})}";
  String go_done_title(Gender gender) =>
      "أنت${_select(gender, {'female': 'ِ', 'other': ''})} متصل${_select(gender, {'female': 'ة', 'other': ''})} الآن";
  String get go_done_help =>
      "تم التحقق من بريدك. حسابك الآن على بلسم ويمكن استعادة كلمة المرور. تبقى بياناتك الصحية على هذا الجهاز.";
  String get go_done_help_backup =>
      "تم التحقق من بريدك. حسابك الآن على بلسم ويمكن استعادة كلمة المرور. تبقى بياناتك الصحية على هذا الجهاز، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get go_done => "تم";
  String get go_row => "الاتصال بالإنترنت";
  String get go_row_sub => "التحقق من بريدك لاستعادة كلمة المرور واستخدام المشاركة";
  String go_cloud_pill(Gender gender) => "اتصل${_select(gender, {'female': 'ي', 'other': ''})}";
  String go_failed(Gender gender) =>
      "تعذّر الاتصال الآن. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get merge_title => "هذا البريد مرتبط بحساب في بلسم بالفعل";
  String merge_help(Gender gender) => "تم تسجيل دخولك إلى ذلك الحساب. ${_select(gender, {
            'female': 'اختاري',
            'other': 'اختر'
          })} ما يحدث لبيانات هذا الهاتف.";
  String get merge_btn => "إضافة بيانات هذا الهاتف إلى حسابي";
  String get merge_note => "تبقى كلمة مرور حسابك كما هي. ولن تُستخدم كلمة المرور التي وضعتها على هذا الهاتف.";
  String get discard_btn => "حذف بيانات بلسم من هذا الهاتف";
  String get discard_confirm_title => "حذف بيانات بلسم من هذا الهاتف؟";
  String get discard_confirm_body => "سيُحذف كل ما أضفته دون اتصال على هذا الهاتف. لا يمكن التراجع عن ذلك.";
  String get discard_confirm_btn => "حذف";
  String merge_failed(Gender gender) => "تعذّر الإكمال. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'go_title':
        return go_title;
      case 'go_help':
        return go_help;
      case 'go_help_backup':
        return go_help_backup;
      case 'go_send':
        return go_send;
      case 'go_code_help':
        return go_code_help;
      case 'go_verify':
        return go_verify;
      case 'go_done_title':
        return go_done_title;
      case 'go_done_help':
        return go_done_help;
      case 'go_done_help_backup':
        return go_done_help_backup;
      case 'go_done':
        return go_done;
      case 'go_row':
        return go_row;
      case 'go_row_sub':
        return go_row_sub;
      case 'go_cloud_pill':
        return go_cloud_pill;
      case 'go_failed':
        return go_failed;
      case 'merge_title':
        return merge_title;
      case 'merge_help':
        return merge_help;
      case 'merge_btn':
        return merge_btn;
      case 'merge_note':
        return merge_note;
      case 'discard_btn':
        return discard_btn;
      case 'discard_confirm_title':
        return discard_confirm_title;
      case 'discard_confirm_body':
        return discard_confirm_body;
      case 'discard_confirm_btn':
        return discard_confirm_btn;
      case 'merge_failed':
        return merge_failed;
      default:
        return super[key];
    }
  }
}

class UpdateStrings_ar extends UpdateStrings {
  final Strings_ar _parent;
  const UpdateStrings_ar(this._parent) : super(_parent);
  String get upd_eyebrow_new => "نسخة جديدة";
  String get upd_eyebrow_required => "تحديث مطلوب";
  String upd_available_t(String app) => "نسخة أحدث من $app متاحة";
  String get upd_available_b => "بياناتك تبقى على جهازك أثناء التحديث.";
  String upd_required_t(String app) => "حدّث $app للمتابعة";
  String get upd_required_b => "هذه النسخة لازمة ليستمر بلسم في العمل بأمان.";
  String get upd_current => "نسختك";
  String get upd_new => "الجديدة";
  String get upd_whats_new => "ما الجديد";
  String get upd_now => "تحديث الآن";
  String get upd_skip => "تخطّي هذه النسخة";
  String get upd_full_notes => "كل التغييرات";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'upd_eyebrow_new':
        return upd_eyebrow_new;
      case 'upd_eyebrow_required':
        return upd_eyebrow_required;
      case 'upd_available_t':
        return upd_available_t;
      case 'upd_available_b':
        return upd_available_b;
      case 'upd_required_t':
        return upd_required_t;
      case 'upd_required_b':
        return upd_required_b;
      case 'upd_current':
        return upd_current;
      case 'upd_new':
        return upd_new;
      case 'upd_whats_new':
        return upd_whats_new;
      case 'upd_now':
        return upd_now;
      case 'upd_skip':
        return upd_skip;
      case 'upd_full_notes':
        return upd_full_notes;
      default:
        return super[key];
    }
  }
}

class WebStrings_ar extends WebStrings {
  final Strings_ar _parent;
  const WebStrings_ar(this._parent) : super(_parent);
  String other_tab_t(String app) => "$app مفتوح في تبويب آخر";
  String get other_tab_b => "حفاظًا على بياناتك، يمكن فتحه في تبويب واحد فقط. أغلق التبويب الآخر ثم حاول مرة أخرى.";
  String get other_tab_retry => "حاول مرة أخرى";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'other_tab_t':
        return other_tab_t;
      case 'other_tab_b':
        return other_tab_b;
      case 'other_tab_retry':
        return other_tab_retry;
      default:
        return super[key];
    }
  }
}

class VaccStrings_ar extends VaccStrings {
  final Strings_ar _parent;
  const VaccStrings_ar(this._parent) : super(_parent);
  String get title => "التطعيمات";
  String get add => "إضافة تطعيم";
  String get empty_t => "لا تطعيمات مسجّلة بعد";
  String empty_b(Gender gender) =>
      "انسخ${_select(gender, {'female': 'ي', 'other': ''})} الجرعات من بطاقة التطعيم الورقية. وحدّد${_select(gender, {
            'female': 'ي',
            'other': ''
          })} موعد الجرعة القادمة بنفسك.";
  String get next_dose => "الجرعة القادمة";
  String dose(int n) => "الجرعة $n";
  String in_days(int n) =>
      "بعد ${_plural(n, one: 'يوم واحد', two: 'يومين', few: '$n أيام', many: '$n يومًا', other: '$n يوم')}";
  String get past_due => "فات موعدها ولم تُسجَّل";
  String was_due(String date) => "كان موعدها $date";
  String get due_today => "موعدها اليوم";
  String days_ago(int n) =>
      "منذ ${_plural(n, one: 'يوم واحد', two: 'يومين', few: '$n أيام', many: '$n يومًا', other: '$n يوم')}";
  String get record => "تسجيل";
  String get given => "أُعطيت";
  String get f_name => "اسم التطعيم";
  String get f_name_ph => "كما هو مكتوب في بطاقة التطعيم";
  String get f_dose => "رقم الجرعة";
  String get f_date => "تاريخ التطعيم";
  String get f_clinic => "مكان التطعيم";
  String get f_clinic_ph => "مثل: المركز الصحي القريب";
  String get f_next => "موعد الجرعة القادمة";
  String get optional => "اختياري";
  String f_next_hint(Gender gender) =>
      "حدّد${_select(gender, {'female': 'يه', 'other': 'ه'})} بنفسك من بطاقة التطعيم أو حسب نصيحة الطبيب.";
  String get f_next_clear => "مسح";
  String get save => "حفظ التطعيم";
  String get edit_t => "تعديل التطعيم";
  String get save_changes => "حفظ التعديلات";
  String get delete => "حذف هذا التطعيم";
  String get delete_t => "حذف هذا التطعيم؟";
  String get delete_b => "سيُحذف من سجل التطعيمات على هذا الجهاز.";
  String tile_next(String date) => "الجرعة القادمة $date";
  String recorded_n(int n) =>
      "${_plural(n, zero: 'لا تطعيمات بعد', one: 'تطعيم واحد مسجّل', two: 'تطعيمان مسجّلان', few: '$n تطعيمات مسجّلة', many: '$n تطعيمًا مسجّلًا', other: '$n تطعيم مسجّل')}";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'add':
        return add;
      case 'empty_t':
        return empty_t;
      case 'empty_b':
        return empty_b;
      case 'next_dose':
        return next_dose;
      case 'dose':
        return dose;
      case 'in_days':
        return in_days;
      case 'past_due':
        return past_due;
      case 'was_due':
        return was_due;
      case 'due_today':
        return due_today;
      case 'days_ago':
        return days_ago;
      case 'record':
        return record;
      case 'given':
        return given;
      case 'f_name':
        return f_name;
      case 'f_name_ph':
        return f_name_ph;
      case 'f_dose':
        return f_dose;
      case 'f_date':
        return f_date;
      case 'f_clinic':
        return f_clinic;
      case 'f_clinic_ph':
        return f_clinic_ph;
      case 'f_next':
        return f_next;
      case 'optional':
        return optional;
      case 'f_next_hint':
        return f_next_hint;
      case 'f_next_clear':
        return f_next_clear;
      case 'save':
        return save;
      case 'edit_t':
        return edit_t;
      case 'save_changes':
        return save_changes;
      case 'delete':
        return delete;
      case 'delete_t':
        return delete_t;
      case 'delete_b':
        return delete_b;
      case 'tile_next':
        return tile_next;
      case 'recorded_n':
        return recorded_n;
      default:
        return super[key];
    }
  }
}

class GrowthStrings_ar extends GrowthStrings {
  final Strings_ar _parent;
  const GrowthStrings_ar(this._parent) : super(_parent);
  String get title => "النمو";
  String get weight => "الوزن (كجم)";
  String get height => "الطول (سم)";
  String get date => "التاريخ";
  String get add => "إضافة قياس";
  String get entries => "القياسات";
  String get empty => "لا قياسات بعد.";
  String kg(String v) => "$v كجم";
  String cm(String v) => "$v سم";
  String invalid(Gender gender) => "راجع${_select(gender, {
            'female': 'ي',
            'other': ''
          })} الأرقام: الوزن من 0.2 إلى 300 كجم، والطول من 20 إلى 250 سم.";
  String tile_last(String date) => "آخر قياس $date";
  String get tile_empty => "لا قياسات بعد";
  String get editing => "تعديل القياس";
  String get save_changes => "حفظ التعديلات";
  String get cancel_edit => "إلغاء التعديل";
  String tap_hint(Gender gender) => "اضغط${_select(gender, {'female': 'ي', 'other': ''})} على قياس لتعديله.";
  String get a11y_delete => "حذف القياس";
  String get delete_t => "حذف هذا القياس؟";
  String get delete_b => "سيُحذف من سجل النمو على هذا الجهاز.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'weight':
        return weight;
      case 'height':
        return height;
      case 'date':
        return date;
      case 'add':
        return add;
      case 'entries':
        return entries;
      case 'empty':
        return empty;
      case 'kg':
        return kg;
      case 'cm':
        return cm;
      case 'invalid':
        return invalid;
      case 'tile_last':
        return tile_last;
      case 'tile_empty':
        return tile_empty;
      case 'editing':
        return editing;
      case 'save_changes':
        return save_changes;
      case 'cancel_edit':
        return cancel_edit;
      case 'tap_hint':
        return tap_hint;
      case 'a11y_delete':
        return a11y_delete;
      case 'delete_t':
        return delete_t;
      case 'delete_b':
        return delete_b;
      default:
        return super[key];
    }
  }
}

class PregnancyStrings_ar extends PregnancyStrings {
  final Strings_ar _parent;
  const PregnancyStrings_ar(this._parent) : super(_parent);
  String get title => "متابعة الحمل";
  String week_n(int n) => "الأسبوع $n";
  String week_lower(int n) => "الأسبوع $n";
  String get week => "الأسبوع";
  String day_n(int n) => "اليوم $n";
  String guidance_week(int n) => "إرشاد الأسبوع $n";
  String get all_weeks => "كل الأسابيع";
  String get weeks_title => "إرشاد الأسابيع";
  String get this_week => "هذا الأسبوع";
  String get tri_1 => "الثلث الأول";
  String get tri_2 => "الثلث الثاني";
  String get tri_3 => "الثلث الثالث";
  String get tri_short_1 => "الأول";
  String get tri_short_2 => "الثاني";
  String get tri_short_3 => "الثالث";
  String days_to_go(int n) =>
      "${_plural(n, one: 'باقٍ يوم واحد', two: 'باقٍ يومان', few: 'باقٍ $n أيام', many: 'باقٍ $n يومًا', other: 'باقٍ $n يوم')}";
  String get days_to_due => "أيام حتى موعد الولادة";
  String get due_today => "موعد الولادة اليوم";
  String days_past_due(int n) =>
      "${_plural(n, one: 'مرّ يوم واحد على موعد الولادة', two: 'مرّ يومان على موعد الولادة', few: 'مرّت $n أيام على موعد الولادة', many: 'مرّ $n يومًا على موعد الولادة', other: 'مرّ $n يوم على موعد الولادة')}";
  String get days_past_due_label => "أيام بعد موعد الولادة";
  String get due_date => "موعد الولادة";
  String get next_visit => "الزيارة القادمة";
  String get prompt_b => "إن كنتِ حاملًا، أضيفي موعد ولادتك واسم طبيب أو طبيبة النساء والتوليد";
  String get hide_a11y => "إخفاء بطاقة متابعة الحمل";
  String get hide_title => "إخفاء بطاقة متابعة الحمل؟";
  String get hide_sub => "لن تظهر هذه البطاقة على الشاشة الرئيسية مرة أخرى.";
  String get hide_note => "يمكنك تفعيل متابعة الحمل في أي وقت من «الملف» › «متابعة الحمل».";
  String get hide_btn => "إخفاء البطاقة";
  String get row_off => "غير مفعّلة";
  String get next_visit_t => "زيارة المتابعة القادمة";
  String get add_visit => "أضيفي موعد زيارتك القادمة";
  String get visit_date => "التاريخ";
  String get visit_time => "الوقت";
  String get visit_time_ph => "مثل: 10:30";
  String get visit_clinic => "العيادة";
  String get visit_remove => "حذف هذه الزيارة";
  String get babies => "الأطفال";
  String get baby => "الطفل";
  String baby_lettered(String x) => "الطفل $x";
  String get baby_letters => "الأول|الثاني|الثالث|الرابع|الخامس|السادس|السابع|الثامن";
  String get attach => "إرفاق";
  String get last_measure => "آخر قياس";
  String get hr => "نبض القلب";
  String get bpm => "نبضة/د";
  String get efw => "الوزن التقديري";
  String get grams => "جم";
  String born_on(String date) => "الميلاد $date";
  String get add_baby => "إضافة طفل";
  String get my_records => "سجلات حملي";
  String get my_records_empty => "تظهر هنا نتائجك أنتِ.";
  String get card_row => "بطاقة الطوارئ في وضع الحمل";
  String get birth_sec => "الولادة وإنهاء المتابعة";
  String get arrived_one => "وصل مولودي";
  String get arrived_multi => "وصل مولود";
  String get end_t => "إنهاء متابعة الحمل";
  String get end_b => "تبقى سجلات هذا الحمل محفوظة فيه على جهازك.";
  String get end_cta => "إنهاء المتابعة";
  String get go_back => "رجوع";
  String get options => "خيارات";
  String get rename => "تغيير الاسم";
  String get stop_t => "إيقاف متابعة هذا الطفل";
  String get stop_b => "تبقى سجلاته محفوظة داخل هذا الحمل على جهازك. ولن تظهر بطاقته بعد الآن.";
  String get stop_cta => "إيقاف المتابعة";
  String get shared_all => "كل الأطفال";
  String get shared => "مشترك";
  String get list_sep => "، ";
  String get pregnant => "حامل";
  String get type_2 => "حمل بتوأم";
  String get type_3 => "حمل بثلاثة توائم";
  String get type_4 => "حمل بأربعة توائم";
  String type_n(int n) => "حمل متعدد ($n)";
  String card_due(String date) => "موعد الولادة $date";
  String get rh_neg => "العامل الريسوسي سالب";
  String get rh_pos => "العامل الريسوسي موجب";
  String get ob => "طبيب النساء والتوليد";
  String get card_note => "اعرضي هذه البطاقة من هاتفك في حالة الطوارئ.";
  String get start_note => "تظهر متابعة الحمل في ملفك أنتِ فقط، ولا تظهر في ملفات العائلة.";
  String get mode_due => "أعرف موعد الولادة";
  String get mode_lmp => "أعرف تاريخ آخر دورة";
  String get lmp => "أول يوم في آخر دورة";
  String get est_due => "الموعد المتوقع للولادة";
  String get pick_date => "اختاري التاريخ";
  String get how_many => "عدد الأطفال";
  String get fewer_babies => "طفل أقل";
  String get more_babies => "طفل إضافي";
  String get add_later => "يمكنك إضافة طفل لاحقًا، مثلًا إذا أظهر الفحص توأمًا.";
  String get ob_name_ph => "الاسم";
  String get phone => "رقم الهاتف";
  String get start_cta => "ابدئي المتابعة";
  String get name_hint => "يمكنك اختيار اسم لهذا الطفل إن أردتِ.";
  String get sec_scan => "السونار والتقارير";
  String get sec_measure => "القياسات";
  String get sec_doc => "التحاليل والمستندات";
  String get nothing_yet => "لا شيء بعد.";
  String get as_entered => "تظهر القياسات كما أدخلتِها تمامًا.";
  String get add_record => "إضافة سجل";
  String get name_sub => "اختياري. اتركيه فارغًا ليظهر الاسم الافتراضي.";
  String get name_ph => "الاسم أو اسم التدليل";
  String get attach_t => "إرفاق سجل";
  String get who => "هذا السجل عن مَن؟";
  String get me => "عنّي — نتائجي أنا";
  String get all_babies => "كل الأطفال — تقرير مشترك";
  String get clear_babies => "إلغاء تحديد الكل";
  String get type => "النوع";
  String get kind_scan => "سونار أو تقرير";
  String get kind_measure => "قياسات";
  String get kind_doc => "تحليل أو مستند";
  String get one_at_a_time => "القياسات تُسجَّل لكل طفل على حدة.";
  String get title_l => "العنوان";
  String get title_ph_measure => "مثل: زيارة اليوم";
  String get title_ph => "مثل: سونار الأسبوع 24";
  String get date => "التاريخ";
  String get hr_field => "نبض القلب (نبضة/د)";
  String get efw_field => "الوزن التقديري (جم)";
  String get other_field => "قياس آخر";
  String get other_ph => "مثل: طول الفخذ";
  String get value => "القيمة";
  String get value_ph => "مثل: 44 مم";
  String get as_written => "اكتبي الأرقام كما في التقرير. لا يفسّرها بلسم.";
  String get file => "الملف";
  String get file_pick => "صوّري أو اختاري ملفًا";
  String get file_local => "يُحفظ على هذا الجهاز فقط";
  String get file_local_backup => "يُحفظ على هذا الجهاز";
  String get file_attached => "ملف مرفق";
  String birth_title(String baby) => "ملف $baby";
  String get birth_title_one => "ملف المولود";
  String get arrived_t => "وصل مولودك";
  String get arrived_b_multi => "أنشئي ملف كل طفل عند ولادته. تبقى متابعة الحمل مفتوحة للبقية.";
  String get arrived_b => "أنشئي ملف طفلك الآن، واختاري السجلات التي تنتقل إليه.";
  String get which => "أي طفل؟";
  String get blood_if_known => "إن كانت معروفة";
  String get moves => "سجلات تنتقل إلى ملف الطفل";
  String get no_records => "لا توجد سجلات لهذا الطفل.";
  String get me_stay => "سجلاتك «عنّي» تبقى في ملفك أنتِ.";
  String get create_cta => "إنشاء الملف";
  String title_of(String name) => "متابعة الحمل · $name";
  String records_of(String name) => "سجلات $name في الحمل";
  String get records_of_empty => "نتائج تحاليل الأم تظهر هنا.";
  String start_note_of(String name, Gender gender) =>
      "تظهر متابعة الحمل في ملف $name فقط. تدير${_select(gender, {'female': 'ين', 'other': ''})}ها من جهازك.";
  String start_cta_of(Gender gender) => "${_select(gender, {'female': 'ابدئي', 'other': 'ابدأ'})} المتابعة";
  String me_of(String name) => "$name — نتائجها هي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'week_n':
        return week_n;
      case 'week_lower':
        return week_lower;
      case 'week':
        return week;
      case 'day_n':
        return day_n;
      case 'guidance_week':
        return guidance_week;
      case 'all_weeks':
        return all_weeks;
      case 'weeks_title':
        return weeks_title;
      case 'this_week':
        return this_week;
      case 'tri_1':
        return tri_1;
      case 'tri_2':
        return tri_2;
      case 'tri_3':
        return tri_3;
      case 'tri_short_1':
        return tri_short_1;
      case 'tri_short_2':
        return tri_short_2;
      case 'tri_short_3':
        return tri_short_3;
      case 'days_to_go':
        return days_to_go;
      case 'days_to_due':
        return days_to_due;
      case 'due_today':
        return due_today;
      case 'days_past_due':
        return days_past_due;
      case 'days_past_due_label':
        return days_past_due_label;
      case 'due_date':
        return due_date;
      case 'next_visit':
        return next_visit;
      case 'prompt_b':
        return prompt_b;
      case 'hide_a11y':
        return hide_a11y;
      case 'hide_title':
        return hide_title;
      case 'hide_sub':
        return hide_sub;
      case 'hide_note':
        return hide_note;
      case 'hide_btn':
        return hide_btn;
      case 'row_off':
        return row_off;
      case 'next_visit_t':
        return next_visit_t;
      case 'add_visit':
        return add_visit;
      case 'visit_date':
        return visit_date;
      case 'visit_time':
        return visit_time;
      case 'visit_time_ph':
        return visit_time_ph;
      case 'visit_clinic':
        return visit_clinic;
      case 'visit_remove':
        return visit_remove;
      case 'babies':
        return babies;
      case 'baby':
        return baby;
      case 'baby_lettered':
        return baby_lettered;
      case 'baby_letters':
        return baby_letters;
      case 'attach':
        return attach;
      case 'last_measure':
        return last_measure;
      case 'hr':
        return hr;
      case 'bpm':
        return bpm;
      case 'efw':
        return efw;
      case 'grams':
        return grams;
      case 'born_on':
        return born_on;
      case 'add_baby':
        return add_baby;
      case 'my_records':
        return my_records;
      case 'my_records_empty':
        return my_records_empty;
      case 'card_row':
        return card_row;
      case 'birth_sec':
        return birth_sec;
      case 'arrived_one':
        return arrived_one;
      case 'arrived_multi':
        return arrived_multi;
      case 'end_t':
        return end_t;
      case 'end_b':
        return end_b;
      case 'end_cta':
        return end_cta;
      case 'go_back':
        return go_back;
      case 'options':
        return options;
      case 'rename':
        return rename;
      case 'stop_t':
        return stop_t;
      case 'stop_b':
        return stop_b;
      case 'stop_cta':
        return stop_cta;
      case 'shared_all':
        return shared_all;
      case 'shared':
        return shared;
      case 'list_sep':
        return list_sep;
      case 'pregnant':
        return pregnant;
      case 'type_2':
        return type_2;
      case 'type_3':
        return type_3;
      case 'type_4':
        return type_4;
      case 'type_n':
        return type_n;
      case 'card_due':
        return card_due;
      case 'rh_neg':
        return rh_neg;
      case 'rh_pos':
        return rh_pos;
      case 'ob':
        return ob;
      case 'card_note':
        return card_note;
      case 'start_note':
        return start_note;
      case 'mode_due':
        return mode_due;
      case 'mode_lmp':
        return mode_lmp;
      case 'lmp':
        return lmp;
      case 'est_due':
        return est_due;
      case 'pick_date':
        return pick_date;
      case 'how_many':
        return how_many;
      case 'fewer_babies':
        return fewer_babies;
      case 'more_babies':
        return more_babies;
      case 'add_later':
        return add_later;
      case 'ob_name_ph':
        return ob_name_ph;
      case 'phone':
        return phone;
      case 'start_cta':
        return start_cta;
      case 'name_hint':
        return name_hint;
      case 'sec_scan':
        return sec_scan;
      case 'sec_measure':
        return sec_measure;
      case 'sec_doc':
        return sec_doc;
      case 'nothing_yet':
        return nothing_yet;
      case 'as_entered':
        return as_entered;
      case 'add_record':
        return add_record;
      case 'name_sub':
        return name_sub;
      case 'name_ph':
        return name_ph;
      case 'attach_t':
        return attach_t;
      case 'who':
        return who;
      case 'me':
        return me;
      case 'all_babies':
        return all_babies;
      case 'clear_babies':
        return clear_babies;
      case 'type':
        return type;
      case 'kind_scan':
        return kind_scan;
      case 'kind_measure':
        return kind_measure;
      case 'kind_doc':
        return kind_doc;
      case 'one_at_a_time':
        return one_at_a_time;
      case 'title_l':
        return title_l;
      case 'title_ph_measure':
        return title_ph_measure;
      case 'title_ph':
        return title_ph;
      case 'date':
        return date;
      case 'hr_field':
        return hr_field;
      case 'efw_field':
        return efw_field;
      case 'other_field':
        return other_field;
      case 'other_ph':
        return other_ph;
      case 'value':
        return value;
      case 'value_ph':
        return value_ph;
      case 'as_written':
        return as_written;
      case 'file':
        return file;
      case 'file_pick':
        return file_pick;
      case 'file_local':
        return file_local;
      case 'file_local_backup':
        return file_local_backup;
      case 'file_attached':
        return file_attached;
      case 'birth_title':
        return birth_title;
      case 'birth_title_one':
        return birth_title_one;
      case 'arrived_t':
        return arrived_t;
      case 'arrived_b_multi':
        return arrived_b_multi;
      case 'arrived_b':
        return arrived_b;
      case 'which':
        return which;
      case 'blood_if_known':
        return blood_if_known;
      case 'moves':
        return moves;
      case 'no_records':
        return no_records;
      case 'me_stay':
        return me_stay;
      case 'create_cta':
        return create_cta;
      case 'title_of':
        return title_of;
      case 'records_of':
        return records_of;
      case 'records_of_empty':
        return records_of_empty;
      case 'start_note_of':
        return start_note_of;
      case 'start_cta_of':
        return start_cta_of;
      case 'me_of':
        return me_of;
      default:
        return super[key];
    }
  }
}

class FamilyStrings_ar extends FamilyStrings {
  final Strings_ar _parent;
  const FamilyStrings_ar(this._parent) : super(_parent);
  String bar_viewing(Gender gender) => "${_select(gender, {'female': 'تعرضين', 'other': 'تعرض'})}";
  String get bar_your_profile => "ملفك";
  String get bar_change => "تغيير";
  String get bar_family => "العائلة";
  String get bar_a11y => "تغيير الملف المعروض";
  String picker_title(Gender gender) => "ملف من ${_select(gender, {'female': 'تعرضين', 'other': 'تعرض'})}؟";
  String picker_sub(Gender gender) =>
      "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} الشخص الذي تظهر بياناته في التطبيق.";
  String picker_you(Gender gender) => "${_select(gender, {'female': 'أنتِ', 'other': 'أنت'})} · ${_select(gender, {
            'female': 'صاحبة الحساب',
            'other': 'صاحب الحساب'
          })}";
  String picker_you_a11y(Gender gender) => "${_select(gender, {'female': 'أنتِ', 'other': 'أنت'})}، ${_select(gender, {
            'female': 'صاحبة الحساب',
            'other': 'صاحب الحساب'
          })}";
  String get manage_family => "إدارة العائلة";
  String picker_note(Gender gender) => "هذه ملفات عائلتك على هذا الجهاز. لتبديل حساب بلسم، اضغط${_select(gender, {
            'female': 'ي',
            'other': ''
          })} على صورتك في أعلى الشاشة الرئيسية.";
  String get acc_sub => "حسابات بلسم المسجّل دخولها على هذا الجهاز. لكل حساب تسجيل دخول خاص به.";
  String get acc_signed_in => "حساب مسجّل الدخول";
  String acc_family_t(Gender gender) => "${_select(gender, {'female': 'تبحثين', 'other': 'تبحث'})} عن ملفات أطفالك؟";
  String acc_family_b(Gender gender) =>
      "ملفات العائلة ليست حسابات، و${_select(gender, {'female': 'تجدينها', 'other': 'تجدها'})} في «العائلة».";
  String get title => "العائلة";
  String get add_member => "إضافة فرد من العائلة";
  String intro(Gender gender) => "${_select(gender, {
            'female': 'تديرين',
            'other': 'تدير'
          })} هذه الملفات من جهازك. لا يحتاج أفراد عائلتك إلى حساب أو تسجيل دخول.";
  String get empty_t => "لا يوجد أفراد بعد";
  String empty_b(Gender gender) => "${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} أطفالك أو والديك لتحتفظ${_select(gender, {'female': 'ي', 'other': ''})} ببطاقة طوارئ لكل منهم.";
  String get stays_local => "بيانات عائلتك محفوظة على هذا الجهاز وحده.";
  String get stays_local_backup => "تبقى بيانات عائلتك على هذا الجهاز، وفي سحابتك الخاصة عند تشغيل النسخ الاحتياطي.";
  String get manual_t => "إدخال البيانات يدويًا";
  String manual_b(Gender gender) =>
      "لطفلك، أو لمن لا يملك حسابًا على بلسم. ${_select(gender, {'female': 'تديرين', 'other': 'تدير'})} ملفه من جهازك.";
  String get group_family => "عائلتي";
  String get group_neighbours => "الجيران";
  String get new_group => "مجموعة جديدة";
  String get new_group_ph => "مثل: زملاء العمل";
  String get rel_son => "ابنك";
  String get rel_daughter => "ابنتك";
  String get rel_child => "طفلك";
  String get rel_mother => "والدتك";
  String get rel_father => "والدك";
  String get rel_parent => "أحد والديك";
  String get rel_brother => "أخوك";
  String get rel_sister => "أختك";
  String get rel_sibling => "أخوك أو أختك";
  String rel_spouse(Gender gender) => "${_select(gender, {'female': 'زوجك', 'other': 'زوجتك'})}";
  String get rel_wife => "زوجتك";
  String get rel_husband => "زوجك";
  String get rel_partner => "زوج/زوجة";
  String get rel_grandparent => "جدّك أو جدّتك";
  String get rel_relative => "قريب أو قريبة";
  String get rel_friend => "صديق أو صديقة";
  String get rel_neighbour => "جار أو جارة";
  String get rel_guardian => "ولي الأمر";
  String get rel_caregiver => "مقدّم رعاية";
  String get rel_other => "قريب";
  String get pick_son => "ابن";
  String get pick_daughter => "ابنة";
  String get pick_mother => "أم";
  String get pick_father => "أب";
  String get pick_sister => "أخت";
  String get pick_brother => "أخ";
  String get pick_spouse => "زوج أو زوجة";
  String get pick_neighbour => "جار أو جارة";
  String get pick_friend => "صديق أو صديقة";
  String get pick_other => "أخرى";
  String age_years(int n) =>
      "${_plural(n, one: 'سنة', two: 'سنتان', few: '$n سنوات', many: '$n سنة', other: '$n سنة')}";
  String age_months(int n) =>
      "${_plural(n, one: 'شهر', two: 'شهران', few: '$n أشهر', many: '$n شهرًا', other: '$n شهر')}";
  String age_and(String years, String months) => "$years و$months";
  String born(String date) => "مواليد $date";
  String get tile_card => "بطاقة الطوارئ";
  String get no_allergies => "لا حساسية مسجّلة";
  String allergies_n(int n) =>
      "${_plural(n, one: 'حساسية واحدة', two: 'نوعان من الحساسية', few: '$n أنواع حساسية', many: '$n نوع حساسية', other: '$n نوع حساسية')}";
  String get tile_meds => "الأدوية";
  String get no_meds => "لا أدوية بعد";
  String meds_n(int n) =>
      "${_plural(n, one: 'دواء واحد', two: 'دواءان', few: '$n أدوية', many: '$n دواءً', other: '$n دواء')}";
  String get tile_records => "السجلات";
  String get no_records => "لا سجلات بعد";
  String records_n(int n) =>
      "${_plural(n, zero: 'لا سجلات', one: 'سجل واحد', two: 'سجلان', few: '$n سجلات', many: '$n سجلًا', other: '$n سجل')}";
  String get tile_medical => "الملف الطبي";
  String get no_blood => "فصيلة الدم غير مسجّلة";
  String conditions_n(int n) =>
      "${_plural(n, one: 'حالة مزمنة واحدة', two: 'حالتان مزمنتان', few: '$n حالات مزمنة', many: '$n حالة مزمنة', other: '$n حالة مزمنة')}";
  String get tile_trends => "المؤشرات";
  String trends_n(int n) =>
      "${_plural(n, one: 'مؤشر واحد', two: 'مؤشران', few: '$n مؤشرات', many: '$n مؤشرًا', other: '$n مؤشر')}";
  String get trends_none => "لا بيانات كافية بعد";
  String tile_preg_off(Gender gender) =>
      "غير مفعّلة · ${_select(gender, {'female': 'ابدئي', 'other': 'ابدأ'})} المتابعة";
  String medical_intro(String name) => "تظهر هذه المعلومات على بطاقة طوارئ $name.";
  String get medical_conditions => "الحالات المزمنة";
  String get medical_allergies_none => "لا حساسية مسجّلة";
  String get medical_conditions_none => "لا حالات مسجّلة";
  String medical_allergy_ph(Gender gender) =>
      "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} حساسية، مثل البنسلين";
  String medical_condition_ph(Gender gender) =>
      "${_select(gender, {'female': 'أضيفي', 'other': 'أضف'})} حالة، مثل الربو";
  String get medical_add => "إضافة";
  String medical_remove(String item) => "إزالة $item";
  String get medical_row_sub => "فصيلة الدم والحساسية والحالات المزمنة";
  String get medical_locked => "هذا الملف للعرض فقط، فلا يمكن تعديله من هنا.";
  String get trends_empty_t => "لا بيانات في هذه الفترة";
  String trends_empty_b(String name, Gender gender) =>
      "تظهر هنا قياسات $name والنمو بمرور الوقت. جرّب${_select(gender, {'female': 'ي', 'other': ''})} فترة أطول.";
  String trends_nothing(String name) => "لا شيء مسجّل لـ$name بعد.";
  String get member_menu => "خيارات أخرى";
  String get edit_details => "تعديل البيانات";
  String get edit_medical => "البيانات الطبية";
  String get close_profile => "إغلاق الملف";
  String close_confirm_t(String name) => "إغلاق ملف $name؟";
  String get close_confirm_b => "تبقى سجلاته على هذا الجهاز للعرض فقط، ولا يظهر الملف في القائمة بعد الآن.";
  String closed_toast(String name) => "أُغلق ملف $name";
  String close_member(String name) => "إغلاق ملف $name";
  String get edit_title => "تعديل الملف";
  String get save_changes => "حفظ التعديلات";
  String get step_basic => "البيانات الأساسية";
  String get step_1_of_2 => "الخطوة 1 من 2 · البيانات الأساسية";
  String get step_2_of_2 => "الخطوة 2 من 2 · الموافقة";
  String get f_relation => "صلة القرابة";
  String get f_name => "الاسم";
  String f_name_ph(Gender gender) => "الاسم كما ${_select(gender, {'female': 'تريدين', 'other': 'تريد'})} أن يظهر";
  String get f_a11y_need_name => "يلزم إدخال الاسم.";
  String get f_a11y_name_long => "الاسم طويل جدًا.";
  String get f_a11y_need_relation => "يلزم اختيار صلة القرابة.";
  String get f_a11y_need_dob => "يلزم إدخال تاريخ الميلاد.";
  String get f_a11y_dob_future => "لا يمكن أن يكون تاريخ الميلاد في المستقبل.";
  String get f_a11y_need_sex => "يلزم اختيار الجنس.";
  String get f_group => "المجموعة";
  String get f_dob => "تاريخ الميلاد";
  String get f_dob_ph => "يوم / شهر / سنة";
  String get consent_next => "سنطلب موافقته في الخطوة التالية";
  String get f_sex => "الجنس";
  String get sex_female => "أنثى";
  String get sex_male => "ذكر";
  String get f_blood => "فصيلة الدم";
  String get optional => "اختياري";
  String get blood_unsure => "لا أعرف";
  String get next => "التالي";
  String get save => "حفظ";
  String consent_title(String name, Gender gender) =>
      "قبل أن ${_select(gender, {'female': 'تديري', 'other': 'تدير'})} ملف $name";
  String consent_body_f(String name, Gender gender) => "$name بالغة، ومعلوماتها الصحية تخصّها. ${_select(gender, {
            'female': 'تأكدي',
            'other': 'تأكد'
          })} أنها توافق على أن ${_select(gender, {'female': 'تديري', 'other': 'تدير'})} بياناتها من جهازك.";
  String consent_body_m(String name, Gender gender) => "$name بالغ، ومعلوماته الصحية تخصّه. ${_select(gender, {
            'female': 'تأكدي',
            'other': 'تأكد'
          })} أنه يوافق على أن ${_select(gender, {'female': 'تديري', 'other': 'تدير'})} بياناته من جهازك.";
  String get consent_stays => "تبقى البيانات على جهازك ولا تُرسل إلى أي مكان.";
  String get consent_stays_backup => "تبقى بيانات هذا الشخص على جهازك، وفي نسختك الاحتياطية المشفّرة عند تشغيلها.";
  String consent_close(Gender gender) => "يمكنك إغلاق الملف في أي وقت.";
  String consent_check_f(String name) => "لديّ موافقة $name على إدارة معلوماتها الصحية";
  String consent_check_m(String name) => "لديّ موافقة $name على إدارة معلوماته الصحية";
  String get consent_hint => "نسألك هذا مرة واحدة فقط لكل فرد بالغ.";
  String add_cta(String name) => "إضافة $name";
  String save_failed(Gender gender) => "تعذّر الحفظ. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get card_brand => "بطاقة طوارئ · بلسم";
  String get card_allergies => "الحساسية";
  String get card_conditions => "الحالات المزمنة";
  String get card_none => "لا شيء مسجّل";
  String get card_contacts => "جهات الاتصال في الطوارئ";
  String get card_no_contacts => "لم تُضف جهة اتصال بعد";
  String card_note(Gender gender) => "اعرض${_select(gender, {
            'female': 'ي',
            'other': ''
          })} هذه البطاقة من هاتفك في حالة الطوارئ. بطاقتك أنت${_select(gender, {
            'female': 'ِ',
            'other': ''
          })} وحدها تحمل رمزًا يمكن للمسعف مسحه.";
  String get own_card_note =>
      "هذه البطاقة محفوظة على هاتفك، فتُفتح دون اتصال بالإنترنت. البطاقة التي تحمل رمزًا يمكن للمسعف مسحه موجودة في ملفك الشخصي.";
  String get add_contact => "إضافة جهة اتصال";
  String get contact_name => "اسم جهة الاتصال";
  String get contact_phone => "رقم الهاتف";
  String get contact_add => "إضافة";
  String a11y_call(String name) => "اتصال بـ$name";
  String get contact_remove => "إزالة جهة الاتصال";
  String a11y_remove_contact(String name) => "إزالة جهة الاتصال $name";
  String contact_remove_t(String name) => "إزالة $name؟";
  String get contact_remove_b => "تُزال جهة الاتصال من بطاقة الطوارئ على هذا الجهاز.";
  String get scan_t => "مسح رمز QR الخاص به";
  String get scan_b => "لمن لديه حساب على بلسم. يوافق على الطلب من تطبيقه.";
  String get link_section => "حسابات مرتبطة";
  String get link_requests => "طلبات الربط";
  String link_asks(String relation) => "طلب إضافتك بصفة $relation";
  String get link_waiting => "بانتظار موافقته";
  String get link_read_only => "للعرض فقط";
  String get link_someone => "مستخدم على بلسم";
  String link_sent(Gender gender) => "تم إرسال الطلب. سيراه في تطبيق بلسم الخاص به.";
  String link_not_found(Gender gender) =>
      "هذا الرمز لم يعد صالحًا. اطلب${_select(gender, {'female': 'ي', 'other': ''})} منه إظهار رمزه الحالي.";
  String link_exists(Gender gender) =>
      "سبق أن ${_select(gender, {'female': 'طلبتِ', 'other': 'طلبت'})} الربط مع هذا الشخص، أو أنكما مرتبطان بالفعل.";
  String link_failed(Gender gender) =>
      "تعذّر إرسال الطلب. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String link_offline(Gender gender) => "لا يوجد إنترنت. تأكد${_select(gender, {
            'female': 'ي',
            'other': ''
          })} من الاتصال وحاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String link_action_failed(Gender gender) =>
      "تعذّر تحديث الربط. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String link_linked_toast(String name, Gender gender) =>
      "${_select(gender, {'female': 'أصبحتِ مرتبطة', 'other': 'أصبحت مرتبطًا'})} بـ$name";
  String get link_card_section => "بطاقة طوارئه";
  String link_card_updated(String date) => "آخر تحديث $date";
  String get link_card_not_shared => "غير مُشارَكة";
  String get link_card_not_shared_b => "لم يشارك بطاقة طوارئه معك.";
  String link_card_stale(Gender gender) =>
      "اطلب${_select(gender, {'female': 'ي', 'other': ''})} منه فتح بلسم لتحديث بطاقته.";
  String get link_share_t => "مشاركة بطاقة طوارئي";
  String link_share_b(Gender gender) => "لا يفتحها إلا هاتفه، لا بلسم ولا أي شخص آخر. ${_select(gender, {
            'female': 'يمكنكِ',
            'other': 'يمكنك'
          })} إيقاف المشاركة في أي وقت.";
  String link_share_failed(Gender gender) =>
      "تعذّر تغيير المشاركة. حاول${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى.";
  String get link_unlink => "إلغاء الربط";
  String link_unlink_t(String name) => "إلغاء الربط مع $name؟";
  String get link_unlink_b => "لن يرى أي منكما بطاقة الآخر بعد الآن.";
  String get link_unlinked_toast => "تم إلغاء الربط";
  String get link_dot_a11y => "طلب ربط بانتظار الرد";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'bar_viewing':
        return bar_viewing;
      case 'bar_your_profile':
        return bar_your_profile;
      case 'bar_change':
        return bar_change;
      case 'bar_family':
        return bar_family;
      case 'bar_a11y':
        return bar_a11y;
      case 'picker_title':
        return picker_title;
      case 'picker_sub':
        return picker_sub;
      case 'picker_you':
        return picker_you;
      case 'picker_you_a11y':
        return picker_you_a11y;
      case 'manage_family':
        return manage_family;
      case 'picker_note':
        return picker_note;
      case 'acc_sub':
        return acc_sub;
      case 'acc_signed_in':
        return acc_signed_in;
      case 'acc_family_t':
        return acc_family_t;
      case 'acc_family_b':
        return acc_family_b;
      case 'title':
        return title;
      case 'add_member':
        return add_member;
      case 'intro':
        return intro;
      case 'empty_t':
        return empty_t;
      case 'empty_b':
        return empty_b;
      case 'stays_local':
        return stays_local;
      case 'stays_local_backup':
        return stays_local_backup;
      case 'manual_t':
        return manual_t;
      case 'manual_b':
        return manual_b;
      case 'group_family':
        return group_family;
      case 'group_neighbours':
        return group_neighbours;
      case 'new_group':
        return new_group;
      case 'new_group_ph':
        return new_group_ph;
      case 'rel_son':
        return rel_son;
      case 'rel_daughter':
        return rel_daughter;
      case 'rel_child':
        return rel_child;
      case 'rel_mother':
        return rel_mother;
      case 'rel_father':
        return rel_father;
      case 'rel_parent':
        return rel_parent;
      case 'rel_brother':
        return rel_brother;
      case 'rel_sister':
        return rel_sister;
      case 'rel_sibling':
        return rel_sibling;
      case 'rel_spouse':
        return rel_spouse;
      case 'rel_wife':
        return rel_wife;
      case 'rel_husband':
        return rel_husband;
      case 'rel_partner':
        return rel_partner;
      case 'rel_grandparent':
        return rel_grandparent;
      case 'rel_relative':
        return rel_relative;
      case 'rel_friend':
        return rel_friend;
      case 'rel_neighbour':
        return rel_neighbour;
      case 'rel_guardian':
        return rel_guardian;
      case 'rel_caregiver':
        return rel_caregiver;
      case 'rel_other':
        return rel_other;
      case 'pick_son':
        return pick_son;
      case 'pick_daughter':
        return pick_daughter;
      case 'pick_mother':
        return pick_mother;
      case 'pick_father':
        return pick_father;
      case 'pick_sister':
        return pick_sister;
      case 'pick_brother':
        return pick_brother;
      case 'pick_spouse':
        return pick_spouse;
      case 'pick_neighbour':
        return pick_neighbour;
      case 'pick_friend':
        return pick_friend;
      case 'pick_other':
        return pick_other;
      case 'age_years':
        return age_years;
      case 'age_months':
        return age_months;
      case 'age_and':
        return age_and;
      case 'born':
        return born;
      case 'tile_card':
        return tile_card;
      case 'no_allergies':
        return no_allergies;
      case 'allergies_n':
        return allergies_n;
      case 'tile_meds':
        return tile_meds;
      case 'no_meds':
        return no_meds;
      case 'meds_n':
        return meds_n;
      case 'tile_records':
        return tile_records;
      case 'no_records':
        return no_records;
      case 'records_n':
        return records_n;
      case 'tile_medical':
        return tile_medical;
      case 'no_blood':
        return no_blood;
      case 'conditions_n':
        return conditions_n;
      case 'tile_trends':
        return tile_trends;
      case 'trends_n':
        return trends_n;
      case 'trends_none':
        return trends_none;
      case 'tile_preg_off':
        return tile_preg_off;
      case 'medical_intro':
        return medical_intro;
      case 'medical_conditions':
        return medical_conditions;
      case 'medical_allergies_none':
        return medical_allergies_none;
      case 'medical_conditions_none':
        return medical_conditions_none;
      case 'medical_allergy_ph':
        return medical_allergy_ph;
      case 'medical_condition_ph':
        return medical_condition_ph;
      case 'medical_add':
        return medical_add;
      case 'medical_remove':
        return medical_remove;
      case 'medical_row_sub':
        return medical_row_sub;
      case 'medical_locked':
        return medical_locked;
      case 'trends_empty_t':
        return trends_empty_t;
      case 'trends_empty_b':
        return trends_empty_b;
      case 'trends_nothing':
        return trends_nothing;
      case 'member_menu':
        return member_menu;
      case 'edit_details':
        return edit_details;
      case 'edit_medical':
        return edit_medical;
      case 'close_profile':
        return close_profile;
      case 'close_confirm_t':
        return close_confirm_t;
      case 'close_confirm_b':
        return close_confirm_b;
      case 'closed_toast':
        return closed_toast;
      case 'close_member':
        return close_member;
      case 'edit_title':
        return edit_title;
      case 'save_changes':
        return save_changes;
      case 'step_basic':
        return step_basic;
      case 'step_1_of_2':
        return step_1_of_2;
      case 'step_2_of_2':
        return step_2_of_2;
      case 'f_relation':
        return f_relation;
      case 'f_name':
        return f_name;
      case 'f_name_ph':
        return f_name_ph;
      case 'f_a11y_need_name':
        return f_a11y_need_name;
      case 'f_a11y_name_long':
        return f_a11y_name_long;
      case 'f_a11y_need_relation':
        return f_a11y_need_relation;
      case 'f_a11y_need_dob':
        return f_a11y_need_dob;
      case 'f_a11y_dob_future':
        return f_a11y_dob_future;
      case 'f_a11y_need_sex':
        return f_a11y_need_sex;
      case 'f_group':
        return f_group;
      case 'f_dob':
        return f_dob;
      case 'f_dob_ph':
        return f_dob_ph;
      case 'consent_next':
        return consent_next;
      case 'f_sex':
        return f_sex;
      case 'sex_female':
        return sex_female;
      case 'sex_male':
        return sex_male;
      case 'f_blood':
        return f_blood;
      case 'optional':
        return optional;
      case 'blood_unsure':
        return blood_unsure;
      case 'next':
        return next;
      case 'save':
        return save;
      case 'consent_title':
        return consent_title;
      case 'consent_body_f':
        return consent_body_f;
      case 'consent_body_m':
        return consent_body_m;
      case 'consent_stays':
        return consent_stays;
      case 'consent_stays_backup':
        return consent_stays_backup;
      case 'consent_close':
        return consent_close;
      case 'consent_check_f':
        return consent_check_f;
      case 'consent_check_m':
        return consent_check_m;
      case 'consent_hint':
        return consent_hint;
      case 'add_cta':
        return add_cta;
      case 'save_failed':
        return save_failed;
      case 'card_brand':
        return card_brand;
      case 'card_allergies':
        return card_allergies;
      case 'card_conditions':
        return card_conditions;
      case 'card_none':
        return card_none;
      case 'card_contacts':
        return card_contacts;
      case 'card_no_contacts':
        return card_no_contacts;
      case 'card_note':
        return card_note;
      case 'own_card_note':
        return own_card_note;
      case 'add_contact':
        return add_contact;
      case 'contact_name':
        return contact_name;
      case 'contact_phone':
        return contact_phone;
      case 'contact_add':
        return contact_add;
      case 'a11y_call':
        return a11y_call;
      case 'contact_remove':
        return contact_remove;
      case 'a11y_remove_contact':
        return a11y_remove_contact;
      case 'contact_remove_t':
        return contact_remove_t;
      case 'contact_remove_b':
        return contact_remove_b;
      case 'scan_t':
        return scan_t;
      case 'scan_b':
        return scan_b;
      case 'link_section':
        return link_section;
      case 'link_requests':
        return link_requests;
      case 'link_asks':
        return link_asks;
      case 'link_waiting':
        return link_waiting;
      case 'link_read_only':
        return link_read_only;
      case 'link_someone':
        return link_someone;
      case 'link_sent':
        return link_sent;
      case 'link_not_found':
        return link_not_found;
      case 'link_exists':
        return link_exists;
      case 'link_failed':
        return link_failed;
      case 'link_offline':
        return link_offline;
      case 'link_action_failed':
        return link_action_failed;
      case 'link_linked_toast':
        return link_linked_toast;
      case 'link_card_section':
        return link_card_section;
      case 'link_card_updated':
        return link_card_updated;
      case 'link_card_not_shared':
        return link_card_not_shared;
      case 'link_card_not_shared_b':
        return link_card_not_shared_b;
      case 'link_card_stale':
        return link_card_stale;
      case 'link_share_t':
        return link_share_t;
      case 'link_share_b':
        return link_share_b;
      case 'link_share_failed':
        return link_share_failed;
      case 'link_unlink':
        return link_unlink;
      case 'link_unlink_t':
        return link_unlink_t;
      case 'link_unlink_b':
        return link_unlink_b;
      case 'link_unlinked_toast':
        return link_unlinked_toast;
      case 'link_dot_a11y':
        return link_dot_a11y;
      default:
        return super[key];
    }
  }
}

class AttributionStrings_ar extends AttributionStrings {
  final Strings_ar _parent;
  const AttributionStrings_ar(this._parent) : super(_parent);
  String chip_a11y(String who) => "سجل التعديلات: $who";
  String by(String name) => "بواسطة $name";
  String edited_by(String name) => "عدّله $name";
  String get someone => "شخص آخر";
  String get you => "أنت";
  String get history_title => "سجل التعديلات";
  String get history_sub => "من أضاف هذا الإدخال أو عدّله، ومتى.";
  String added_this(String name) => "أضافه $name";
  String edited_this(String name) => "عدّله $name";
  String shared_this(String name) => "شاركه $name";
  String you_added(Gender gender) => "أضفت${_select(gender, {'female': 'ِ', 'other': 'َ'})}ه أنت";
  String you_edited(Gender gender) => "عدّلت${_select(gender, {'female': 'ِ', 'other': 'َ'})}ه أنت";
  String get role_family => "من العائلة";
  String get role_doctor => "طبيب";
  String get role_clinic => "عيادة";
  String get locked => "يحتفظ بلسم بهذا السجل ولا يمكن تعديله.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'chip_a11y':
        return chip_a11y;
      case 'by':
        return by;
      case 'edited_by':
        return edited_by;
      case 'someone':
        return someone;
      case 'you':
        return you;
      case 'history_title':
        return history_title;
      case 'history_sub':
        return history_sub;
      case 'added_this':
        return added_this;
      case 'edited_this':
        return edited_this;
      case 'shared_this':
        return shared_this;
      case 'you_added':
        return you_added;
      case 'you_edited':
        return you_edited;
      case 'role_family':
        return role_family;
      case 'role_doctor':
        return role_doctor;
      case 'role_clinic':
        return role_clinic;
      case 'locked':
        return locked;
      default:
        return super[key];
    }
  }
}

class MaintenanceStrings_ar extends MaintenanceStrings {
  final Strings_ar _parent;
  const MaintenanceStrings_ar(this._parent) : super(_parent);
  String get eyebrow => "صيانة";
  String get strip_title => "صيانة · وضع العرض فقط";
  String get strip_details => "التفاصيل";
  String get ro_title => "بلسم في وضع الصيانة";
  String get ro_body => "نعمل على تحسين بلسم. ما زال بإمكانك عرض كل ما على هاتفك.";
  String get block_title => "بلسم متوقف مؤقتًا للصيانة";
  String get block_body => "نجري أعمالًا عاجلة للحفاظ على أمان بياناتك الصحية. سيعود التطبيق قريبًا.";
  String get pre_body =>
      "تسجيل الدخول وإنشاء الحسابات متوقفان مؤقتًا. يمكنك الآن استخدام بلسم على هذا الجهاز فقط، وربط حسابك لاحقًا.";
  String get paused_title => "الإضافة والتعديل متوقفان مؤقتًا";
  String paused_body(Gender gender) => "بلسم في وضع الصيانة. حاول${_select(gender, {
            'female': 'ي',
            'other': ''
          })} مرة أخرى بعد انتهائها. لم يُفقد أي شيء.";
  String get still_available => "ما زال متاحًا";
  String get paused_for_now => "متوقف مؤقتًا";
  String get ok_view => "عرض سجلاتك وأدويتك ونتائجك";
  String get ok_card => "بطاقة الطوارئ ورمز QR";
  String get ok_doses => "مواعيد أدويتك وجرعاتها على هاتفك";
  String get paused_log => "إضافة القياسات والسجلات والأدوية";
  String get paused_sync => "المزامنة والمشاركة مع الأطباء";
  String get paused_signin => "تسجيل الدخول وإنشاء حسابات جديدة";
  String get got_it => "حسنًا";
  String get open_card => "فتح بطاقة الطوارئ";
  String get device_only => "استخدمه على هذا الجهاز فقط";
  String call_emergency(String number, Gender gender) =>
      "اتصل${_select(gender, {'female': 'ي', 'other': ''})} بالطوارئ $number";
  String check_again(Gender gender) => "تحقّق${_select(gender, {'female': 'ي', 'other': ''})} مرة أخرى";
  String get checking => "جارٍ التحقق…";
  String until(String time) => "حتى $time تقريبًا";
  String until_tomorrow(String time) => "حتى $time غدًا تقريبًا";
  String get end_unknown => "سنعلن موعد العودة قريبًا";
  String get sheet_eyebrow => "وضع العرض فقط";
  String get close => "إغلاق";
  String left_hm(int h, int m) => "يعود خلال $h س و$m د تقريبًا";
  String left_h(int h) => "يعود خلال $h س تقريبًا";
  String left_m(int m) =>
      "يعود خلال ${_plural(m, one: 'دقيقة', two: 'دقيقتين', few: '$m دقائق', many: '$m دقيقة', other: '$m دقيقة')} تقريبًا";
  String get left_unknown => "المدة غير معلنة بعد";
  String get progress_label => "تقدّم الصيانة";
  String strip_a11y(String countdown) => "تفاصيل الصيانة. $countdown";
  String get message_title => "رسالة من فريق بلسم";
  String get data_safe => "بياناتك على هذا الهاتف آمنة ولن يُحذف منها شيء.";
  String get fab_paused => "الإضافة متوقفة أثناء الصيانة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'eyebrow':
        return eyebrow;
      case 'strip_title':
        return strip_title;
      case 'strip_details':
        return strip_details;
      case 'ro_title':
        return ro_title;
      case 'ro_body':
        return ro_body;
      case 'block_title':
        return block_title;
      case 'block_body':
        return block_body;
      case 'pre_body':
        return pre_body;
      case 'paused_title':
        return paused_title;
      case 'paused_body':
        return paused_body;
      case 'still_available':
        return still_available;
      case 'paused_for_now':
        return paused_for_now;
      case 'ok_view':
        return ok_view;
      case 'ok_card':
        return ok_card;
      case 'ok_doses':
        return ok_doses;
      case 'paused_log':
        return paused_log;
      case 'paused_sync':
        return paused_sync;
      case 'paused_signin':
        return paused_signin;
      case 'got_it':
        return got_it;
      case 'open_card':
        return open_card;
      case 'device_only':
        return device_only;
      case 'call_emergency':
        return call_emergency;
      case 'check_again':
        return check_again;
      case 'checking':
        return checking;
      case 'until':
        return until;
      case 'until_tomorrow':
        return until_tomorrow;
      case 'end_unknown':
        return end_unknown;
      case 'sheet_eyebrow':
        return sheet_eyebrow;
      case 'close':
        return close;
      case 'left_hm':
        return left_hm;
      case 'left_h':
        return left_h;
      case 'left_m':
        return left_m;
      case 'left_unknown':
        return left_unknown;
      case 'progress_label':
        return progress_label;
      case 'strip_a11y':
        return strip_a11y;
      case 'message_title':
        return message_title;
      case 'data_safe':
        return data_safe;
      case 'fab_paused':
        return fab_paused;
      default:
        return super[key];
    }
  }
}

class OwnSyncStrings_ar extends OwnSyncStrings {
  final Strings_ar _parent;
  const OwnSyncStrings_ar(this._parent) : super(_parent);
  String get sync_what => "ما يُنسخ ويُزامَن";
  String get row_title => "الملفات والبيانات للنسخ والمزامنة";
  String row_own(int n) =>
      "${_plural(n, one: 'ملف واحد بمكان مزامنة خاص', two: 'ملفان بمكان مزامنة خاص', few: '$n ملفات بمكان مزامنة خاص', many: '$n ملفًا بمكان مزامنة خاص', other: '$n ملف بمكان مزامنة خاص')}";
  String get row_meta => "النسخة تضم كل الملفات دائمًا. اختيار مكان المزامنة لكل نوع يكون للجميع أو لملفات بعينها.";
  String get intro =>
      "نسختك الاحتياطية تضم دائمًا كل الملفات وكل بياناتها. ويمكن أن يُزامَن كل نوع أيضًا، للجميع أو لملفات بعينها.";
  String get intro_no_backup => "النسخ الاحتياطي متوقف. ويمكن أن يُزامَن كل نوع، للجميع أو لملفات بعينها.";
  String get sync_all => "مزامنة الكل";
  String get rec_both => "منسوخ ومُزامَن";
  String get rec_backed => "محفوظ احتياطيًا";
  String get rec_synced => "مُزامَن";
  String get pk_select => "تحديد";
  String get pk_all => "تحديد الكل";
  String get pk_none => "إلغاء تحديد الكل";
  String pk_count(int n, int m) => "اخترت $n من $m";
  String pk_first(Gender gender) => "اختر${_select(gender, {'female': 'ي', 'other': ''})} نوعًا أو أكثر";
  String pk_change(int n) =>
      "تغيير مكان ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}";
  String get pk_back => "رجوع";
  String pk_kinds(int n) =>
      "${_plural(n, one: 'نوع واحد', two: 'نوعان', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}";
  String get pk_records => "كل السجلات";
  String get pk_records_what => "التحاليل والأشعة والأدوية وبقية السجلات معًا";
  String pk_stop(int n) =>
      "نوقف مزامنة ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}. تبقى على هذا الجهاز.";
  String pk_only(int n, String clouds) =>
      "كل ما اخترته (${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}) يُزامَن مع $clouds فقط.";
  String pk_move(int n, String from, String to) =>
      "ننقل ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')} من $from إلى $to.";
  String pk_sync(int n, String clouds) =>
      "نُزامن ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')} مع $clouds.";
  String pk_move_btn(int n) =>
      "نقل ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}";
  String pk_stopped(int n) =>
      "توقفت مزامنة ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')}";
  String pk_moved(int n, String to) =>
      "تم نقل ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')} إلى $to";
  String pk_syncing(int n, String clouds) =>
      "تتم مزامنة ${_plural(n, one: 'نوع واحد', two: 'نوعين', few: '$n أنواع', many: '$n نوعًا', other: '$n نوع')} مع $clouds";
  String gl_ok(String when) => "محدَّثة · $when";
  String get gl_running => "جارٍ النسخ…";
  String gl_running_n(int percent) => "جارٍ النسخ… $percent%";
  String get gl_off => "على هذا الجهاز فقط";
  String get gl_off_synced => "بلا نسخة احتياطية";
  String get gl_turn_on => "تشغيل";
  String get gl_never => "لا نسخة بعد";
  String gl_stale(int n) =>
      "لا نسخة منذ ${_plural(n, one: 'يوم واحد', two: 'يومين', few: '$n أيام', many: '$n يومًا', other: '$n يوم')}";
  String get gl_offline => "بانتظار الإنترنت";
  String get gl_wifi => "بانتظار Wi-Fi";
  String get gl_paused => "النسخ متوقف مؤقتًا";
  String get gl_full => "السحابة ممتلئة";
  String get gl_signed_out => "خرجت من حساب السحابة";
  String get gl_password => "كلمة المرور مطلوبة";
  String get gl_low => "مساحة الجهاز قليلة";
  String get gl_attention => "النسخ يحتاج انتباهك";
  String get for_whom => "لمن";
  String get all_profiles => "كل الملفات";
  String get you => "أنت";
  String get own_choice => "خاص";
  String get own_choice_a11y => "اختيار خاص";
  String get mixed => "مختلف";
  String get help_all => "كل ملف بلا اختيار خاص يتبع هذا. لتغيير ملف أو أكثر وحده، يكفي تحديده.";
  String help_some(String names, Gender gender) => "ما ${_select(gender, {
            'female': 'تغيّرينه',
            'other': 'تغيّره'
          })} هنا يخص $names فقط. الباقي يتبع «كل الملفات». ${_select(gender, {
            'female': 'اختاري',
            'other': 'اختر'
          })} أكثر من ملف لتغييرهم معًا.";
  String not_same(String names) => "ليس نفسه لـ $names";
  String and(String first, String last) => "$first و$last";
  String get comma => "، ";
  String get new_title => "أضف الملفات الجديدة تلقائيًا";
  String get new_on => "الملفات التي تُضاف لاحقًا تتبع «كل الملفات». ويلزم أن يوافق البالغ أولًا";
  String get new_off => "الملفات التي تُضاف لاحقًا تدخل النسخة، ولا تُزامَن إلا باختيارك";
  String get new_off_no_backup => "الملفات التي تُضاف لاحقًا تبقى على هذا الجهاز إلى أن يتغيّر اختيارك";
  String get done => "تم";
  String sum_both(String cloud) => "الجهاز · نسخة ومزامنة في $cloud";
  String sum_apart(String backup, String sync) => "الجهاز · نسخة في $backup · مزامنة مع $sync";
  String clouds(int n) =>
      "${_plural(n, one: 'سحابة واحدة', two: 'سحابتين', few: '$n سحابات', many: '$n سحابة', other: '$n سحابة')}";
  String get st_not_yet => "لم تتم المزامنة بعد";
  String get st_not_stored => "تمت المزامنة، لكن تعذّر حفظ بعضها هنا";
  String get st_phone_full => "مساحة هذا الهاتف ممتلئة. يلزم توفير مساحة لإكمال المزامنة";
  String get st_syncing => "جارٍ المزامنة…";
  String st_syncing_n(int n, int m) => "جارٍ المزامنة… ($n من $m)";
  String st_synced(String when) => "تمت المزامنة $when";
  String get st_synced_plain => "تمت المزامنة";
  String get st_files => "تمت المزامنة. ما زالت الملفات تُرفع";
  String get st_files_away => "تمت المزامنة. بعض الملفات لم يصل إلى هذا الهاتف بعد";
  String get st_offline => "في انتظار الإنترنت";
  String get st_wifi => "في انتظار الواي فاي";
  String st_signed_out(String cloud) => "تم تسجيل الخروج من $cloud. المزامنة متوقفة";
  String st_other_account(String cloud) => "الهاتف على حساب $cloud آخر. المزامنة متوقفة";
  String st_not_found(String cloud) => "النسخة المتزامنة ليست في $cloud هذا";
  String st_not_answering(String cloud) => "لا يستجيب $cloud. المزامنة متوقفة";
  String st_full(String cloud) => "مساحة $cloud ممتلئة. المزامنة متوقفة";
  String get st_failed => "تعذّرت المزامنة. ستُعاد المحاولة";
  String get st_password => "المزامنة تحتاج كلمة المرور";
  String get st_too_old => "المزامنة تحتاج تحديث بلسم";
  String get st_paused => "متوقفة مؤقتًا. راجع العناصر المحذوفة";
  String get st_account => "متوقفة مؤقتًا. راجع اختياراتك";
  String get st_agreement => "في انتظار الموافقة";
  String st_once(String names, int n) => "تبدأ المزامنة بعد موافقة $names";
  String st_once_n(int n) =>
      "${_plural(n, one: 'تبدأ المزامنة بعد موافقة بالغ واحد', two: 'تبدأ المزامنة بعد موافقة بالغين اثنين', few: 'تبدأ المزامنة بعد موافقة $n بالغين', many: 'تبدأ المزامنة بعد موافقة $n بالغًا', other: 'تبدأ المزامنة بعد موافقة $n بالغ')}";
  String st_waits(String names) => "في انتظار موافقة $names";
  String st_waits_n(int n) =>
      "${_plural(n, one: 'في انتظار موافقة بالغ واحد', two: 'في انتظار موافقة بالغين اثنين', few: 'في انتظار موافقة $n بالغين', many: 'في انتظار موافقة $n بالغًا', other: 'في انتظار موافقة $n بالغ')}";
  String st_only(String names, String state) => "$names فقط: $state";
  String st_only_n(int n, String state) =>
      "${_plural(n, one: 'ملف واحد فقط', two: 'ملفان فقط', few: '$n ملفات فقط', many: '$n ملفًا فقط', other: '$n ملف فقط')}: $state";
  String st_removing(String cloud) => "في انتظار الإزالة من $cloud";
  String get st_elsewhere => "أُوقفت من هاتفك الآخر";
  String get st_gone => "النسخة المتزامنة لم تعد موجودة";
  String st_last(String when) => "آخر مزامنة $when";
  String get ago_now => "الآن";
  String ago_min(int n) => "قبل $n د";
  String ago_hours(int n) =>
      "${_plural(n, one: 'قبل ساعة', two: 'قبل ساعتين', few: 'قبل $n ساعات', many: 'قبل $n ساعة', other: 'قبل $n ساعة')}";
  String ago_days(int n) =>
      "${_plural(n, one: 'قبل يوم', two: 'قبل يومين', few: 'قبل $n أيام', many: 'قبل $n يومًا', other: 'قبل $n يوم')}";
  String get kind_nothing => "لا شيء للمزامنة بعد";
  String kind_where_help(String kind) => "مكان حفظ «$kind» يُختار لها كلها معًا، من «التخزين والسحابة».";
  String kind_files(String size) => "الملفات المتزامنة من هذا الهاتف: $size";
  String get photo_elsewhere => "لهذه المتابعة صورة لم تصل إلى هذا الهاتف بعد.";
  String get file_uploading => "ما زال الملف يُرفع. يصل إلى هواتفك الأخرى بعد وصوله إلى سحابتك.";
  String get file_away => "لم يصل هذا الملف إلى هذا الهاتف بعد. يصل عند المزامنة.";
  String get file_damaged => "وصل هذا الملف تالفًا. ستتكرر المحاولة.";
  String file_large(int mb) =>
      "الملف أكبر من حد المزامنة ($mb ميجابايت). يبقى على هذا الهاتف، وفي نسختك الاحتياطية إن كان النسخ يعمل.";
  String file_large_there(int mb) => "الملف أكبر من حد المزامنة ($mb ميجابايت). يبقى على الهاتف الذي أُضيف منه.";
  String get file_rest => "أُغلق بلسم أثناء تجهيز هذا الملف. تتكرر المحاولة غدًا. الملف محفوظ على هذا الهاتف.";
  String get file_rest_there => "أُغلق بلسم أثناء حفظ هذا الملف هنا. تتكرر المحاولة غدًا.";
  String get file_not_here => "هذا الملف ليس على هذا الهاتف.";
  String get file_nowhere => "هذا الملف ليس على هذا الهاتف، ولا في سحابتك. ربما ما زال على الهاتف الذي أُضيف منه.";
  String file_away_n(int n, String which, int total) =>
      "${_plural(n, one: 'الملف', two: 'الملفان', few: 'الملفات', many: 'الملفات', other: 'الملفات')} $which من $total: لا تتوفر على هذا الهاتف بعد. تصل عند المزامنة.";
  String file_which(int n, String which, int total, String words) =>
      "${_plural(n, one: 'الملف', two: 'الملفان', few: 'الملفات', many: 'الملفات', other: 'الملفات')} $which من $total: $words";
  String get photo_replace => "لهذه المتابعة صورة لم تصل إلى هذا الهاتف بعد. أي صورة تُضاف هنا تحل محلها.";
  String get ed_back => "كل البيانات";
  String get ed_same => "مثل كل الملفات";
  String get ed_own => "اختيار خاص";
  String get ed_mixed => "مختلف بينهم";
  String get ed_device => "نسخة دائمة، تعمل دون إنترنت";
  String get ed_not_connected => "غير مربوط";
  String get ed_connect => "ربط";
  String ed_connect_a11y(String cloud) => "ربط $cloud";
  String get ed_backup_here => "نسختك الاحتياطية هنا · ويمكن المزامنة هنا أيضًا";
  String get ed_syncing => "تتم المزامنة";
  String get ed_will => "ستتم المزامنة";
  String get ed_will_go => "ستُحذف النسخة";
  String get ed_will_go_sync => "ستُحذف نسخة المزامنة";
  String get ks_backup => "نسخة احتياطية";
  String get ks_no_backup => "دون نسخة احتياطية";
  String get ks_none => "غير منسوخ أو مُزامَن";
  String ed_moving(String cloud) => "تُحذف بعد وصول الكل إلى $cloud";
  String get ed_connected => "مربوط";
  String get ed_some_people => "تتم المزامنة لبعض هذه الملفات";
  String get ed_some_kinds => "بعض هذه الأنواع هنا";
  String get ed_iphone => "على آيفون فقط";
  String get ed_soon => "قريبًا";
  String get ed_gone => "تُحذف عند الحفظ";
  String get ed_gone_sync => "تُحذف نسخة المزامنة عند الحفظ";
  String get ed_phones_first => "تلزم مزامنة هواتفك أولًا";
  String ed_failed(String kind) => "لم يكتمل: $kind";
  String ed_who(String names) => "لـ $names";
  String get group_home => "للحساب كله";
  String get home_has => "ملفات العائلة، البيانات الأساسية، الملف الطبي، الإعدادات";
  String get home_copied => "نسخ مع السجلات";
  String get home_locked => "للحساب كله · غيّرها من «كل الملفات»";
  String get home_in => "ما فيها";
  String get home_family => "ملفات العائلة";
  String get home_basic => "البيانات الأساسية";
  String get home_settings => "إعدادات التطبيق";
  String home_move(String from, String to) =>
      "ننقل ملفات العائلة والبيانات الأساسية والملف الطبي والإعدادات من $from إلى $to، ونحذفها من القديمة بعد الانتهاء.";
  String home_move_btn(String to) => "انقل الكل إلى $to";
  String home_copy_in(String clouds) => "نسخة من البيانات الأساسية في $clouds مع سجلاتك";
  String get home_note =>
      "سحابة واحدة للحساب كله، فلا تختلف نسختان أبدًا. تذهب نسخة من البيانات الأساسية مع السجلات أينما زُومنت، حتى تعرف السجلات صاحبها.";
  String get home_no_android => "لن يصل هذا إلى أجهزة أندرويد. إن كنت تستخدم النوعين، فالأنسب Google Drive.";
  String get home_not_here => "هذا للسجلات فقط. السحابة الرئيسية لا تتغير من هنا.";
  String ed_backup_note(String cloud) => "النسخة الاحتياطية في $cloud منفصلة وتشمل هذا دائمًا.";
  String get group_rest => "السجلات والمتابعة";
  String get ed_differ => "اختياراتهم مختلفة. تحديد سحابة يجعلها واحدة فيها.";
  String get ed_save => "حفظ ومزامنة";
  String get ed_sync_now => "مزامنة الآن";
  String get ed_device_only => "الإبقاء على الجهاز فقط";
  String get ed_syncing_btn => "جارٍ المزامنة…";
  String ed_pick(Gender gender) => "${_select(gender, {'female': 'اختاري', 'other': 'اختر'})} سحابة أولًا";
  String get ed_same_btn => "استخدم نفس اختيار كل الملفات";
  String get ed_encrypted => "تُشفَّر بياناتك على هذا الهاتف قبل رفعها. ومكانها من اختيارك.";
  String get ed_saved => "تم الحفظ";
  String get ed_leave_title => "هل تريد حفظ التغيير؟";
  String get ed_leave_body => "تغيّر مكان المزامنة ولم يُحفظ بعد.";
  String get ed_leave_drop => "عدم الحفظ";
  String get pr_looking => "تجهيز بياناتك";
  String get pr_reading => "قراءة النسخة المتزامنة";
  String get pr_adding => "الإضافة إلى هذا الجهاز";
  String get pr_sending => "الإرسال";
  String get pr_files_up => "إرسال الملفات";
  String get pr_files_down => "استلام الملفات";
  String pr_count(int n, int m) => "$n من $m";
  String on_title(String cloud) => "المزامنة مع $cloud";
  String on_looking(String cloud) => "جارٍ فحص $cloud…";
  String get on_p1_t => "نفس البيانات على هواتفك";
  String on_p1_b(String cloud) => "ما يقع عليه اختيارك يبقى نفسه على كل هاتف يستخدم $cloud الخاص بك.";
  String get on_p2_t => "لا يفتحها أحد غيرك";
  String get on_p2_b => "تُشفَّر على هذا الهاتف أولًا. لا يستطيع جوجل ولا بلسم قراءتها.";
  String get on_p2_b_icloud => "تُشفَّر على هذا الهاتف أولًا. لا تستطيع Apple ولا بلسم قراءتها.";
  String get on_p3_t => "لا شيء يُزامَن قبل اختيارك";
  String get on_p3_b =>
      "بعد ذلك يأتي اختيار أنواع البيانات والملفات. ومن وقتها، ما يُحذف هنا يُحذف من هواتفك الأخرى أيضًا.";
  String on_agree(Gender gender) => "أوافق على حفظ البيانات التي أختارها، مشفّرة، في سحابتي الخاصة";
  String on_agree_first(Gender gender) => "${_select(gender, {'female': 'وافقي', 'other': 'وافق'})} أولًا";
  String get on_mobile => "استخدام بيانات الهاتف أيضًا";
  String get on_mobile_sub => "عند الإيقاف: الواي فاي فقط. وللنسخ أيضًا";
  String get mobile_body =>
      "أنت غير متصل بالواي فاي. المزامنة الآن تستخدم بيانات الهاتف، وقد تُحتسب رسوم. السماح الدائم يشمل النسخ الاحتياطي أيضًا.";
  String get on_pw_have => "كلمة المرور";
  String get on_pw_have_b => "هي كلمة مرور نسختك الاحتياطية، وتفتح البيانات المتزامنة على هواتفك الأخرى.";
  String get on_pw_first => "أدخل كلمة المرور أولًا";
  String get on_pw_new =>
      "الخطوة التالية هي اختيار كلمة مرور. تفتح بياناتك المتزامنة على هواتفك الأخرى، ونسختك الاحتياطية.";
  String get on_pw_icloud =>
      "التالي: كلمة مرور تفتح بياناتك على هواتفك الأخرى. بدونها، يحتاج أي آيفون آخر إلى سلسلة مفاتيح آي كلاود على الجهازين، ولا يستطيع بلسم التأكد منها، أو إلى رمز من هذا الهاتف.";
  String get on_pw_all => "كلمة المرور هذه ستفتح أيضًا ما تتم مزامنته الآن مع سحابتك الأخرى.";
  String get on_pw_new_body => "تفتح بياناتك المتزامنة على هواتفك الأخرى، ونسختك الاحتياطية أيضًا.";
  String get on_btn => "تشغيل المزامنة";
  String get on_no_password => "تشغيل بدون كلمة مرور";
  String get on_wait => "أبقِ هذه الشاشة مفتوحة حتى ينتهي ذلك.";
  String get on_others => "حساب بلسم آخر يستخدم المزامنة هنا أيضًا. ويبقى منفصلًا.";
  String get on_rejoin => "كانت المزامنة تعمل هنا من قبل. ما تغيّر أو حُذف منذ ذلك الوقت سيُرسل إلى هواتفك الأخرى.";
  String get jo_title => "المزامنة تعمل هنا بالفعل";
  String get jo_title_maybe => "وُجدت بيانات متزامنة";
  String jo_mine(String cloud, String when) => "في $cloud الخاص بك بيانات بلسم متزامنة، بدأت $when.";
  String jo_maybe(String cloud, String when) => "في $cloud هذا بيانات بلسم متزامنة، بدأت $when. هل هي لك؟";
  String get jo_no => "لا، أريد مزامنة جديدة";
  String get jo_own => "بدء نسخة جديدة";
  String get jo_pw => "المطلوب كلمة المرور التي اخترتها عند تشغيل المزامنة أو النسخ الاحتياطي على هاتفك الآخر.";
  String get jo_pw_wrong => "كلمة المرور غير صحيحة. يمكنك المحاولة مرة أخرى.";
  String get jo_pw_lost =>
      "إن نسيتها: يمكن مسح رمز، أو اختيار كلمة مرور جديدة من الهاتف الذي ما زال يزامن: «التخزين والسحابة» ثم السحابة.";
  String get jo_no_password =>
      "هذه البيانات بلا كلمة مرور. تُفتح وحدها إذا كانت سلسلة مفاتيح آي كلاود تعمل على الجهازين، وقد يأخذ ذلك بضع دقائق. ويمكن أيضًا مسح رمز من الآيفون الآخر.";
  String get jo_no_password_code => "هذه البيانات بلا كلمة مرور. لفتحها يلزم مسح رمز من الآيفون الآخر.";
  String get jo_open => "فتح";
  String get jo_what => "ما سيحدث";
  String jo_in(int n, String kind) =>
      "$kind: ${_plural(n, one: 'عنصر واحد يصل إلى هذا الهاتف', two: 'عنصران يصلان إلى هذا الهاتف', few: '$n عناصر تصل إلى هذا الهاتف', many: '$n عنصرًا يصل إلى هذا الهاتف', other: '$n عنصر يصل إلى هذا الهاتف')}";
  String jo_out(int n, String kind) =>
      "$kind: ${_plural(n, one: 'عنصر واحد يذهب إلى هواتفك الأخرى', two: 'عنصران يذهبان إلى هواتفك الأخرى', few: '$n عناصر تذهب إلى هواتفك الأخرى', many: '$n عنصرًا يذهب إلى هواتفك الأخرى', other: '$n عنصر يذهب إلى هواتفك الأخرى')}";
  String get jo_same => "كل شيء متطابق بالفعل هنا وهناك.";
  String get jo_unread => "تعذّرت قراءة اختيارات هاتفك الآخر. ربما ما زال يُرسل. يمكنك المحاولة بعد قليل.";
  String get jo_btn => "انضمام";
  String get jo_unfinished =>
      "بدأ هاتفك الآخر تشغيل المزامنة هنا ولم يُكمله. يلزم إكماله هناك أولًا ثم المحاولة هنا. ويمكن أيضًا تشغيل المزامنة من هذا الهاتف.";
  String get jo_too_new => "على هاتفك الآخر إصدار أحدث من بلسم. يلزم تحديث بلسم هنا أولًا.";
  String er_denied(String cloud) => "يحتاج بلسم إلى مجلده المخفي في $cloud الخاص بك. لم يتغيّر شيء.";
  String get er_offline => "لا يوجد إنترنت. لم يتغيّر شيء.";
  String er_signed_out(String cloud) => "تم تسجيل الخروج من $cloud. يلزم الربط مرة أخرى.";
  String get er_icloud_out =>
      "هذا الآيفون غير متصل بحساب آي كلاود، أو آي كلاود متوقف لبلسم. تلزم مراجعة الإعدادات ثم المحاولة مرة أخرى.";
  String get er_icloud_silent =>
      "لا يستجيب آي كلاود. ربما يطلب الآيفون كلمة مرور حساب Apple. يلزم فتح الإعدادات وتسجيل الدخول إن طُلب ذلك، ثم المحاولة مرة أخرى.";
  String er_other_account(String cloud) => "الهاتف على حساب $cloud آخر. لم يتغيّر شيء.";
  String er_full(String cloud) => "مساحة $cloud ممتلئة. يلزم توفير مساحة ثم المحاولة مرة أخرى.";
  String er_failed(String cloud) => "لم يستجب $cloud. يمكنك المحاولة بعد قليل.";
  String get er_failed_plain => "لم ينجح ذلك. يمكنك المحاولة بعد قليل.";
  String get er_busy => "هناك استعادة تعمل الآن. يمكنك المحاولة بعد انتهائها.";
  String get er_retry => "محاولة أخرى";
  String ad_title(String name) => "هل وافق صاحب ملف $name؟";
  String ad_body(String name) =>
      "ملف $name لشخص بالغ. المزامنة ترسل بياناته، مشفّرة، إلى سحابتك الخاصة وهواتفك الأخرى. يلزم سؤاله أولًا. يسألك بلسم هذا مرة واحدة.";
  String get ad_yes => "نعم، وافق";
  String get ad_no => "ليس الآن";
  String ad_left_out(String name) => "لا يُزامَن ملف $name قبل موافقته";
  String ad_left_out_n(int n) =>
      "${_plural(n, one: 'ملف بالغ واحد لا يُزامَن قبل موافقته', two: 'ملفا بالغين لا يُزامَنان قبل موافقتهما', few: '$n ملفات لبالغين لا تُزامَن قبل موافقتهم', many: '$n ملفًا لبالغين لا تُزامَن قبل موافقتهم', other: '$n ملف لبالغين لا تُزامَن قبل موافقتهم')}";
  String get ad_people => "في انتظار موافقتهم";
  String get ad_people_body => "هذه ملفات بالغين. لا يُزامَن منها شيء قبل تأكيدك أنهم وافقوا.";
  String get ad_people_none => "وافق الجميع.";
  String ad_ask_a11y(String name) => "تأكيد موافقة $name";
  String get jc_title => "إضافة هاتف آخر";
  String get jc_sub => "عرض رمز يمسحه لفتح بياناتك المتزامنة";
  String jc_how(String cloud) =>
      "على الهاتف الآخر: «التخزين والسحابة» ثم $cloud. عند العثور على بياناتك: «مسح رمز من هاتفك الآخر».";
  String get jc_once => "يعمل الرمز مرة واحدة، لمدة 5 دقائق، ومع حسابك السحابي فقط. يجب ألا يراه غير هاتفك الآخر.";
  String get jc_show => "عرض الرمز";
  String get jc_reason => "عرض الرمز الذي يفتح بياناتك المتزامنة";
  String get jc_no_lock =>
      "لا يوجد قفل شاشة على هذا الهاتف، لذلك لا يُعرض الرمز. يمكن إعداده من إعدادات الهاتف، أو استخدام كلمة المرور على الهاتف الآخر.";
  String get jc_refused => "لم يُفتح قفل الهاتف، لذلك لا يُعرض الرمز.";
  String get jc_making => "جارٍ إنشاء الرمز. إن كانت المزامنة جارية، يظهر بعدها.";
  String get jc_ready => "الرمز على الشاشة";
  String get jc_qr_a11y => "رمز لهاتفك الآخر. توضع كاميرته أمام هذه الشاشة.";
  String jc_until(String time) => "يعمل مرة واحدة، حتى $time";
  String get jc_type => "تعذّر المسح؟ عرض رمز للكتابة";
  String get jc_typed => "يُكتب هذا على الهاتف الآخر:";
  String get jc_done => "تم";
  String get jc_again => "إنشاء رمز جديد";
  String get jc_over => "انتهت الدقائق الخمس. لم يعد ذلك الرمز يعمل.";
  String get jc_left => "أُغلق بلسم أو تُرك، لذلك لم يعد ذلك الرمز يعمل.";
  String get jc_seen => "التُقطت صورة للشاشة أو سُجّلت، لذلك لم يعد ذلك الرمز يعمل.";
  String jc_seen_still(String time) =>
      "التُقطت صورة للشاشة أو سُجّلت، وتعذّر إيقاف الرمز. يظل يعمل حتى $time. بعد عودة الإنترنت، يوقفه «إنشاء رمز جديد».";
  String jc_left_still(String time) =>
      "أُغلق بلسم أو تُرك، وتعذّر إيقاف الرمز. يظل يعمل حتى $time. بعد عودة الإنترنت، يوقفه «إنشاء رمز جديد».";
  String get jc_ending => "جارٍ إيقاف الرمز…";
  String get js_btn => "مسح رمز من هاتفك الآخر";
  String get js_title => "الفتح برمز";
  String js_how(String cloud) => "على الهاتف الذي يزامن: «التخزين والسحابة» ثم $cloud ثم «إضافة هاتف آخر».";
  String get js_point => "توجّه الكاميرا إلى الرمز على هاتفك الآخر";
  String get js_not => "هذا ليس رمزًا من «إضافة هاتف آخر»";
  String get js_bad =>
      "هذا الرمز لا يعمل: استُخدم، أو مرت عليه أكثر من 5 دقائق، أو فيه خطأ. يلزم التأكد من الحروف، أو إنشاء رمز جديد على هاتفك الآخر.";
  String get js_gone => "لم يعد هذا الرمز يعمل. يلزم إنشاء رمز جديد على هاتفك الآخر.";
  String get js_no_camera => "يمكن كتابة الرمز في الأسفل.";
  String get js_type => "تعذّر المسح؟ كتابة الرمز";
  String js_length(int n) => "الرمز من $n حرفًا ورقمًا.";
  String get js_first => "يلزم مسح الرمز أو كتابته أولًا";
  String get cl_title => "المزامنة هنا";
  String get cl_accounts => "المزامنة: حسابات السحابة";
  String get cl_intro => "كل شيء محفوظ على هذا الجهاز. لك أن تختار ما يُزامَن، وإلى أي سحابة.";
  String get cl_intro_device => "حسابك غير متصل، لذا يمكنك المزامنة مع سحابتك الخاصة فقط.";
  String get cl_connect_hint => "اربط سحابة للمزامنة معها.";
  String cl_connected_n(int n) =>
      "مربوط · ${_plural(n, one: 'فئة واحدة', two: 'فئتان', few: '$n فئات', many: '$n فئة', other: '$n فئة')}";
  String get cl_connected_none => "مربوط · لا شيء بعد";
  String cl_syncs_n(int n) =>
      "مزامنة ${_plural(n, one: 'فئة واحدة', two: 'فئتين', few: '$n فئات', many: '$n فئة', other: '$n فئة')}";
  String cl_backup(String how) => "النسخ: $how";
  String cl_sync(String how) => "المزامنة: $how";
  String cl_disconnect_a11y(String cloud) => "فصل المزامنة عن $cloud";
  String cl_dis_title(String cloud) => "إيقاف المزامنة مع $cloud؟";
  String get cl_dis_body => "يبقى ما على هذا الهاتف كما هو في الحالتين. ولا تتأثر النسخة الاحتياطية هناك.";
  String get cl_dis_here => "الإيقاف على هذا الهاتف";
  String get cl_dis_here_b => "تبقى النسخة المتزامنة لهواتفك الأخرى.";
  String get cl_dis_all => "حذف النسخة لكل هواتفي";
  String cl_dis_all_b(String cloud) =>
      "تتوقف المزامنة على كل هاتف، وتُحذف النسخة من $cloud. الملفات الموجودة هناك فقط تصل إلى هنا أولًا. ويحتفظ كل هاتف بما عليه.";
  String get cl_cancel => "إلغاء";
  String get lo_title => "بعض البيانات ليس على هذا الهاتف";
  String lo_files(int n, String cloud) =>
      "${_plural(n, one: 'ملف واحد موجود', two: 'ملفان موجودان', few: '$n ملفات موجودة', many: '$n ملفًا موجودًا', other: '$n ملف موجود')} في $cloud فقط.";
  String lo_unread(String cloud) => "تعذّرت قراءة كل ما في $cloud، وقد يكون هناك المزيد.";
  String get lo_lost => "المتابعة تحذف تلك النسخة، ويضيع ما ليس على أي من هواتفك.";
  String lo_kept(String cloud) => "بعد المتابعة لن يصل ذلك إلى هذا الهاتف. ويبقى في $cloud لهواتفك الأخرى.";
  String get lo_first => "لاستلامها أولًا: الاتصال بالواي فاي ثم «مزامنة الآن».";
  String get lo_go => "المتابعة بدونها";
  String get cl_stopped => "توقفت المزامنة على هذا الهاتف";
  String get cl_deleted => "حُذفت النسخة المتزامنة";
  String get cl_delete => "حذف النسخة المتزامنة";
  String get cl_flag_off => "المزامنة غير متاحة الآن، ولا يُرسل شيء. ما زالت نسختك المتزامنة في سحابتك.";
  String get cl_password => "اختيار كلمة مرور جديدة";
  String get cl_password_sub => "لبياناتك المتزامنة، ولنسختك الاحتياطية إن كانت تعمل";
  String get cl_password_done => "حُفظت كلمة المرور الجديدة";
  String get cl_new_key => "البدء من جديد بمفتاح جديد";
  String get cl_new_key_sub => "إن ضاع هاتف أو سُرق";
  String get cl_new_key_body =>
      "ينشئ بلسم نسخة متزامنة جديدة في هذه السحابة، ويأخذ من القديمة ما ليس هنا ثم يحذفها. لن يقرأ الجهاز الضائع أي جديد فيها. وعلى أجهزتك الأخرى الانضمام مرة أخرى.";
  String get cl_new_key_btn => "البدء من جديد";
  String get at_open => "إدخال كلمة المرور";
  String get at_open_title => "المزامنة تحتاج كلمة المرور";
  String at_other_body(String cloud) => "نسختك المتزامنة في حساب $cloud آخر. لن يُرسل أو يُحذف شيء قبل الرجوع إليه.";
  String get at_other_btn => "اختيار الحساب";
  String get at_other_icloud =>
      "نسختك في حساب آي كلاود آخر. لن يُرسل أو يُحذف أي شيء قبل العودة إليه من إعدادات الآيفون.";
  String get at_not_found_body =>
      "ربما هي في حساب آخر، وربما حُذفت. لا يستطيع بلسم معرفة ذلك. يبقى ما على هذا الهاتف كما هو. يمكن الرجوع إلى الحساب الآخر، أو البدء من جديد بنسخة جديدة، أو إيقاف المزامنة هنا.";
  String get at_not_found_again =>
      "ينشئ بلسم نسخة متزامنة جديدة هنا. وإن كانت القديمة في حساب آخر، فستبقى هناك. وتحتاج هواتفك الأخرى إلى الانضمام إلى الجديدة.";
  String at_left_title(String cloud) => "ربما ما زالت نسخة متزامنة قديمة في $cloud";
  String get at_left_body =>
      "هي من قبل إعادة تثبيت بلسم على هذا الهاتف. يُفضَّل إبقاؤها إن كان هاتف آخر يستخدمها، أو إن كانت فيها بيانات تحتاجها. لا يمكن استعادتها بعد الحذف.";
  String get at_left_first =>
      "هي من قبل إعادة تثبيت بلسم على هذا الهاتف، وقد تكون النسخة السليمة الوحيدة. يمكن حذفها بعد الانضمام إلى نسخة أو رؤية ما فيها.";
  String get at_left_look => "رؤية ما فيها";
  String get at_left_delete => "حذفها";
  String get at_full_title => "مساحة هذا الهاتف ممتلئة";
  String get at_full_body =>
      "تعذّر حفظ ما وصل. لم يضع شيء: ما زال في سحابتك. يلزم توفير مساحة على هذا الهاتف ثم المحاولة مرة أخرى.";
  String get sa_title => "لم يُحفظ على هذا الهاتف";
  String get sa_body => "ما زالت في سحابتك وعلى هاتفك الآخر. تتكرر المحاولة عند كل مزامنة. قد يساعد تحديث بلسم.";
  String get sa_newer_title => "يحتاج إلى تحديث بلسم";
  String get sa_newer_body =>
      "وصل هذا من هاتف عليه نسخة أحدث من بلسم. يظهر هنا بعد تحديث بلسم. حتى ذلك الحين يبقى في سحابتك.";
  String sa_item(String kind, String name) => "$kind: $name";
  String sa_more(int n) => "و$n غيرها";
  String get at_gone_title => "النسخة المتزامنة لم تعد موجودة";
  String at_gone_body(String cloud) =>
      "حُذفت من هاتف آخر أو من $cloud. يبقى ما على هذا الهاتف كما هو. هل نبدأ بنسخة جديدة؟";
  String get at_gone_btn => "البدء من جديد";
  String get at_gone_stop => "إيقاف المزامنة هنا";
  String get at_account_title => "أصبح الحسابان حسابًا واحدًا";
  String get at_account_body =>
      "المزامنة متوقفة مؤقتًا حتى لا يُرسل شيء دون علمك. بعد مراجعة ما يُزامَن أدناه، يمكنك المتابعة.";
  String get at_account_btn => "متابعة المزامنة";
  String get at_paused_title => "هل حُذفت هذه عن قصد؟";
  String at_paused_body(int n, String kind, String who) =>
      "${_plural(n, one: 'اختفى عنصر واحد', two: 'اختفى عنصران', few: 'اختفت $n عناصر', many: 'اختفى $n عنصرًا', other: 'اختفى $n عنصر')} من «$kind» ($who) على هذا الهاتف. لم يُحذف شيء في مكان آخر.";
  String get at_paused_yes => "نعم، حذفها من كل مكان";
  String get at_paused_no => "لا، إعادتها";
  String get at_same_title => "هل هو الشخص نفسه؟";
  String at_same_body(String name) => "في سحابتك ملف باسم $name. هل هو لشخص موجود على هذا الهاتف؟";
  String at_same_n(int n) => "ملفات العائلة على هذا الهاتف: $n";
  String get at_same_none => "لا، إضافته كملف جديد";
  String at_same_pick(String name) => "نعم، $name";
  String get at_same_in_use => "هذا الملف يُزامَن بالفعل كشخص آخر. يمكنك إضافته كملف جديد بدلًا من ذلك.";
  String get rv_title => "تغيّر على هاتفين";
  String rv_deleted(String name) => "«$name» حُذف من هاتف وتغيّر على هاتف آخر. احتفظ به بلسم.";
  String rv_differs(String name) => "«$name» ليس نفسه على هواتفك. أيهما الصحيح؟";
  String get rv_meanwhile => "تغيّر هذا مرة أخرى في هذه الأثناء، فلم يُحفظ اختيارك. يلزم الاختيار من جديد.";
  String get rv_keep => "الاحتفاظ به";
  String get rv_delete => "حذفه";
  String get rv_in_use => "المستخدم الآن";
  String get rv_before => "من قبل المزامنة";
  String rv_item_in(String kind) => "عنصر في «$kind»";
  String rv_reading(String at) => "قراءة $at";
  String rv_check_in(String at) => "متابعة $at";
  String rv_measure(String at) => "قياس $at";
  String get rv_from_here => "من هذا الهاتف";
  String get rv_from_there => "من هاتف آخر";
  String get rv_file => "ملف";
  String get rv_file_here => "الملف على هذا الهاتف";
  String get rv_file_there => "الملف على الهاتف الآخر";
  String get rv_photo_here => "صورة على هذا الهاتف";
  String get rv_photo_there => "صورة على الهاتف الآخر";
  String rv_temp(String n) => "الحرارة $n °م";
  String rv_details(String name) => "بيانات $name";
  String get rv_details_own => "بياناتك";
  String rv_whose(String item, String who) => "$item ($who)";
  String get rv_yes => "نعم";
  String get rv_no => "لا";
  String get rv_empty => "فارغ";
  RvFieldsOwnSyncStrings_ar get rv_fields => RvFieldsOwnSyncStrings_ar(this);
  String rv_what(String fields) => "المختلف: $fields";
  String get rv_plan_name => "الاسم";
  String get rv_plan_dose => "الكمية";
  String get rv_plan_times => "المواعيد";
  String get rv_plan_dates => "التواريخ";
  String get rv_plan_controlled => "دواء خاضع للرقابة";
  String get rv_plan_note => "الملاحظة";
  String get rv_plan_nothing => "لا شيء يمكن عرضه";
  String get md_no_dose => "بلا كمية";
  String md_daily(String times) => "كل يوم الساعة $times";
  String md_days(String days, String times) => "$days الساعة $times";
  String md_once(String times) => "مرة واحدة، الساعة $times";
  String md_hours(int n, String times) =>
      "كل ${_plural(n, one: 'ساعة', two: 'ساعتين', few: '$n ساعات', many: '$n ساعة', other: '$n ساعة')} بدءًا من $times";
  String md_every(int n, String times) =>
      "كل ${_plural(n, one: 'يوم', two: 'يومين', few: '$n أيام', many: '$n يومًا', other: '$n يوم')} الساعة $times";
  String md_first(String day) => "أول يوم: $day";
  String md_last(String day) => "آخر يوم: $day";
  String md_stopped(String day) => "متوقف. آخر يوم: $day";
  String get md_open => "بلا تاريخ انتهاء";
  String md_note(String note) => "ملاحظة: $note";
  String get md_asked => "له نسختان. يلزم اختيار الصحيحة أعلاه.";
  String get md_asked_there => "لهذا الدواء نسختان. يلزم اختيار الصحيحة في شاشة الأدوية.";
  String get md_deleted => "حُذف من هاتف. يلزم اختيار الاحتفاظ به أو حذفه أعلاه.";
  String get md_deleted_there => "حُذف من هاتف. يلزم اختيار الاحتفاظ به أو حذفه في شاشة الأدوية.";
  String get md_same_t => "الدواء نفسه مرتان؟";
  String md_same_b(String name) =>
      "«$name» في قائمتك أكثر من مرة، ربما أُدخل على هاتفين. عند الاحتفاظ بواحد يتوقف الباقي، وتبقى جرعاته في السجل.";
  String md_same_both(String name) =>
      "على كل هاتف احتُفظ بـ«$name» مختلف. أيهما الصحيح؟ يبقى الأول في قائمتك حتى الاختيار.";
  String get md_same_keep => "الاحتفاظ بهذا فقط";
  String get md_same_all => "الاحتفاظ بها كلها";
  String get md_none_t => "هل هذا الدواء متوقف؟";
  String md_none_b(String name) =>
      "كان «$name» في قائمتك أكثر من مرة، وأوقف كل هاتف واحدًا مختلفًا. لا يوجد أي منها في قائمتك الآن. هل هذا صحيح؟";
  String get md_none_yes => "نعم، كلها متوقفة";
  String get md_none_back => "لا، إعادة هذا إلى قائمتي";
  String md_none_yes_done(String name) => "يبقى «$name» متوقفًا";
  String md_none_back_done(String name) => "عاد «$name» إلى قائمتك";
  String md_stale(String when) => "آخر مزامنة $when";
  String get md_never => "لم تتم المزامنة على هذا الهاتف بعد";
  String get md_stale_body => "ربما تنقص جرعات سُجلت على هاتفك الآخر.";
  String del_also(String cloud) => "ويُحذف أيضًا من هواتفك الأخرى ومن $cloud.";
  String del_also_n(String cloud) => "وتُحذف أيضًا من هواتفك الأخرى ومن $cloud.";
  String del_also_kind(String kind, String cloud) => "«$kind»: الحذف يشمل هواتفك الأخرى و$cloud.";
  String rs_left_out(int n) =>
      "${_plural(n, one: 'لم يُستعد عنصر واحد محذوف', two: 'لم يُستعد عنصران محذوفان', few: 'لم تُستعد $n عناصر محذوفة', many: 'لم يُستعد $n عنصرًا محذوفًا', other: 'لم يُستعد $n عنصر محذوف')}، لأن هذا النوع يُزامَن وقد حُذف.";
  String rs_replace(String kinds) =>
      "بالنسبة لما يُزامَن ($kinds)، تُعتمد الحالة الأحدث في سحابتك، ومعها ما حُذف. لاستعادة حالة أقدم لنوع ما، يلزم إيقاف مزامنته أولًا.";
  String get rs_open => "فتح اختيارات المزامنة";
  String get ac_go_online => "تبقى المزامنة كما هي، مع نفس النسخة في سحابتك.";
  String get pv_intro_body =>
      "قبل المتابعة، راجع كيف نتعامل مع بياناتك. تبقى بياناتك الصحية على جهازك، إلا إذا اخترت نسخها أو مزامنتها إلى سحابتك الخاصة. وعندها تُشفَّر أولًا.";
  String get pv_collect_body =>
      "بيانات حسابك الأساسية فقط: البريد والدولة واللغة. تُحفظ سجلاتك الصحية على جهازك. وعند تشغيل النسخ أو المزامنة، تذهب نسخة مشفّرة إلى آي كلاود أو جوجل درايف الخاص بك. لا يستطيع بلسم قراءتها.";
  String get consent_stays =>
      "تبقى بيانات هذا الشخص على هاتفك. تدخل نسختك الاحتياطية إن كان النسخ يعمل، ولا تُزامَن إلا بموافقته.";
  String get stays_local => "تبقى بيانات عائلتك على هذا الهاتف، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get go_done_help =>
      "تم التحقق من بريدك. حسابك الآن على بلسم ويمكن استعادة كلمة المرور. تبقى بياناتك الصحية على هذا الجهاز، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get go_help =>
      "نرسل رمزًا إلى بريدك للتحقق منه. تبقى بياناتك على هذا الجهاز، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get pf_secure => "تبقى بياناتك على هذا الجهاز، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get care_add_note => "الاسم فقط مطلوب. ما تضيفه يبقى على جهازك، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String care_import_note(Gender gender) =>
      "راجع${_select(gender, {'female': 'ي', 'other': ''})} نوع كل جهة اتصال، ثم ${_select(gender, {
            'female': 'أضيفيها',
            'other': 'أضفها'
          })}. تبقى على جهازك، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get pv_deletion_body => "حذف حسابك يمحو بياناتك من نظامنا ومن هذا الجهاز، ويحذف النسخة المتزامنة من سحابتك.";
  String get where_body => "تُحفظ نسختك الاحتياطية في حسابك أنت. والمزامنة منفصلة عنها.";
  String get store_whole_journal =>
      "النسخ الاحتياطي ينسخ يومياتك كلها كملف واحد مشفّر. أما المزامنة فتُختار لكل نوع من البيانات.";
  String get eco_share_text =>
      "أستخدم بلسم لمتابعة صحتي، مجاني ومفتوح. بياناتي على هاتفي، وفي سحابتي الخاصة إن اخترت ذلك. حمّله من هنا:";
  String care_add_help(Gender gender) => "${_select(gender, {
            'female': 'أضيفي',
            'other': 'أضف'
          })} الأطباء والصيدليات ومقدّمي الرعاية الذين تتعامل${_select(gender, {
            'female': 'ين',
            'other': ''
          })} معهم. كل ما ${_select(gender, {
            'female': 'تضيفينه',
            'other': 'تضيفه'
          })} يبقى على هذا الجهاز، وفي سحابتك الخاصة عند النسخ أو المزامنة.";
  String get saved_local => "حُفظ على هذا الهاتف.";
  String ac_rm_title(String cloud) => "بياناتك المتزامنة في $cloud";
  String get ac_rm_body => "قد تكون هواتفك الأخرى ما زالت تستخدمها. يمكن حذفها إن لم تعد هناك حاجة إليها.";
  String get ac_rm_keep => "إبقاؤها هناك";
  String get ac_rm_delete => "حذفها أيضًا";
  String ac_owed(String cloud) =>
      "لم تُحذف النسخة المتزامنة من $cloud بعد. سيحاول بلسم مرة أخرى عند فتحه مع وجود إنترنت.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'sync_what':
        return sync_what;
      case 'row_title':
        return row_title;
      case 'row_own':
        return row_own;
      case 'row_meta':
        return row_meta;
      case 'intro':
        return intro;
      case 'intro_no_backup':
        return intro_no_backup;
      case 'sync_all':
        return sync_all;
      case 'rec_both':
        return rec_both;
      case 'rec_backed':
        return rec_backed;
      case 'rec_synced':
        return rec_synced;
      case 'pk_select':
        return pk_select;
      case 'pk_all':
        return pk_all;
      case 'pk_none':
        return pk_none;
      case 'pk_count':
        return pk_count;
      case 'pk_first':
        return pk_first;
      case 'pk_change':
        return pk_change;
      case 'pk_back':
        return pk_back;
      case 'pk_kinds':
        return pk_kinds;
      case 'pk_records':
        return pk_records;
      case 'pk_records_what':
        return pk_records_what;
      case 'pk_stop':
        return pk_stop;
      case 'pk_only':
        return pk_only;
      case 'pk_move':
        return pk_move;
      case 'pk_sync':
        return pk_sync;
      case 'pk_move_btn':
        return pk_move_btn;
      case 'pk_stopped':
        return pk_stopped;
      case 'pk_moved':
        return pk_moved;
      case 'pk_syncing':
        return pk_syncing;
      case 'gl_ok':
        return gl_ok;
      case 'gl_running':
        return gl_running;
      case 'gl_running_n':
        return gl_running_n;
      case 'gl_off':
        return gl_off;
      case 'gl_off_synced':
        return gl_off_synced;
      case 'gl_turn_on':
        return gl_turn_on;
      case 'gl_never':
        return gl_never;
      case 'gl_stale':
        return gl_stale;
      case 'gl_offline':
        return gl_offline;
      case 'gl_wifi':
        return gl_wifi;
      case 'gl_paused':
        return gl_paused;
      case 'gl_full':
        return gl_full;
      case 'gl_signed_out':
        return gl_signed_out;
      case 'gl_password':
        return gl_password;
      case 'gl_low':
        return gl_low;
      case 'gl_attention':
        return gl_attention;
      case 'for_whom':
        return for_whom;
      case 'all_profiles':
        return all_profiles;
      case 'you':
        return you;
      case 'own_choice':
        return own_choice;
      case 'own_choice_a11y':
        return own_choice_a11y;
      case 'mixed':
        return mixed;
      case 'help_all':
        return help_all;
      case 'help_some':
        return help_some;
      case 'not_same':
        return not_same;
      case 'and':
        return and;
      case 'comma':
        return comma;
      case 'new_title':
        return new_title;
      case 'new_on':
        return new_on;
      case 'new_off':
        return new_off;
      case 'new_off_no_backup':
        return new_off_no_backup;
      case 'done':
        return done;
      case 'sum_both':
        return sum_both;
      case 'sum_apart':
        return sum_apart;
      case 'clouds':
        return clouds;
      case 'st_not_yet':
        return st_not_yet;
      case 'st_not_stored':
        return st_not_stored;
      case 'st_phone_full':
        return st_phone_full;
      case 'st_syncing':
        return st_syncing;
      case 'st_syncing_n':
        return st_syncing_n;
      case 'st_synced':
        return st_synced;
      case 'st_synced_plain':
        return st_synced_plain;
      case 'st_files':
        return st_files;
      case 'st_files_away':
        return st_files_away;
      case 'st_offline':
        return st_offline;
      case 'st_wifi':
        return st_wifi;
      case 'st_signed_out':
        return st_signed_out;
      case 'st_other_account':
        return st_other_account;
      case 'st_not_found':
        return st_not_found;
      case 'st_not_answering':
        return st_not_answering;
      case 'st_full':
        return st_full;
      case 'st_failed':
        return st_failed;
      case 'st_password':
        return st_password;
      case 'st_too_old':
        return st_too_old;
      case 'st_paused':
        return st_paused;
      case 'st_account':
        return st_account;
      case 'st_agreement':
        return st_agreement;
      case 'st_once':
        return st_once;
      case 'st_once_n':
        return st_once_n;
      case 'st_waits':
        return st_waits;
      case 'st_waits_n':
        return st_waits_n;
      case 'st_only':
        return st_only;
      case 'st_only_n':
        return st_only_n;
      case 'st_removing':
        return st_removing;
      case 'st_elsewhere':
        return st_elsewhere;
      case 'st_gone':
        return st_gone;
      case 'st_last':
        return st_last;
      case 'ago_now':
        return ago_now;
      case 'ago_min':
        return ago_min;
      case 'ago_hours':
        return ago_hours;
      case 'ago_days':
        return ago_days;
      case 'kind_nothing':
        return kind_nothing;
      case 'kind_where_help':
        return kind_where_help;
      case 'kind_files':
        return kind_files;
      case 'photo_elsewhere':
        return photo_elsewhere;
      case 'file_uploading':
        return file_uploading;
      case 'file_away':
        return file_away;
      case 'file_damaged':
        return file_damaged;
      case 'file_large':
        return file_large;
      case 'file_large_there':
        return file_large_there;
      case 'file_rest':
        return file_rest;
      case 'file_rest_there':
        return file_rest_there;
      case 'file_not_here':
        return file_not_here;
      case 'file_nowhere':
        return file_nowhere;
      case 'file_away_n':
        return file_away_n;
      case 'file_which':
        return file_which;
      case 'photo_replace':
        return photo_replace;
      case 'ed_back':
        return ed_back;
      case 'ed_same':
        return ed_same;
      case 'ed_own':
        return ed_own;
      case 'ed_mixed':
        return ed_mixed;
      case 'ed_device':
        return ed_device;
      case 'ed_not_connected':
        return ed_not_connected;
      case 'ed_connect':
        return ed_connect;
      case 'ed_connect_a11y':
        return ed_connect_a11y;
      case 'ed_backup_here':
        return ed_backup_here;
      case 'ed_syncing':
        return ed_syncing;
      case 'ed_will':
        return ed_will;
      case 'ed_will_go':
        return ed_will_go;
      case 'ed_will_go_sync':
        return ed_will_go_sync;
      case 'ks_backup':
        return ks_backup;
      case 'ks_no_backup':
        return ks_no_backup;
      case 'ks_none':
        return ks_none;
      case 'ed_moving':
        return ed_moving;
      case 'ed_connected':
        return ed_connected;
      case 'ed_some_people':
        return ed_some_people;
      case 'ed_some_kinds':
        return ed_some_kinds;
      case 'ed_iphone':
        return ed_iphone;
      case 'ed_soon':
        return ed_soon;
      case 'ed_gone':
        return ed_gone;
      case 'ed_gone_sync':
        return ed_gone_sync;
      case 'ed_phones_first':
        return ed_phones_first;
      case 'ed_failed':
        return ed_failed;
      case 'ed_who':
        return ed_who;
      case 'group_home':
        return group_home;
      case 'home_has':
        return home_has;
      case 'home_copied':
        return home_copied;
      case 'home_locked':
        return home_locked;
      case 'home_in':
        return home_in;
      case 'home_family':
        return home_family;
      case 'home_basic':
        return home_basic;
      case 'home_settings':
        return home_settings;
      case 'home_move':
        return home_move;
      case 'home_move_btn':
        return home_move_btn;
      case 'home_copy_in':
        return home_copy_in;
      case 'home_note':
        return home_note;
      case 'home_no_android':
        return home_no_android;
      case 'home_not_here':
        return home_not_here;
      case 'ed_backup_note':
        return ed_backup_note;
      case 'group_rest':
        return group_rest;
      case 'ed_differ':
        return ed_differ;
      case 'ed_save':
        return ed_save;
      case 'ed_sync_now':
        return ed_sync_now;
      case 'ed_device_only':
        return ed_device_only;
      case 'ed_syncing_btn':
        return ed_syncing_btn;
      case 'ed_pick':
        return ed_pick;
      case 'ed_same_btn':
        return ed_same_btn;
      case 'ed_encrypted':
        return ed_encrypted;
      case 'ed_saved':
        return ed_saved;
      case 'ed_leave_title':
        return ed_leave_title;
      case 'ed_leave_body':
        return ed_leave_body;
      case 'ed_leave_drop':
        return ed_leave_drop;
      case 'pr_looking':
        return pr_looking;
      case 'pr_reading':
        return pr_reading;
      case 'pr_adding':
        return pr_adding;
      case 'pr_sending':
        return pr_sending;
      case 'pr_files_up':
        return pr_files_up;
      case 'pr_files_down':
        return pr_files_down;
      case 'pr_count':
        return pr_count;
      case 'on_title':
        return on_title;
      case 'on_looking':
        return on_looking;
      case 'on_p1_t':
        return on_p1_t;
      case 'on_p1_b':
        return on_p1_b;
      case 'on_p2_t':
        return on_p2_t;
      case 'on_p2_b':
        return on_p2_b;
      case 'on_p2_b_icloud':
        return on_p2_b_icloud;
      case 'on_p3_t':
        return on_p3_t;
      case 'on_p3_b':
        return on_p3_b;
      case 'on_agree':
        return on_agree;
      case 'on_agree_first':
        return on_agree_first;
      case 'on_mobile':
        return on_mobile;
      case 'on_mobile_sub':
        return on_mobile_sub;
      case 'mobile_body':
        return mobile_body;
      case 'on_pw_have':
        return on_pw_have;
      case 'on_pw_have_b':
        return on_pw_have_b;
      case 'on_pw_first':
        return on_pw_first;
      case 'on_pw_new':
        return on_pw_new;
      case 'on_pw_icloud':
        return on_pw_icloud;
      case 'on_pw_all':
        return on_pw_all;
      case 'on_pw_new_body':
        return on_pw_new_body;
      case 'on_btn':
        return on_btn;
      case 'on_no_password':
        return on_no_password;
      case 'on_wait':
        return on_wait;
      case 'on_others':
        return on_others;
      case 'on_rejoin':
        return on_rejoin;
      case 'jo_title':
        return jo_title;
      case 'jo_title_maybe':
        return jo_title_maybe;
      case 'jo_mine':
        return jo_mine;
      case 'jo_maybe':
        return jo_maybe;
      case 'jo_no':
        return jo_no;
      case 'jo_own':
        return jo_own;
      case 'jo_pw':
        return jo_pw;
      case 'jo_pw_wrong':
        return jo_pw_wrong;
      case 'jo_pw_lost':
        return jo_pw_lost;
      case 'jo_no_password':
        return jo_no_password;
      case 'jo_no_password_code':
        return jo_no_password_code;
      case 'jo_open':
        return jo_open;
      case 'jo_what':
        return jo_what;
      case 'jo_in':
        return jo_in;
      case 'jo_out':
        return jo_out;
      case 'jo_same':
        return jo_same;
      case 'jo_unread':
        return jo_unread;
      case 'jo_btn':
        return jo_btn;
      case 'jo_unfinished':
        return jo_unfinished;
      case 'jo_too_new':
        return jo_too_new;
      case 'er_denied':
        return er_denied;
      case 'er_offline':
        return er_offline;
      case 'er_signed_out':
        return er_signed_out;
      case 'er_icloud_out':
        return er_icloud_out;
      case 'er_icloud_silent':
        return er_icloud_silent;
      case 'er_other_account':
        return er_other_account;
      case 'er_full':
        return er_full;
      case 'er_failed':
        return er_failed;
      case 'er_failed_plain':
        return er_failed_plain;
      case 'er_busy':
        return er_busy;
      case 'er_retry':
        return er_retry;
      case 'ad_title':
        return ad_title;
      case 'ad_body':
        return ad_body;
      case 'ad_yes':
        return ad_yes;
      case 'ad_no':
        return ad_no;
      case 'ad_left_out':
        return ad_left_out;
      case 'ad_left_out_n':
        return ad_left_out_n;
      case 'ad_people':
        return ad_people;
      case 'ad_people_body':
        return ad_people_body;
      case 'ad_people_none':
        return ad_people_none;
      case 'ad_ask_a11y':
        return ad_ask_a11y;
      case 'jc_title':
        return jc_title;
      case 'jc_sub':
        return jc_sub;
      case 'jc_how':
        return jc_how;
      case 'jc_once':
        return jc_once;
      case 'jc_show':
        return jc_show;
      case 'jc_reason':
        return jc_reason;
      case 'jc_no_lock':
        return jc_no_lock;
      case 'jc_refused':
        return jc_refused;
      case 'jc_making':
        return jc_making;
      case 'jc_ready':
        return jc_ready;
      case 'jc_qr_a11y':
        return jc_qr_a11y;
      case 'jc_until':
        return jc_until;
      case 'jc_type':
        return jc_type;
      case 'jc_typed':
        return jc_typed;
      case 'jc_done':
        return jc_done;
      case 'jc_again':
        return jc_again;
      case 'jc_over':
        return jc_over;
      case 'jc_left':
        return jc_left;
      case 'jc_seen':
        return jc_seen;
      case 'jc_seen_still':
        return jc_seen_still;
      case 'jc_left_still':
        return jc_left_still;
      case 'jc_ending':
        return jc_ending;
      case 'js_btn':
        return js_btn;
      case 'js_title':
        return js_title;
      case 'js_how':
        return js_how;
      case 'js_point':
        return js_point;
      case 'js_not':
        return js_not;
      case 'js_bad':
        return js_bad;
      case 'js_gone':
        return js_gone;
      case 'js_no_camera':
        return js_no_camera;
      case 'js_type':
        return js_type;
      case 'js_length':
        return js_length;
      case 'js_first':
        return js_first;
      case 'cl_title':
        return cl_title;
      case 'cl_accounts':
        return cl_accounts;
      case 'cl_intro':
        return cl_intro;
      case 'cl_intro_device':
        return cl_intro_device;
      case 'cl_connect_hint':
        return cl_connect_hint;
      case 'cl_connected_n':
        return cl_connected_n;
      case 'cl_connected_none':
        return cl_connected_none;
      case 'cl_syncs_n':
        return cl_syncs_n;
      case 'cl_backup':
        return cl_backup;
      case 'cl_sync':
        return cl_sync;
      case 'cl_disconnect_a11y':
        return cl_disconnect_a11y;
      case 'cl_dis_title':
        return cl_dis_title;
      case 'cl_dis_body':
        return cl_dis_body;
      case 'cl_dis_here':
        return cl_dis_here;
      case 'cl_dis_here_b':
        return cl_dis_here_b;
      case 'cl_dis_all':
        return cl_dis_all;
      case 'cl_dis_all_b':
        return cl_dis_all_b;
      case 'cl_cancel':
        return cl_cancel;
      case 'lo_title':
        return lo_title;
      case 'lo_files':
        return lo_files;
      case 'lo_unread':
        return lo_unread;
      case 'lo_lost':
        return lo_lost;
      case 'lo_kept':
        return lo_kept;
      case 'lo_first':
        return lo_first;
      case 'lo_go':
        return lo_go;
      case 'cl_stopped':
        return cl_stopped;
      case 'cl_deleted':
        return cl_deleted;
      case 'cl_delete':
        return cl_delete;
      case 'cl_flag_off':
        return cl_flag_off;
      case 'cl_password':
        return cl_password;
      case 'cl_password_sub':
        return cl_password_sub;
      case 'cl_password_done':
        return cl_password_done;
      case 'cl_new_key':
        return cl_new_key;
      case 'cl_new_key_sub':
        return cl_new_key_sub;
      case 'cl_new_key_body':
        return cl_new_key_body;
      case 'cl_new_key_btn':
        return cl_new_key_btn;
      case 'at_open':
        return at_open;
      case 'at_open_title':
        return at_open_title;
      case 'at_other_body':
        return at_other_body;
      case 'at_other_btn':
        return at_other_btn;
      case 'at_other_icloud':
        return at_other_icloud;
      case 'at_not_found_body':
        return at_not_found_body;
      case 'at_not_found_again':
        return at_not_found_again;
      case 'at_left_title':
        return at_left_title;
      case 'at_left_body':
        return at_left_body;
      case 'at_left_first':
        return at_left_first;
      case 'at_left_look':
        return at_left_look;
      case 'at_left_delete':
        return at_left_delete;
      case 'at_full_title':
        return at_full_title;
      case 'at_full_body':
        return at_full_body;
      case 'sa_title':
        return sa_title;
      case 'sa_body':
        return sa_body;
      case 'sa_newer_title':
        return sa_newer_title;
      case 'sa_newer_body':
        return sa_newer_body;
      case 'sa_item':
        return sa_item;
      case 'sa_more':
        return sa_more;
      case 'at_gone_title':
        return at_gone_title;
      case 'at_gone_body':
        return at_gone_body;
      case 'at_gone_btn':
        return at_gone_btn;
      case 'at_gone_stop':
        return at_gone_stop;
      case 'at_account_title':
        return at_account_title;
      case 'at_account_body':
        return at_account_body;
      case 'at_account_btn':
        return at_account_btn;
      case 'at_paused_title':
        return at_paused_title;
      case 'at_paused_body':
        return at_paused_body;
      case 'at_paused_yes':
        return at_paused_yes;
      case 'at_paused_no':
        return at_paused_no;
      case 'at_same_title':
        return at_same_title;
      case 'at_same_body':
        return at_same_body;
      case 'at_same_n':
        return at_same_n;
      case 'at_same_none':
        return at_same_none;
      case 'at_same_pick':
        return at_same_pick;
      case 'at_same_in_use':
        return at_same_in_use;
      case 'rv_title':
        return rv_title;
      case 'rv_deleted':
        return rv_deleted;
      case 'rv_differs':
        return rv_differs;
      case 'rv_meanwhile':
        return rv_meanwhile;
      case 'rv_keep':
        return rv_keep;
      case 'rv_delete':
        return rv_delete;
      case 'rv_in_use':
        return rv_in_use;
      case 'rv_before':
        return rv_before;
      case 'rv_item_in':
        return rv_item_in;
      case 'rv_reading':
        return rv_reading;
      case 'rv_check_in':
        return rv_check_in;
      case 'rv_measure':
        return rv_measure;
      case 'rv_from_here':
        return rv_from_here;
      case 'rv_from_there':
        return rv_from_there;
      case 'rv_file':
        return rv_file;
      case 'rv_file_here':
        return rv_file_here;
      case 'rv_file_there':
        return rv_file_there;
      case 'rv_photo_here':
        return rv_photo_here;
      case 'rv_photo_there':
        return rv_photo_there;
      case 'rv_temp':
        return rv_temp;
      case 'rv_details':
        return rv_details;
      case 'rv_details_own':
        return rv_details_own;
      case 'rv_whose':
        return rv_whose;
      case 'rv_yes':
        return rv_yes;
      case 'rv_no':
        return rv_no;
      case 'rv_empty':
        return rv_empty;
      case 'rv_fields':
        return rv_fields;
      case 'rv_what':
        return rv_what;
      case 'rv_plan_name':
        return rv_plan_name;
      case 'rv_plan_dose':
        return rv_plan_dose;
      case 'rv_plan_times':
        return rv_plan_times;
      case 'rv_plan_dates':
        return rv_plan_dates;
      case 'rv_plan_controlled':
        return rv_plan_controlled;
      case 'rv_plan_note':
        return rv_plan_note;
      case 'rv_plan_nothing':
        return rv_plan_nothing;
      case 'md_no_dose':
        return md_no_dose;
      case 'md_daily':
        return md_daily;
      case 'md_days':
        return md_days;
      case 'md_once':
        return md_once;
      case 'md_hours':
        return md_hours;
      case 'md_every':
        return md_every;
      case 'md_first':
        return md_first;
      case 'md_last':
        return md_last;
      case 'md_stopped':
        return md_stopped;
      case 'md_open':
        return md_open;
      case 'md_note':
        return md_note;
      case 'md_asked':
        return md_asked;
      case 'md_asked_there':
        return md_asked_there;
      case 'md_deleted':
        return md_deleted;
      case 'md_deleted_there':
        return md_deleted_there;
      case 'md_same_t':
        return md_same_t;
      case 'md_same_b':
        return md_same_b;
      case 'md_same_both':
        return md_same_both;
      case 'md_same_keep':
        return md_same_keep;
      case 'md_same_all':
        return md_same_all;
      case 'md_none_t':
        return md_none_t;
      case 'md_none_b':
        return md_none_b;
      case 'md_none_yes':
        return md_none_yes;
      case 'md_none_back':
        return md_none_back;
      case 'md_none_yes_done':
        return md_none_yes_done;
      case 'md_none_back_done':
        return md_none_back_done;
      case 'md_stale':
        return md_stale;
      case 'md_never':
        return md_never;
      case 'md_stale_body':
        return md_stale_body;
      case 'del_also':
        return del_also;
      case 'del_also_n':
        return del_also_n;
      case 'del_also_kind':
        return del_also_kind;
      case 'rs_left_out':
        return rs_left_out;
      case 'rs_replace':
        return rs_replace;
      case 'rs_open':
        return rs_open;
      case 'ac_go_online':
        return ac_go_online;
      case 'pv_intro_body':
        return pv_intro_body;
      case 'pv_collect_body':
        return pv_collect_body;
      case 'consent_stays':
        return consent_stays;
      case 'stays_local':
        return stays_local;
      case 'go_done_help':
        return go_done_help;
      case 'go_help':
        return go_help;
      case 'pf_secure':
        return pf_secure;
      case 'care_add_note':
        return care_add_note;
      case 'care_import_note':
        return care_import_note;
      case 'pv_deletion_body':
        return pv_deletion_body;
      case 'where_body':
        return where_body;
      case 'store_whole_journal':
        return store_whole_journal;
      case 'eco_share_text':
        return eco_share_text;
      case 'care_add_help':
        return care_add_help;
      case 'saved_local':
        return saved_local;
      case 'ac_rm_title':
        return ac_rm_title;
      case 'ac_rm_body':
        return ac_rm_body;
      case 'ac_rm_keep':
        return ac_rm_keep;
      case 'ac_rm_delete':
        return ac_rm_delete;
      case 'ac_owed':
        return ac_owed;
      default:
        return super[key];
    }
  }
}

class RvFieldsOwnSyncStrings_ar extends RvFieldsOwnSyncStrings {
  final OwnSyncStrings_ar _parent;
  const RvFieldsOwnSyncStrings_ar(this._parent) : super(_parent);
  String get name => "الاسم";
  String get severity => "الشدة";
  String get is_controlled_substance => "دواء خاضع للرقابة";
  String get icd10_code => "رمز التشخيص";
  String get onset_year => "سنة البداية";
  String get phone => "رقم الهاتف";
  String get phone2 => "رقم هاتف آخر";
  String get email => "البريد الإلكتروني";
  String get relation => "صلة القرابة";
  String get is_primary => "أول من يُتصل به";
  String get blood_type => "فصيلة الدم";
  String get weight_kg => "الوزن (كجم)";
  String get height_cm => "الطول (سم)";
  String get type => "النوع";
  String get specialty => "التخصص";
  String get clinic => "العيادة";
  String get address => "العنوان";
  String get map_url => "رابط الخريطة";
  String get notes => "الملاحظات";
  String get display_name => "الاسم";
  String get date_of_birth => "تاريخ الميلاد";
  String get sex => "الجنس";
  String get gender => "الجنس";
  String get national_id => "الرقم القومي";
  String get relationship => "صلة القرابة";
  String get created_at => "تاريخ الإضافة";
  String get title => "العنوان";
  String get recorded_on => "التاريخ";
  String get fetal_hr_bpm => "نبض القلب (نبضة/د)";
  String get efw_g => "الوزن التقديري (جم)";
  String get other => "قياس آخر";
  String get tags => "الوسوم";
  String get result_note => "النتيجة";
  String get taken_at => "التاريخ";
  String get filing => "النوع";
  String get file => "عن الملف";
  String get attachment => "الملف";
  String get attachment_kind => "نوع الملف";
  String get clinician => "اسم الطبيب";
  String get reference => "الرقم المرجعي";
  String get items => "الأدوية";
  String get issued_at => "تاريخ الإصدار";
  String get valid_until => "صالحة حتى";
  String get source => "أُضيف من";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)] as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'severity':
        return severity;
      case 'is_controlled_substance':
        return is_controlled_substance;
      case 'icd10_code':
        return icd10_code;
      case 'onset_year':
        return onset_year;
      case 'phone':
        return phone;
      case 'phone2':
        return phone2;
      case 'email':
        return email;
      case 'relation':
        return relation;
      case 'is_primary':
        return is_primary;
      case 'blood_type':
        return blood_type;
      case 'weight_kg':
        return weight_kg;
      case 'height_cm':
        return height_cm;
      case 'type':
        return type;
      case 'specialty':
        return specialty;
      case 'clinic':
        return clinic;
      case 'address':
        return address;
      case 'map_url':
        return map_url;
      case 'notes':
        return notes;
      case 'display_name':
        return display_name;
      case 'date_of_birth':
        return date_of_birth;
      case 'sex':
        return sex;
      case 'gender':
        return gender;
      case 'national_id':
        return national_id;
      case 'relationship':
        return relationship;
      case 'created_at':
        return created_at;
      case 'title':
        return title;
      case 'recorded_on':
        return recorded_on;
      case 'fetal_hr_bpm':
        return fetal_hr_bpm;
      case 'efw_g':
        return efw_g;
      case 'other':
        return other;
      case 'tags':
        return tags;
      case 'result_note':
        return result_note;
      case 'taken_at':
        return taken_at;
      case 'filing':
        return filing;
      case 'file':
        return file;
      case 'attachment':
        return attachment;
      case 'attachment_kind':
        return attachment_kind;
      case 'clinician':
        return clinician;
      case 'reference':
        return reference;
      case 'items':
        return items;
      case 'issued_at':
        return issued_at;
      case 'valid_until':
        return valid_until;
      case 'source':
        return source;
      default:
        return super[key];
    }
  }
}
