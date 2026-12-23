// ignore_for_file: unused_element, unused_field, camel_case_types, annotate_overrides, prefer_single_quotes
// GENERATED FILE, do not edit!
// dart format off
import 'package:i69n/i69n.dart' as i69n;
import 'messages.i69n.dart';

String get _languageCode => 'ar';
String get _localeName => 'ar';

class Messages_ar extends Messages {
  const Messages_ar();
  StatusMessages_ar get status => StatusMessages_ar(this);
  CommonMessages_ar get common => CommonMessages_ar(this);
  ErrorMessages_ar get error => ErrorMessages_ar(this);
  MediaMessages_ar get media => MediaMessages_ar(this);
  NotfoundMessages_ar get notfound => NotfoundMessages_ar(this);
  CountryMessages_ar get country => CountryMessages_ar(this);
  LanguageMessages_ar get language => LanguageMessages_ar(this);
  RelationMessages_ar get relation => RelationMessages_ar(this);
  String get nav_home => "الرئيسية";
  String get nav_card => "البطاقة";
  String get nav_meds => "الأدوية";
  String get nav_sessions => "الأجهزة";
  String get nav_settings => "الإعدادات";
  String get trust_on_device => "على الجهاز";
  String get trust_private => "خاص";
  String get trust_offline => "يعمل دون اتصال";
  String get backup_save_title => "احفظ رمز الاسترداد";
  String get backup_save_body =>
      "هذا الرمز وحده يعيد بياناتك الصحية إلى جهاز جديد. اكتبه واحفظه في مكان آمن. إذا فقدته، لا يمكننا استرجاعه.";
  String get backup_saved => "حفظته";
  String get restore_title => "استعادة بياناتك؟";
  String get restore_body =>
      "وجدنا نسخة احتياطية في حسابك السحابي. أدخل رمز الاسترداد لاستعادة ملفك الصحي وأدويتك وسجلك.";
  String get restore_code_label => "رمز الاسترداد";
  String get restore_error =>
      "الرمز غير صحيح أو لا توجد نسخة احتياطية. حاول مرة أخرى.";
  String get restore_action => "استعادة";
  String get calendar_months =>
      "يناير|فبراير|مارس|أبريل|مايو|يونيو|يوليو|أغسطس|سبتمبر|أكتوبر|نوفمبر|ديسمبر";
  String get calendar_weekdays => "أحد|اثنين|ثلاثاء|أربعاء|خميس|جمعة|سبت";
  String get calendar_weekdays_full =>
      "الأحد|الاثنين|الثلاثاء|الأربعاء|الخميس|الجمعة|السبت";
  String get calendar_prev_month => "الشهر السابق";
  String get calendar_next_month => "الشهر التالي";
  String get calendar_choose_year => "اختيار السنة";
  String get sheet_scrim => "إغلاق النافذة";
  String step_of(int current, int total) => "الخطوة $current من $total";
  String otp_digit(int current, int total) => "الرقم $current من $total";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'status':
        return status;
      case 'common':
        return common;
      case 'error':
        return error;
      case 'media':
        return media;
      case 'notfound':
        return notfound;
      case 'country':
        return country;
      case 'language':
        return language;
      case 'relation':
        return relation;
      case 'nav_home':
        return nav_home;
      case 'nav_card':
        return nav_card;
      case 'nav_meds':
        return nav_meds;
      case 'nav_sessions':
        return nav_sessions;
      case 'nav_settings':
        return nav_settings;
      case 'trust_on_device':
        return trust_on_device;
      case 'trust_private':
        return trust_private;
      case 'trust_offline':
        return trust_offline;
      case 'backup_save_title':
        return backup_save_title;
      case 'backup_save_body':
        return backup_save_body;
      case 'backup_saved':
        return backup_saved;
      case 'restore_title':
        return restore_title;
      case 'restore_body':
        return restore_body;
      case 'restore_code_label':
        return restore_code_label;
      case 'restore_error':
        return restore_error;
      case 'restore_action':
        return restore_action;
      case 'calendar_months':
        return calendar_months;
      case 'calendar_weekdays':
        return calendar_weekdays;
      case 'calendar_weekdays_full':
        return calendar_weekdays_full;
      case 'calendar_prev_month':
        return calendar_prev_month;
      case 'calendar_next_month':
        return calendar_next_month;
      case 'calendar_choose_year':
        return calendar_choose_year;
      case 'sheet_scrim':
        return sheet_scrim;
      case 'step_of':
        return step_of;
      case 'otp_digit':
        return otp_digit;
      default:
        return super[key];
    }
  }
}

class StatusMessages_ar extends StatusMessages {
  final Messages_ar _parent;
  const StatusMessages_ar(this._parent) : super(_parent);
  String get title => "حالة الخدمة";
  String get operational => "الخدمة تعمل بشكل طبيعي";
  String get degraded => "الخدمة بطيئة";
  String get down => "انقطاع في الخدمة";
  String get unknown => "الحالة غير معروفة";
  String get incidents => "الأعطال";
  String get no_incidents => "لا توجد أعطال";
  String get incident => "عطل";
  String get unavailable => "الحالة غير متاحة";
  String get unavailable_body =>
      "تعذّر معرفة حالة الخدمة. تحتاج مساعدة؟ تواصل مع الدعم أدناه.";
  String get need_help => "تحتاج مساعدة؟";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'title':
        return title;
      case 'operational':
        return operational;
      case 'degraded':
        return degraded;
      case 'down':
        return down;
      case 'unknown':
        return unknown;
      case 'incidents':
        return incidents;
      case 'no_incidents':
        return no_incidents;
      case 'incident':
        return incident;
      case 'unavailable':
        return unavailable;
      case 'unavailable_body':
        return unavailable_body;
      case 'need_help':
        return need_help;
      default:
        return super[key];
    }
  }
}

class CommonMessages_ar extends CommonMessages {
  final Messages_ar _parent;
  const CommonMessages_ar(this._parent) : super(_parent);
  String get continue_ => "متابعة";
  String get back => "رجوع";
  String get cancel => "إلغاء";
  String get confirm => "تأكيد";
  String get next => "التالي";
  String get done => "تم";
  String get retry => "حاول مرة أخرى";
  String get save => "حفظ";
  String get delete => "حذف";
  String get close => "إغلاق";
  String get copy => "نسخ";
  String get skip => "تخطّي";
  String get clear => "مسح";
  String get dismiss => "تجاهل";
  String get loading => "جارٍ التحميل";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'continue_':
        return continue_;
      case 'back':
        return back;
      case 'cancel':
        return cancel;
      case 'confirm':
        return confirm;
      case 'next':
        return next;
      case 'done':
        return done;
      case 'retry':
        return retry;
      case 'save':
        return save;
      case 'delete':
        return delete;
      case 'close':
        return close;
      case 'copy':
        return copy;
      case 'skip':
        return skip;
      case 'clear':
        return clear;
      case 'dismiss':
        return dismiss;
      case 'loading':
        return loading;
      default:
        return super[key];
    }
  }
}

class ErrorMessages_ar extends ErrorMessages {
  final Messages_ar _parent;
  const ErrorMessages_ar(this._parent) : super(_parent);
  String get unknown => "حدث خطأ ما. حاول مرة أخرى.";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'unknown':
        return unknown;
      default:
        return super[key];
    }
  }
}

class MediaMessages_ar extends MediaMessages {
  final Messages_ar _parent;
  const MediaMessages_ar(this._parent) : super(_parent);
  String get unavailable => "الصورة غير متاحة";
  String get unavailable_retry => "الصورة غير متاحة. إعادة المحاولة";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'unavailable':
        return unavailable;
      case 'unavailable_retry':
        return unavailable_retry;
      default:
        return super[key];
    }
  }
}

class NotfoundMessages_ar extends NotfoundMessages {
  final Messages_ar _parent;
  const NotfoundMessages_ar(this._parent) : super(_parent);
  String get title => "الصفحة غير موجودة";
  String get body => "الصفحة التي تبحث عنها غير موجودة.";
  String get go_home => "العودة إلى الرئيسية";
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
      case 'go_home':
        return go_home;
      default:
        return super[key];
    }
  }
}

class CountryMessages_ar extends CountryMessages {
  final Messages_ar _parent;
  const CountryMessages_ar(this._parent) : super(_parent);
  EgCountryMessages_ar get eg => EgCountryMessages_ar(this);
  SaCountryMessages_ar get sa => SaCountryMessages_ar(this);
  AeCountryMessages_ar get ae => AeCountryMessages_ar(this);
  QaCountryMessages_ar get qa => QaCountryMessages_ar(this);
  KwCountryMessages_ar get kw => KwCountryMessages_ar(this);
  BhCountryMessages_ar get bh => BhCountryMessages_ar(this);
  OmCountryMessages_ar get om => OmCountryMessages_ar(this);
  JoCountryMessages_ar get jo => JoCountryMessages_ar(this);
  LbCountryMessages_ar get lb => LbCountryMessages_ar(this);
  MaCountryMessages_ar get ma => MaCountryMessages_ar(this);
  UsCountryMessages_ar get us => UsCountryMessages_ar(this);
  GbCountryMessages_ar get gb => GbCountryMessages_ar(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'eg':
        return eg;
      case 'sa':
        return sa;
      case 'ae':
        return ae;
      case 'qa':
        return qa;
      case 'kw':
        return kw;
      case 'bh':
        return bh;
      case 'om':
        return om;
      case 'jo':
        return jo;
      case 'lb':
        return lb;
      case 'ma':
        return ma;
      case 'us':
        return us;
      case 'gb':
        return gb;
      default:
        return super[key];
    }
  }
}

class EgCountryMessages_ar extends EgCountryMessages {
  final CountryMessages_ar _parent;
  const EgCountryMessages_ar(this._parent) : super(_parent);
  String get name => "مصر";
  String get demonym => "مصري";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class SaCountryMessages_ar extends SaCountryMessages {
  final CountryMessages_ar _parent;
  const SaCountryMessages_ar(this._parent) : super(_parent);
  String get name => "السعودية";
  String get demonym => "سعودي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class AeCountryMessages_ar extends AeCountryMessages {
  final CountryMessages_ar _parent;
  const AeCountryMessages_ar(this._parent) : super(_parent);
  String get name => "الإمارات";
  String get demonym => "إماراتي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class QaCountryMessages_ar extends QaCountryMessages {
  final CountryMessages_ar _parent;
  const QaCountryMessages_ar(this._parent) : super(_parent);
  String get name => "قطر";
  String get demonym => "قطري";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class KwCountryMessages_ar extends KwCountryMessages {
  final CountryMessages_ar _parent;
  const KwCountryMessages_ar(this._parent) : super(_parent);
  String get name => "الكويت";
  String get demonym => "كويتي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class BhCountryMessages_ar extends BhCountryMessages {
  final CountryMessages_ar _parent;
  const BhCountryMessages_ar(this._parent) : super(_parent);
  String get name => "البحرين";
  String get demonym => "بحريني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class OmCountryMessages_ar extends OmCountryMessages {
  final CountryMessages_ar _parent;
  const OmCountryMessages_ar(this._parent) : super(_parent);
  String get name => "عُمان";
  String get demonym => "عُماني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class JoCountryMessages_ar extends JoCountryMessages {
  final CountryMessages_ar _parent;
  const JoCountryMessages_ar(this._parent) : super(_parent);
  String get name => "الأردن";
  String get demonym => "أردني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class LbCountryMessages_ar extends LbCountryMessages {
  final CountryMessages_ar _parent;
  const LbCountryMessages_ar(this._parent) : super(_parent);
  String get name => "لبنان";
  String get demonym => "لبناني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class MaCountryMessages_ar extends MaCountryMessages {
  final CountryMessages_ar _parent;
  const MaCountryMessages_ar(this._parent) : super(_parent);
  String get name => "المغرب";
  String get demonym => "مغربي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class UsCountryMessages_ar extends UsCountryMessages {
  final CountryMessages_ar _parent;
  const UsCountryMessages_ar(this._parent) : super(_parent);
  String get name => "الولايات المتحدة";
  String get demonym => "أمريكي";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class GbCountryMessages_ar extends GbCountryMessages {
  final CountryMessages_ar _parent;
  const GbCountryMessages_ar(this._parent) : super(_parent);
  String get name => "المملكة المتحدة";
  String get demonym => "بريطاني";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      case 'demonym':
        return demonym;
      default:
        return super[key];
    }
  }
}

class LanguageMessages_ar extends LanguageMessages {
  final Messages_ar _parent;
  const LanguageMessages_ar(this._parent) : super(_parent);
  ArLanguageMessages_ar get ar => ArLanguageMessages_ar(this);
  EnLanguageMessages_ar get en => EnLanguageMessages_ar(this);
  FrLanguageMessages_ar get fr => FrLanguageMessages_ar(this);
  UrLanguageMessages_ar get ur => UrLanguageMessages_ar(this);
  FaLanguageMessages_ar get fa => FaLanguageMessages_ar(this);
  TrLanguageMessages_ar get tr => TrLanguageMessages_ar(this);
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'ar':
        return ar;
      case 'en':
        return en;
      case 'fr':
        return fr;
      case 'ur':
        return ur;
      case 'fa':
        return fa;
      case 'tr':
        return tr;
      default:
        return super[key];
    }
  }
}

class ArLanguageMessages_ar extends ArLanguageMessages {
  final LanguageMessages_ar _parent;
  const ArLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "العربية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class EnLanguageMessages_ar extends EnLanguageMessages {
  final LanguageMessages_ar _parent;
  const EnLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "الإنجليزية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class FrLanguageMessages_ar extends FrLanguageMessages {
  final LanguageMessages_ar _parent;
  const FrLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "الفرنسية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class UrLanguageMessages_ar extends UrLanguageMessages {
  final LanguageMessages_ar _parent;
  const UrLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "الأردية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class FaLanguageMessages_ar extends FaLanguageMessages {
  final LanguageMessages_ar _parent;
  const FaLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "الفارسية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class TrLanguageMessages_ar extends TrLanguageMessages {
  final LanguageMessages_ar _parent;
  const TrLanguageMessages_ar(this._parent) : super(_parent);
  String get name => "التركية";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'name':
        return name;
      default:
        return super[key];
    }
  }
}

class RelationMessages_ar extends RelationMessages {
  final Messages_ar _parent;
  const RelationMessages_ar(this._parent) : super(_parent);
  String get spouse => "زوج/زوجة";
  String get partner => "زوج/زوجة";
  String get parent => "أحد الوالدين";
  String get child => "ابن/ابنة";
  String get sibling => "أخ/أخت";
  String get grandparent => "جد/جدة";
  String get relative => "قريب";
  String get friend => "صديق";
  String get guardian => "ولي الأمر";
  String get caregiver => "مقدّم الرعاية";
  String get neighbour => "جار/جارة";
  String get other => "أخرى";
  Object operator [](String key) {
    var index = key.indexOf('.');
    if (index > 0) {
      return (this[key.substring(0, index)]
          as i69n.I69nMessageBundle)[key.substring(index + 1)];
    }
    switch (key) {
      case 'spouse':
        return spouse;
      case 'partner':
        return partner;
      case 'parent':
        return parent;
      case 'child':
        return child;
      case 'sibling':
        return sibling;
      case 'grandparent':
        return grandparent;
      case 'relative':
        return relative;
      case 'friend':
        return friend;
      case 'guardian':
        return guardian;
      case 'caregiver':
        return caregiver;
      case 'neighbour':
        return neighbour;
      case 'other':
        return other;
      default:
        return super[key];
    }
  }
}
