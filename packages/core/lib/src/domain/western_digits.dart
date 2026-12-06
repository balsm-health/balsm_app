/// Arabic-Indic (`٠-٩`) and Persian (`۰-۹`) digits folded to ASCII `0-9` (FR-213); every other character is
/// kept as typed. The one implementation for any field a patient may type on an Arabic or Persian keyboard.
///
/// Pure Dart, safe in any layer. PHI-safe: a local transform, never logged or sent anywhere.
String toWesternDigits(String input) {
  int western(int rune) {
    if (rune >= 0x0660 && rune <= 0x0669) return 0x30 + (rune - 0x0660);
    if (rune >= 0x06F0 && rune <= 0x06F9) return 0x30 + (rune - 0x06F0);
    return rune;
  }

  return String.fromCharCodes(input.runes.map(western));
}
