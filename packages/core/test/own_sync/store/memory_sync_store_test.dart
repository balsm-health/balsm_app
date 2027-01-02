import 'package:core/src/own_sync/store/memory_sync_store.dart';

import 'sync_store_contract.dart';

void main() => syncStoreContract('the pretend cloud', _MemoryHarness.new);

class _MemoryHarness implements SyncStoreHarness {
  @override
  final MemorySyncStore store = MemorySyncStore(now: () => DateTime.utc(2020, 6));

  @override
  void makeUnreadable(String name) => store.unreadable.add(name);

  @override
  void makeReadable(String name) => store.unreadable.remove(name);
}
