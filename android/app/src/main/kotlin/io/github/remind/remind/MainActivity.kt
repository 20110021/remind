package io.github.remind.remind

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import org.json.JSONArray

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "remind/system")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestBatteryExemption" -> {
                        requestBatteryExemption()
                        result.success(null)
                    }
                    "startRepeatAt" -> {
                        startRepeatAt(call.argument<Int>("id")!!, call.argument<Number>("at")!!.toLong())
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Moves the first alarm of a repeating notification, which the plugin always sets to the next
     * matching time of day. From there on the plugin repeats it by itself. This edits the plugin's
     * own list, so check it when upgrading flutter_local_notifications.
     */
    private fun startRepeatAt(id: Int, at: Long) {
        val prefs = getSharedPreferences(SCHEDULED, MODE_PRIVATE)
        val list = JSONArray(prefs.getString(SCHEDULED, "[]"))
        val details = (0 until list.length()).map(list::getJSONObject).first { it.getInt("id") == id }
        val zone = ZoneId.of(details.getString("timeZoneName"))
        details.put("scheduledDateTime", LocalDateTime.ofInstant(Instant.ofEpochMilli(at), zone).toString())
        prefs.edit().putString(SCHEDULED, list.toString()).apply()

        val alarm = PendingIntent.getBroadcast(
            this,
            id,
            Intent(this, ScheduledNotificationReceiver::class.java)
                .putExtra("notificationDetails", details.toString()),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val alarms = getSystemService(AlarmManager::class.java)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(at, alarm), alarm)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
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
        const val SCHEDULED = "scheduled_notifications"
    }
}
