package io.github.ezzeldinabdulhafiz.memora

import android.Manifest
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "memora/recording").setMethodCallHandler { call, result ->
            val service = Intent(this, RecordingService::class.java)
            try {
                when (call.method) {
                    "start" -> {
                        if (Build.VERSION.SDK_INT >= 33) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7)
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(service) else startService(service)
                        result.success(null)
                    }
                    "stop" -> { stopService(service); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) { result.error("recording_service", e.message, null) }
        }
    }
}
