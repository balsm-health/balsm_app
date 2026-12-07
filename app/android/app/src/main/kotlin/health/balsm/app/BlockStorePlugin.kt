package health.balsm.app

import android.content.Context
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.DeleteBytesRequest
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Backs lib/src/backup/keys/block_store_key_store.dart. Holds backup master
 * keys in Google Block Store, one entry per backup (the Dart side names the
 * entry `balsm.backup.bmk.<backupId>`), so a restored device recovers them
 * silently and phones on the same Google account never overwrite or delete
 * each other's key. Block Store calls are asynchronous; results complete
 * from the Task listeners. Key bytes are never logged.
 */
class BlockStorePlugin(context: Context, messenger: BinaryMessenger) {
    private val client by lazy { Blockstore.getClient(context) }

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(::onMethodCall)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isE2EEncryptionAvailable" -> client.isEndToEndEncryptionAvailable
                .addOnSuccessListener { result.success(it) }
                .addOnFailureListener { fail(result, it) }

            "store" -> store(call, result)
            "retrieve" -> retrieve(call, result)
            "delete" -> delete(call, result)
            "hasAnyKey" -> hasAnyKey(result)
            else -> result.notImplemented()
        }
    }

    /** The entry name, which must be one of this app's backup key entries. */
    private fun entry(call: MethodCall, result: MethodChannel.Result): String? {
        val key = call.argument<String>("key")
        if (key == null || !key.startsWith(KEY_PREFIX)) {
            result.error("blockstore", "a backup key entry is required", null)
            return null
        }
        return key
    }

    private fun store(call: MethodCall, result: MethodChannel.Result) {
        val key = entry(call, result) ?: return
        val bytes = call.argument<ByteArray>("bytes")
        if (bytes == null) {
            result.error("blockstore", "store requires bytes", null)
            return
        }
        val data = StoreBytesData.Builder().setKey(key).setBytes(bytes).setShouldBackupToCloud(true).build()
        client.storeBytes(data)
            .addOnSuccessListener { result.success(null) }
            .addOnFailureListener { fail(result, it) }
    }

    private fun retrieve(call: MethodCall, result: MethodChannel.Result) {
        val key = entry(call, result) ?: return
        val request = RetrieveBytesRequest.Builder().setKeys(listOf(key)).build()
        client.retrieveBytes(request)
            .addOnSuccessListener { response -> result.success(response.blockstoreDataMap[key]?.bytes) }
            .addOnFailureListener { fail(result, it) }
    }

    /**
     * Whether any of this app's backup key entries exists, answered as a
     * yes/no only: no entry names or bytes cross the channel. Read-only, no UI.
     */
    private fun hasAnyKey(result: MethodChannel.Result) {
        val request = RetrieveBytesRequest.Builder().setRetrieveAll(true).build()
        client.retrieveBytes(request)
            .addOnSuccessListener { response ->
                result.success(response.blockstoreDataMap.keys.any { it.startsWith(KEY_PREFIX) })
            }
            .addOnFailureListener { fail(result, it) }
    }

    private fun delete(call: MethodCall, result: MethodChannel.Result) {
        val key = entry(call, result) ?: return
        client.deleteBytes(DeleteBytesRequest.Builder().setKeys(listOf(key)).build())
            .addOnSuccessListener { result.success(null) }
            .addOnFailureListener { fail(result, it) }
    }

    private fun fail(result: MethodChannel.Result, error: Exception) {
        result.error("blockstore", error.message ?: error.javaClass.simpleName, null)
    }

    private companion object {
        const val CHANNEL = "balsm/blockstore"
        const val KEY_PREFIX = "balsm.backup.bmk."
    }
}
