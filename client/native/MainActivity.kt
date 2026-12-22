package com.nightshift.gaming

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Development shell only. Published Android builds use the embedded engine. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nightshift/stream")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEmbedded" -> result.success(false)
                    "openClient", "launch" -> result.error(
                        "stream_client", "Install the standalone Echo APK to use streaming.", null)
                    else -> result.notImplemented()
                }
            }
    }
}
