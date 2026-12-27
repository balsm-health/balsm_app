/// The debug-only `ext.balsm.*` hooks design QA and the docshots driver call.
/// One test: they bind once per isolate, to the first shell that mounts.
library;

import 'dart:convert';

import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:app/balsm_app/shell.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'support/cov_shell_harness.dart';
import 'support/flag_overrides.dart';

class _Accounts extends Mock implements ReadAccountRepository {}

void main() {
  testWidgets('each hook drives the running app', (tester) async {
    final accounts = _Accounts();
    when(() => accounts.refresh(any())).thenAnswer((_) async {});
    final api = FakeAccountApi();
    final state = PatientAppState()..attachFlags(flagsWith(const {}));
    await pumpShell(
      tester,
      state: state,
      overrides: [
        readAccountRepositoryProvider.overrideWithValue(accounts),
        accountApiProvider.overrideWithValue(api),
      ],
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);

    Future<Map<String, dynamic>> call(String name, [Map<String, String> params = const {}]) async {
      final response = debugExtensionHandlers['ext.balsm.$name']!('ext.balsm.$name', params);
      await frames(tester);
      final result = await response;
      return {
        if (result.result != null) ...jsonDecode(result.result!) as Map<String, dynamic>,
        if (result.errorDetail != null) 'error': result.errorDetail,
      };
    }

    await call('setTab', {'tab': 'meds'});
    expect(state.tab, AppTab.meds);
    await call('setTab', {'tab': 'home'});

    expect(await call('scroll'), containsPair('ok', true));

    await call('setLang', {'lang': 'ar'});
    expect(state.lang, LanguageCode.ar);
    expect(api.language, 'ar');
    verify(() => accounts.refresh('self')).called(1);
    await call('setLang');
    expect(state.lang, LanguageCode.en);

    expect(await call('setGender', {'gender': 'female'}), containsPair('gender', 'female'));

    final flag = AppFlags.motherChild.key;
    expect(await call('setFlag', {'key': flag, 'on': 'true'}), containsPair('on', true));
    expect(await call('setFlag', {'key': flag, 'on': 'false'}), containsPair('on', false));
    expect(await call('setFlag', {'key': flag}), containsPair('ok', true));
    expect(await call('setFlag', {'key': 'nope'}), containsPair('error', 'unknown flag nope'));
    await call('setFlag', {'key': flag, 'on': 'true'});

    expect(await call('checkinNext'), containsPair('ok', false));
    var advanced = 0;
    state.qaCheckinAdvance = () => advanced++;
    expect(await call('checkinNext'), containsPair('ok', true));
    expect(advanced, 1);
    state.qaCheckinAdvance = null;

    expect(await call('open', {'screen': 'close'}), containsPair('screen', 'close'));
    expect(navigator.canPop(), isFalse);
    for (final screen in [
      'personal',
      'medical',
      'care',
      'emergency',
      'privacy',
      'feedback',
      'ecosystem',
      'storage',
      'quicklog',
      'checkin',
      'addRx',
      'switcher',
      'pregnancy',
      'pregnancyWeeks',
      'pregnancyCard',
      'baby',
    ]) {
      expect(await call('open', {'screen': screen}), containsPair('screen', screen), reason: screen);
    }

    await call('go', {'route': AppRoutes.welcome});
    expect(state.route, AppRoutes.welcome);
    await call('go');
    expect(state.route, AppRoutes.app);

    // The app taken down while the hook waits: an error, not a crash.
    final late = debugExtensionHandlers['ext.balsm.open']!('ext.balsm.open', {'screen': 'personal'});
    await unmountShell(tester);
    expect((await late).errorDetail, 'no navigator');
  });
}
