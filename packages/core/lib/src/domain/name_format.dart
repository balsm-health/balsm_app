/// The most characters a first or last name may hold.
const int kMaxPersonNameLength = 50;

/// Why a typed first or last name cannot be used.
enum NameIssue { badCharacters, tooLong }

// Letters of any language (Arabic marks included), then spaces, a hyphen, an
// apostrophe (straight or curly) and a full stop; it must start with a letter.
// Digits, symbols and emoji are not part of a name.
final RegExp _name = RegExp(r"^\p{L}[\p{L}\p{M} .'’-]*$", unicode: true);

/// What is wrong with [input] as a first or last name; null when it is fine or
/// empty (a name is optional where it is not required by the screen).
/// Surrounding whitespace is ignored.
NameIssue? nameIssue(String input) {
  final name = input.trim();
  if (name.isEmpty) return null;
  if (name.length > kMaxPersonNameLength) return NameIssue.tooLong;
  return _name.hasMatch(name) ? null : NameIssue.badCharacters;
}
