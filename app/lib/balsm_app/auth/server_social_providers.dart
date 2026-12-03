import 'dart:async';
import 'dart:convert';

import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the API server last said about Sign in with Apple and Google
/// (`GET /auth/providers`): the server's switch, one of the rules in
/// `offeredSocialProviders`.
sealed class ServerSocialProviders {
  const ServerSocialProviders();
}

/// No answer yet on this device: nothing is offered until the server says so.
final class ServerProvidersUnknown extends ServerSocialProviders {
  const ServerProvidersUnknown();
}

/// The server predates the route (404): the PostHog flags decide alone.
final class ServerProvidersUnsupported extends ServerSocialProviders {
  const ServerProvidersUnsupported();
}

/// Which providers the server accepts.
@immutable
final class ServerProvidersKnown extends ServerSocialProviders {
  const ServerProvidersKnown({required this.apple, required this.google});

  final bool apple;
  final bool google;

  @override
  bool operator ==(Object other) => other is ServerProvidersKnown && other.apple == apple && other.google == google;

  @override
  int get hashCode => Object.hash(apple, google);

  @override
  String toString() => 'ServerProvidersKnown(apple: $apple, google: $google)';
}

/// The server's provider switch: the last answer, remembered on the device so
/// a launch without network still knows it. Asked at app start and whenever
/// Welcome, the email screen or Account details opens
/// ([ServerSocialProvidersController.refresh]).
final serverSocialProvidersProvider =
    NotifierProvider<ServerSocialProvidersController, ServerSocialProviders>(ServerSocialProvidersController.new);

class ServerSocialProvidersController extends Notifier<ServerSocialProviders> {
  static const _kStore = 'balsm.auth.providers';
  static const _kUnsupported = 'unsupported';

  Future<void>? _inFlight;

  @override
  ServerSocialProviders build() {
    scheduleMicrotask(_restore);
    return const ServerProvidersUnknown();
  }

  /// Asks the server again. Concurrent calls share one request. Offline, a
  /// timeout or a 5xx changes nothing: the last answer stands.
  Future<void> refresh() => _inFlight ??= _refresh().whenComplete(() => _inFlight = null);

  Future<void> _refresh() async {
    ServerSocialProviders answer;
    try {
      final res = await ref.read(authApiProvider).getProviders();
      answer = ServerProvidersKnown(apple: res.apple, google: res.google);
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
      answer = const ServerProvidersUnsupported();
    } on Object catch (_) {
      // No API wired, or a platform fault: keep what we had.
      return;
    }
    if (!ref.mounted) return;
    state = answer;
    await _save(answer);
  }

  /// Starts from what an earlier launch remembered, unless a fresh answer has
  /// already arrived.
  Future<void> _restore() async {
    final String? raw;
    try {
      raw = await ref.read(globalKVDataSourceProvider).get<String>(_kStore);
    } on Object catch (_) {
      return; // No device store wired, or unreadable: start unknown.
    }
    if (!ref.mounted || state is! ServerProvidersUnknown) return;
    if (_decode(raw) case final remembered?) state = remembered;
  }

  Future<void> _save(ServerSocialProviders answer) async {
    final raw = switch (answer) {
      ServerProvidersKnown(:final apple, :final google) => jsonEncode({'apple': apple, 'google': google}),
      ServerProvidersUnsupported() => _kUnsupported,
      ServerProvidersUnknown() => null,
    };
    if (raw == null) return;
    try {
      await ref.read(globalKVDataSourceProvider).put<String>(_kStore, raw);
    } on Object catch (_) {
      // The answer still holds for this launch.
    }
  }

  static ServerSocialProviders? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw == _kUnsupported) return const ServerProvidersUnsupported();
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      return ServerProvidersKnown(apple: json['apple'] == true, google: json['google'] == true);
    } on Object catch (_) {
      return null;
    }
  }
}
