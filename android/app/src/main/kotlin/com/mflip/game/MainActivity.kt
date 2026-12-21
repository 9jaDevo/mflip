package com.mflip.game

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 712) {
            pending?.success(VaultReminder.allowed(this))
            pending = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mflip/reminders")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "request" -> {
                        if (android.os.Build.VERSION.SDK_INT >= 33 && !VaultReminder.allowed(this) && pending == null) {
                            pending = result
                            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 712)
                        } else result.success(VaultReminder.allowed(this))
                    }
                    "replace" -> {
                        VaultReminder.replace(this, call.arguments as Map<*, *>)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mflip/platform")
            .setMethodCallHandler { call, result ->
                if (call.method == "isPlayGamesPc") {
                    result.success(packageManager.hasSystemFeature("com.google.android.play.feature.HPE_EXPERIENCE"))
                } else {
                    result.notImplemented()
                }
            }
    }
}
