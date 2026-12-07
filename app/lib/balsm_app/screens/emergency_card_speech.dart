import '../i18n/strings.i69n.dart';

/// What a screen reader says for the emergency card and its QR.
///
/// The card is drawn for the eye: "O+" in large type, allergies under a
/// small label, a contact name over a number. Read node by node that is
/// "O plus", a bare list, a name with no role. These build the same facts as
/// sentences instead, in the patient's language.

/// A blood type spoken: "O positive", "AB negative"; Bombay ("Oh") as written.
String spokenBloodType(EmergencyStrings e, String code) {
  final group = code.replaceAll(RegExp('[+−-]'), '');
  if (code.endsWith('+')) return e.a11y_blood_pos(group);
  if (code.endsWith('-') || code.endsWith('−')) return e.a11y_blood_neg(group);
  return code;
}

/// "Blood type O positive." — or that none is recorded.
String bloodSentence(EmergencyStrings e, String? code) =>
    code == null || code.isEmpty ? e.a11y_blood_unknown : e.a11y_blood(spokenBloodType(e, code));

/// "Allergies: penicillin, latex." — or "No known allergies."
String allergiesSentence(EmergencyStrings e, List<String> names, String sep) =>
    names.isEmpty ? e.a11y_no_allergies : e.a11y_allergies(names.join(sep));

/// "Chronic conditions: asthma." — or "No chronic conditions."
String conditionsSentence(EmergencyStrings e, List<String> names, String sep) =>
    names.isEmpty ? e.a11y_no_conditions : e.a11y_conditions(names.join(sep));

/// "Emergency contact: name, number." — or that there is none.
String contactSentence(EmergencyStrings e, ({String name, String phone})? contact) =>
    contact == null ? e.a11y_no_contact : e.a11y_contact(contact.name, contact.phone);

/// A countdown in words, largest units first: "2 days, 3 hours", "4 minutes,
/// 10 seconds". Never "2d 3h 4m", which a screen reader spells out.
String spokenDuration(EmergencyStrings e, Duration d, String sep) {
  final days = d.inDays;
  final hours = d.inHours % 24;
  final minutes = d.inMinutes % 60;
  final seconds = d.inSeconds % 60;
  final parts = days > 0
      ? [e.a11y_days(days), if (hours > 0) e.a11y_hours(hours)]
      : hours > 0
          ? [e.a11y_hours(hours), if (minutes > 0) e.a11y_minutes(minutes)]
          : [if (minutes > 0) e.a11y_minutes(minutes), e.a11y_seconds(seconds)];
  return parts.join(sep);
}
