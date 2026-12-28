package com.mflip.game

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var eventChannel: MethodChannel? = null
    private var eventLink: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == Intent.ACTION_VIEW) {
            eventLink = intent.dataString
            eventChannel?.invokeMethod("available", null)
        }
    }

    private var pending: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 712) {
            pending?.success(VaultReminder.allowed(this))
            pending = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!CardExport.result(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CardExport.bind(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mflip/cards"))
        PlatformGames(this).register(flutterEngine.dartExecutor.binaryMessenger)
        if (intent.action == Intent.ACTION_VIEW) eventLink = intent.dataString
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mflip/invite")
            .setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                if (call.method != "share" || text == null) {
                    result.notImplemented()
                } else {
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    try {
                        startActivity(Intent.createChooser(send, "Invite friends"))
                        result.success(true)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.success(false)
                    }
                }
            }
        eventChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mflip/events")
        eventChannel?.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                val link = eventLink
                eventLink = null
                result.success(link)
            } else result.notImplemented()
        }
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
