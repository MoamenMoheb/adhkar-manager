package com.moamenmoheb.adhkar_sanctuary

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import org.json.JSONArray

object AzanOverlayHelper {
    private const val PREFS_NAME = "adhkar_azan_overlay"
    private const val KEY_ENABLED = "overlay_enabled"
    private const val KEY_VIBRATE = "overlay_vibrate"
    private const val KEY_WALLPAPER = "wallpaper_key"
    private const val KEY_SOUND = "sound_key"
    private const val KEY_CITY = "city_name"
    private const val KEY_CITY_EN = "city_name_en"
    private const val KEY_SCHEDULE = "overlay_schedule_json"
    private const val ALARM_REQUEST_CODE = 9201
    private const val ALARM_SHOW_REQUEST_CODE = 9202
    private const val TEST_ALARM_REQUEST_CODE = 9203
    const val FULLSCREEN_NOTIF_ID = 8899
    const val FULLSCREEN_CHANNEL_ID = "adhkar_azan_overlay_fs_v2"

    fun isArabic(context: Context): Boolean {
        return context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.app_language_code", "ar") != "en"
    }

    fun canDrawOverlays(context: Context): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)
    }

    fun canUseFullScreenIntent(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.canUseFullScreenIntent()
    }

    fun isEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_ENABLED, false)
    }

    fun isVibrate(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_VIBRATE, false)
    }

    fun getWallpaperKey(context: Context): String {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_WALLPAPER, "wall_makkah") ?: "wall_makkah"
    }

    fun getSoundKey(context: Context): String {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SOUND, "azan") ?: "azan"
    }

    fun getCityName(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!isArabic(context)) {
            val en = prefs.getString(KEY_CITY_EN, "") ?: ""
            if (en.isNotBlank()) return en
        }
        return prefs.getString(KEY_CITY, "") ?: ""
    }

    fun saveConfigAndSchedule(
        context: Context,
        enabled: Boolean,
        vibrate: Boolean,
        wallpaperKey: String,
        soundKey: String,
        cityName: String,
        cityNameEn: String,
        scheduleJson: String
    ) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_ENABLED, enabled)
            .putBoolean(KEY_VIBRATE, vibrate)
            .putString(KEY_WALLPAPER, wallpaperKey)
            .putString(KEY_SOUND, soundKey)
            .putString(KEY_CITY, cityName)
            .putString(KEY_CITY_EN, cityNameEn)
            .putString(KEY_SCHEDULE, scheduleJson)
            .apply()

        if (enabled) {
            scheduleNextAlarm(context)
        } else {
            cancelAlarm(context)
        }
    }

    fun cancelAlarm(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(buildAlarmPendingIntent(context, "", "", "", "", 0L, isTest = false))
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        title: String,
        titleEn: String,
        timeText: String,
        timeTextEn: String,
        prayerTimeMs: Long,
        isTest: Boolean
    ): PendingIntent {
        val intent = Intent(context, AzanOverlayAlarmReceiver::class.java).apply {
            putExtra("title", title)
            putExtra("titleEn", titleEn)
            putExtra("timeText", timeText)
            putExtra("timeTextEn", timeTextEn)
            putExtra("prayerTimeMs", prayerTimeMs)
            putExtra("isTest", isTest)
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(
            context,
            if (isTest) TEST_ALARM_REQUEST_CODE else ALARM_REQUEST_CODE,
            intent,
            flags
        )
    }

    private fun buildShowAppPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("open_tab", "prayers")
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, ALARM_SHOW_REQUEST_CODE, intent, flags)
    }

    private fun scheduleAlarmClockOrExact(context: Context, triggerMs: Long, pi: PendingIntent) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                // AlarmClock priority bypasses Doze and grants Android 12-15 BAL exemption.
                val info = AlarmManager.AlarmClockInfo(triggerMs, buildShowAppPendingIntent(context))
                am.setAlarmClock(info, pi)
                return
            }
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
                }
            } else {
                am.setExact(AlarmManager.RTC_WAKEUP, triggerMs, pi)
            }
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, pi)
            }
        }
    }

    fun scheduleTestAlarm(
        context: Context,
        delaySeconds: Int,
        prayerName: String,
        prayerNameEn: String,
        prayerTime: String,
        prayerTimeEn: String,
        cityName: String,
        cityNameEn: String
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_CITY, cityName)
            .putString(KEY_CITY_EN, cityNameEn)
            .apply()

        val triggerMs = System.currentTimeMillis() + (delaySeconds.coerceAtLeast(2) * 1000L)
        val pi = buildAlarmPendingIntent(
            context = context,
            title = prayerName,
            titleEn = prayerNameEn,
            timeText = prayerTime,
            timeTextEn = prayerTimeEn,
            prayerTimeMs = triggerMs,
            isTest = true
        )
        scheduleAlarmClockOrExact(context, triggerMs, pi)
    }

    fun scheduleNextAlarm(context: Context) {
        if (!isEnabled(context)) {
            cancelAlarm(context)
            return
        }
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SCHEDULE, null) ?: return
        val now = System.currentTimeMillis()

        var bestTitle: String? = null
        var bestTitleEn = ""
        var bestTimeText = ""
        var bestTimeTextEn = ""
        var bestMs = Long.MAX_VALUE

        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                val timeMs = obj.getLong("timeMs")
                if (timeMs > now + 2000L && timeMs < bestMs) {
                    bestMs = timeMs
                    bestTitle = obj.optString("title", "حان الآن موعد الصلاة")
                    bestTitleEn = obj.optString("titleEn", "Prayer Time")
                    bestTimeText = obj.optString("body", "")
                    bestTimeTextEn = obj.optString("bodyEn", bestTimeText)
                }
            }
        } catch (_: Exception) {
            return
        }

        val targetTitle = bestTitle ?: return
        val pi = buildAlarmPendingIntent(
            context = context,
            title = targetTitle,
            titleEn = bestTitleEn,
            timeText = bestTimeText,
            timeTextEn = bestTimeTextEn,
            prayerTimeMs = bestMs,
            isTest = false
        )
        scheduleAlarmClockOrExact(context, bestMs, pi)
    }
}
