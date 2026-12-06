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
 * Backs lib/src/backup/keys/block_store_key_store.dart. Holds the backup master
 * key in Google Block Store so a restored device recovers it silently. Block
 * Store calls are asynchronous; results complete from the Task listeners.
 * Key bytes are never logged.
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
            "retrieve" -> retrieve(result)

            "delete" -> client
                .deleteBytes(DeleteBytesRequest.Builder().setKeys(listOf(BMK_KEY, ID_KEY)).build())
                .addOnSuccessListener { result.success(null) }
                .addOnFailureListener { fail(result, it) }

            else -> result.notImplemented()
        }
    }

    private fun store(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        val bytes = call.argument<ByteArray>("bytes")
        val backupId = call.argument<String>("backupId")
        if (key == null || bytes == null || backupId == null) {
            result.error("blockstore", "store requires key, bytes and backupId", null)
            return
        }
        val keyData = StoreBytesData.Builder().setKey(key).setBytes(bytes).setShouldBackupToCloud(true).build()
        client.storeBytes(keyData)
            .addOnSuccessListener {
                val idData = StoreBytesData.Builder()
                    .setKey(ID_KEY)
                    .setBytes(backupId.toByteArray(Charsets.UTF_8))
                    .setShouldBackupToCloud(true)
                    .build()
                client.storeBytes(idData)
                    .addOnSuccessListener { result.success(null) }
                    .addOnFailureListener { fail(result, it) }
            }
            .addOnFailureListener { fail(result, it) }
    }

    private fun retrieve(result: MethodChannel.Result) {
        val request = RetrieveBytesRequest.Builder().setKeys(listOf(BMK_KEY, ID_KEY)).build()
        client.retrieveBytes(request)
            .addOnSuccessListener { response ->
                val data = response.blockstoreDataMap
                val bytes = data[BMK_KEY]?.bytes
                val id = data[ID_KEY]?.bytes
                if (bytes == null || id == null) {
                    result.success(null)
                } else {
                    result.success(mapOf("bytes" to bytes, "backupId" to String(id, Charsets.UTF_8)))
                }
            }
            .addOnFailureListener { fail(result, it) }
    }

    private fun fail(result: MethodChannel.Result, error: Exception) {
        result.error("blockstore", error.message ?: error.javaClass.simpleName, null)
    }

    private companion object {
        const val CHANNEL = "balsm/blockstore"
        const val BMK_KEY = "balsm.backup.bmk"
        const val ID_KEY = "balsm.backup.id"
    }
}
