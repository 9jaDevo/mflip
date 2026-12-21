package com.mflip.game

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
