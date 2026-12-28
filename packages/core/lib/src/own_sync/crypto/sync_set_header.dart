import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../backup/backup_exceptions.dart';
import '../../backup/keys/backup_keys.dart';
import '../../backup/keys/recovery_key.dart';
import 'join_code.dart';
import 'sync_exceptions.dart';
import 'sync_keys.dart';

/// The one object of a synced copy that is not encrypted: how to open the
/// rest. Holds the key wrapped with the password and the recovery key, a
/// check value and the owner's tag; no name, kind, profile or phone.
@immutable
class SyncSetHeader {
  const SyncSetHeader({required this.keyCheck, required this.ownerTag, this.password, this.recovery, this.offer});

  factory SyncSetHeader.decode(Uint8List bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if ((json['r']! as int) > format) throw const SyncTooNewException();
      return SyncSetHeader(
        keyCheck: json['check']! as String,
        ownerTag: json['owner']! as String,
        password: _wrapped(json['pw']),
        recovery: _wrapped(json['rk']),
        offer: _wrapped(json['jo']),
      );
    } on SyncTooNewException {
      rethrow;
    } on Object {
      throw const SyncObjectException();
    }
  }

  static Future<SyncSetHeader> create(
    SyncKeys keys, {
    required String ownerTag,
    String? password,
    RecoveryKey? recovery,
  }) async =>
      SyncSetHeader(
        keyCheck: await keys.check(),
        ownerTag: ownerTag,
        password: password == null ? null : await wrapMaster(keys.master, password),
        recovery: recovery == null ? null : await wrapMaster(keys.master, recovery.value),
      );

  /// The same copy, with some of what stands around its key replaced, and
  /// without an [offer]: that is never carried on.
  SyncSetHeader copyWith({String? ownerTag, WrappedKey? password, WrappedKey? recovery}) => SyncSetHeader(
        keyCheck: keyCheck,
        ownerTag: ownerTag ?? this.ownerTag,
        password: password ?? this.password,
        recovery: recovery ?? this.recovery,
      );

  /// The same copy, for a while open to the phone that is given [code].
  Future<SyncSetHeader> offering(SyncKeys keys, JoinCode code) async => SyncSetHeader(
        keyCheck: keyCheck,
        ownerTag: ownerTag,
        password: password,
        recovery: recovery,
        offer: await wrapMaster(keys.master, code.value),
      );

  static const format = 1;

  /// The tag a header is stored under.
  static const tag = 'header';

  final String keyCheck;

  /// Tells the patient's own copy from another Balsm account's.
  final String ownerTag;
  final WrappedKey? password;
  final WrappedKey? recovery;

  /// The key wrapped with a [JoinCode] that another phone is shown just now.
  /// Older versions of Balsm do not look at it.
  final WrappedKey? offer;

  Uint8List encode() => utf8.encode(
        jsonEncode({
          'f': format,
          // The oldest format that may read this copy.
          'r': format,
          'check': keyCheck,
          'owner': ownerTag,
          if (password != null) 'pw': password!.toJson(),
          if (recovery != null) 'rk': recovery!.toJson(),
          if (offer != null) 'jo': offer!.toJson(),
        }),
      );

  Future<bool> isOpenedBy(SyncKeys keys) async => await keys.check() == keyCheck;

  Future<SyncKeys> openWithPassword(String password) => _open(this.password, password);

  Future<SyncKeys> openWithRecoveryKey(RecoveryKey key) => _open(recovery, key.value);

  /// Throws [SyncJoinCodeException] when [code] is not the one on offer.
  Future<SyncKeys> openWithCode(JoinCode code) async {
    try {
      return await _open(offer, code.value);
    } on SyncWrongKeyException {
      throw const SyncJoinCodeException();
    }
  }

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
