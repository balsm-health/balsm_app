package health.balsm.app

import android.content.Context
import android.os.StatFs
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Backs lib/balsm_app/backup/backup_wiring.dart (diskFreeBytes): bytes free on
 * the volume holding the app's files, checked before a backup or restore
 * writes the database snapshot.
 */
class DiskSpacePlugin(context: Context, messenger: BinaryMessenger) {
    private val filesDir = context.filesDir

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "freeBytes") {
                try {
                    result.success(StatFs(filesDir.path).availableBytes)
                } catch (e: IllegalArgumentException) {
                    result.error("unavailable", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private companion object {
        const val CHANNEL = "balsm/disk"
    }
}
