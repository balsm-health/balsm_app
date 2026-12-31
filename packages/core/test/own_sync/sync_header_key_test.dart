import 'package:core/own_sync.dart';
import 'package:flutter_test/flutter_test.dart';

/// Whether a copy's key stays on each device: every device that joins has to
/// know. Invented data only.
void main() {
  final keys = SyncKeys.generate();
  Future<SyncSetHeader> header({bool keepsKeyHere = true}) =>
      SyncSetHeader.create(keys, ownerTag: 'me', keepsKeyHere: keepsKeyHere);

  test('is said in the first object', () async {
    expect(SyncSetHeader.decode((await header()).encode()).keepsKeyHere, isTrue);
  });
  test('is not said of another copy', () async {
    expect(SyncSetHeader.decode((await header(keepsKeyHere: false)).encode()).keepsKeyHere, isFalse);
  });
  test('stays when the password changes', () async {
    expect((await header()).copyWith(ownerTag: 'other').keepsKeyHere, isTrue);
  });
  test('stays when two devices change it at once', () async {
    final base = await header();
    expect(SyncSetHeader.merged(base, base.copyWith(ownerTag: 'a'), base).keepsKeyHere, isTrue);
  });
}
