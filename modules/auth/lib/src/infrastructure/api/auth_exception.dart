import '../../domain/value_objects/account_link_offer.dart';

/// Typed exception for auth-related API errors.
/// PHI constraint: [message] must not contain email, userId, or other PII.
class AuthException implements Exception {
  const AuthException({
    required this.code,
    required this.message,
    this.statusCode,
    this.retryAfterSeconds,
    this.attemptsLeft,
    this.linkOffer,
  });

  /// Machine-readable error code (e.g. 'otp_expired', 'account_locked').
  final String code;

  /// The HTTP status, when the error came from a response.
  final int? statusCode;

  /// Human-readable message safe for display. Must not contain PII.
  final String message;

  /// The `Retry-After` header (seconds) of a lock (423) or rate limit (429).
  final int? retryAfterSeconds;

  /// Tries left after a wrong link code (401 `InvalidCode`).
  final int? attemptsLeft;

  /// The choice to offer after a first Apple/Google sign-in found an existing
  /// account (409 `AccountLinkRequired`). Holds an email: never log it.
  final AccountLinkOffer? linkOffer;

  @override
  String toString() => 'AuthException($code): $message';
}
