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
/// "2 Dec 2026, 9:14 AM", with Arabic month names in Arabic. Digits stay
/// Western in both languages, as in the design and the rest of the app.
String formatBackupDate(Messages m, DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final tag = _dateLocale(m);
  final sameDay = local.year == today.year && local.month == today.month && local.day == today.day;
  // intl writes `ar` dates in Arabic-Indic digits; the design keeps them Western.
  DateFormat western(DateFormat f) => f..useNativeDigits = false;
  return sameDay
      ? m.todayAt(western(DateFormat.jm(tag)).format(local))
      : western(DateFormat.yMMMd(tag).add_jm()).format(local);
}

/// The day a backup was made, for a sentence: "28 Nov" this year, else
/// "28 Nov 2025", with Arabic month names in Arabic and Western digits.
String formatBackupDay(Messages m, DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final tag = _dateLocale(m);
  final thisYear = local.year == (now ?? DateTime.now()).toLocal().year;
  final f = (thisYear ? DateFormat.MMMd(tag) : DateFormat.yMMMd(tag))..useNativeDigits = false;
  return f.format(local);
}

/// A whole number for a sentence (Western digits in both languages).
String formatBackupCount(Messages m, int n) => '$n';

/// "1.2 GB" / "340 MB" (Arabic: "1.2 جيجابايت" / "340 ميجابايت"); empty when
/// unknown. Without [m], English units and digits.
String formatBackupBytes(int? bytes, {Messages? m}) {
  if (bytes == null || bytes <= 0) return '';
  const mb = 1 << 20;
  const gb = 1 << 30;
  final big = bytes >= gb;
  final n = big ? (bytes / gb).toStringAsFixed(1) : '${(bytes / mb).ceil()}';
  if (m == null) return big ? '$n GB' : '$n MB';
  return big ? m.sizeGb(n) : m.sizeMb(n);
}
