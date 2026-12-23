import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Restore extends RestoreService {
  _Restore() : super(adapter: ICloudBackupAdapter(), snapshot: _Snapshot(), storage: FakeSecureStorage(), userId: 'u1');

  final codes = <String>[];
  Completer<void> answer = Completer<void>();

  @override
  Future<void> restore(String recoveryCode) {
    codes.add(recoveryCode);
    return answer.future;
  }
}

class _Snapshot implements SnapshotPort {
  @override
  Future<Map<String, dynamic>> export() async => {};
  @override
  Future<void> import(Map<String, dynamic> snapshot) async {}
}

void main() {
  const code = 'AAAAA-BBBBB-CCCCC-DDDDD-EEEEE-FFFFF';

  Future<BuildContext> pump(WidgetTester tester, String language) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: const [...GlobalMaterialLocalizations.delegates],
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold();
          },
        ),
      ),
    );
    return context;
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  }

  const language = 'en';
  const title = 'Save your recovery code';
  const saved = "I've saved it";
  const restoreTitle = 'Restore your data?';
  const restoreError = 'Wrong code';
  const restoreAction = 'Restore';
  const skip = 'Skip';

  testWidgets('$language: the recovery code is shown, copied, and only the button closes it', (tester) async {
    final semantics = tester.ensureSemantics();
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    final context = await pump(tester, language);
    var closed = false;
    unawaited(showRecoveryCodeDialog(context, code).then((_) => closed = true));
    await tester.pumpAndSettle();

    expect(find.text(title), findsOneWidget);
    expect(find.bySemanticsLabel(code), findsOneWidget);
    expect(find.ancestor(of: find.text(code), matching: find.byType(SelectionArea)), findsOneWidget);
    await expectAccessible(tester);

    await tester.tap(find.text('Copy'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(copied, [code]);
    expect(closed, isFalse);
    await tester.tap(find.text(saved));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    semantics.dispose();
  });

  testWidgets('$language: restore stays open while working, explains a failure, then succeeds', (tester) async {
    final semantics = tester.ensureSemantics();
    final restore = _Restore();
    final context = await pump(tester, language);
    bool? result;
    unawaited(showRestoreDialog(context, restore).then((r) => result = r));
    await tester.pumpAndSettle();
    expect(find.text(restoreTitle), findsOneWidget);
    await expectAccessible(tester); // empty

    await tester.enterText(find.byType(TextField), code);
    await tester.pumpAndSettle();
    await expectAccessible(tester); // with data
    await tester.tap(find.text(restoreAction));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(restoreTitle), findsOneWidget, reason: 'cannot be dismissed mid-restore');

    restore.answer.completeError(const BackupDecryptException('wrong'));
    await tester.pumpAndSettle();
    expect(find.textContaining(restoreError), findsOneWidget);
    await expectAccessible(tester);

    restore.answer = Completer<void>()..complete();
    await tester.tap(find.text(restoreAction));
    await tester.pumpAndSettle();
    expect(restore.codes, [code, code]);
    expect(result, isTrue);
    semantics.dispose();
  });

  testWidgets('$language: skip returns false', (tester) async {
    final context = await pump(tester, language);
    bool? result;
    unawaited(showRestoreDialog(context, _Restore()).then((r) => result = r));
    await tester.pumpAndSettle();
    await tester.tap(find.text(skip));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('a tap outside also returns false', (tester) async {
    final context = await pump(tester, 'en');
    bool? result;
    unawaited(showRestoreDialog(context, _Restore()).then((r) => result = r));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('the Arabic dialogs meet the guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    final context = await pump(tester, 'ar');
    unawaited(showRecoveryCodeDialog(context, code));
    await tester.pumpAndSettle();
    expect(find.text('احفظ رمز الاسترداد'), findsOneWidget);
    await expectAccessible(tester);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    unawaited(showRestoreDialog(context, _Restore()));
    await tester.pumpAndSettle();
    await expectAccessible(tester);
    semantics.dispose();
  });
}
