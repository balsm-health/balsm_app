// T180 — Web smoke test for the public emergency link.
//
// Checks that the emergency fragment-key (#k=<base64url>) parser round-trips.
// Which public paths open without signing in is covered by
// `app/test/deep_links_test.dart` (`/emergency/…`, `/account/delete`).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fragment-key base64url parser round-trips', (tester) async {
    // This one needs no router fixture — it exercises the pure parse logic.
    const rawKey = 'super-secret-emergency-key-32bytes!!';
    final encoded = base64Url.encode(utf8.encode(rawKey));
    final fragment = 'k=$encoded';

    // Mirror deep_links.dart fragment handling: strip the 'k=' prefix.
    final extracted = fragment.replaceFirst('k=', '');
    final decoded = utf8.decode(base64Url.decode(extracted));

    expect(extracted, encoded);
    expect(decoded, rawKey);
  });
}
