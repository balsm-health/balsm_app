import 'package:core/src/own_sync/status/scope_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ScopeStatus status(OwnSyncState state) => ScopeStatus(cloud: 'drive', kind: 'care', profile: 'self', state: state);
  OwnSyncState? shown(List<OwnSyncState> states) => ScopeStatus.mostUrgent(states.map(status))?.state;

  test('nothing to show for no scopes', () => expect(shown([]), isNull));

  test('one failure is shown over many synced', () {
    expect(shown([OwnSyncState.synced, OwnSyncState.failed, OwnSyncState.synced]), OwnSyncState.failed);
  });

  test('"Synced" is not shown while one is waiting', () {
    expect(shown([OwnSyncState.synced, OwnSyncState.waitingToRemove]), OwnSyncState.waitingToRemove);
  });

  test('"Synced" is not shown while files are uploading', () {
    expect(shown([OwnSyncState.synced, OwnSyncState.filesUploading]), OwnSyncState.filesUploading);
  });

  test('"Off" is shown only when nothing syncs', () {
    expect(shown([OwnSyncState.off, OwnSyncState.synced]), OwnSyncState.synced);
  });

  test('a missing password is the most urgent', () {
    expect(shown(OwnSyncState.values), OwnSyncState.needsPassword);
  });
}
