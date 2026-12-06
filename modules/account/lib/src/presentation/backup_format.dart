import 'package:intl/intl.dart';

import 'i18n/i18n.dart';

/// "Wi-Fi" as one unbreakable, left-to-right token: the hyphen is U+2011 (no
/// line break at it) and the word sits in a first-strong isolate
/// (U+2068…U+2069), so in an Arabic sentence it neither splits across lines
/// nor drags the punctuation after it to the wrong side.
const kWifiToken = '\u2068Wi\u2011Fi\u2069';

/// [text] wrapped in a first-strong isolate, for a name from outside the
/// bundle (a phone's model) placed inside a translated sentence.
String isolateBackupToken(String text) => '\u2068$text\u2069';

/// [text] with its ASCII digits (and decimal point) in the bundle's script:
/// Arabic-Indic digits for Arabic, unchanged otherwise. intl formats `ar`
/// with Latin digits, which reads as English inside an Arabic sentence.
String backupDigits(Messages m, String text) {
  if (m.localeTag != 'ar') return text;
  int arabic(int rune) => switch (rune) {
        >= 0x30 && <= 0x39 => 0x0660 + (rune - 0x30),
        0x2E => 0x066B, // '.' → '٫', the Arabic decimal separator
        _ => rune,
      };
  return String.fromCharCodes(text.runes.map(arabic));
}

/// The bundle's locale for intl, or English when its date data is not loaded
/// (the app loads it with `GlobalMaterialLocalizations`). Before any date data
/// is initialized intl throws rather than answering; then only its built-in
/// `en_US` can format.
String _dateLocale(Messages m) {
  try {
    return DateFormat.localeExists(m.localeTag) ? m.localeTag : 'en';
  } on Object {
    return 'en_US';
  }
}

/// When a backup was made, for a sentence: "Today, 9:14 AM" or
/// "2 Dec 2026, 9:14 AM", with Arabic month names and digits in Arabic.
String formatBackupDate(Messages m, DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final tag = _dateLocale(m);
  final sameDay = local.year == today.year && local.month == today.month && local.day == today.day;
  final text = sameDay ? m.todayAt(DateFormat.jm(tag).format(local)) : DateFormat.yMMMd(tag).add_jm().format(local);
  return backupDigits(m, text);
}

/// A whole number in the bundle's digits.
String formatBackupCount(Messages m, int n) => backupDigits(m, '$n');

/// "1.2 GB" / "340 MB" (Arabic: "1٫2 جيجابايت" / "340 ميجابايت"); empty when
/// unknown. Without [m], English units and digits.
String formatBackupBytes(int? bytes, {Messages? m}) {
  if (bytes == null || bytes <= 0) return '';
  const mb = 1 << 20;
  const gb = 1 << 30;
  final big = bytes >= gb;
  final n = big ? (bytes / gb).toStringAsFixed(1) : '${(bytes / mb).ceil()}';
  if (m == null) return big ? '$n GB' : '$n MB';
  final digits = backupDigits(m, n);
  return big ? m.sizeGb(digits) : m.sizeMb(digits);
}
