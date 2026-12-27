import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ScopeStatus status(SyncState state) => ScopeStatus(cloud: 'drive', kind: 'care', profile: 'self', state: state);
  SyncState? shown(List<SyncState> states) => ScopeStatus.mostUrgent(states.map(status))?.state;

  test('nothing to show for no scopes', () => expect(shown([]), isNull));

  test('one failure is shown over many synced', () {
    expect(shown([SyncState.synced, SyncState.failed, SyncState.synced]), SyncState.failed);
  });

  test('"Synced" is not shown while one is waiting', () {
    expect(shown([SyncState.synced, SyncState.waitingToRemove]), SyncState.waitingToRemove);
  });

  test('"Synced" is not shown while files are uploading', () {
    expect(shown([SyncState.synced, SyncState.filesUploading]), SyncState.filesUploading);
  });

  test('"Off" is shown only when nothing syncs', () {
    expect(shown([SyncState.off, SyncState.synced]), SyncState.synced);
  });

  test('a missing password is the most urgent', () {
    expect(shown(SyncState.values), SyncState.needsPassword);
  });
}
