import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _User extends Notifier<UserId?> {
  @override
  UserId? build() => const UserId.value('u1');

  // A test handle on the signed-in user, not a property of it.
  // ignore: use_setters_to_change_properties
  void set(UserId? id) => state = id;
}

final _userProvider = NotifierProvider<_User, UserId?>(_User.new);

/// What this session remembers about a deletion belongs to the person signed
/// in: it never carries over to whoever signs in next.
void main() {
  ProviderContainer make() {
    final container = ProviderContainer(
      overrides: [currentUserIdProvider.overrideWith((ref) => ref.watch(_userProvider))],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('signing out forgets the pending email confirmation', () {
    final container = make();
    container.read(deletionAwaitingEmailProvider.notifier).markAwaiting();
    expect(container.read(deletionAwaitingEmailProvider), isTrue);

    container.read(_userProvider.notifier).set(null);

    expect(container.read(deletionAwaitingEmailProvider), isFalse);
  });

  test('another account signing in starts clean', () {
    final container = make();
    container.read(deletionAwaitingEmailProvider.notifier).markAwaiting();

    container.read(_userProvider.notifier).set(const UserId.value('u2'));

    expect(container.read(deletionAwaitingEmailProvider), isFalse);
  });
}
