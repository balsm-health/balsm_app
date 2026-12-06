import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const c = TranslationCatalog();

  test('resolves the English default bundle', () {
    expect(c.translate('common.done'), 'Done');
  });

  test('resolves an Arabic locale', () {
    expect(c.translate('common.done', locale: 'ar'), isNotEmpty);
    expect(c.translate('common.done', locale: 'ar-EG'), isNotEmpty);
  });

  test('all ar-* regions resolve to the single Arabic bundle', () {
    final base = c.translate('common.done', locale: 'ar');
    void isBase(String l) => expect(c.translate('common.done', locale: l), base);
    ['ar-SA', 'ar-AE', 'ar-EG'].forEach(isBase);
  });

  test('missing key falls back to the key itself', () {
    expect(c.translate('does.not.exist'), 'does.not.exist');
    expect(c.translate('does.not.exist', locale: 'ar-SA'), 'does.not.exist');
  });

  test('a namespace key (non-leaf) falls back to the key', () {
    expect(c.translate('common'), 'common');
  });

  test('aliased reserved-word key resolves (common.continue)', () {
    expect(c.translate('common.continue'), 'Continue');
  });

  test('unknown locale falls back to the English bundle', () {
    expect(c.translate('common.done', locale: 'fr'), 'Done');
  });

  test('hasTranslation reflects presence', () {
    expect(c.hasTranslation('common.done', 'en'), isTrue);
    expect(c.hasTranslation('does.not.exist', 'en'), isFalse);
  });
}
