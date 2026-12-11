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
  CountryMessages_ar get country => CountryMessages_ar(this);
  EmailMessages_ar get email => EmailMessages_ar(this);
  OtpMessages_ar get otp => OtpMessages_ar(this);
  SocialMessages_ar get social => SocialMessages_ar(this);
  IdentityMessages_ar get identity => IdentityMessages_ar(this);
  LockoutMessages_ar get lockout => LockoutMessages_ar(this);
  String errorLockedFor(int seconds) =>
      "محاولات كثيرة. حاول مجددًا بعد ${_plural(seconds, one: 'ثانية واحدة', two: 'ثانيتين', few: '$seconds ثوانٍ', many: '$seconds ثانية', other: '$seconds ثانية')}.";
  String get errorInvalidRequest =>
      "هناك شيء غير صحيح فيما أدخلته. راجعه وحاول مجددًا.";
  String get errorUnauthorized => "سجّل الدخول مرة أخرى.";
  String get errorForbidden => "ليس لديك صلاحية الوصول إلى هذا.";
  String get errorNotFound => "لم نتمكن من العثور على ذلك.";
  String get errorConflict =>
      "هذا موجود بالفعل. جرّب تسجيل الدخول بدلًا من ذلك.";
  String get errorValidation => "بعض البيانات غير صحيحة. راجعها وحاول مجددًا.";
  String get errorLocked => "محاولات كثيرة. انتظر قليلًا ثم حاول مجددًا.";
  String get errorRateLimited => "محاولات كثيرة. انتظر لحظة ثم حاول مجددًا.";
  String get errorServer => "حدث خطأ من جانبنا. حاول مرة أخرى بعد بضع دقائق.";
  String get errorOtpExpired => "انتهت صلاحية الرمز. اطلب رمزًا جديدًا.";
  String get errorOtpInvalid => "الرمز غير صحيح. راجعه وحاول مجددًا.";
  String get errorUnexpected => "حدث خطأ ما. حاول مرة أخرى.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'country':
        return country;
      case 'email':
        return email;
      case 'otp':
        return otp;
      case 'social':
        return social;
      case 'identity':
        return identity;
      case 'lockout':
        return lockout;
      case 'errorLockedFor':
        return errorLockedFor;
      case 'errorInvalidRequest':
        return errorInvalidRequest;
      case 'errorUnauthorized':
        return errorUnauthorized;
      case 'errorForbidden':
        return errorForbidden;
      case 'errorNotFound':
        return errorNotFound;
      case 'errorConflict':
        return errorConflict;
      case 'errorValidation':
        return errorValidation;
      case 'errorLocked':
        return errorLocked;
      case 'errorRateLimited':
        return errorRateLimited;
      case 'errorServer':
        return errorServer;
      case 'errorOtpExpired':
        return errorOtpExpired;
      case 'errorOtpInvalid':
        return errorOtpInvalid;
      case 'errorUnexpected':
        return errorUnexpected;
      default:
        return super[key];
    }
  }
}

class CountryMessages_ar extends CountryMessages {
  final Messages_ar _parent;
  const CountryMessages_ar(this._parent) : super(_parent);
  String get title => "اختر دولتك";
  String get search => "ابحث عن الدول";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'search':
        return search;
      default:
        return super[key];
    }
  }
}

class EmailMessages_ar extends EmailMessages {
  final Messages_ar _parent;
  const EmailMessages_ar(this._parent) : super(_parent);
  String get title => "أدخل بريدك الإلكتروني";
  String get label => "البريد الإلكتروني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'label':
        return label;
      default:
        return super[key];
    }
  }
}

class OtpMessages_ar extends OtpMessages {
  final Messages_ar _parent;
  const OtpMessages_ar(this._parent) : super(_parent);
  String get title => "أدخل رمز التحقق";
  String get subtitle => "أرسلنا رمزًا إلى بريدك الإلكتروني";
  ErrorOtpMessages_ar get error => ErrorOtpMessages_ar(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'subtitle':
        return subtitle;
      case 'error':
        return error;
      default:
        return super[key];
    }
  }
}

class ErrorOtpMessages_ar extends ErrorOtpMessages {
  final OtpMessages_ar _parent;
  const ErrorOtpMessages_ar(this._parent) : super(_parent);
  String get invalid => "الرمز غير صحيح. راجعه وحاول مجددًا.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'invalid':
        return invalid;
      default:
        return super[key];
    }
  }
}

class SocialMessages_ar extends SocialMessages {
  final Messages_ar _parent;
  const SocialMessages_ar(this._parent) : super(_parent);
  String get title => "تابع باستخدام";
  String get subtitle => "استخدم حساب Google أو Apple لتسجيل الدخول بأمان.";
  String get google => "المتابعة باستخدام Google";
  String get apple => "المتابعة باستخدام Apple";
  ErrorSocialMessages_ar get error => ErrorSocialMessages_ar(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'subtitle':
        return subtitle;
      case 'google':
        return google;
      case 'apple':
        return apple;
      case 'error':
        return error;
      default:
        return super[key];
    }
  }
}

class ErrorSocialMessages_ar extends ErrorSocialMessages {
  final SocialMessages_ar _parent;
  const ErrorSocialMessages_ar(this._parent) : super(_parent);
  String get google => "تعذّر تسجيل الدخول عبر Google. حاول مرة أخرى.";
  String get googleToken =>
      "تعذّر الحصول على رمز تسجيل الدخول من Google. حاول مرة أخرى.";
  String get apple => "تعذّر تسجيل الدخول عبر Apple. حاول مرة أخرى.";
  String get appleToken =>
      "تعذّر الحصول على رمز تسجيل الدخول من Apple. حاول مرة أخرى.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'google':
        return google;
      case 'googleToken':
        return googleToken;
      case 'apple':
        return apple;
      case 'appleToken':
        return appleToken;
      default:
        return super[key];
    }
  }
}

class IdentityMessages_ar extends IdentityMessages {
  final Messages_ar _parent;
  const IdentityMessages_ar(this._parent) : super(_parent);
  String get inUse =>
      "هذا الحساب مستخدم بالفعل مع حساب آخر في بلسم. سجّل الدخول به هناك، أو استخدم حسابًا مختلفًا.";
  String get alreadyLinked =>
      "حساب آخر من نفس خدمة تسجيل الدخول متصل بالفعل. افصله أولًا.";
  String get lastMethod =>
      "لا يمكنك فصل طريقتك الوحيدة لتسجيل الدخول. اربط طريقة أخرى أولًا.";
  String get unavailable => "طريقة تسجيل الدخول هذه غير متاحة حاليًا.";
  String get emailInUse =>
      "هذا البريد الإلكتروني مستخدم لتسجيل الدخول إلى حساب آخر في بلسم. استخدم بريدًا مختلفًا.";
  String get invalidCode =>
      "الرمز غير صحيح أو انتهت صلاحيته. تحقّق منه، أو اطلب رمزًا جديدًا.";
  String get weakPassword => "استخدم 8 أحرف على الأقل لكلمة المرور.";
  String get invalidEmail => "أدخل عنوان بريد إلكتروني صحيحًا.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'inUse':
        return inUse;
      case 'alreadyLinked':
        return alreadyLinked;
      case 'lastMethod':
        return lastMethod;
      case 'unavailable':
        return unavailable;
      case 'emailInUse':
        return emailInUse;
      case 'invalidCode':
        return invalidCode;
      case 'weakPassword':
        return weakPassword;
      case 'invalidEmail':
        return invalidEmail;
      default:
        return super[key];
    }
  }
}

class LockoutMessages_ar extends LockoutMessages {
  final Messages_ar _parent;
  const LockoutMessages_ar(this._parent) : super(_parent);
  String get title => "محاولات كثيرة جدًا";
  String get body =>
      "محاولات كثيرة. تم إيقاف حسابك مؤقتًا. حاول مرة أخرى لاحقًا.";
  String get retry => "حاول مرة أخرى";
  String get needHelp => "تحتاج مساعدة؟";
  String contactSupport(String email) => "راسل $email";
  String get serviceStatus => "تحقق من حالة الخدمة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'body':
        return body;
      case 'retry':
        return retry;
      case 'needHelp':
        return needHelp;
      case 'contactSupport':
        return contactSupport;
      case 'serviceStatus':
        return serviceStatus;
      default:
        return super[key];
    }
  }
}
