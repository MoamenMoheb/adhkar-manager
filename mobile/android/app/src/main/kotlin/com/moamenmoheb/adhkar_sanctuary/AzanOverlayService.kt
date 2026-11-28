package com.moamenmoheb.adhkar_sanctuary

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.TextView

class AzanOverlayService : Service() {
    companion object {
        const val ACTION_START = "com.moamenmoheb.adhkar_sanctuary.ACTION_AZAN_START"
        const val ACTION_MUTE = "com.moamenmoheb.adhkar_sanctuary.ACTION_AZAN_MUTE"
        const val ACTION_STOP = "com.moamenmoheb.adhkar_sanctuary.ACTION_AZAN_STOP"
        const val ACTION_OPEN_QIBLA = "com.moamenmoheb.adhkar_sanctuary.ACTION_AZAN_QIBLA"

        @Volatile
        var isServiceMuted: Boolean = false
            private set

        @Volatile
        var isServiceRunning: Boolean = false
            private set

        private val stateListeners = mutableSetOf<(Boolean) -> Unit>()

        fun addMuteListener(listener: (Boolean) -> Unit) {
            stateListeners.add(listener)
        }

        fun removeMuteListener(listener: (Boolean) -> Unit) {
            stateListeners.remove(listener)
        }

        private fun notifyMuteListeners(muted: Boolean) {
            for (l in stateListeners.toList()) {
                try {
                    l(muted)
                } catch (_: Exception) {
                }
            }
        }
    }

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var screenWakeLock: PowerManager.WakeLock? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val autoStopRunnable = Runnable { stopSelfCleanly() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START
        when (action) {
            ACTION_MUTE -> {
                muteAudioAndVibration()
                return START_NOT_STICKY
            }
            ACTION_STOP -> {
                stopSelfCleanly()
                return START_NOT_STICKY
            }
            ACTION_OPEN_QIBLA -> {
                stopAudioAndVibration()
                removeOverlayView()
                launchQibla()
                stopSelfCleanly()
                return START_NOT_STICKY
            }
        }

        isServiceRunning = true
        val isAr = AzanOverlayHelper.isArabic(this)
        val prayerName = intent?.getStringExtra("prayerName")
            ?: if (isAr) "صلاة الفجر" else "Fajr Prayer"
        val prayerTime = intent?.getStringExtra("prayerTime") ?: ""
        val cityName = intent?.getStringExtra("cityName") ?: AzanOverlayHelper.getCityName(this)
        val wallpaperKey = intent?.getStringExtra("wallpaperKey") ?: AzanOverlayHelper.getWallpaperKey(this)
        val soundKey = intent?.getStringExtra("soundKey") ?: AzanOverlayHelper.getSoundKey(this)
        val vibrate = intent?.getBooleanExtra("vibrate", AzanOverlayHelper.isVibrate(this)) ?: false

        // Always start foreground immediately so Android 8-15 does not kill the service.
        val activityIntent = AzanOverlayActivity.buildLaunchIntent(
            context = this,
            prayerName = prayerName,
            prayerTime = prayerTime,
            cityName = cityName,
            wallpaperKey = wallpaperKey,
            soundKey = soundKey,
            vibrate = vibrate,
            isPreview = false,
            fromService = true
        )
        val notif = buildNotification(prayerName, prayerTime, activityIntent, isAr)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                AzanOverlayHelper.FULLSCREEN_NOTIF_ID,
                notif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(AzanOverlayHelper.FULLSCREEN_NOTIF_ID, notif)
        }

        stopAudioAndVibration()
        isServiceMuted = soundKey == "silent"
        notifyMuteListeners(isServiceMuted)

        if (soundKey != "silent") {
            startAzanSound(soundKey)
        }
        if (vibrate && !isServiceMuted) {
            startGentleVibration()
        }

        mainHandler.removeCallbacks(autoStopRunnable)
        // Safety ceiling so audio/overlay never stays orphaned indefinitely if MediaPlayer has no callback.
        mainHandler.postDelayed(autoStopRunnable, 6 * 60 * 1000L)

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val isScreenInteractive = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT_WATCH) {
            pm.isInteractive
        } else {
            @Suppress("DEPRECATION")
            pm.isScreenOn
        }
        val isLocked = km.isKeyguardLocked
        val isDisplayOffOrLocked = !isScreenInteractive || isLocked

        if (isDisplayOffOrLocked) {
            removeOverlayView()
            acquireWakeupLock(pm)
            try {
                startActivity(activityIntent)
            } catch (_: Exception) {
            }
        } else {
            if (AzanOverlayHelper.canDrawOverlays(this)) {
                showWindowOverlay(prayerName, prayerTime, cityName, wallpaperKey, isAr)
            } else {
                try {
                    startActivity(activityIntent)
                } catch (_: Exception) {
                }
            }
        }

        return START_NOT_STICKY
    }

    @Suppress("DEPRECATION")
    private fun acquireWakeupLock(pm: PowerManager) {
        try {
            screenWakeLock?.let { if (it.isHeld) it.release() }
            val wl = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    PowerManager.ON_AFTER_RELEASE,
                "adhkar_sanctuary:azan_screen_wake"
            )
            wl.setReferenceCounted(false)
            wl.acquire(10_000L)
            screenWakeLock = wl
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeupLock() {
        try {
            screenWakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
        }
        screenWakeLock = null
    }

    private fun buildNotification(
        prayerName: String,
        prayerTime: String,
        activityIntent: Intent,
        isAr: Boolean
    ): Notification {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val existing = nm.getNotificationChannel(AzanOverlayHelper.FULLSCREEN_CHANNEL_ID)
            if (existing == null) {
                val ch = NotificationChannel(
                    AzanOverlayHelper.FULLSCREEN_CHANNEL_ID,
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

        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        val fsPi = PendingIntent.getActivity(
            this,
            AzanOverlayHelper.FULLSCREEN_NOTIF_ID,
            activityIntent,
            piFlags
        )

        val muteIntent = Intent(this, AzanOverlayService::class.java).apply { action = ACTION_MUTE }
        val mutePi = PendingIntent.getService(this, 8901, muteIntent, piFlags)

        val qiblaIntent = Intent(this, AzanOverlayService::class.java).apply { action = ACTION_OPEN_QIBLA }
        val qiblaPi = PendingIntent.getService(this, 8902, qiblaIntent, piFlags)

        val stopIntent = Intent(this, AzanOverlayService::class.java).apply { action = ACTION_STOP }
        val stopPi = PendingIntent.getService(this, 8903, stopIntent, piFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, AzanOverlayHelper.FULLSCREEN_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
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
            .setOngoing(true)
            .setContentIntent(fsPi)
            .setFullScreenIntent(fsPi, true)

        @Suppress("DEPRECATION")
        builder
            .addAction(0, if (isAr) "كتم" else "Mute", mutePi)
            .addAction(0, if (isAr) "القبلة" else "Qibla", qiblaPi)
            .addAction(0, if (isAr) "إغلاق" else "Dismiss", stopPi)

        return builder.build()
    }

    private fun showWindowOverlay(
        prayerName: String,
        prayerTime: String,
        cityName: String,
        wallpaperKey: String,
        isAr: Boolean
    ) {
        removeOverlayView()
        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm

        val view = LayoutInflater.from(this).inflate(R.layout.activity_azan_overlay, null)
        overlayView = view

        val wallView = view.findViewById<ImageView>(R.id.azan_wall_image)
        val wallRes = resources.getIdentifier(wallpaperKey, "drawable", packageName)
            .takeIf { it != 0 } ?: R.drawable.wall_makkah
        wallView.setImageResource(wallRes)

        view.findViewById<TextView>(R.id.azan_badge_text).text =
            if (isAr) "حان الآن موعد الأذان" else "Prayer Time Has Arrived"
        view.findViewById<TextView>(R.id.azan_prayer_name).text = prayerName

        val timeView = view.findViewById<TextView>(R.id.azan_prayer_time)
        timeView.text = prayerTime
        timeView.visibility = if (prayerTime.isNotBlank()) View.VISIBLE else View.GONE

        val cityView = view.findViewById<TextView>(R.id.azan_city_label)
        cityView.text = cityName
        cityView.visibility = if (cityName.isNotBlank()) View.VISIBLE else View.GONE

        val btnSilent = view.findViewById<ImageButton>(R.id.azan_btn_silent)
        val lblSilent = view.findViewById<TextView>(R.id.azan_lbl_silent)
        fun refreshMuteUi() {
            btnSilent.alpha = if (isServiceMuted) 0.55f else 1.0f
            lblSilent.text = if (isServiceMuted) {
                if (isAr) "تم الكتم" else "Muted"
            } else {
                if (isAr) "كتم الصوت" else "Mute"
            }
        }
        refreshMuteUi()

        view.findViewById<TextView>(R.id.azan_lbl_qibla).text =
            if (isAr) "اتجاه القبلة" else "Qibla"
        view.findViewById<TextView>(R.id.azan_lbl_cancel).text =
            if (isAr) "إغلاق" else "Dismiss"

        btnSilent.setOnClickListener {
            muteAudioAndVibration()
            refreshMuteUi()
        }

        view.findViewById<ImageButton>(R.id.azan_btn_qibla).setOnClickListener {
            stopAudioAndVibration()
            removeOverlayView()
            launchQibla()
            stopSelfCleanly()
        }

        view.findViewById<ImageButton>(R.id.azan_btn_cancel).setOnClickListener {
            stopSelfCleanly()
        }

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val layoutParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            type,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.CENTER
        }

        try {
            wm.addView(view, layoutParams)
        } catch (_: Exception) {
            overlayView = null
        }
    }

    private fun removeOverlayView() {
        val v = overlayView ?: return
        overlayView = null
        try {
            windowManager?.removeViewImmediate(v)
        } catch (_: Exception) {
        }
    }

    private fun launchQibla() {
        val qiblaIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra("open_tab", "qibla")
        }
        try {
            startActivity(qiblaIntent)
        } catch (_: Exception) {
        }
    }

    private fun muteAudioAndVibration() {
        stopAudioAndVibration()
        isServiceMuted = true
        notifyMuteListeners(true)
    }

    private fun startAzanSound(soundKey: String) {
        try {
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )

            if (soundKey == "default") {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                if (uri == null) {
                    player.release()
                    return
                }
                player.setDataSource(this, uri)
            } else {
                val resId = resources.getIdentifier(soundKey, "raw", packageName)
                    .takeIf { it != 0 } ?: R.raw.azan
                val afd = resources.openRawResourceFd(resId)
                player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                afd.close()
            }

            player.setOnCompletionListener { mp ->
                mp.release()
                if (mediaPlayer === mp) mediaPlayer = null
                stopVibration()
            }
            player.prepare()
            player.start()
            mediaPlayer = player
        } catch (_: Exception) {
        }
    }

    private fun startGentleVibration() {
        try {
            val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
                vm.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            }
            vibrator = vib
            val pattern = longArrayOf(0L, 500L, 1200L)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(pattern, 0)
            }
        } catch (_: Exception) {
        }
    }

    private fun stopVibration() {
        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }
        vibrator = null
    }

    private fun stopAudioAndVibration() {
        stopVibration()
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) mp.stop()
                mp.release()
            }
        } catch (_: Exception) {
        }
        mediaPlayer = null
    }

    private fun stopSelfCleanly() {
        mainHandler.removeCallbacks(autoStopRunnable)
        stopAudioAndVibration()
        removeOverlayView()
        releaseWakeupLock()
        isServiceRunning = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacks(autoStopRunnable)
        stopAudioAndVibration()
        removeOverlayView()
        releaseWakeupLock()
        isServiceRunning = false
        super.onDestroy()
    }
}
