import 'package:core/core.dart' show PButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../demo/demo_kit.dart' show settle, tapWhenReady;
import 'cloud_backup_kit.dart';

/// The one-time backup ask on an iPhone: Turn on backup -> Where (iCloud
/// first and picked) -> "Locked with your device's key" (the key is kept in
/// iCloud Keychain, no password needed) -> "Add a password too" -> the
/// password sheet, optional here ("Not now"). Its live rules (at least 8
/// characters, both match) and the "I've saved my password" tick gate Save.
///
/// The required variants (Android, or an iPhone whose key does not sync) are
/// covered by app/test/backup_consent_sheet_test.dart and
/// modules/account/test/backup_settings_screen_test.dart.
void main() {
  cloudBackupTest('backup ask, where, and the password sheet rules', ($) async {
    final tester = $.tester;
    pretendSignedInToICloud(tester);
    final c = await bootCloudBackup($);
    final m = c.account;

    await openDeviceOnlyForm(tester);
    await createDeviceAccount(tester, c);
    await waitForBackupAsk(tester);
    await tapId(tester, 'backup.consentTurnOn');

    // Where: iCloud and Google Drive offered, each in the person's own account.
    await waitFor(tester, byId('backup.where.icloud'));
    expect(byId('backup.where.gdrive'), findsOneWidget);
    expect(find.text(c.app.restore.where_title), findsOneWidget);
    expect(find.text(c.app.restore.where_drive), findsOneWidget);
    expect(find.text(c.app.restore.where_icloud), findsOneWidget);
    await shot(tester, 'c1-where');

    await tapId(tester, 'backup.where.icloud');
    await tapId(tester, 'backup.whereContinue');

    // How it's locked: the phone's key, a password only as a second lock.
    await waitFor(tester, byId('backup.protectAddPassword'));
    expect(find.text(m.protectTitle), findsOneWidget);
    expect(byId('backup.protectTurnOn'), findsOneWidget);
    expect(byId('backup.protectRecoveryKey'), findsOneWidget);
    await shot(tester, 'c1b-protect');
    await tapId(tester, 'backup.protectAddPassword');

    // The sheet, optional.
    await waitFor(tester, byId('backup.password'));
    expect(find.text(m.passwordSheetTitle), findsOneWidget);
    expect(find.text(m.passwordOptionalBody), findsOneWidget);
    expect(byId('backup.passwordSkip'), findsOneWidget);

    final save = find.widgetWithText(PButton, m.passwordSave);
    bool saveEnabled() => tester.widget<PButton>(save).onTap != null;
    final lengthRule = m.pwRuleLength('8');

    Future<void> type(String password, String confirm) async {
      await tester.enterText(_field('backup.password'), password);
      await tester.enterText(_field('backup.passwordConfirm'), confirm);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(tester, 4);
    }

    // Too short, matching: the length rule is not met, Save stays off.
    await type('short1', 'short1');
    expect(_ruleMet(lengthRule), isFalse);
    expect(_ruleMet(m.pwRuleMatch), isTrue);
    expect(saveEnabled(), isFalse);
    await shot(tester, 'c2-password-too-short');

    // Long enough, not matching.
    await type('TestBackup1', 'TestBackup2');
    expect(_ruleMet(lengthRule), isTrue);
    expect(_ruleMet(m.pwRuleMatch), isFalse);
    expect(saveEnabled(), isFalse);
    await shot(tester, 'c3-password-mismatch');

    // Both rules met: Save still waits for the tick.
    await type('TestBackup1', 'TestBackup1');
    expect(_ruleMet(lengthRule), isTrue);
    expect(_ruleMet(m.pwRuleMatch), isTrue);
    expect(saveEnabled(), isFalse);

    await tapWhenReady(tester, find.text(m.pwSavedAck));
    expect(saveEnabled(), isTrue);
    await shot(tester, 'c4-password-ready');

    await tapWhenReady(tester, save);
    await waitForHome(tester, c);
    expect(byId('backup.password'), findsNothing);
  });
}

/// The text field inside the password sheet's field [id].
Finder _field(String id) => find.descendant(of: byId(id), matching: find.byType(EditableText)).hitTestable().first;

/// Whether the rule row with [text] shows as met (its Semantics is checked).
bool _ruleMet(String text) {
  final rule = find.ancestor(of: find.text(text), matching: find.byType(Semantics)).first;
  final props = (rule.evaluate().single.widget as Semantics).properties;
  return props.checked ?? false;
}
