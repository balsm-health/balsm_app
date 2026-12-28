package health.balsm.app

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Backs lib/balsm_app/own_sync/private_screen.dart: asks for the phone's own
 * lock, and keeps the screen out of screenshots, recordings and the app
 * switcher while a code is on it. What is on the screen never comes here.
 */
class PrivateScreenPlugin(private val activity: Activity, messenger: BinaryMessenger) {
    private var waiting: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "unlock" -> unlock(call.argument<String>("reason"), result)
                "hide" -> {
                    activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "show" -> {
                    activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // The newer BiometricPrompt has no way to a PIN alone before Android 11.
    @Suppress("DEPRECATION")
    private fun unlock(reason: String?, result: MethodChannel.Result) {
        val keyguard = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val intent = if (keyguard.isDeviceSecure) keyguard.createConfirmDeviceCredentialIntent(null, reason) else null
        if (intent == null) return result.success("none")
        waiting?.success("refused")
        waiting = result
        try {
            activity.startActivityForResult(intent, REQUEST)
        } catch (e: ActivityNotFoundException) {
            answer("refused")
        }
    }

    /** True when the answer was for this. */
    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        answer(if (resultCode == Activity.RESULT_OK) "opened" else "refused")
        return true
    }

    private fun answer(what: String) {
        waiting?.success(what)
        waiting = null
    }

    private companion object {
        const val CHANNEL = "balsm/private_screen"

        // Apart from those of the Flutter plugins; at most 16 bits.
        const val REQUEST = 0x5C0D
    }
}
