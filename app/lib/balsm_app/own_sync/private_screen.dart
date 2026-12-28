import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How asking for the phone's own lock ended.
enum LockAnswer {
  opened,
  refused,

  /// The phone has no lock to ask for.
  none,
}

/// The phone's lock, and a screen that is kept out of pictures: not in the app
/// switcher, and where the phone allows it not in a screenshot either.
abstract interface class PrivateScreen {
  /// Asks for the phone's PIN, pattern, face or fingerprint. [reason] is shown.
  Future<LockAnswer> unlock(String reason);

  /// From now until [show], what is on the screen is kept out of pictures.
  Future<void> hide();
  Future<void> show();

  /// A picture was taken after all, or the screen is being recorded: iOS says
  /// so but does not prevent it.
  Stream<void> get pictures;
}

/// Answered by PrivateScreenPlugin.kt and PrivateScreenPlugin.swift. Nothing
/// that is on the screen is ever sent there.
class PhonePrivateScreen implements PrivateScreen {
  PhonePrivateScreen({MethodChannel channel = const MethodChannel('balsm/private_screen')}) : _channel = channel {
    _channel.setMethodCallHandler((call) async => call.method == 'picture' ? _pictures.add(null) : null);
  }

  final MethodChannel _channel;
  final _pictures = StreamController<void>.broadcast();

  @override
  Stream<void> get pictures => _pictures.stream;

  /// Anything unexpected counts as refused: the lock is never skipped.
  @override
  Future<LockAnswer> unlock(String reason) async {
    try {
      return switch (await _channel.invokeMethod<String>('unlock', {'reason': reason})) {
        'opened' => LockAnswer.opened,
        'none' => LockAnswer.none,
        _ => LockAnswer.refused,
      };
    } on Exception {
      return LockAnswer.refused;
    }
  }

  /// Throws when the phone cannot: then nothing may be shown.
  @override
  Future<void> hide() => _channel.invokeMethod<void>('hide');

  @override
  Future<void> show() async {
    try {
      await _channel.invokeMethod<void>('show');
    } on Exception {
      // It stays kept out of pictures, which does no harm.
    }
  }
}

/// Null where there is none (the web, a computer): no code is shown there.
final privateScreenProvider = Provider<PrivateScreen?>(
  (_) => switch (defaultTargetPlatform) {
    _ when kIsWeb => null,
    TargetPlatform.iOS || TargetPlatform.android => PhonePrivateScreen(),
    _ => null,
  },
);
