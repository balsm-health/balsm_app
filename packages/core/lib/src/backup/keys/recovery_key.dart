import 'dart:math';
import 'dart:typed_data';

/// Characters of a recovery key: Crockford's base32 (no I, L, O or U, so
/// nothing reads as another character).
const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Characters in a recovery key (`backup.jsx` BkRecoveryEnter: "the
/// 24-character recovery key").
const kRecoveryKeyLength = 24;

/// Random bytes behind a key: 15 bytes = 120 bits = exactly 24 base32
/// characters.
const _keyBytes = 15;

/// [input] as it was typed, in the characters of a key: dashes, spaces and
/// lower case do not matter, and O, I and L read as 0, 1 and 1. Null when
/// there is anything else in it.
String? cleanKeyText(String input) {
  final clean =
      input.toUpperCase().replaceAll(RegExp(r'[\s\-‐-―]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
  return clean.split('').every(_alphabet.contains) ? clean : null;
}

/// A backup recovery key: a second way to open the backup when its own key
/// did not sync to the new phone (iCloud Keychain off, or an Android phone
/// with no screen lock) and the password is lost.
///
/// 120 random bits from a secure RNG, written as 24 characters in six groups
/// of four (`K7QM-4XD2-…`). The master key is wrapped with it exactly as with
/// the password (Argon2id, then AES-256-GCM; see `wrapMaster`), so each guess
/// also costs a 64 MiB memory-hard derivation.
///
/// Never logged, never stored: only the wrapped master key is kept (in the
/// manifest header and the phone's keychain). [toString] hides it.
class RecoveryKey {
  RecoveryKey._(this.value);

  /// A fresh key.
  factory RecoveryKey.generate([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = Uint8List.fromList(List<int>.generate(_keyBytes, (_) => rng.nextInt(256)));
    return RecoveryKey._(_encode(bytes));
  }

  /// [input] as the patient typed it: dashes, spaces and lower case do not
  /// matter, and O, I and L read as 0, 1 and 1. Null when it is not 24 key
  /// characters.
  static RecoveryKey? tryParse(String input) {
    final clean = cleanKeyText(input);
    return clean == null || clean.length != kRecoveryKeyLength ? null : RecoveryKey._(clean);
  }

  /// The 24 characters, no separators: what the master key is wrapped with.
  final String value;

  /// Six groups of four, joined by dashes, as shown and saved.
  String get grouped => groups.join('-');

  /// The six groups of four characters.
  List<String> get groups => List.generate(kRecoveryKeyLength ~/ 4, (i) => value.substring(i * 4, i * 4 + 4));

  @override
  String toString() => 'RecoveryKey(hidden)';

  static String _encode(Uint8List bytes) {
    final bits = bytes.map((b) => b.toRadixString(2).padLeft(8, '0')).join();
    return List.generate(bits.length ~/ 5, (i) => _alphabet[int.parse(bits.substring(i * 5, i * 5 + 5), radix: 2)])
        .join();
  }
}
