import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Names of files in the vault. Invented names only.
void main() {
  const id = '01890a5d-ac96-774b-bcce-b302099a8057';

  for (final (locator, isPdf) in [
    ('owner/page.pdf.enc', true),
    ('owner/PAGE.PDF.enc', true),
    ('page.pdf', true),
    ('owner/page.jpg.enc', false),
    ('owner/pdf.enc', false),
  ]) {
    test('$locator is a PDF: $isPdf', () {
      expect(isVaultPdf(locator), isPdf);
    });
  }

  test('two files picked under one name are kept under two', () {
    expect(uniqueVaultName(id, 'page.pdf'), isNot('page.pdf'));
  });

  test('and are shown under the name they were picked with', () {
    expect(vaultDisplayName('owner/${uniqueVaultName(id, 'page.pdf')}.enc'), 'page.pdf');
  });
}
