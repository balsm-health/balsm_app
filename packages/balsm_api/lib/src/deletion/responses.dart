class DeletionIntakeResponse {
  const DeletionIntakeResponse({required this.graceUntil, this.deletionState, this.confirmation});

  factory DeletionIntakeResponse.fromJson(Map<String, dynamic> json) => DeletionIntakeResponse(
        // Unparseable reads as unknown: the request still went through.
        graceUntil: _utc(json['grace_until']),
        deletionState: json['deletion_state'] as String?,
        confirmation: json['confirmation'] as String?,
      );

  /// End of the grace period; null while awaiting email confirmation.
  final DateTime? graceUntil;

  /// 'email' when the server emailed a confirmation link and the grace period
  /// has not started; 'none' (or absent, older servers) when it started now.
  final String? confirmation;

  bool get awaitsEmailConfirmation => confirmation == 'email';

  /// Wire values: 'ACTIVE' | 'DELETION_REQUESTED' | 'DELETION_CANCELLED'.
  final String? deletionState;
}

class DeletionCancelResponse {
  const DeletionCancelResponse({this.deletionState});

  factory DeletionCancelResponse.fromJson(Map<String, dynamic> json) =>
      DeletionCancelResponse(deletionState: json['deletion_state'] as String?);

  final String? deletionState;
}

/// Where an account's deletion stands (`GET /account/deletion/status`, and the
/// answer to resend and cancel-pending).
class DeletionStatusResponse {
  const DeletionStatusResponse({required this.state, this.emailSentTo, this.expiresAt, this.graceUntil});

  factory DeletionStatusResponse.fromJson(Map<String, dynamic> json) => DeletionStatusResponse(
        state: json['state'] as String? ?? 'none',
        emailSentTo: json['email_sent_to'] as String?,
        expiresAt: _utc(json['expires_at']),
        graceUntil: _utc(json['grace_until']),
      );

  /// Wire values: 'none' | 'awaiting_email_confirmation' | 'scheduled'.
  final String state;

  /// The address the link went to, masked by the server (`m***@g***.com`).
  final String? emailSentTo;

  /// When the emailed link stops working.
  final DateTime? expiresAt;

  /// End of the grace period once scheduled.
  final DateTime? graceUntil;
}

/// `POST /deletion/confirm` (JSON): the status shape, `scheduled` with
/// `grace_until`. Read leniently — only the date matters here.
class DeletionLinkConfirmResponse {
  const DeletionLinkConfirmResponse({this.graceUntil});

  factory DeletionLinkConfirmResponse.fromJson(Map<String, dynamic> json) =>
      DeletionLinkConfirmResponse(graceUntil: _utc(json['grace_until']));

  final DateTime? graceUntil;
}

/// `POST /account/deletion/reauth-code`: where the code went (masked) and how
/// long it works.
class DeletionReauthCodeResponse {
  const DeletionReauthCodeResponse({this.sentTo, this.expiresIn});

  factory DeletionReauthCodeResponse.fromJson(Map<String, dynamic> json) => DeletionReauthCodeResponse(
        sentTo: json['sent_to'] as String?,
        expiresIn: switch (json['expires_in_seconds']) {
          final int s => Duration(seconds: s),
          _ => null,
        },
      );

  /// Masked by the server (`m***@p***.com`).
  final String? sentTo;
  final Duration? expiresIn;
}

DateTime? _utc(Object? raw) => raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
