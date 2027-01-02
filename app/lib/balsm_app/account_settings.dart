import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_state.dart';

/// Keeps the language, which goes with the account, in its encrypted database
/// as well, so that it is in the backup and sync. The country does not go
/// along: it says where this device is.
///
/// What the database has counts: after a restore, or once another of the
/// patient's devices changed it, the app takes it over from there. Except
/// for a language chosen while nobody was signed in: that is the later choice.
class AccountSettingsKeeper {
  AccountSettingsKeeper(this._ref, this._state) {
    _shown = _state.lang;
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
  late LanguageCode _shown;
  ProviderSubscription<Object?>? _database;
  Future<void> _last = Future.value();
  bool _isDone = false;

  void dispose() {
    _isDone = true;
    _state.removeListener(_changed);
    [..._subs, _database].nonNulls.map((sub) => sub.close).forEach(_call);
  }

  static void _call(void Function() close) => close();

  void _changed() {
    if (_state.lang == _shown) return;
    final chosen = _shown = _state.lang;
    // Kept until there is an account to save it for.
    _state.hasUnsavedLang = true;
    unawaited(_inTurn((store, user) => _save(store, user, chosen)));
  }

  Future<void> _save(AccountSettingsStore store, String user, LanguageCode chosen) async {
    await store.saveLanguage(user, chosen.value, chosenAt: DateTime.now());
    if (_state.lang == chosen) _state.hasUnsavedLang = false;
  }

  Future<void> _take() => _inTurn((store, user) async {
        // A restore puts another database in place.
        _database ??= _ref.listenManual(appDatabaseProvider, (_, __) => unawaited(_take()));
        if (_state.hasUnsavedLang) return _save(store, user, _state.lang);
        final saved = await store.language(user);
        if (saved == null) return store.saveLanguage(user, _shown.value);
        // Changed here meanwhile: that is written next.
        if (_isDone || _state.lang != _shown) return;
        final next = LanguageCode.resolveUi(saved: saved, deviceTags: [_shown.value]);
        if (next == _shown) return;
        _shown = next;
        _state.setLang(next);
      });

  /// One after the other. Without an account there is nobody to keep it for,
  /// and a failure costs nothing: the preferences have it too.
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
