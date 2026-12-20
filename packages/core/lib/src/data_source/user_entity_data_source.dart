import 'package:equatable/equatable.dart';

import '../../core.dart';

/// Data partitioned by user. Null scope = current authenticated user
/// (`currentUserIdProvider`); explicit [UserId] overrides.
///
/// Holds everything user-specific — including the user's data AT a facility
/// (appointments, prescriptions at clinic X: put the `EntityId` in the key or
/// value, keep the partition on the user). PHI lives here, never in
/// entity/global scope, so logout-wipe (`clear`) removes it reliably.
abstract class UserEntityDataSource<K, V> extends ScopedDataSource<K, V, UserEntityFilter> {}

class UserEntityFilter extends Equatable {
  const UserEntityFilter({this.userId, this.entityId});
  final UserId? userId;
  final EntityId? entityId;

  @override
  List<Object?> get props => [userId, entityId];
}
