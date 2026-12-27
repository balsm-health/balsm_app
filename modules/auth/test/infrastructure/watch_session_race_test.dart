import 'dart:async';

import 'package:auth/auth.dart';
import 'package:auth/src/infrastructure/repositories/secure_storage_auth_repository.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// Holds back the last of the session's three reads, and lets the test change what is stored.
class _Storage extends SecureStorageWrapper {
  String? token = 'token';
  final hold = Completer<void>();

  @override
  Future<String?> readToken(String key) async {
    final value = token;
    if (key == 'balsm.refresh_token') await hold.future;
    return value;
  }
}

void main() {
  test('a sign-out during the first session read is delivered', () async {
    final storage = _Storage();
    final bus = EventBus();
    final sessions = <AuthSession>[];
    final sub = SecureStorageAuthRepository(storage: storage, eventBus: bus).watchSession().listen(sessions.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();

    storage.token = null;
    bus.publish(const SessionExpired());
    storage.hold.complete();
    await pumpEventQueue();

    expect(sessions.last, isA<Unauthenticated>());
  });
}
