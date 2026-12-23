import 'package:core/core.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

final _controller = TextEditingController();

/// Every kit control, enabled and with content.
Widget controls(BuildContext context) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const BalsmField(label: 'Name', hint: 'Your name', helperText: 'As printed'),
        const BalsmField.email(label: 'Email', errorText: 'Required'),
        const BalsmField.numeric(label: 'Count', enabled: false),
        AuthInput(controller: _controller, hint: 'Email address', accent: Accent.blue),
        AuthInput(controller: _controller, hint: 'Code', accent: Accent.blue, mono: true, id: 'code'),
        PButton('Primary', onTap: () {}),
        PButton('Secondary', variant: BtnVariant.secondary, size: BtnSize.sm, onTap: () {}),
        PButton('Ghost', variant: BtnVariant.ghost, large: true, onTap: () {}),
        PButton('Soft', variant: BtnVariant.soft, onTap: () {}),
        PButton('Danger', variant: BtnVariant.danger, block: true, onTap: () {}),
        PButton('Link', variant: BtnVariant.link, onTap: () {}),
        PButton('Gradient', gradient: true, icon: Icons.add, trailingIcon: Icons.arrow_forward, onTap: () {}),
        const PButton('Blocked', blockedReason: 'Enter a name'),
        SocialButton(brand: SocialBrand.apple, label: 'Continue with Apple', onTap: () {}),
        SocialButton(brand: SocialBrand.google, label: 'Continue with Google', onTap: () {}),
        Row(
          children: [
            BalsmRoundButton(icon: const Icon(Icons.close), semanticLabel: 'Close', onTap: () {}),
            BalsmRoundButton.ghost(icon: const Icon(Icons.add), semanticLabel: 'Add', onTap: () {}),
          ],
        ),
        Pressable(button: true, onTap: () {}, child: const SizedBox(height: 48, child: Text('Press'))),
        BalsmAppBar.withBack(title: 'Title', onBack: () {}, trailing: const Text('Edit')),
      ],
    );

void main() {
  setUp(ScreenReader.reset);

  for (final (language, highContrast) in [('en', false), ('ar', true)]) {
    testWidgets('controls are accessible ($language)', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(const Builder(builder: controls), language: language, highContrast: highContrast));
      await tester.pumpAndSettle();

      await expectAccessible(tester);
      handle.dispose();
    });
  }

  testWidgets('BalsmField filters digits, reports input and rings on focus', (tester) async {
    final typed = <String>[];
    final submitted = <String>[];
    await tester.pumpWidget(
      app(
        Column(
          children: [
            BalsmField.numeric(label: 'Count', onChanged: typed.add, onSubmitted: submitted.add),
            const BalsmField(label: 'Note', errorText: 'Bad', maxLines: 3),
          ],
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).first, 'a1٢b');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(typed, ['1٢']);
    expect(submitted, ['1٢']);

    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    expect(find.text('Bad'), findsOneWidget);
  });

  testWidgets('each BalsmField variant asks for its keyboard', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            BalsmField(label: 'a'),
            BalsmField.email(label: 'b'),
            BalsmField.numeric(label: 'c'),
            BalsmField(label: 'd', variant: BalsmFieldVariant.date),
            BalsmField(label: 'e', variant: BalsmFieldVariant.dropdown),
          ],
        ),
      ),
    );

    expect(tester.widgetList<TextField>(find.byType(TextField)).map((f) => f.keyboardType), [
      TextInputType.text,
      TextInputType.emailAddress,
      TextInputType.number,
      TextInputType.datetime,
      TextInputType.text,
    ]);
  });

  testWidgets('an unspoken hint is drawn but left out of the field name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        Column(
          children: [
            Semantics(
              label: 'Search',
              child: TextField(decoration: const InputDecoration().withUnspokenHint('Search')),
            ),
            TextField(decoration: const InputDecoration(hintMaxLines: 1).withUnspokenHint('Other')),
          ],
        ),
      ),
    );

    expect(find.text('Search'), findsOneWidget);
    expect(tester.getSemantics(find.byType(TextField).first).label, 'Search');
    handle.dispose();
  });

  group('BalsmOtpRow', () {
    Future<List<String>> pump(WidgetTester tester) async {
      final done = <String>[];
      await tester.pumpWidget(app(BalsmOtpRow(onCompleted: done.add, length: 4)));
      return done;
    }

    Finder box(int i) => find.byType(TextField).at(i);
    String text(WidgetTester tester, int i) => tester.widget<TextField>(box(i)).controller!.text;

    testWidgets('each box is a named text field', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);

      expect(find.bySemanticsLabel('Digit 1 of 4'), findsOneWidget);
      expect(find.bySemanticsLabel('Digit 4 of 4'), findsOneWidget);
      await expectAccessible(tester);
      handle.dispose();
    });

    testWidgets('advances box by box, folds Arabic digits and completes', (tester) async {
      final done = await pump(tester);

      for (final (i, digit) in const ['1', '٢', '3', '4'].indexed) {
        await tester.enterText(box(i), digit);
        await tester.pumpAndSettle();
      }

      expect(done, ['1234']);
      expect(find.text('•'), findsNWidgets(4));
    });

    testWidgets('a paste fills every box', (tester) async {
      final done = await pump(tester);

      await tester.enterText(box(0), '987654');
      await tester.pump();

      expect(done, ['9876']);
    });

    testWidgets('a short paste fills what it has without completing', (tester) async {
      final done = await pump(tester);

      await tester.enterText(box(0), '98');
      await tester.pump();

      expect(done, isEmpty);
      expect(find.text('•'), findsNWidgets(2));
    });

    testWidgets('typing into a filled box replaces only that digit', (tester) async {
      await pump(tester);
      await tester.enterText(box(2), '5');

      await tester.enterText(box(2), '57');
      await tester.pump();

      expect([for (var i = 0; i < 4; i++) text(tester, i)], ['', '', '7', '']);
    });

    testWidgets('backspace on an empty box clears the one before', (tester) async {
      await pump(tester);
      await tester.enterText(box(0), '1');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();

      expect(text(tester, 0), '');
      expect(find.text('•'), findsNothing);
    });
  });

  group('PButton', () {
    testWidgets('a blocked button says why when activated', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
          (message) async {
        sent.add(message);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(SystemChannels.accessibility, null),
      );
      await tester.pumpWidget(app(const Center(child: PButton('Save', blockedReason: 'Enter a name'))));

      final node = tester.getSemantics(find.byType(PButton));
      expect(node, isSemantics(isButton: true, isEnabled: false, hint: 'Enter a name', hasTapAction: true));
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(type: SemanticsAction.tap, nodeId: node.id, viewId: tester.view.viewId),
      );
      await tester.pump();

      expect(sent.single.toString(), contains('Enter a name'));
      handle.dispose();
    });

    testWidgets('loading shows a spinner and takes no taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(app(Center(child: PButton('Save', loading: true, onTap: () => taps++))));

      await tester.tap(find.byType(PButton));
      expect(taps, 0);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('grows and wraps under large text, cross-fading its label', (tester) async {
      await tester.pumpWidget(
        app(
          textScale: 2,
          const Center(child: SizedBox(width: 160, child: PButton('A fairly long label', animateLabel: true))),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(AnimatedSwitcher), findsOneWidget);
      expect(tester.getSize(find.byType(PButton)).height, greaterThan(52));
    });

    testWidgets('reduced motion swaps the label at once', (tester) async {
      await tester.pumpWidget(app(reduceMotion: true, const PButton('Next', animateLabel: true)));

      expect(tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration, Duration.zero);
    });
  });

  testWidgets('a busy SocialButton reads name then loading, in each language', (tester) async {
    final handle = tester.ensureSemantics();
    for (final (language, label) in [('en', 'Google, Loading'), ('ar', 'Google، Loading')]) {
      await tester.pumpWidget(
        app(
          language: language,
          const SocialButton(
            brand: SocialBrand.google,
            label: 'Google',
            loadingLabel: 'Loading',
            busy: true,
            onTap: null,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('round button presses, cancels and ignores taps when disabled', (tester) async {
    var taps = 0;
    Widget button({bool enabled = true}) =>
        app(Center(child: BalsmRoundButton(icon: const Icon(Icons.add), enabled: enabled, onTap: () => taps++)));

    await tester.pumpWidget(button());
    await tester.tap(find.byType(BalsmRoundButton));
    final gesture = await tester.startGesture(tester.getCenter(find.byType(BalsmRoundButton)));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(taps, 1);

    await tester.pumpWidget(button(enabled: false));
    await tester.tap(find.byType(BalsmRoundButton));
    expect(taps, 1);
  });

  testWidgets('Pressable scales while held and carries its actions when it excludes the child', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    var holds = 0;
    await tester.pumpWidget(
      app(
        Center(
          child: Pressable(
            button: true,
            semanticLabel: 'Open',
            excludeSemantics: true,
            onTap: () => taps++,
            onLongPress: () => holds++,
            child: const SizedBox(width: 60, height: 60),
          ),
        ),
      ),
    );
    double scale() => tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    final gesture = await tester.startGesture(tester.getCenter(find.byType(Pressable)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(scale(), 0.98);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scale(), 1);
    await tester.longPress(find.byType(Pressable));
    await tester.pumpAndSettle();

    expect((taps, holds), (1, 1));
    expect(
      tester.getSemantics(find.byType(Pressable)),
      isSemantics(label: 'Open', isButton: true, hasTapAction: true, hasLongPressAction: true),
    );
    handle.dispose();
  });

  group('BalsmAppBar', () {
    testWidgets('the back button is named and pops by default', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(app(const SizedBox()));
      tester.state<NavigatorState>(find.byType(Navigator)).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: BalsmAppBar(variant: BalsmAppBarVariant.withBackButton)),
            ),
          );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();

      expect(find.byType(BalsmAppBar), findsNothing);
      handle.dispose();
    });

    testWidgets('the avatar variant shows its leading widget, and title-only has none', (tester) async {
      await tester.pumpWidget(
        app(
          const Column(
            children: [
              BalsmAppBar.withAvatar(leading: BalsmAvatar(initials: 'AB'), title: 'Home'),
              BalsmAppBar.withAvatar(leading: null),
              BalsmAppBar(title: 'Plain'),
            ],
          ),
        ),
      );

      expect(find.byType(BalsmAvatar), findsOneWidget);
      expect(find.text('Plain'), findsOneWidget);
    });
  });

  testWidgets('each logo variant has its size and only the spinner turns', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            BalsmLogoMark.small(),
            BalsmLogoMark.medium(),
            BalsmLogoMark.large(),
            BalsmLogoMark.spinner(),
            BalsmLogoMark(),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(BalsmLogoMark), findsNWidgets(5));
    expect(
      find.descendant(of: find.byType(BalsmLogoMark), matching: find.byType(RotationTransition)),
      findsOneWidget,
    );
  });

  group('showAppSheet', () {
    Future<void> open(
      WidgetTester tester, {
      required Size size,
      SheetSize sheet = SheetSize.md,
      EdgeInsets padding = EdgeInsets.zero,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        app(
          padding: padding,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSheet<void>(
                context,
                name: 'test',
                size: sheet,
                builder: (_) => const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [SheetGrab(), Text('body')],
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('a compact window gets a bottom sheet with the drag pill above the nav bar', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, size: const Size(400, 800), padding: const EdgeInsets.only(bottom: 30));

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.getSize(find.descendant(of: find.byType(SheetGrab), matching: find.byType(Container))).width, 38);
      expect(tester.getBottomLeft(find.text('body')).dy, lessThanOrEqualTo(770));
      expect(find.bySemanticsLabel('Close sheet'), findsOneWidget);
      handle.dispose();
    });

    for (final (sheet, width) in [(SheetSize.md, 460.0), (SheetSize.lg, 640.0)]) {
      testWidgets('a wide window gets a $sheet dialog without the pill', (tester) async {
        await open(tester, size: const Size(1200, 900), sheet: sheet);

        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.getSize(find.text('body')).width, width);
        expect(tester.getSize(find.byType(SheetGrab)), Size(width, 0));
      });
    }

    test('presentation notifies only when it flips', () {
      const sheet = SheetPresentation(dialog: false, child: SizedBox());
      expect(const SheetPresentation(dialog: true, child: SizedBox()).updateShouldNotify(sheet), isTrue);
      expect(sheet.updateShouldNotify(sheet), isFalse);
    });
  });

  group('showBalsmDatePicker', () {
    Future<List<DateTime?>> open(
      WidgetTester tester, {
      String language = 'en',
      DateTime? initial,
      DateTime? first,
      DateTime? last,
    }) async {
      final result = <DateTime?>[];
      await tester.pumpWidget(
        app(
          language: language,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result.add(
                await showBalsmDatePicker(
                  context,
                  initial: initial,
                  firstDate: first ?? DateTime(2018),
                  lastDate: last ?? DateTime(2022, 12, 31),
                  title: 'Pick',
                  confirmLabel: 'OK',
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    for (final (language, initial) in [('en', DateTime(2020, 6, 15)), ('ar', null)]) {
      testWidgets('is accessible with and without a selection ($language)', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, language: language, initial: initial);

        await expectAccessible(tester);
        handle.dispose();
      });
    }

    testWidgets('steps across year boundaries, picks a year and confirms', (tester) async {
      final handle = tester.ensureSemantics();
      final result = await open(tester, initial: DateTime(2020, 1, 15));

      await tester.tap(find.bySemanticsLabel('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2019'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('January 2020'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next month'));
      await tester.tap(find.bySemanticsLabel('Previous month'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('January 2020'));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.text('2020')), isSemantics(isButton: true, isSelected: true));
      await expectAccessible(tester);
      await tester.tap(find.text('2021'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(result, [DateTime(2021, 1, 3)]);
      handle.dispose();
    });

    testWidgets('close returns nothing', (tester) async {
      final handle = tester.ensureSemantics();
      final result = await open(tester);

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();

      expect(result, [null]);
      handle.dispose();
    });
  });
}
