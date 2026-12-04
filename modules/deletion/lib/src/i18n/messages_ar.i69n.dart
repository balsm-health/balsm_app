// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'messages.i69n.dart';

String get _languageCode => 'ar';
String get _localeName => 'ar';

String _plural(int count,
        {String? zero,
        String? one,
        String? two,
        String? few,
        String? many,
        String? other}) =>
    i69n.plural(count, _languageCode,
        zero: zero, one: one, two: two, few: few, many: many, other: other);

class Messages_ar extends Messages {
  const Messages_ar();
  String get title => "حذف الحساب";
  String get confirm => "تأكيد الحذف";
  String get cancelled => "تم إلغاء الحذف";
  String get publicTitle => "حذف حسابك";
  String get verifyHeading => "تأكيد هويتك";
  String get verifyBody =>
      "نرسل رمزًا لمرة واحدة حتى لا يتمكن غيرك من حذف حسابك.";
  String get verifyContinue => "متابعة";
  String get sendCode => "أرسل لي رمزًا";
  String get sendCodeAgain => "أرسل رمزًا جديدًا";
  String get otpLabel => "الرمز لمرة واحدة";
  String get publicCancelTitle => "إلغاء حذف الحساب";
  String get publicCancelAction => "إلغاء الحذف";
  String get dataHeading => "ما الذي يحدث لبياناتك";
  String get dataIntro =>
      "حذف حسابك نهائي. إليك بالضبط ما يُحتفظ به وما يُحذف وما يُمسح.";
  String get columnRetained => "يُحتفظ به";
  String get columnDeleted => "يُحذف";
  String get columnWiped => "يُمسح";
  String get itemDisclosureRecord => "سجل الإفصاح";
  String get itemDeletionLog => "سجل الحذف";
  String get itemAccount => "الحساب";
  String get itemHandle => "اسم المستخدم";
  String get itemSessions => "الجلسات";
  String get itemCareTeamCloud => "فريق الرعاية (النسخة السحابية)";
  String get itemPhiDevice => "كل البيانات الصحية على الجهاز";
  String get itemCareTeam => "فريق الرعاية";
  String get itemPhiServer => "كل البيانات الصحية على الخادم (بعد فترة السماح)";
  String get requestDeletion => "طلب حذف الحساب";
  String get safeBody => "حسابك بأمان. لم يُحذف أي شيء.";
  String get returnHome => "العودة إلى الرئيسية";
  String get scheduledTitle => "تمت جدولة الحذف";
  String get areYouSure => "هل أنت متأكد؟";
  String get scheduledBody => "لا يزال بإمكانك الإلغاء حتى تنتهي فترة السماح.";
  String get confirmBody =>
      "سيؤدي هذا إلى جدولة حذف حسابك نهائيًا. يمكنك الإلغاء في أي وقت قبل انتهاء فترة السماح.";
  String get confirmAction => "نعم، احذف حسابي";
  String get checkEmailTitle => "تحقق من بريدك الإلكتروني لتأكيد حذف حسابك";
  String get checkEmailBody =>
      "أرسلنا رابطًا إلى بريدك الإلكتروني. لا تتم جدولة حذف حسابك إلا بعد فتحه والتأكيد. يعمل الرابط مرة واحدة وتنتهي صلاحيته خلال ٢٤ ساعة.";
  String get deleteNowAction => "احذف الآن (تطوير)";
  String get deleteNowTitle => "حذف هذا الحساب الآن؟";
  String get deleteNowBody =>
      "لإصدارات التطوير فقط. يُمحى الحساب وكل ما على خوادم بلسم فورًا، دون فترة سماح ودون إمكانية التراجع.";
  String get deleteNowConfirm => "احذف الآن";
  String get deleteNowUnavailable => "هذا الخادم لا يسمح بالحذف الفوري";
  String get scheduledFor => "موعد الحذف";
  String get graceEnded => "انتهت فترة السماح";
  String remainingDays(int days, int hours) =>
      "متبقٍ ${_plural(days, one: 'يوم واحد', two: 'يومان', few: '$days أيام', many: '$days يومًا', other: '$days يوم')} و${_plural(hours, zero: '0 ساعة', one: 'ساعة واحدة', two: 'ساعتان', few: '$hours ساعات', many: '$hours ساعة', other: '$hours ساعة')}";
  String remainingTime(int hours, int minutes, int seconds) =>
      "متبقٍ $hours س $minutes د $seconds ث";
  String get welcomeBack => "مرحبًا بعودتك";
  String scheduledOn(String date) => "حسابك مجدول للحذف في $date.";
  String get changedMind => "غيّرت رأيك؟ يمكنك إلغاء الحذف والاحتفاظ بحسابك.";
  String get soon => "قريبًا";
  String get publicConfirmBody =>
      "سيؤدي هذا إلى جدولة حذف حسابك نهائيًا. يمكنك الإلغاء خلال فترة السماح.";
  String deletedOn(String date) => "سيُحذف حسابك نهائيًا في $date.";
  String get reauthTitle => "تأكيد هويتك";
  String get reauthBody => "لحمايتك، سجّل الدخول مرة أخرى قبل حذف حسابك.";
  String get reauthPasswordLabel => "كلمة المرور";
  String get reauthShowPassword => "إظهار كلمة المرور";
  String get reauthHidePassword => "إخفاء كلمة المرور";
  String get reauthContinue => "متابعة";
  String get reauthOr => "أو";
  String get reauthApple => "المتابعة باستخدام Apple";
  String get reauthGoogle => "المتابعة باستخدام Google";
  String get reauthSocialFailed => "تعذّر تأكيد تسجيل الدخول. حاول مرة أخرى.";
  String get reauthFailed =>
      "لم يتطابق ذلك مع حسابك. تحقّق من كلمة المرور، أو تابع بالحساب الذي سجّلت به.";
  String get reauthRequired => "سجّل الدخول مرة أخرى لتأكيد هويتك.";
  String get tooManyAttempts =>
      "محاولات كثيرة. انتظر بضع دقائق ثم حاول مرة أخرى.";
  String checkEmailSentTo(String email) =>
      "أرسلنا رابطًا إلى $email. لن يُجدوَل حذف حسابك إلا بعد فتحه وتأكيده. يعمل الرابط مرة واحدة وتنتهي صلاحيته خلال 24 ساعة.";
  String get resendEmail => "إعادة إرسال الرسالة";
  String resendIn(String time) => "إعادة الإرسال بعد $time";
  String get resendSent => "أرسلنا رابطًا جديدًا. الرابط السابق لم يعد يعمل.";
  String get resendLimited => "طلبت عدة رسائل. حاول لاحقًا.";
  String get cancelRequest => "إلغاء الطلب";
  String get viewRequest => "عرض طلب الحذف";
  String get linkConfirmTitle => "تأكيد حذف الحساب";
  String get linkConfirmBody =>
      "يبدأ التأكيد فترة السماح. يُحذف حسابك عند انتهائها ما لم تُلغِ الطلب قبل ذلك.";
  String get linkConfirmedTitle => "تم تأكيد الحذف";
  String get linkExpired =>
      "انتهت صلاحية هذا الرابط أو سبق استخدامه. اطلب الحذف مرة أخرى من التطبيق.";
  String get linkFailed => "تعذّر التأكيد هنا. يمكنك الإكمال في المتصفح.";
  String get openInBrowser => "الفتح في المتصفح";
  String get genericError => "حدث خطأ ما. حاول مرة أخرى.";
  String get offlineError => "أنت غير متصل. تحقّق من الاتصال وحاول مرة أخرى.";
  String get linkCancelTitle => "هل تريد الاحتفاظ بحسابك؟";
  String get linkCancelBody =>
      "يؤدي هذا إلى إلغاء طلب الحذف، ولن يُحذف أي شيء. إذا لم تطلب حذف حسابك، فغيّر كلمة المرور.";
  String get keepAccount => "الاحتفاظ بحسابي";
  String get reauthEmailCode => "أرسل لي رمزًا بالبريد الإلكتروني";
  String reauthCodeSentTo(String email) =>
      "أرسلنا رمزًا من 6 أرقام إلى $email. يعمل الرمز لمدة 10 دقائق.";
  String get reauthCodeSent =>
      "أرسلنا رمزًا من 6 أرقام إلى بريدك الإلكتروني. يعمل الرمز لمدة 10 دقائق.";
  String get reauthCodeLabel => "الرمز المكوّن من 6 أرقام";
  String get reauthResendCode => "إعادة إرسال الرمز";
  String reauthResendCodeIn(String time) => "إعادة إرسال الرمز بعد $time";
  String get reauthNoEmail =>
      "لا يوجد بريد إلكتروني في هذا الحساب لإرسال رمز إليه.";
  String get reauthUnavailable =>
      "لا يمكن تأكيد تسجيل دخولك على هذا الجهاز. جرّب على الجهاز الذي تسجّل الدخول منه.";
  String get scheduledDateUnknown => "سيُحذف حسابك عند انتهاء فترة السماح.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'confirm':
        return confirm;
      case 'cancelled':
        return cancelled;
      case 'publicTitle':
        return publicTitle;
      case 'verifyHeading':
        return verifyHeading;
      case 'verifyBody':
        return verifyBody;
      case 'verifyContinue':
        return verifyContinue;
      case 'sendCode':
        return sendCode;
      case 'sendCodeAgain':
        return sendCodeAgain;
      case 'otpLabel':
        return otpLabel;
      case 'publicCancelTitle':
        return publicCancelTitle;
      case 'publicCancelAction':
        return publicCancelAction;
      case 'dataHeading':
        return dataHeading;
      case 'dataIntro':
        return dataIntro;
      case 'columnRetained':
        return columnRetained;
      case 'columnDeleted':
        return columnDeleted;
      case 'columnWiped':
        return columnWiped;
      case 'itemDisclosureRecord':
        return itemDisclosureRecord;
      case 'itemDeletionLog':
        return itemDeletionLog;
      case 'itemAccount':
        return itemAccount;
      case 'itemHandle':
        return itemHandle;
      case 'itemSessions':
        return itemSessions;
      case 'itemCareTeamCloud':
        return itemCareTeamCloud;
      case 'itemPhiDevice':
        return itemPhiDevice;
      case 'itemCareTeam':
        return itemCareTeam;
      case 'itemPhiServer':
        return itemPhiServer;
      case 'requestDeletion':
        return requestDeletion;
      case 'safeBody':
        return safeBody;
      case 'returnHome':
        return returnHome;
      case 'scheduledTitle':
        return scheduledTitle;
      case 'areYouSure':
        return areYouSure;
      case 'scheduledBody':
        return scheduledBody;
      case 'confirmBody':
        return confirmBody;
      case 'confirmAction':
        return confirmAction;
      case 'checkEmailTitle':
        return checkEmailTitle;
      case 'checkEmailBody':
        return checkEmailBody;
      case 'deleteNowAction':
        return deleteNowAction;
      case 'deleteNowTitle':
        return deleteNowTitle;
      case 'deleteNowBody':
        return deleteNowBody;
      case 'deleteNowConfirm':
        return deleteNowConfirm;
      case 'deleteNowUnavailable':
        return deleteNowUnavailable;
      case 'scheduledFor':
        return scheduledFor;
      case 'graceEnded':
        return graceEnded;
      case 'remainingDays':
        return remainingDays;
      case 'remainingTime':
        return remainingTime;
      case 'welcomeBack':
        return welcomeBack;
      case 'scheduledOn':
        return scheduledOn;
      case 'changedMind':
        return changedMind;
      case 'soon':
        return soon;
      case 'publicConfirmBody':
        return publicConfirmBody;
      case 'deletedOn':
        return deletedOn;
      case 'reauthTitle':
        return reauthTitle;
      case 'reauthBody':
        return reauthBody;
      case 'reauthPasswordLabel':
        return reauthPasswordLabel;
      case 'reauthShowPassword':
        return reauthShowPassword;
      case 'reauthHidePassword':
        return reauthHidePassword;
      case 'reauthContinue':
        return reauthContinue;
      case 'reauthOr':
        return reauthOr;
      case 'reauthApple':
        return reauthApple;
      case 'reauthGoogle':
        return reauthGoogle;
      case 'reauthSocialFailed':
        return reauthSocialFailed;
      case 'reauthFailed':
        return reauthFailed;
      case 'reauthRequired':
        return reauthRequired;
      case 'tooManyAttempts':
        return tooManyAttempts;
      case 'checkEmailSentTo':
        return checkEmailSentTo;
      case 'resendEmail':
        return resendEmail;
      case 'resendIn':
        return resendIn;
      case 'resendSent':
        return resendSent;
      case 'resendLimited':
        return resendLimited;
      case 'cancelRequest':
        return cancelRequest;
      case 'viewRequest':
        return viewRequest;
      case 'linkConfirmTitle':
        return linkConfirmTitle;
      case 'linkConfirmBody':
        return linkConfirmBody;
      case 'linkConfirmedTitle':
        return linkConfirmedTitle;
      case 'linkExpired':
        return linkExpired;
      case 'linkFailed':
        return linkFailed;
      case 'openInBrowser':
        return openInBrowser;
      case 'genericError':
        return genericError;
      case 'offlineError':
        return offlineError;
      case 'linkCancelTitle':
        return linkCancelTitle;
      case 'linkCancelBody':
        return linkCancelBody;
      case 'keepAccount':
        return keepAccount;
      case 'reauthEmailCode':
        return reauthEmailCode;
      case 'reauthCodeSentTo':
        return reauthCodeSentTo;
      case 'reauthCodeSent':
        return reauthCodeSent;
      case 'reauthCodeLabel':
        return reauthCodeLabel;
      case 'reauthResendCode':
        return reauthResendCode;
      case 'reauthResendCodeIn':
        return reauthResendCodeIn;
      case 'reauthNoEmail':
        return reauthNoEmail;
      case 'reauthUnavailable':
        return reauthUnavailable;
      case 'scheduledDateUnknown':
        return scheduledDateUnknown;
      default:
        return super[key];
    }
  }
}
