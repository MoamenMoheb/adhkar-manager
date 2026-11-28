package com.moamenmoheb.adhkar_sanctuary

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class AzanOverlayAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val isTest = intent?.getBooleanExtra("isTest", false) ?: false
        if (!isTest) {
            AzanOverlayHelper.scheduleNextAlarm(context)
        }

        if (!isTest && !AzanOverlayHelper.isEnabled(context)) return

        val isAr = AzanOverlayHelper.isArabic(context)
        val titleAr = intent?.getStringExtra("title")?.takeIf { it.isNotBlank() } ?: "حان الآن موعد الصلاة"
        val titleEn = intent?.getStringExtra("titleEn")?.takeIf { it.isNotBlank() } ?: "Prayer Time"
        val timeAr = intent?.getStringExtra("timeText") ?: ""
        val timeEn = intent?.getStringExtra("timeTextEn")?.takeIf { it.isNotBlank() } ?: timeAr

        val prayerName = if (isAr) titleAr else titleEn
        val prayerTime = if (isAr) timeAr else timeEn
        val cityName = AzanOverlayHelper.getCityName(context)
        val wallpaperKey = AzanOverlayHelper.getWallpaperKey(context)
        val soundKey = AzanOverlayHelper.getSoundKey(context)
        val vibrate = AzanOverlayHelper.isVibrate(context)

        val serviceIntent = Intent(context, AzanOverlayService::class.java).apply {
            action = AzanOverlayService.ACTION_START
            putExtra("prayerName", prayerName)
            putExtra("prayerTime", prayerTime)
            putExtra("cityName", cityName)
            putExtra("wallpaperKey", wallpaperKey)
            putExtra("soundKey", soundKey)
            putExtra("vibrate", vibrate)
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (_: Exception) {
            // Emergency fallback if OS rejects foreground service launch
            if (AzanOverlayHelper.canDrawOverlays(context)) {
                val overlayIntent = AzanOverlayActivity.buildLaunchIntent(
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
                    context.startActivity(overlayIntent)
                } catch (_: Exception) {
                }
            }
        }
    }
}
