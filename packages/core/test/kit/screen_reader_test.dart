import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Everything sent to the accessibility channel: announcements and focus moves.
List<Map<Object?, Object?>> listen(WidgetTester tester) {
  final sent = <Map<Object?, Object?>>[];
  tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility,
      (message) async {
    sent.add(message! as Map<Object?, Object?>);
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(SystemChannels.accessibility, null),
  );
  return sent;
}

Iterable<String> spoken(List<Map<Object?, Object?>> sent) =>
    sent.where((m) => m['type'] == 'announce').map((m) => (m['data']! as Map<Object?, Object?>)['message']! as String);

int focusMoves(List<Map<Object?, Object?>> sent) => sent.where((m) => m['type'] == 'focus').length;

Future<BuildContext> pumpContext(WidgetTester tester, {Widget child = const SizedBox()}) async {
  late BuildContext context;
  await tester.pumpWidget(
    app(
      Builder(
        builder: (c) {
          context = c;
          return child;
        },
      ),
    ),
  );
  return context;
}

Widget titled(String title) => Scaffold(body: RouteTitle(child: Text(title)));

void main() {
  setUp(ScreenReader.reset);

  testWidgets('announce speaks once within the repeat window and ignores empty text', (tester) async {
    final sent = listen(tester);
    final context = await pumpContext(tester);

    ScreenReader.announce(context, '');
    ScreenReader.announceOnce(context, 'Saved');
    ScreenReader.announceOnce(context, 'Saved');

    expect(spoken(sent), ['Saved']);
    expect(ScreenReader.spokeRecently('Saved'), isTrue);
    expect(ScreenReader.spokeRecently('Deleted'), isFalse);
  });

  testWidgets(
    'focus and focusFirstHeading are silent with no screen reader',
    (tester) async {
      final sent = listen(tester);
      final context = await pumpContext(tester, child: const Text('Title'));

      ScreenReader.focus(context);
      expect(ScreenReader.focusFirstHeading(context), isFalse);
      expect(sent, isEmpty);
    },
    semanticsEnabled: false,
  );

  testWidgets('focusFirstHeading skips hidden text, then falls back to any text', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = listen(tester);
    final context = await pumpContext(
      tester,
      child: const Column(
        children: [
          ExcludeSemantics(child: Text('excluded')),
          Offstage(child: Text('offstage')),
          Visibility(visible: false, child: Text('invisible')),
          Text('first line'),
        ],
      ),
    );

    expect(ScreenReader.focusFirstHeading(context), isTrue);
    ScreenReader.focus(context);
    expect(focusMoves(sent), 2);
    handle.dispose();
  });

  testWidgets('focusFirstHeading reports nothing to focus on an empty screen', (tester) async {
    final handle = tester.ensureSemantics();
    final context = await pumpContext(tester);

    expect(ScreenReader.focusFirstHeading(context), isFalse);
    handle.dispose();
  });

  testWidgets('a route title is a heading that names the route', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(const RouteTitle(child: Text('Settings'))));

    expect(tester.getSemantics(find.text('Settings')), isSemantics(isHeader: true, namesRoute: true));
    handle.dispose();
  });

  testWidgets(
    'on iOS the title does not also name the route',
    (tester) async {
      expect(titleNamesRoute, isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'RouteHeadingFocus moves focus to a pushed or replaced title',
      (tester) async {
        final handle = tester.ensureSemantics();
        final sent = listen(tester);
        final context = await pumpContextWithObserver(tester);
        expect(focusMoves(sent), 0, reason: 'the first route is left alone');

        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => titled('pushed')));
        await tester.pumpAndSettle();
        await tester.pump(RouteHeadingFocus.androidSettle);
        expect(focusMoves(sent), 1);

        Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => titled('replaced')));
        await tester.pumpAndSettle();
        await tester.pump(RouteHeadingFocus.androidSettle);
        expect(focusMoves(sent), 2);
        handle.dispose();
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'a route with no transition is focused after its frame, unless covered by then',
    (tester) async {
      final handle = tester.ensureSemantics();
      final sent = listen(tester);
      final context = await pumpContextWithObserver(tester);
      PageRoute<void> instant(String title) => PageRouteBuilder<void>(
            transitionDuration: Duration.zero,
            pageBuilder: (_, __, ___) => titled(title),
          );

      Navigator.of(context).push(instant('one'));
      await tester.pumpAndSettle();
      await tester.pump(RouteHeadingFocus.androidSettle);
      expect(focusMoves(sent), 1);

      // Replacing with an already-finished route takes the no-animation path.
      RouteHeadingFocus().didReplace();
      Navigator.of(context)
        ..push(instant('two'))
        ..push(instant('three'));
      await tester.pumpAndSettle();
      await tester.pump(RouteHeadingFocus.androidSettle);
      expect(focusMoves(sent), 2, reason: 'only the route on top is focused');
      handle.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('FocusHeadingOnShow focuses content swapped in place, unless disabled or covered', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = listen(tester);
    Widget tab(Key key, {bool enabled = true}) =>
        app(FocusHeadingOnShow(key: key, enabled: enabled, child: const Text('tab')));

    await tester.pumpWidget(tab(const Key('off'), enabled: false));
    expect(focusMoves(sent), 0);
    await tester.pumpWidget(tab(const Key('on')));
    await tester.pump();
    expect(focusMoves(sent), 1);
    handle.dispose();
  });

  testWidgets('FocusHeadingOnShow leaves the reader alone behind a dialog', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = listen(tester);
    var shown = false;
    late StateSetter rebuild;
    final context = await pumpContext(
      tester,
      child: StatefulBuilder(
        builder: (_, setState) {
          rebuild = setState;
          return Visibility(visible: shown, child: const FocusHeadingOnShow(child: Text('tab')));
        },
      ),
    );
    showDialog<void>(context: context, builder: (_) => const Text('dialog'));
    await tester.pumpAndSettle();

    rebuild(() => shown = true);
    await tester.pump();
    await tester.pump();

    expect(focusMoves(sent), 0);
    handle.dispose();
  });

  testWidgets('a polite LiveMessage is a live region and is not repeated after an announcement', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = listen(tester);
    Widget message(String text) => app(LiveMessage(message: text, child: Text(text)));

    await tester.pumpWidget(message('Name is required'));
    expect(tester.getSemantics(find.text('Name is required')), isSemantics(isLiveRegion: true));
    expect(spoken(sent), isEmpty, reason: 'Android reads the region by itself');
    expect(ScreenReader.spokeRecently('Name is required'), isTrue);

    final context = tester.element(find.text('Name is required'));
    ScreenReader.announce(context, 'Date is required');
    await tester.pumpWidget(message('Date is required'));
    expect(tester.getSemantics(find.text('Date is required')), isNot(isSemantics(isLiveRegion: true)));
    expect(spoken(sent), ['Date is required']);
    handle.dispose();
  });

  testWidgets(
    'on iOS a polite LiveMessage is announced',
    (tester) async {
      final sent = listen(tester);
      await tester.pumpWidget(app(const LiveMessage(message: 'Saved', child: Text('Saved'))));

      expect(spoken(sent), ['Saved']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('an assertive LiveMessage is announced and is not a live region', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = listen(tester);
    await tester.pumpWidget(app(const LiveMessage(message: 'Failed', assertive: true, child: Text('Failed'))));

    expect(spoken(sent), ['Failed']);
    expect(tester.getSemantics(find.text('Failed')), isNot(isSemantics(isLiveRegion: true)));
    handle.dispose();
  });
}

Future<BuildContext> pumpContextWithObserver(WidgetTester tester) async {
  late BuildContext context;
  await tester.pumpWidget(
    app(
      observers: [RouteHeadingFocus()],
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    ),
  );
  return context;
}
