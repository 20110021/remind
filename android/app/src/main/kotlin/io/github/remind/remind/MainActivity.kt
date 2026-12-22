package io.github.remind.remind

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "remind/system")
            .setMethodCallHandler { call, result ->
                if (call.method == "requestBatteryExemption") {
                    requestBatteryExemption()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    /** Shows the system dialog once; declining it is final. */
    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption() {
        val prefs = getPreferences(MODE_PRIVATE)
        val power = getSystemService(PowerManager::class.java)
        if (prefs.getBoolean(ASKED, false) || power.isIgnoringBatteryOptimizations(packageName)) return
        prefs.edit().putBoolean(ASKED, true).apply()
        try {
            startActivity(
                Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                ),
            )
        } catch (_: ActivityNotFoundException) {
            // Some systems have no such dialog.
        }
    }

    private companion object {
        const val ASKED = "battery_exemption_asked"
    }
}
