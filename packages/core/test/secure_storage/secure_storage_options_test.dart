import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // iOS looks items up by it too: naming one hides every item saved under
  // another, the database key included.
  test('iOS lookups name no accessibility', () {
    expect(SecureStorageWrapper.storage.iOptions.toMap(), isNot(contains('accessibility')));
  });
}
