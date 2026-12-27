import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

extension on Widget {
  Widget get sized => SizedBox(height: 100, child: this);
}

/// Every static kit widget, with content.
Widget populated(BuildContext context) => ListView(
      children: [
        BalsmListCard(
          children: [
            BalsmListRow(leading: const Icon(Icons.phone_iphone), label: 'Row one', sublabel: 'Detail', onTap: () {}),
            const BalsmListRow(label: 'Row two', showChevron: false, trailing: Text('Value')),
            const BalsmListRow(label: 'Row three'),
          ],
        ),
        BalsmMedRow(name: 'Item A', dose: 'Once', tone: BalsmMedTone.info, onTap: () {}),
        const BalsmMedRow(
          name: 'Item B',
          dose: 'Twice',
          tone: BalsmMedTone.controlled,
          trailing: BalsmPill(label: 'Taken', variant: BalsmPillVariant.success),
          mergeTrailing: true,
        ),
        const BalsmMedRow(name: 'Item C', dose: 'Once', tone: BalsmMedTone.success, trailing: Text('Due')),
        Wrap(
          children: [
            for (final v in BalsmPillVariant.values) BalsmPill(label: v.name, variant: v, showDot: true),
          ],
        ),
        const BalsmCard(child: Text('Standard')),
        const BalsmCard.accent(child: Text('Accent')),
        const BalsmCard.danger(child: Text('Danger')),
        const BalsmCard.cream(child: Text('Cream')),
        const BalsmAvatar(initials: 'AB'),
        BalsmHeroCard.prompt(eyebrow: 'Today', title: 'Check in', ctaLabel: 'Start', clockMeta: '1 min', onCta: () {}),
        const BalsmHeroCard.done(eyebrow: 'Today', title: 'Done', ctaLabel: 'View', clockMeta: '1 min'),
        const BalsmMetricGrid(
          tiles: [
            BalsmMetricTile(
              label: 'Up',
              value: '1',
              unit: 'x',
              icon: Icons.add,
              trend: BalsmMetricTrend.up,
              trendLabel: 'more',
            ),
            BalsmMetricTile(label: 'Down', value: '2', trend: BalsmMetricTrend.down, trendLabel: 'less'),
            BalsmMetricTile(label: 'Flat', value: '3'),
          ],
        ),
        for (final mood in BalsmMood.values) BalsmMoodFace(mood: mood, selected: mood == BalsmMood.happy),
        BalsmTrustStrip(items: BalsmTrustStrip.defaultItems(context)),
        const BalsmStepDots(totalSteps: 3, currentStep: 2),
        BalsmSegmented<int>(options: const [1, 2], labelOf: (v) => 'Option $v', selected: 1, onChanged: (_) {}),
        const OrDivider(label: 'or'),
        const Row(
          children: [
            BalsmIcon(Icons.star, semanticLabel: 'Star'),
            BalsmIcon(Icons.star, weight: BalsmIconWeight.emphasis),
          ],
        ),
        BalsmBottomNav(tabs: BalsmBottomNav.defaultTabs(context), currentIndex: 0, onTap: (_) {}),
      ],
    );

/// The list-shaped widgets with nothing in them.
const empty = Column(
  children: [
    BalsmListCard(children: []),
    BalsmMetricGrid(tiles: []),
    BalsmTrustStrip(items: []),
    BalsmStepDots(totalSteps: 0, currentStep: 0),
  ],
);

/// An asset bundle whose assets never arrive ([stall]) or are missing.
class _Bundle extends CachingAssetBundle {
  _Bundle({this.stall = false});
  final bool stall;

  @override
  Future<ByteData> load(String key) =>
      stall ? Completer<ByteData>().future : Future<ByteData>.error(StateError('missing $key'));
}

void main() {
  // The app's solid test font: a block per glyph, so contrast is the ink's and not its anti-aliased edges, which Linux
  // and macOS draw differently.
  setUpAll(() async {
    final solid = File('../../app/test/fonts/solid_test.ttf').readAsBytesSync().buffer.asByteData();
    const families = ['Inter', 'Montserrat', 'IBM Plex Sans', 'IBM Plex Sans Arabic', 'IBM Plex Mono', 'Roboto'];
    await Future.wait(families.map((f) => (FontLoader(f)..addFont(Future.value(solid))).load()));
  });

  testWidgets('the logo shows a spinner until its asset arrives', (tester) async {
    await tester.pumpWidget(app(DefaultAssetBundle(bundle: _Bundle(stall: true), child: const BalsmLogoMark())));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a missing wash leaves the welcome content on cream', (tester) async {
    await tester.pumpWidget(
      app(DefaultAssetBundle(bundle: _Bundle(), child: const BalsmWelcomeBackground(child: Text('Welcome')))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome'), findsOneWidget);
  });

  // A const constructor runs at compile time, so coverage only sees one built from a run-time value.
  testWidgets('widgets build from run-time values', (tester) async {
    final text = 'x${DateTime.now().year}';
    final key = ValueKey(text);
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        SheetPresentation(
          dialog: true,
          child: ListView(
            children: [
              BalsmAvatar(initials: text),
              BalsmCard(child: Text(text)),
              BalsmCard.accent(child: Text(text)),
              BalsmCard.danger(child: Text(text)),
              BalsmCard.cream(child: Text(text)),
              BalsmHeroCard.done(eyebrow: text, title: text),
              BalsmIcon(Icons.star, key: ValueKey('icon $text')),
              BalsmMetricGrid(tiles: [BalsmMetricTile(label: text, value: text)]),
              BalsmStepDots(totalSteps: text.length, currentStep: 1),
              OrDivider(label: text),
              SheetGrab(key: ValueKey('grab $text')),
              BalsmField(label: text),
              BalsmField.email(label: text),
              BalsmAppBar(title: text),
              BalsmAppBar.withAvatar(leading: Text(text)),
              BalsmLogoMark(key: key),
              BalsmLogoMark.small(key: ValueKey('small $text')),
              BalsmLogoMark.medium(key: ValueKey('medium $text')),
              BalsmLogoMark.large(key: ValueKey('large $text')),
              BalsmLogoMark.spinner(key: ValueKey('spinner $text')),
              BalsmWelcomeBackground(key: ValueKey('wash $text'), child: Text(text)).sized,
              ProviderScope(
                overrides: [serviceStatusProvider.overrideWith((ref) => Completer<ServiceHealth>().future)],
                child: SizedBox(height: 300, child: StatusScreen(key: ValueKey('status $text'))),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(BalsmLogoMark), findsNWidgets(5));
    expect(find.byType(StatusScreen), findsOneWidget);
  });

  for (final (language, highContrast) in [('en', false), ('ar', true)]) {
    testWidgets('populated widgets are accessible ($language)', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(400, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(const Builder(builder: populated), language: language, highContrast: highContrast));
      await tester.pumpAndSettle();

      await expectAccessible(tester);
      handle.dispose();
    });
  }

  testWidgets('empty widgets are accessible', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(empty));
    await expectAccessible(tester);
    handle.dispose();
  });

  testWidgets('BalsmListCard keeps mergeTrailing and drops only the last divider', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        const BalsmListCard(
          children: [
            BalsmListRow(label: 'Phone', trailing: Text('This device'), mergeTrailing: true),
            BalsmListRow(label: 'Tablet', trailing: Text('Other')),
          ],
        ),
      ),
    );

    expect(tester.getSemantics(find.text('This device')).label, 'Phone\nThis device');
    expect(tester.getSemantics(find.text('Other')).label, 'Other');
    expect(find.byType(Divider), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tappable row is one button that runs its action', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      app(BalsmListRow(label: 'Sessions', sublabel: '2 devices', trailing: const Text('On'), onTap: () => taps++)),
    );

    expect(tester.getSemantics(find.text('Sessions')), isSemantics(isButton: true, label: 'Sessions\n2 devices\nOn'));
    await tester.tap(find.text('Sessions'));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('a long pill label wraps instead of overflowing', (tester) async {
    await tester.pumpWidget(
      app(
        Center(
          child: SizedBox(
            width: 120,
            child: Center(
              child: BalsmPill(label: '@${'a' * 30}', variant: BalsmPillVariant.info, showDot: true),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BalsmPill)).width, lessThanOrEqualTo(120));
  });

  test('initials come from the first and last name', () {
    expect(BalsmAvatar.initialsFrom('  first middle last '), 'FL');
    expect(BalsmAvatar.initialsFrom('solo'), 'S');
    expect(BalsmAvatar.initialsFrom('   '), '');
  });

  testWidgets('the hero prompt runs its action, mirrored in Arabic', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      app(
        language: 'ar',
        BalsmHeroCard.prompt(eyebrow: 'e', title: 't', ctaLabel: 'Go', onCta: () => taps++),
      ),
    );

    await tester.tap(find.text('Go'));
    expect(taps, 1);
  });

  testWidgets('step dots say the step, or the given label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(const BalsmStepDots(totalSteps: 3, currentStep: 2)));
    expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);

    await tester.pumpWidget(app(const BalsmStepDots(totalSteps: 3, currentStep: 2, semanticLabel: 'Middle')));
    expect(find.bySemanticsLabel('Middle'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('segmented control marks the selection and reports the tap', (tester) async {
    final handle = tester.ensureSemantics();
    final picked = <int>[];
    await tester.pumpWidget(
      app(BalsmSegmented<int>(options: const [1, 2], labelOf: (v) => 'Option $v', selected: 1, onChanged: picked.add)),
    );

    expect(tester.getSemantics(find.text('Option 1')), isSemantics(isButton: true, isSelected: true));
    expect(tester.getSemantics(find.text('Option 2')), isSemantics(isButton: true, isSelected: false));
    await tester.tap(find.text('Option 2'));
    expect(picked, [2]);
    handle.dispose();
  });

  testWidgets('bottom nav marks the current tab, pads the home bar and reports the tap', (tester) async {
    final handle = tester.ensureSemantics();
    final picked = <int>[];
    await tester.pumpWidget(
      app(
        padding: const EdgeInsets.only(bottom: 30),
        Builder(
          builder: (context) =>
              BalsmBottomNav(tabs: BalsmBottomNav.defaultTabs(context), currentIndex: 2, onTap: picked.add),
        ),
      ),
    );

    expect(tester.getSemantics(find.text('Meds')), isSemantics(isButton: true, isSelected: true));
    await tester.tap(find.text('Home'));
    expect(picked, [0]);
    handle.dispose();
  });

  testWidgets('mood face repaints only when mood or selection changes', (tester) async {
    Future<CustomPainter> painter(BalsmMood mood, {bool selected = false}) async {
      await tester.pumpWidget(app(BalsmMoodFace(mood: mood, selected: selected)));
      return tester
          .widget<CustomPaint>(find.descendant(of: find.byType(BalsmMoodFace), matching: find.byType(CustomPaint)))
          .painter!;
    }

    final sad = await painter(BalsmMood.sad);
    expect((await painter(BalsmMood.sad)).shouldRepaint(sad), isFalse);
    expect((await painter(BalsmMood.happy)).shouldRepaint(sad), isTrue);
    expect((await painter(BalsmMood.sad, selected: true)).shouldRepaint(sad), isTrue);
  });

  testWidgets('welcome background keeps its child over the wash', (tester) async {
    await tester.pumpWidget(app(const BalsmWelcomeBackground(child: Text('Welcome'))));
    await tester.pumpAndSettle();

    expect(find.text('Welcome'), findsOneWidget);
  });
}
