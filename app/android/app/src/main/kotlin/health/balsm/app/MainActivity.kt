package health.balsm.app

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var privateScreen: PrivateScreenPlugin? = null

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (privateScreen?.onActivityResult(requestCode, resultCode) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BlockStorePlugin(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        DiskSpacePlugin(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        privateScreen = PrivateScreenPlugin(this, flutterEngine.dartExecutor.binaryMessenger)
        // Answers lib/brands/balsm/install_source.dart. Firebase Test Lab, which
        // runs Play's pre-launch report, sets this system setting on its devices.
        // Product analytics skips them.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "health.balsm.app/install_source")
            .setMethodCallHandler { call, result ->
                if (call.method == "isTestDistribution") {
                    result.success(Settings.System.getString(contentResolver, "firebase.test.lab") == "true")
                } else {
                    result.notImplemented()
                }
            }
    }
}
