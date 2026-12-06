import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'server_url.dart';

/// A user-defined backend saved from the Dev Config Environment tab.
class SavedEnv {
  const SavedEnv({required this.id, required this.name, required this.url});
  factory SavedEnv.fromJson(Map<String, dynamic> j) =>
      SavedEnv(id: j['id'] as String, name: j['name'] as String, url: j['url'] as String);
  final String id;
  final String name;
  final String url;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'url': url};
}

/// Feature-flag descriptor for the Environment tab (mirrors devconfig.jsx
/// `DC_FLAGS`). Persist-only for now — toggles are stored, effects are wired
/// per-flag over time.
class DevFlag {
  const DevFlag(this.id, this.label, this.desc);
  final String id;
  final String label;
  final String desc;
}

/// Id of the flag that lifts the care map's zoom floor. Named so callers
/// reference it rather than retyping the string.
const kFlagMapNoZoomFloor = 'map_no_zoom_floor';

const kDevFlags = <DevFlag>[
  DevFlag(
    kFlagMapNoZoomFloor,
    'Map: no zoom floor',
    'Query the care directory at any zoom, to inspect national coverage',
  ),
  DevFlag('offline', 'Force offline mode', 'Simulate no network connectivity'),
  DevFlag('slow_net', 'Throttle to 3G', 'Limit API throughput to 400 kbps'),
  DevFlag('mock_api', 'Mock API responses', 'Serve fixture data instead of live'),
  DevFlag('rtl_dbg', 'RTL debug overlay', 'Highlight directionality issues'),
];

/// Persists Dev Config state: saved custom environments and feature flags in
/// [SharedPreferences]; the log-encryption key in the OS keychain (never prefs
/// — it is a secret). Dev-tooling only.
class DevConfigStore extends ChangeNotifier {
  DevConfigStore({FlutterSecureStorage? secureStorage})
      // macOS: legacy file keychain — the data-protection keychain needs a
      // provisioned keychain-access-group entitlement (-34018 without it).
      : _secure =
            secureStorage ?? const FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));

  /// Shared instance, so a flag toggled in Dev Config is visible to the code it
  /// affects. The screen and the features that read flags must see the same
  /// object or a toggle changes nothing outside the panel.
  static final DevConfigStore instance = DevConfigStore();

  final FlutterSecureStorage _secure;

  static const _kSavedEnvs = 'balsm_dev_saved_envs';
  static const _kFlagPrefix = 'balsm_flag_';
  static const _kEncKey = 'balsm.dev_log_key';

  List<SavedEnv> _savedEnvs = [];
  final Map<String, bool> _flags = Map.fromEntries(kDevFlags.map((f) => MapEntry(f.id, false)));
  String _encKey = '';

  List<SavedEnv> get savedEnvs => List.unmodifiable(_savedEnvs);
  bool flag(String id) => _flags[id] ?? false;
  String get encKey => _encKey;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getString(_kSavedEnvs);
    if (raw != null) {
      try {
        final loaded = (jsonDecode(raw) as List).map((e) => SavedEnv.fromJson(e as Map<String, dynamic>)).toList();
        // Older builds saved a custom server as typed, so `192.168.8.3:5050`
        // may be stored without its scheme. Repair it the way the active
        // server is repaired on boot, or the entry never matches the server it
        // selects. One that cannot be repaired stays as it is, to edit or delete.
        _savedEnvs = loaded
            .map(
              (e) => switch (normalizeServerUrl(e.url)) {
                final url? when url != e.url => SavedEnv(id: e.id, name: e.name, url: url),
                _ => e,
              },
            )
            .toList();
        if (!listEquals(_savedEnvs.map((e) => e.url).toList(), loaded.map((e) => e.url).toList())) {
          await _persistEnvs();
        }
      } on Object catch (_) {
        _savedEnvs = [];
      }
    }

    void readFlag(DevFlag f) => _flags[f.id] = prefs.getBool('$_kFlagPrefix${f.id}') ?? false;
    kDevFlags.forEach(readFlag);

    _encKey = await _secure.read(key: _kEncKey) ?? '';
    if (_encKey.isEmpty) {
      _encKey = _generateKey();
      await _secure.write(key: _kEncKey, value: _encKey);
    }

    notifyListeners();
  }

  Future<SavedEnv> addSavedEnv(String name, String url) async {
    final env = SavedEnv(id: 'saved_${DateTime.now().microsecondsSinceEpoch}', name: name.trim(), url: url.trim());
    _savedEnvs = [..._savedEnvs, env];
    await _persistEnvs();
    return env;
  }

  Future<void> updateSavedEnv(String id, String name, String url) async {
    _savedEnvs = _savedEnvs.map((e) => e.id == id ? SavedEnv(id: id, name: name.trim(), url: url.trim()) : e).toList();
    await _persistEnvs();
  }

  Future<void> deleteSavedEnv(String id) async {
    _savedEnvs = _savedEnvs.where((e) => e.id != id).toList();
    await _persistEnvs();
  }

  Future<void> setFlag(String id, bool value) async {
    _flags[id] = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_kFlagPrefix$id', value);
    notifyListeners();
  }

  /// Mints a new log-encryption key and keeps it.
  ///
  /// The key is shown in Dev Config and copied out to whoever is meant to open
  /// an exported bundle, so it travels: into a chat, a ticket, a screenshot.
  /// Regenerating is how a key that has travelled stops opening the next
  /// export. Bundles already exported keep their old key and are unreadable
  /// with this one — the exports are encrypted with the key of the moment, not
  /// re-encrypted later.
  Future<String> regenerateEncKey() async {
    _encKey = _generateKey();
    await _secure.write(key: _kEncKey, value: _encKey);
    notifyListeners();
    return _encKey;
  }

  Future<void> _persistEnvs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSavedEnvs, jsonEncode(_savedEnvs.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  static String _generateKey() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(20, (_) => rnd.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}
