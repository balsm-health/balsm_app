import 'package:dio/dio.dart';

import 'offline.dart';

/// Transport-level error thrown by every Dio-backed API implementation.
///
/// PHI constraint: [toString] must never include [serverMessage] or any
/// payload content — server text may echo user input (emails, names).
class ApiException implements Exception, OfflineAware {
  const ApiException({
    required this.code,
    this.statusCode,
    this.serverMessage,
    this.retryAfterSeconds,
    this.fromEnvelope = false,
    this.isOffline = false,
    this.methods,
    this.details,
  });

  factory ApiException.fromDioException(DioException e) {
    // A caller-initiated cancellation is not a server error — surface it
    // distinctly so callers can ignore it rather than show a failure.
    if (e.type == DioExceptionType.cancel) {
      return const ApiException(code: 'cancelled');
    }
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String? code;
    String? message;
    List<String>? methods;
    Map<String, dynamic>? details;
    if (data is Map<String, dynamic>) {
      code = data['code'] as String?;
      message = data['message'] as String?;
      methods = _methods(data['methods']);
      final error = data['error'];
      if (error is Map<String, dynamic>) {
        code ??= error['code'] as String?;
        message ??= error['message'] as String?;
        methods ??= _methods(error['methods']);
        details = error;
      }
    }
    final retryAfterRaw = e.response?.headers.value('Retry-After');
    return ApiException(
      code: code ?? codeForStatus(status),
      statusCode: status,
      serverMessage: message,
      retryAfterSeconds: retryAfterRaw == null ? null : int.tryParse(retryAfterRaw),
      isOffline: isOfflineError(e),
      methods: methods,
      details: details,
    );
  }

  factory ApiException.fromEnvelopeError(Object error, {int? statusCode}) {
    if (error is Map<String, dynamic>) {
      return ApiException(
        code: (error['code'] as String?) ?? 'server_error',
        statusCode: statusCode,
        serverMessage: error['message'] as String?,
        fromEnvelope: true,
        details: error,
      );
    }
    return ApiException(
      code: 'server_error',
      statusCode: statusCode,
      fromEnvelope: true,
    );
  }

  /// The string entries of a `methods` list; anything else reads as absent.
  static List<String>? _methods(Object? raw) => raw is List ? List<String>.unmodifiable(raw.whereType<String>()) : null;

  /// Machine-readable code: server-provided `code` when present, else
  /// derived from the HTTP status via [codeForStatus].
  final String code;

  final int? statusCode;

  /// Raw server-provided message. May contain PII — the display layer
  /// decides whether to show it; never log it.
  final String? serverMessage;

  /// Parsed `Retry-After` header in seconds (lockout/rate-limit responses).
  final int? retryAfterSeconds;

  /// True when the failure came from a `{data, error}` envelope on an
  /// otherwise-successful HTTP response (legacy behavior surfaces these as
  /// validation failures with the server message).
  final bool fromEnvelope;

  /// Whether the request never reached a server.
  ///
  /// Decided at construction, where the [DioException] is still in hand, and
  /// carried because every caller catches [ApiException] rather than the dio
  /// error. `code == 'network_error'` cannot stand in for it: that code is also
  /// produced for the null status of a malformed body and for any unmapped
  /// status, and treating those as "offline" would serve stale data to hide a
  /// server bug.
  @override
  final bool isOffline;

  /// The ways this account can prove a recent sign-in, from a 403
  /// `ReauthRequired` body (`password`, `apple`, `google`, `email_code`). Null
  /// when the server sent no list (older servers, and every other error).
  final List<String>? methods;

  /// The whole `error` object of a `{"error": {...}}` body, for refusals that
  /// carry more than a code: `attempts_left` on a wrong link code, the `link`
  /// challenge on 409 `AccountLinkRequired`. Null when the body had none.
  ///
  /// PHI: may hold an email; read typed fields from it, never log it.
  final Map<String, dynamic>? details;

  /// `attempts_left` from a 401 `InvalidCode` body, when the server sent it.
  int? get attemptsLeft => switch (details?['attempts_left']) { final num n => n.toInt(), _ => null };

  bool get isUnauthorized => statusCode == 401 || statusCode == 403;

  /// True when the request was aborted via its [CancelToken].
  bool get isCancelled => code == 'cancelled';

  /// Status → code mapping, lifted verbatim from the legacy auth adapter
  /// (plus 410 for expired emergency-QR tokens).
  static String codeForStatus(int? status) => switch (status) {
        null => 'network_error',
        400 => 'invalid_request',
        401 => 'unauthorized',
        403 => 'forbidden',
        404 => 'not_found',
        409 => 'conflict',
        410 => 'gone',
        422 => 'validation_error',
        423 => 'account_locked',
        429 => 'rate_limited',
        >= 500 => 'server_error',
        _ => 'network_error',
      };

  @override
  String toString() => 'ApiException(code: $code, status: $statusCode)';
}
