class DeletionIntakeResponse {
  const DeletionIntakeResponse({required this.graceUntil, this.deletionState, this.confirmation});

  factory DeletionIntakeResponse.fromJson(Map<String, dynamic> json) => DeletionIntakeResponse(
        graceUntil: switch (json['grace_until']) {
          final String s => DateTime.parse(s).toUtc(),
          _ => null,
        },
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
