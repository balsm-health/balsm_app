// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'messages.i69n.dart';

String get _languageCode => 'ar';
String get _localeName => 'ar';

class Messages_ar extends Messages {
  const Messages_ar();
  AccountMessages_ar get account => AccountMessages_ar(this);
  HandleMessages_ar get handle => HandleMessages_ar(this);
  String get backupTitle => "النسخ الاحتياطي والمزامنة";
  String get backupStatus => "الحالة";
  String get backupNow => "نسخ احتياطي الآن";
  String get confirmIdentityTitle => "تأكيد هويتك";
  String get confirmIdentityBody =>
      "يتطلب تغيير بلدك تأكيد هويتك. سيُطلب منك تسجيل الدخول مجددًا.";
  String get privacyDisclosureTitle => "إفصاح الخصوصية";
  String privacyDisclosureBody(String authority) =>
      "تخضع بياناتك الآن لإشراف $authority. يرجى مراجعة شروط الخصوصية المحدّثة.";
  String get iUnderstand => "فهمت";
  String get loadError => "تعذّر تحميل الحساب.";
  String get noAccount => "لا يوجد حساب.";
  String get countryWarning => "يتطلب تغيير البلد تأكيد الهوية.";
  String get languageIntro => "اختر لغتك المفضلة.";
  String get handleFormatHint => "من 3 إلى 30 حرفًا: a-z و0-9 و_ أو .";
  String get handleCheckFailed => "تعذّر التحقق من التوفر";
  String get claimTitle => "احجز اسم المستخدم";
  String get claimIntro =>
      "اختر @اسم مستخدم فريدًا. يمكن للآخرين العثور عليك به.";
  String get suggestions => "اقتراحات";
  String get claimAction => "حجز الاسم";
  String get sectionAccount => "الحساب";
  String get sectionBackup => "النسخ الاحتياطي";
  String get sectionPrivacy => "الخصوصية";
  String get sectionEmergency => "الطوارئ";
  String get rowHandle => "اسم المستخدم";
  String get notSet => "غير محدد";
  String get rowSessions => "الجلسات";
  String get rowDeleteAccount => "حذف الحساب";
  String get rowEmergencyCard => "بطاقة الطوارئ";
  String get notAvailableYet => "غير متاح بعد.";
  String get backupExplainer =>
      "تُشفَّر بياناتك من طرف إلى طرف على هذا الهاتف قبل أن تصل إلى iCloud أو Google Drive الخاص بك. لا يمكن لبلسم قراءتها أبدًا.";
  String get backupSwitch => "نسخ احتياطي إلى السحابة";
  String get backupOffNote =>
      "النسخ الاحتياطي متوقف. تبقى بياناتك على هذا الهاتف فقط.";
  String get backupUnavailable => "النسخ الاحتياطي السحابي غير متاح الآن.";
  String backupKept(String target) => "نسختك الاحتياطية في $target محفوظة";
  String get backupRestore => "استعادة";
  String get targetIcloud => "iCloud";
  String get targetDrive => "Google Drive";
  String get backupTargetRow => "النسخ الاحتياطي إلى";
  String get statusOff => "متوقف";
  String get statusNever => "لا توجد نسخة احتياطية بعد";
  String get statusSyncing => "جارٍ النسخ الاحتياطي…";
  String statusProgress(String done, String total) =>
      "جارٍ نسخ $done من $total ملف";
  String statusSynced(String when) => "آخر نسخة احتياطية $when";
  String statusStale(String when) =>
      "آخر نسخة احتياطية $when. مرّ أكثر من أسبوع، فانسخ احتياطيًا الآن.";
  String get statusOffline => "لا يوجد اتصال. سيتم النسخ عند الاتصال.";
  String get statusError => "لم تكتمل آخر نسخة احتياطية. ستُعاد المحاولة.";
  String statusQuotaFull(String target) =>
      "مساحة $target ممتلئة. أفرغ بعض المساحة ثم أعد النسخ الاحتياطي.";
  String get statusOwnedElsewhere =>
      "هذه النسخة الاحتياطية مستخدمة من هاتف آخر.";
  String get statusNeedsPassword => "أضف كلمة مرور لبدء النسخ الاحتياطي.";
  String statusLowSpace(String size) =>
      "أفرغ $size على هذا الهاتف لإجراء النسخ الاحتياطي.";
  String get statusPaused => "النسخ الاحتياطي متوقف مؤقتًا.";
  String get agoNow => "الآن";
  String agoMinutes(String n) => "قبل $n د";
  String agoHours(String n) => "قبل $n س";
  String agoDays(String n) => "قبل $n ي";
  String get backUpSeparately => "نسخ هذا الهاتف احتياطيًا بشكل منفصل";
  String get backupNotRun => "لم يتم تشغيل النسخ الاحتياطي.";
  String get cellularTitle => "استخدام بيانات الجوال";
  String get cellularSub => "إيقاف: تنتظر النسخ التلقائية شبكة Wi-Fi.";
  String get passwordRow => "كلمة مرور النسخ الاحتياطي";
  String get passwordNotSet => "غير محددة";
  String get passwordIsSet => "محددة";
  String get passwordAdd => "إضافة كلمة مرور";
  String get passwordChange => "تغيير كلمة المرور";
  String get passwordRemove => "إزالة كلمة المرور";
  String get passwordSaved => "تم حفظ كلمة المرور";
  String get passwordRemoved => "تمت إزالة كلمة المرور";
  String get passwordSheetTitle => "كلمة مرور النسخ الاحتياطي";
  String get passwordRequiredBody =>
      "اختر كلمة مرور لحماية نسختك الاحتياطية. ستحتاج إليها للاستعادة على هاتف جديد، ولا يستطيع بلسم إعادة تعيينها.";
  String get passwordOptionalBody =>
      "أضف كلمة مرور لتتمكن من الاستعادة حتى لو فقدت الوصول إلى سلسلة مفاتيح iCloud. لا يستطيع بلسم إعادة تعيينها.";
  String get passwordField => "كلمة المرور";
  String get passwordConfirmField => "تأكيد كلمة المرور";
  String passwordTooShort(String min) => "استخدم $min أحرف على الأقل.";
  String get passwordMismatch => "كلمتا المرور غير متطابقتين.";
  String get passwordSave => "حفظ كلمة المرور";
  String get passwordSkip => "تخطّي";
  String get passwordCancel => "إلغاء";
  String get bannerPassword =>
      "أضف كلمة مرور لتتمكن من الاستعادة حتى لو فقدت الوصول إلى سلسلة مفاتيح iCloud.";
  String get bannerAdd => "إضافة كلمة مرور";
  String get bannerDismiss => "إخفاء";
  String get deleteBackup => "حذف النسخة الاحتياطية";
  String deleteBackupTitle(String target) =>
      "حذف النسخة الاحتياطية في $target؟";
  String get deleteBackupBody =>
      "تبقى بياناتك على هذا الهاتف. لا يمكن التراجع عن هذا.";
  String get deleteBackupConfirm => "حذف";
  String get deleteBackupDone => "تم حذف النسخة الاحتياطية";
  String get stopTitle => "إيقاف النسخ الاحتياطي؟";
  String stopBody(String target) =>
      "لن تُنسخ التغييرات الجديدة احتياطيًا إلى $target. تبقى بياناتك على هذا الهاتف.";
  String stopDeleteBody(String target) =>
      "هل تريد حذف النسخة في $target أيضًا؟ تبقى بياناتك على هذا الهاتف.";
  String get stopConfirm => "إيقاف النسخ الاحتياطي";
  String get keep => "إبقاء";
  String get cancel => "إلغاء";
  String get backingUp => "جارٍ النسخ الاحتياطي…";
  String get backupComplete => "اكتمل النسخ الاحتياطي";
  String get backupFailed => "لم يكتمل النسخ الاحتياطي.";
  String get replaceTitle => "استبدال نسختك الاحتياطية؟";
  String replaceBody(String date) =>
      "ستُستبدل نسختك الاحتياطية من $date. هل تريد استعادتها بدلًا من ذلك؟";
  String get replaceConfirm => "استبدال";
  String get switchDeleteBody =>
      "تُنسخ بياناتك إلى المكان الجديد أولًا. يمكنك إبقاء النسخة القديمة أو حذفها.";
  String erasedOld(String target) =>
      "حُذفت النسخة القديمة في $target لأن حسابًا أزلته كان لا يزال يجب محوه منها.";
  String get switchFailed => "لم تُنقل النسخة الاحتياطية. تبقى حيث كانت.";
  String get connectDrive => "ربط Google Drive";
  String get driveNotConnected => "لم يُربط Google Drive. لم يتغيّر شيء.";
  String get restoreFromDrive => "الاستعادة من Google Drive";
  String get restoreTitle => "الاستعادة من نسخة احتياطية";
  String get finishRestore => "إكمال الاستعادة";
  String get finishRestoreSub => "لم تكتمل استعادة على هذا الهاتف";
  String get consentDeclinedNote =>
      "انسخ يومياتك احتياطيًا إلى سحابتك الخاصة، مشفّرة بالكامل، ليتمكن هاتف جديد من استعادتها.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'account':
        return account;
      case 'handle':
        return handle;
      case 'backupTitle':
        return backupTitle;
      case 'backupStatus':
        return backupStatus;
      case 'backupNow':
        return backupNow;
      case 'confirmIdentityTitle':
        return confirmIdentityTitle;
      case 'confirmIdentityBody':
        return confirmIdentityBody;
      case 'privacyDisclosureTitle':
        return privacyDisclosureTitle;
      case 'privacyDisclosureBody':
        return privacyDisclosureBody;
      case 'iUnderstand':
        return iUnderstand;
      case 'loadError':
        return loadError;
      case 'noAccount':
        return noAccount;
      case 'countryWarning':
        return countryWarning;
      case 'languageIntro':
        return languageIntro;
      case 'handleFormatHint':
        return handleFormatHint;
      case 'handleCheckFailed':
        return handleCheckFailed;
      case 'claimTitle':
        return claimTitle;
      case 'claimIntro':
        return claimIntro;
      case 'suggestions':
        return suggestions;
      case 'claimAction':
        return claimAction;
      case 'sectionAccount':
        return sectionAccount;
      case 'sectionBackup':
        return sectionBackup;
      case 'sectionPrivacy':
        return sectionPrivacy;
      case 'sectionEmergency':
        return sectionEmergency;
      case 'rowHandle':
        return rowHandle;
      case 'notSet':
        return notSet;
      case 'rowSessions':
        return rowSessions;
      case 'rowDeleteAccount':
        return rowDeleteAccount;
      case 'rowEmergencyCard':
        return rowEmergencyCard;
      case 'notAvailableYet':
        return notAvailableYet;
      case 'backupExplainer':
        return backupExplainer;
      case 'backupSwitch':
        return backupSwitch;
      case 'backupOffNote':
        return backupOffNote;
      case 'backupUnavailable':
        return backupUnavailable;
      case 'backupKept':
        return backupKept;
      case 'backupRestore':
        return backupRestore;
      case 'targetIcloud':
        return targetIcloud;
      case 'targetDrive':
        return targetDrive;
      case 'backupTargetRow':
        return backupTargetRow;
      case 'statusOff':
        return statusOff;
      case 'statusNever':
        return statusNever;
      case 'statusSyncing':
        return statusSyncing;
      case 'statusProgress':
        return statusProgress;
      case 'statusSynced':
        return statusSynced;
      case 'statusStale':
        return statusStale;
      case 'statusOffline':
        return statusOffline;
      case 'statusError':
        return statusError;
      case 'statusQuotaFull':
        return statusQuotaFull;
      case 'statusOwnedElsewhere':
        return statusOwnedElsewhere;
      case 'statusNeedsPassword':
        return statusNeedsPassword;
      case 'statusLowSpace':
        return statusLowSpace;
      case 'statusPaused':
        return statusPaused;
      case 'agoNow':
        return agoNow;
      case 'agoMinutes':
        return agoMinutes;
      case 'agoHours':
        return agoHours;
      case 'agoDays':
        return agoDays;
      case 'backUpSeparately':
        return backUpSeparately;
      case 'backupNotRun':
        return backupNotRun;
      case 'cellularTitle':
        return cellularTitle;
      case 'cellularSub':
        return cellularSub;
      case 'passwordRow':
        return passwordRow;
      case 'passwordNotSet':
        return passwordNotSet;
      case 'passwordIsSet':
        return passwordIsSet;
      case 'passwordAdd':
        return passwordAdd;
      case 'passwordChange':
        return passwordChange;
      case 'passwordRemove':
        return passwordRemove;
      case 'passwordSaved':
        return passwordSaved;
      case 'passwordRemoved':
        return passwordRemoved;
      case 'passwordSheetTitle':
        return passwordSheetTitle;
      case 'passwordRequiredBody':
        return passwordRequiredBody;
      case 'passwordOptionalBody':
        return passwordOptionalBody;
      case 'passwordField':
        return passwordField;
      case 'passwordConfirmField':
        return passwordConfirmField;
      case 'passwordTooShort':
        return passwordTooShort;
      case 'passwordMismatch':
        return passwordMismatch;
      case 'passwordSave':
        return passwordSave;
      case 'passwordSkip':
        return passwordSkip;
      case 'passwordCancel':
        return passwordCancel;
      case 'bannerPassword':
        return bannerPassword;
      case 'bannerAdd':
        return bannerAdd;
      case 'bannerDismiss':
        return bannerDismiss;
      case 'deleteBackup':
        return deleteBackup;
      case 'deleteBackupTitle':
        return deleteBackupTitle;
      case 'deleteBackupBody':
        return deleteBackupBody;
      case 'deleteBackupConfirm':
        return deleteBackupConfirm;
      case 'deleteBackupDone':
        return deleteBackupDone;
      case 'stopTitle':
        return stopTitle;
      case 'stopBody':
        return stopBody;
      case 'stopDeleteBody':
        return stopDeleteBody;
      case 'stopConfirm':
        return stopConfirm;
      case 'keep':
        return keep;
      case 'cancel':
        return cancel;
      case 'backingUp':
        return backingUp;
      case 'backupComplete':
        return backupComplete;
      case 'backupFailed':
        return backupFailed;
      case 'replaceTitle':
        return replaceTitle;
      case 'replaceBody':
        return replaceBody;
      case 'replaceConfirm':
        return replaceConfirm;
      case 'switchDeleteBody':
        return switchDeleteBody;
      case 'erasedOld':
        return erasedOld;
      case 'switchFailed':
        return switchFailed;
      case 'connectDrive':
        return connectDrive;
      case 'driveNotConnected':
        return driveNotConnected;
      case 'restoreFromDrive':
        return restoreFromDrive;
      case 'restoreTitle':
        return restoreTitle;
      case 'finishRestore':
        return finishRestore;
      case 'finishRestoreSub':
        return finishRestoreSub;
      case 'consentDeclinedNote':
        return consentDeclinedNote;
      default:
        return super[key];
    }
  }
}

class AccountMessages_ar extends AccountMessages {
  final Messages_ar _parent;
  const AccountMessages_ar(this._parent) : super(_parent);
  String get settings => "الإعدادات";
  String get country => "الدولة";
  String get language => "اللغة";
  String get offline => "لا يوجد اتصال. هذا يحتاج إلى إنترنت.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'settings':
        return settings;
      case 'country':
        return country;
      case 'language':
        return language;
      case 'offline':
        return offline;
      default:
        return super[key];
    }
  }
}

class HandleMessages_ar extends HandleMessages {
  final Messages_ar _parent;
  const HandleMessages_ar(this._parent) : super(_parent);
  String get title => "اختر المعرّف الخاص بك";
  String get available => "متاح";
  String get taken => "مستخدم بالفعل";
  String get invalid => "معرّف غير صالح";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'available':
        return available;
      case 'taken':
        return taken;
      case 'invalid':
        return invalid;
      default:
        return super[key];
    }
  }
}
