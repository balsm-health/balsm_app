import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_state.dart';

/// Keeps the settings that go with the account (language and country) in its
/// encrypted database as well, so that they are in the backup and sync.
///
/// What the database has counts: after a restore, or once another of the
/// patient's devices changed them, the app takes them over from there.
class AccountSettingsKeeper {
  AccountSettingsKeeper(this._ref, this._state) {
    _shown = _current;
    _state.addListener(_changed);
    _subs = [
      _ref.listenManual(currentUserIdProvider, (_, __) => unawaited(_take()), fireImmediately: true),
      _ref.listenManual(dataRevisionProvider, (_, __) => unawaited(_take())),
    ];
  }

  final WidgetRef _ref;
  final PatientAppState _state;
  late final List<ProviderSubscription<Object?>> _subs;

  /// What the app shows and the database was told.
  late ({LanguageCode lang, CountryCode country}) _shown;
  ProviderSubscription<Object?>? _database;
  Future<void> _last = Future.value();
  bool _isDone = false;

  ({LanguageCode lang, CountryCode country}) get _current => (lang: _state.lang, country: _state.country);

  void dispose() {
    _isDone = true;
    _state.removeListener(_changed);
    [..._subs, _database].nonNulls.map((sub) => sub.close).forEach(_call);
  }

  static void _call(void Function() close) => close();

  void _changed() {
    if (_current == _shown) return;
    final chosen = _shown = _current;
    unawaited(
      _inTurn(
        (store, user) =>
            store.save(user, lang: chosen.lang.value, country: chosen.country.value, chosenAt: DateTime.now()),
      ),
    );
  }

  Future<void> _take() => _inTurn((store, user) async {
        // A restore puts another database in place.
        _database ??= _ref.listenManual(appDatabaseProvider, (_, __) => unawaited(_take()));
        final saved = await store.read(user);
        if (saved == null) return store.save(user, lang: _shown.lang.value, country: _shown.country.value);
        // Changed here meanwhile: that is written next.
        if (_isDone || _current != _shown) return;
        final next = (
          lang: switch (saved.lang) {
            final lang? => LanguageCode.resolveUi(saved: lang, deviceTags: [_shown.lang.value]),
            null => _shown.lang,
          },
          country: CountryCode.tryFromCode(saved.country ?? '') ?? _shown.country,
        );
        if (next == _shown) return;
        _shown = next;
        _state.takeSettings(lang: next.lang, country: next.country);
      });

  /// One after the other. Without an account there is nobody to keep them for,
  /// and a failure costs nothing: the preferences have them too.
  Future<void> _inTurn(Future<void> Function(AccountSettingsStore store, String user) body) =>
      _last = _last.then((_) async {
        if (_isDone) return;
        try {
          final user = _ref.read(currentUserIdProvider)?.value;
          if (user != null) await body(AccountSettingsStore(_ref.read(appDatabaseProvider)), user);
        } on Object catch (e) {
          debugPrint('account settings: ${e.runtimeType}');
        }
      });
}
