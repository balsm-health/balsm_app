import 'package:balsm_api/balsm_api.dart';

/// Synthetic sessions only — no real device or person.
SessionResponse session(
  String id, {
  String type = 'ios',
  bool current = false,
  String? location,
  DateTime? lastActivity,
}) =>
    SessionResponse(
      id: id,
      deviceId: 'dev-$id',
      deviceLabel: 'Device $id',
      deviceType: type,
      firstSeenAt: DateTime.utc(2026),
      lastActivityAt: lastActivity ?? DateTime.utc(2026, 2),
      isCurrent: current,
      approxLocation: location,
    );

class ScriptedSessionsApi implements SessionsApi {
  List<SessionResponse> sessions = const [];
  ApiException? error;
  int revokedCount = 1;
  int listCalls = 0;
  final revoked = <String>[];

  /// Throws [error] when one is set.
  Future<void> _answer() async => switch (error) { final e? => throw e, _ => null };

  @override
  Future<List<SessionResponse>> listSessions({CancelToken? cancelToken}) async {
    listCalls++;
    await _answer();
    return sessions;
  }

  @override
  Future<void> revokeSession(String sessionId, {CancelToken? cancelToken}) async {
    await _answer();
    revoked.add(sessionId);
  }

  @override
  Future<RevokeAllSessionsResponse> revokeAllSessions({CancelToken? cancelToken}) async {
    await _answer();
    return RevokeAllSessionsResponse(revokedCount: revokedCount);
  }
}
