package com.moamenmoheb.adhkar_sanctuary

import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import org.json.JSONArray
import kotlin.math.abs

object AzanOverlayHelper {
    private const val PREFS_NAME = "adhkar_azan_overlay"
    private const val KEY_ENABLED = "overlay_enabled"
    private const val KEY_VIBRATE = "overlay_vibrate"
    private const val KEY_WALLPAPER = "wallpaper_key"
    private const val KEY_SOUND = "sound_key"
    private const val KEY_CITY = "city_name"
    private const val KEY_CITY_EN = "city_name_en"
    private const val KEY_SCHEDULE = "overlay_schedule_json"
    private const val KEY_LAST_TRIGGERED_MS = "last_triggered_prayer_ms"
    private const val ALARM_REQUEST_CODE = 9201
    private const val ALARM_SHOW_REQUEST_CODE = 9202
    private const val TEST_ALARM_REQUEST_CODE = 9203
    private const val MIUI_OP_AUTOSTART = 10008
    private const val MIUI_OP_SHOW_WHEN_LOCKED = 10020
    private const val MIUI_OP_BACKGROUND_START_ACTIVITY = 10021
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

    fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return am.canScheduleExactAlarms()
    }

    fun isXiaomiDevice(): Boolean {
        val mfg = Build.MANUFACTURER ?: ""
        val brand = Build.BRAND ?: ""
        return mfg.equals("xiaomi", ignoreCase = true) ||
            brand.equals("xiaomi", ignoreCase = true) ||
            brand.equals("redmi", ignoreCase = true) ||
            brand.equals("poco", ignoreCase = true)
    }

    private fun checkMiuiOp(context: Context, opCode: Int): Boolean {
        if (!isXiaomiDevice()) return true
        return try {
            val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val method = ops.javaClass.getMethod(
                "checkOpNoThrow",
                Int::class.javaPrimitiveType,
                Int::class.javaPrimitiveType,
                String::class.java
            )
            val res = method.invoke(ops, opCode, Process.myUid(), context.packageName) as? Int
            res == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            true
        }
    }

    fun canShowOnLockScreen(context: Context): Boolean = checkMiuiOp(context, MIUI_OP_SHOW_WHEN_LOCKED)

    fun canStartActivityFromBackground(context: Context): Boolean =
        checkMiuiOp(context, MIUI_OP_BACKGROUND_START_ACTIVITY)

    fun canAutostart(context: Context): Boolean = checkMiuiOp(context, MIUI_OP_AUTOSTART)

    fun isIgnoringBatteryOptimizations(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            pm.isIgnoringBatteryOptimizations(context.packageName)
        } catch (_: Exception) {
            true
        }
    }

    fun openMiuiPermissionEditor(context: Context) {
        val candidates = listOf(
            Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                setClassName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.permissions.PermissionsEditorActivity"
                )
                putExtra("extra_pkgname", context.packageName)
            },
            Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                setClassName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.permissions.AppPermissionsEditorActivity"
                )
                putExtra("extra_pkgname", context.packageName)
            },
            Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                putExtra("extra_pkgname", context.packageName)
            }
        )
        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
        try {
            context.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", context.packageName, null)
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (_: Exception) {
        }
    }

    fun requestIgnoreBatteryOptimizations(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val intents = listOf(
            Intent(
                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                Uri.fromParts("package", context.packageName, null)
            ),
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", context.packageName, null)
            )
        )
        for (intent in intents) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
                return
            } catch (_: Exception) {
            }
        }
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

    /**
     * AzanOverlayService runs either when the full-screen overlay is enabled OR
     * when a custom Azan reciter sound is selected (so full Azan audio plays reliably
     * via Alarm usage MediaPlayer instead of truncated Doze-delayed notification tones).
     */
    fun shouldRunAzanService(context: Context): Boolean {
        if (isEnabled(context)) return true
        val sound = getSoundKey(context)
        return sound != "silent" && sound != "default"
    }

    fun getCityName(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!isArabic(context)) {
            val en = prefs.getString(KEY_CITY_EN, "") ?: ""
            if (en.isNotBlank()) return en
        }
        return prefs.getString(KEY_CITY, "") ?: ""
    }

    @Synchronized
    fun claimPrayerTrigger(context: Context, prayerTimeMs: Long): Boolean {
        if (prayerTimeMs <= 0L) return true
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val last = prefs.getLong(KEY_LAST_TRIGGERED_MS, 0L)
        if (abs(last - prayerTimeMs) < 90_000L) {
            return false
        }
        prefs.edit().putLong(KEY_LAST_TRIGGERED_MS, prayerTimeMs).commit()
        return true
    }

    fun isPrayerScheduled(context: Context, prayerTimeMs: Long): Boolean {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_SCHEDULE, null) ?: return false
        return try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val t = arr.getJSONObject(i).optLong("timeMs", 0L)
                if (abs(t - prayerTimeMs) < 60_000L) return true
            }
            false
        } catch (_: Exception) {
            false
        }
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

        if (shouldRunAzanService(context)) {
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
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()) {
                    // AlarmClock priority bypasses Doze and grants Android 12-15 BAL exemption.
                    val info = AlarmManager.AlarmClockInfo(triggerMs, buildShowAppPendingIntent(context))
                    am.setAlarmClock(info, pi)
                    return
                }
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
        if (!shouldRunAzanService(context)) {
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

    fun ensureFullscreenChannel(context: Context, isAr: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = nm.getNotificationChannel(FULLSCREEN_CHANNEL_ID)
            if (existing == null) {
                val ch = NotificationChannel(
                    FULLSCREEN_CHANNEL_ID,
                    if (isAr) "شاشة الأذان الكاملة" else "Full-Screen Azan",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = if (isAr) {
                        "تفتح شاشة الأذان الإسلامية عند دخول وقت الصلاة"
                    } else {
                        "Shows the full-screen Islamic Azan alert at prayer time"
                    }
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                nm.createNotificationChannel(ch)
            }
        }
    }

    fun buildAzanNotification(
        context: Context,
        prayerName: String,
        prayerTime: String,
        activityIntent: Intent,
        isAr: Boolean,
        withFullScreenIntent: Boolean,
        ongoing: Boolean
    ): Notification {
        ensureFullscreenChannel(context, isAr)

        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        val fsPi = PendingIntent.getActivity(
            context,
            FULLSCREEN_NOTIF_ID,
            activityIntent,
            piFlags
        )

        val muteIntent = Intent(context, AzanOverlayService::class.java).apply {
            action = AzanOverlayService.ACTION_MUTE
        }
        val mutePi = PendingIntent.getService(context, 8901, muteIntent, piFlags)

        val qiblaIntent = Intent(context, AzanOverlayService::class.java).apply {
            action = AzanOverlayService.ACTION_OPEN_QIBLA
        }
        val qiblaPi = PendingIntent.getService(context, 8902, qiblaIntent, piFlags)

        val stopIntent = Intent(context, AzanOverlayService::class.java).apply {
            action = AzanOverlayService.ACTION_STOP
        }
        val stopPi = PendingIntent.getService(context, 8903, stopIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, FULLSCREEN_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

        val contentText = if (prayerTime.isNotEmpty()) {
            if (isAr) "$prayerTime • حيّ على الصلاة" else "$prayerTime • Hayya 'ala-s-Salah"
        } else {
            if (isAr) "حان الآن موعد الأذان" else "Prayer time has arrived"
        }

        builder
            .setSmallIcon(R.drawable.ic_notif_logo)
            .setContentTitle(prayerName)
            .setContentText(contentText)
            .setColor(Color.parseColor("#064E3B"))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(ongoing)
            .setAutoCancel(!ongoing)
            .setContentIntent(fsPi)

        if (withFullScreenIntent) {
            builder.setFullScreenIntent(fsPi, true)
        }

        @Suppress("DEPRECATION")
        builder
            .addAction(0, if (isAr) "كتم" else "Mute", mutePi)
            .addAction(0, if (isAr) "القبلة" else "Qibla", qiblaPi)
            .addAction(0, if (isAr) "إغلاق" else "Dismiss", stopPi)

        return builder.build()
    }

    fun launchAzanServiceOrFallback(
        context: Context,
        prayerName: String,
        prayerTime: String,
        showOverlay: Boolean
    ) {
        val isAr = isArabic(context)
        val cityName = getCityName(context)
        val wallpaperKey = getWallpaperKey(context)
        val soundKey = getSoundKey(context)
        val vibrate = isVibrate(context)

        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            val wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "adhkar_sanctuary:azan_trigger")
            wl.setReferenceCounted(false)
            wl.acquire(15_000L)
        } catch (_: Exception) {
        }

        val serviceIntent = Intent(context, AzanOverlayService::class.java).apply {
            action = AzanOverlayService.ACTION_START
            putExtra("prayerName", prayerName)
            putExtra("prayerTime", prayerTime)
            putExtra("cityName", cityName)
            putExtra("wallpaperKey", wallpaperKey)
            putExtra("soundKey", soundKey)
            putExtra("vibrate", vibrate)
            putExtra("showOverlay", showOverlay)
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (_: Exception) {
            // Emergency fallback if OS rejects foreground service launch
            val activityIntent = AzanOverlayActivity.buildLaunchIntent(
                context = context,
                prayerName = prayerName,
                prayerTime = prayerTime,
                cityName = cityName,
                wallpaperKey = wallpaperKey,
                soundKey = soundKey,
                vibrate = vibrate,
                isPreview = false,
                fromService = false
            )
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val notif = buildAzanNotification(
                    context = context,
                    prayerName = prayerName,
                    prayerTime = prayerTime,
                    activityIntent = activityIntent,
                    isAr = isAr,
                    withFullScreenIntent = showOverlay,
                    ongoing = false
                )
                nm.notify(FULLSCREEN_NOTIF_ID, notif)
            } catch (_: Exception) {
            }

            if (showOverlay && canDrawOverlays(context)) {
                try {
                    context.startActivity(activityIntent)
                } catch (_: Exception) {
                }
            }
        }
    }

    fun triggerFromStickyIfMissed(context: Context, state: StickyPrayerDisplayState) {
        if (!state.isPostAzan) return
        val ageMs = System.currentTimeMillis() - state.prayerTimeMs
        if (ageMs < 0L || ageMs > 120_000L) return
        if (!shouldRunAzanService(context)) return
        if (!isPrayerScheduled(context, state.prayerTimeMs)) return
        if (!claimPrayerTrigger(context, state.prayerTimeMs)) return

        launchAzanServiceOrFallback(
            context = context,
            prayerName = state.title,
            prayerTime = state.timeText,
            showOverlay = isEnabled(context)
        )
    }
}
