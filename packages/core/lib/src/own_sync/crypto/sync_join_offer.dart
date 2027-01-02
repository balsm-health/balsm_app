import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../backup/backup_exceptions.dart';
import '../../backup/keys/backup_keys.dart';
import 'join_code.dart';
import 'sync_keys.dart';

/// What lies in the patient's cloud while a [JoinCode] is shown: the key
/// wrapped with it. An object of its own: it can be deleted at once, and
/// nothing that is done with a code touches the copy's first object.
@immutable
class SyncJoinOffer {
  const SyncJoinOffer({required this.keyCheck, required this.wrapped});

  /// Null when [bytes] are something else: a claim, or damaged.
  static SyncJoinOffer? tryDecode(Uint8List bytes) {
    try {
      return switch (jsonDecode(utf8.decode(bytes))) {
        {'check': final String check, 'jo': final Map<String, dynamic> wrapped} =>
          SyncJoinOffer(keyCheck: check, wrapped: WrappedKey.fromJson(wrapped)),
        _ => null,
      };
    } on FormatException {
      return null;
    } on BackupDecryptException {
      return null;
    }
  }

  static Future<SyncJoinOffer> create(SyncKeys keys, JoinCode code) async =>
      SyncJoinOffer(keyCheck: await keys.check(), wrapped: await wrapMaster(keys.master, code.value));

  /// The tag offers and claims are stored under.
  static const tag = 'join';

  final String keyCheck;
  final WrappedKey wrapped;

  Uint8List encode() => utf8.encode(jsonEncode({'check': keyCheck, 'jo': wrapped.toJson()}));

  /// Null when [code] is not the one of this offer.
  Future<SyncKeys?> openWith(JoinCode code) async {
    try {
      final keys = SyncKeys(await unwrapMaster(wrapped, code.value));
      return await keys.check() == keyCheck ? keys : null;
    } on BackupDecryptException {
      return null;
    }
  }

  /// Stored by the phone that takes the offer called [offer], so that another
  /// one doing the same at that moment sees it.
  static Uint8List claimOn(String offer) => utf8.encode(jsonEncode({'of': offer}));

  static bool isClaimOn(String offer, Uint8List bytes) {
    try {
      return switch (jsonDecode(utf8.decode(bytes))) {
        {'of': final String of} => of == offer,
        _ => false,
      };
    } on FormatException {
      return false;
    }
  }
}
