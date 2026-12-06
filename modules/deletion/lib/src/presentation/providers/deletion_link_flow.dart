import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/use_cases/deletion_status_use_cases.dart';

/// The emailed-link screen: a request in flight, and what the last one came to.
@immutable
class DeletionLinkState {
  const DeletionLinkState({this.busy = false, this.outcome});

  final bool busy;

  /// Null until the person taps the button.
  final LinkOutcome? outcome;

  @override
  bool operator ==(Object other) => other is DeletionLinkState && other.busy == busy && other.outcome == outcome;

  @override
  int get hashCode => Object.hash(busy, outcome);
}

/// Follows an emailed deletion link when the person taps the button. The
/// token passes through [follow] and is never kept or logged.
class DeletionLinkNotifier extends Notifier<DeletionLinkState> {
  @override
  DeletionLinkState build() => const DeletionLinkState();

  Future<void> follow(DeletionLinkAction action, String token) async {
    if (state.busy) return;
    state = DeletionLinkState(busy: true, outcome: state.outcome);
    final outcome = await ref.read(followDeletionLinkUseCaseProvider).call(action, token);
    if (!ref.mounted) return;
    state = DeletionLinkState(outcome: outcome);
  }
}

/// One link screen at a time; dropped when it closes.
final NotifierProvider<DeletionLinkNotifier, DeletionLinkState> deletionLinkProvider =
    NotifierProvider.autoDispose<DeletionLinkNotifier, DeletionLinkState>(DeletionLinkNotifier.new);
