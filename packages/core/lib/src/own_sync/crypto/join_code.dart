import '../../backup/keys/recovery_key.dart';

/// What one phone shows and another scans or types to open the synced copy.
/// 80 random bits, good once and for minutes. It is not the key and opens
/// nothing without the patient's cloud: the key lies there wrapped with it
/// (`SyncSetHeader.offer`), as it does with the password.
///
/// Never logged, never stored. [toString] hides it.
class JoinCode {
  const JoinCode._(this.value);

  factory JoinCode.generate() => JoinCode._(RecoveryKey.generate().value.substring(0, length));

  /// [input] as it was scanned ([qrText]) or typed: spaces, dashes and lower
  /// case do not matter, and O, I and L read as 0, 1 and 1. Null when it is no
  /// such code.
  static JoinCode? tryParse(String input) {
    final text = input.trim();
    final clean = cleanKeyText(text.startsWith(_mark) ? text.substring(_mark.length) : text);
    return clean == null || clean.length != length ? null : JoinCode._(clean);
  }

  static const length = 16;

  /// Tells it from any other QR code. No link: a camera app has nothing to
  /// open, and nothing to send the code to.
  static const _mark = 'balsm-join:1:';

  final String value;

  String get qrText => '$_mark$value';

  /// Four groups of four, as it is read out and typed.
  List<String> get groups => List.generate(length ~/ 4, (i) => value.substring(i * 4, i * 4 + 4));

  @override
  String toString() => 'JoinCode(hidden)';
}
