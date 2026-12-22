package com.nightshift.gaming

import android.content.Intent
import android.content.ComponentName
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nightshift/stream")
            .setMethodCallHandler { call, result ->
                if (call.method == "openClient") {
                    val launch = packageManager.getLaunchIntentForPackage("com.limelight.noir")
                    if (launch == null) {
                        result.error("stream_client", "Install Artemis before opening streaming settings.", null)
                    } else {
                        startActivity(launch)
                        result.success(null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "launch") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val hostName = call.argument<String>("hostName")
                val hostUuid = call.argument<String>("hostUuid")
                val gameName = call.argument<String>("gameName")
                val gameUuid = call.argument<String>("gameUuid")
                if (hostName.isNullOrBlank() || gameName.isNullOrBlank()) {
                    result.error("invalid", "Missing host or game name", null)
                    return@setMethodCallHandler
                }
                // Artemis's ShortcutTrampoline resolves existing paired credentials.
                val intent = Intent().apply {
                    component = ComponentName("com.limelight.noir", "com.limelight.ShortcutTrampoline")
                    putExtra("Name", hostName)
                    putExtra("AppName", gameName)
                    if (!hostUuid.isNullOrBlank()) putExtra("UUID", hostUuid)
                    if (!gameUuid.isNullOrBlank()) putExtra("AppUUID", gameUuid)
                }
                try {
                    startActivity(intent)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("stream_client", "Artemis could not be opened. Install and pair it first.", null)
                }
            }
    }
}
