import 'package:app/balsm_app/account_settings.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The language is kept with the account. Invented data only.
void main() {
  late AppDatabase db;
  late PatientAppState state;
  AccountSettingsStore store() => AccountSettingsStore(db);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    state = PatientAppState()..lang = LanguageCode.en;
  });
  tearDown(() => db.close());

  Future<ProviderContainer> open(WidgetTester tester) async {
    late AccountSettingsKeeper keeper;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWith((_) => db),
          currentUserIdProvider.overrideWith((_) => const UserId.value('u1')),
        ],
        child: _Host(onReady: (ref) => keeper = AccountSettingsKeeper(ref, state)),
      ),
    );
    addTearDown(() => keeper.dispose());
    await tester.runAsync(pumpEventQueue);
    return ProviderScope.containerOf(tester.element(find.byType(_Host)));
  }

  testWidgets('what the app started with is noted', (tester) async {
    await open(tester);
    expect(await store().language('u1'), 'en');
  });

  testWidgets('a change is saved', (tester) async {
    await open(tester);
    state.setLang(LanguageCode.ar);
    await tester.runAsync(pumpEventQueue);
    expect(await store().language('u1'), 'ar');
  });

  testWidgets('what a backup brought is taken over', (tester) async {
    await store().saveLanguage('u1', 'ar', chosenAt: DateTime(2026));
    await open(tester);
    expect(state.lang, LanguageCode.ar);
  });

  group('a language chosen while signed out', () {
    setUp(() async {
      await store().saveLanguage('u1', 'en', chosenAt: DateTime(2026));
      state
        ..lang = LanguageCode.ar
        ..hasUnsavedLang = true;
    });

    testWidgets('stays at sign-in', (tester) async {
      await open(tester);
      expect(state.lang, LanguageCode.ar);
    });

    testWidgets('is saved for the account', (tester) async {
      await open(tester);
      expect(await store().language('u1'), 'ar');
    });

    testWidgets('counts once', (tester) async {
      await open(tester);
      expect(state.hasUnsavedLang, isFalse);
    });
  });

  testWidgets('the country stays as this device has it', (tester) async {
    await store().saveLanguage('u1', 'ar', chosenAt: DateTime(2026));
    final before = state.country;
    await open(tester);
    expect(state.country, before);
  });

  testWidgets('and so is what another device changed', (tester) async {
    final container = await open(tester);
    await store().saveLanguage('u1', 'ar', chosenAt: DateTime(2026));
    container.read(dataRevisionProvider.notifier).dataChanged();
    await tester.runAsync(pumpEventQueue);
    expect(state.lang, LanguageCode.ar);
  });
}

class _Host extends ConsumerStatefulWidget {
  const _Host({required this.onReady});
  final void Function(WidgetRef ref) onReady;
  @override
  ConsumerState<_Host> createState() => _HostState();
}

class _HostState extends ConsumerState<_Host> {
  @override
  void initState() {
    super.initState();
    widget.onReady(ref);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
