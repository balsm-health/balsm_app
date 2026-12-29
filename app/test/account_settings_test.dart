import 'package:app/balsm_app/account_settings.dart';
import 'package:app/balsm_app/app_state.dart';
import 'package:core/core.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Language and country are kept with the account. Invented data only.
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
    expect((await store().read('u1'))?.lang, 'en');
  });

  testWidgets('a change is saved', (tester) async {
    await open(tester);
    state.setLang(LanguageCode.ar);
    await tester.runAsync(pumpEventQueue);
    expect((await store().read('u1'))?.lang, 'ar');
  });

  testWidgets('what a backup brought is taken over', (tester) async {
    await store().save('u1', lang: 'ar', country: 'SA', chosenAt: DateTime(2026));
    await open(tester);
    expect((state.lang, state.country.value), (LanguageCode.ar, 'SA'));
  });

  testWidgets('and so is what another device changed', (tester) async {
    final container = await open(tester);
    await store().save('u1', lang: 'ar', country: 'EG', chosenAt: DateTime(2026));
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
