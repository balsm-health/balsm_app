import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../backup/backup_exceptions.dart';
import '../../backup/keys/backup_keys.dart';
import '../../backup/keys/recovery_key.dart';
import 'sync_exceptions.dart';
import 'sync_keys.dart';

/// The one object of a synced copy that is not encrypted: how to open the
/// rest. Holds the key wrapped with the password and the recovery key, a
/// check value and the owner's tag; no name, kind, profile or phone.
@immutable
class SyncSetHeader {
  const SyncSetHeader({
    required this.keyCheck,
    required this.ownerTag,
    this.password,
    this.recovery,
    this.hasFormerOffer = false,
    this.keepsKeyHere = false,
  });

  /// What two phones made of [base] at the same moment, with what each of
  /// them changed. Where both changed the same, the [later] one counts.
  SyncSetHeader.merged(SyncSetHeader base, SyncSetHeader earlier, SyncSetHeader later)
      : this(
          keyCheck: base.keyCheck,
          ownerTag: later.ownerTag == base.ownerTag ? earlier.ownerTag : later.ownerTag,
          password: _isSame(later.password, base.password) ? earlier.password : later.password,
          recovery: _isSame(later.recovery, base.recovery) ? earlier.recovery : later.recovery,
          keepsKeyHere: base.keepsKeyHere,
        );

  factory SyncSetHeader.decode(Uint8List bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if ((json['r']! as int) > format) throw const SyncTooNewException();
      return SyncSetHeader(
        keyCheck: json['check']! as String,
        ownerTag: json['owner']! as String,
        password: _wrapped(json['pw']),
        recovery: _wrapped(json['rk']),
        hasFormerOffer: json.containsKey('jo'),
        keepsKeyHere: json['here'] == true,
      );
    } on SyncTooNewException {
      rethrow;
    } on Object {
      throw const SyncObjectException();
    }
  }

  /// Null when [bytes] are damaged. Without a header when a newer app version
  /// wrote it: this one cannot open it.
  static ({SyncSetHeader? header})? tryDecode(Uint8List bytes) {
    try {
      return (header: SyncSetHeader.decode(bytes));
    } on SyncTooNewException {
      return (header: null);
    } on SyncObjectException {
      return null;
    }
  }

  static Future<SyncSetHeader> create(
    SyncKeys keys, {
    required String ownerTag,
    String? password,
    RecoveryKey? recovery,
    bool keepsKeyHere = false,
  }) async =>
      SyncSetHeader(
        keyCheck: await keys.check(),
        ownerTag: ownerTag,
        password: password == null ? null : await wrapMaster(keys.master, password),
        recovery: recovery == null ? null : await wrapMaster(keys.master, recovery.value),
        keepsKeyHere: keepsKeyHere,
      );

  /// The same copy, with some of what stands around its key replaced.
  SyncSetHeader copyWith({String? ownerTag, WrappedKey? password, WrappedKey? recovery}) => SyncSetHeader(
        keyCheck: keyCheck,
        ownerTag: ownerTag ?? this.ownerTag,
        password: password ?? this.password,
        recovery: recovery ?? this.recovery,
        keepsKeyHere: keepsKeyHere,
      );

  static bool _isSame(WrappedKey? a, WrappedKey? b) => jsonEncode(a?.toJson()) == jsonEncode(b?.toJson());

  static const format = 1;

  /// The tag a header is stored under.
  static const tag = 'header';

  final String keyCheck;

  /// Tells the patient's own copy from another Balsm account's.
  final String ownerTag;
  final WrappedKey? password;
  final WrappedKey? recovery;

  /// Whether the key lies in it wrapped with a code, as earlier versions of
  /// Balsm did. Never written again: any other header is without it.
  final bool hasFormerOffer;

  /// Whether each device keeps the key to itself: it is not put where Apple or
  /// Google would give it to the patient's other devices, as one of them may be
  /// in other hands.
  final bool keepsKeyHere;

  Uint8List encode() => utf8.encode(
        jsonEncode({
          'f': format,
          // The oldest format that may read this copy.
          'r': format,
          'check': keyCheck,
          'owner': ownerTag,
          if (password != null) 'pw': password!.toJson(),
          if (recovery != null) 'rk': recovery!.toJson(),
          if (keepsKeyHere) 'here': true,
        }),
      );

  Future<bool> isOpenedBy(SyncKeys keys) async => await keys.check() == keyCheck;

  Future<SyncKeys> openWithPassword(String password) => _open(this.password, password);

  Future<SyncKeys> openWithRecoveryKey(RecoveryKey key) => _open(recovery, key.value);

  Future<SyncKeys> _open(WrappedKey? wrapped, String secret) async {
    if (wrapped == null) throw const SyncWrongKeyException();
    try {
      final keys = SyncKeys(await unwrapMaster(wrapped, secret));
      return await isOpenedBy(keys) ? keys : throw const SyncWrongKeyException();
    } on BackupDecryptException {
      throw const SyncWrongKeyException();
    }
  }

  static WrappedKey? _wrapped(Object? json) => json == null ? null : WrappedKey.fromJson(json as Map<String, dynamic>);
}
