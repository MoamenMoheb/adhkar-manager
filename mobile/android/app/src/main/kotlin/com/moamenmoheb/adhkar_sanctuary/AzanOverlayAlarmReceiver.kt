package com.moamenmoheb.adhkar_sanctuary

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AzanOverlayAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val isTest = intent?.getBooleanExtra("isTest", false) ?: false
        if (!isTest) {
            AzanOverlayHelper.scheduleNextAlarm(context)
        }

        if (!isTest && !AzanOverlayHelper.shouldRunAzanService(context)) return

        val prayerTimeMs = intent?.getLongExtra("prayerTimeMs", 0L) ?: 0L
        if (!isTest && prayerTimeMs > 0L && !AzanOverlayHelper.claimPrayerTrigger(context, prayerTimeMs)) {
            return
        }

        val isAr = AzanOverlayHelper.isArabic(context)
        val titleAr = intent?.getStringExtra("title")?.takeIf { it.isNotBlank() } ?: "حان الآن موعد الصلاة"
        val titleEn = intent?.getStringExtra("titleEn")?.takeIf { it.isNotBlank() } ?: "Prayer Time"
        val timeAr = intent?.getStringExtra("timeText") ?: ""
        val timeEn = intent?.getStringExtra("timeTextEn")?.takeIf { it.isNotBlank() } ?: timeAr

        val prayerName = if (isAr) titleAr else titleEn
        val prayerTime = if (isAr) timeAr else timeEn
        val showOverlay = isTest || AzanOverlayHelper.isEnabled(context)

        AzanOverlayHelper.launchAzanServiceOrFallback(
            context = context,
            prayerName = prayerName,
            prayerTime = prayerTime,
            showOverlay = showOverlay
        )
    }
}
