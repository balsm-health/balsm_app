import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The backup, storage and restore copy fits an iPad as well as an iPhone: it
/// says "device", in English and Arabic. Only what is really about phones may
/// say so: mobile data (Arabic "phone data") and moving between iPhone and
/// Android.
void main() {
  /// The bundle's lines, or those of one top-level [section] of it.
  Iterable<String> lines(String path, [String? section]) {
    final all = File(path).readAsLinesSync();
    final from = section == null ? 0 : all.indexWhere((l) => l.startsWith('  "$section": {'));
    return all.skip(from).takeWhile((l) => section == null || !l.startsWith('  }'));
  }

  /// The text after the key, without the allowed phrases.
  String copy(String line) => ['iPhone and Android', 'آيفون وأندرويد', 'بيانات الهاتف']
      .fold(line.replaceFirst(RegExp(r'^\s*"[^"]*":\s*'), ''), (text, allowed) => text.replaceAll(allowed, ''));

  final namesAPhone = RegExp('phone|هاتف|آيفون|iPhone', caseSensitive: false);

  for (final (name, path, section) in [
    ('account, en', '../modules/account/lib/src/i18n/messages.i69n.jsonc', null),
    ('account, ar', '../modules/account/lib/src/i18n/messages_ar.i69n.jsonc', null),
    ('storage, en', 'lib/balsm_app/i18n/strings.i69n.jsonc', 'storage'),
    ('storage, ar', 'lib/balsm_app/i18n/strings_ar.i69n.jsonc', 'storage'),
    ('restore, en', 'lib/balsm_app/i18n/strings.i69n.jsonc', 'restore'),
    ('restore, ar', 'lib/balsm_app/i18n/strings_ar.i69n.jsonc', 'restore'),
  ]) {
    test('$name: never calls the device a phone', () {
      final entries = lines(path, section).where((l) => RegExp(r'^\s*"').hasMatch(l));
      expect(entries.length, greaterThan(50), reason: 'the section was found');
      expect(entries.where((l) => namesAPhone.hasMatch(copy(l))), isEmpty);
    });
  }
}
