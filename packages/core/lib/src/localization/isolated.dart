import 'dart:ui' show TextDirection;

/// [text] kept in one piece inside a line that is read [around] it: "5 mg" in
/// an Arabic line is otherwise shown as "mg 5", or torn apart when a time
/// follows. An amount written in Arabic keeps its own direction.
///
/// For what is shown: never store it, and a screen reader needs none of it.
String isolated(String text, TextDirection around) =>
    text.isEmpty || around == TextDirection.ltr && !_arabic.hasMatch(text) ? text : '\u2068$text\u2069';

/// The same for each part of a line of several, such as "5 mg · 2×/day".
String isolatedParts(String text, TextDirection around) =>
    text.split(_between).map((part) => isolated(part, around)).join(_between);

const _between = ' · ';
final _arabic = RegExp('[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC]');

/// How a number and its [unit] are laid out where each has its own style: as
/// the text around them for an Arabic unit, else from left to right.
TextDirection? readingDirection(String? unit) => unit != null && _arabic.hasMatch(unit) ? null : TextDirection.ltr;
