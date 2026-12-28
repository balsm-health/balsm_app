import '../crypto/join_code.dart';
import '../merge/item_state.dart';

/// What this phone began with the codes it was shown, so that it can go on
/// when the connection broke: its own claims are no other phone's. In memory
/// only, without the codes themselves: names of objects in the cloud, by a
/// fingerprint of the code.
class JoinClaims {
  JoinClaims();

  /// The ones of this phone, for as long as Balsm is open.
  static final JoinClaims ofThisPhone = JoinClaims();

  final Map<String, ({String offer, Set<String> claims})> _begun = {};

  static String _keyOf(JoinCode code) => fingerprint(code.value);

  /// The offer that [code] opened when it was tried before.
  String? offerOf(JoinCode code) => _begun[_keyOf(code)]?.offer;

  /// The names this phone stored claims under for [code].
  Set<String> of(JoinCode code) => _begun[_keyOf(code)]?.claims ?? const {};

  void begin(JoinCode code, {required String offer}) =>
      _begun.putIfAbsent(_keyOf(code), () => (offer: offer, claims: {}));

  /// Before it is stored: when the connection breaks then, nobody knows
  /// whether it was.
  void add(JoinCode code, String claim) => _begun[_keyOf(code)]?.claims.add(claim);

  void end(JoinCode code) => _begun.remove(_keyOf(code));
}
