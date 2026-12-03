/// Where this account's deletion stands, as the server reports it.
enum DeletionStatusState {
  /// Nothing requested (or the request was dropped).
  none,

  /// A confirmation link was emailed; nothing is scheduled until it is opened.
  awaitingEmailConfirmation,

  /// Confirmed: the grace period is running.
  scheduled;

  /// Unknown values read as [none]: a newer server state this build has not
  /// heard of must not strand the person on a screen they cannot leave.
  static DeletionStatusState fromWire(String? raw) => switch (raw) {
        'awaiting_email_confirmation' => awaitingEmailConfirmation,
        'scheduled' => scheduled,
        _ => none,
      };
}

class DeletionStatus {
  const DeletionStatus({required this.state, this.emailSentTo, this.expiresAt, this.graceUntil});

  static const none = DeletionStatus(state: DeletionStatusState.none);

  final DeletionStatusState state;

  /// Masked by the server (`m***@g***.com`); the full address never reaches
  /// the app here.
  final String? emailSentTo;

  /// When the emailed link stops working.
  final DateTime? expiresAt;

  /// End of the grace period, once scheduled.
  final DateTime? graceUntil;
}
