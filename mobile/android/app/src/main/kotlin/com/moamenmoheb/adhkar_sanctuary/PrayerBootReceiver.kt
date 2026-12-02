package com.moamenmoheb.adhkar_sanctuary

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class PrayerBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            if (PrayerStickyHelper.isEnabled(context)) {
                PrayerStickyHelper.startOrRefreshService(context)
            }
            if (AzanOverlayHelper.shouldRunAzanService(context)) {
                AzanOverlayHelper.scheduleNextAlarm(context)
            }
        }
    }
}
