package com.moamenmoheb.adhkar_sanctuary

import android.app.KeyguardManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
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

        @Volatile
        private var activeInstance: AzanOverlayService? = null

        private val stateListeners = mutableSetOf<(Boolean) -> Unit>()

        fun addMuteListener(listener: (Boolean) -> Unit) {
            stateListeners.add(listener)
        }

        fun removeMuteListener(listener: (Boolean) -> Unit) {
            stateListeners.remove(listener)
        }

        fun hideWindowOverlayFromActivity() {
            val svc = activeInstance ?: return
            svc.mainHandler.post {
                svc.removeOverlayView()
            }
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
    private var audioWakeLock: PowerManager.WakeLock? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var userPresentReceiver: BroadcastReceiver? = null
    private var flipDetector: FlipToMuteDetector? = null
    private var refreshOverlayMuteUi: (() -> Unit)? = null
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

        activeInstance = this
        isServiceRunning = true
        unregisterUnlockReceiver()

        val isAr = AzanOverlayHelper.isArabic(this)
        val prayerName = intent?.getStringExtra("prayerName")
            ?: if (isAr) "صلاة الفجر" else "Fajr Prayer"
        val prayerTime = intent?.getStringExtra("prayerTime") ?: ""
        val cityName = intent?.getStringExtra("cityName") ?: AzanOverlayHelper.getCityName(this)
        val wallpaperKey = intent?.getStringExtra("wallpaperKey") ?: AzanOverlayHelper.getWallpaperKey(this)
        val soundKey = intent?.getStringExtra("soundKey") ?: AzanOverlayHelper.getSoundKey(this)
        val vibrate = intent?.getBooleanExtra("vibrate", AzanOverlayHelper.isVibrate(this)) ?: false
        val showOverlay = intent?.getBooleanExtra("showOverlay", AzanOverlayHelper.isEnabled(this))
            ?: AzanOverlayHelper.isEnabled(this)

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
        val notif = AzanOverlayHelper.buildAzanNotification(
            context = this,
            prayerName = prayerName,
            prayerTime = prayerTime,
            activityIntent = activityIntent,
            isAr = isAr,
            withFullScreenIntent = showOverlay,
            ongoing = true
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                AzanOverlayHelper.FULLSCREEN_NOTIF_ID,
                notif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK or
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(AzanOverlayHelper.FULLSCREEN_NOTIF_ID, notif)
        }

        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        acquireAudioWakeLock(pm)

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

        if (showOverlay && soundKey != "silent") {
            startFlipToMute()
        }

        if (!showOverlay) {
            removeOverlayView()
            return START_NOT_STICKY
        }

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
            // If MIUI or Android 14+ blocks activity launch on lockscreen, show WindowManager overlay as soon as user unlocks.
            registerUnlockOverlayReceiver(prayerName, prayerTime, cityName, wallpaperKey, isAr)
        } else {
            if (AzanOverlayHelper.canDrawOverlays(this)) {
                val shown = showWindowOverlay(prayerName, prayerTime, cityName, wallpaperKey, isAr)
                if (!shown) {
                    try {
                        startActivity(activityIntent)
                    } catch (_: Exception) {
                    }
                }
            } else {
                try {
                    startActivity(activityIntent)
                } catch (_: Exception) {
                }
            }
        }

        return START_NOT_STICKY
    }

    private fun registerUnlockOverlayReceiver(
        prayerName: String,
        prayerTime: String,
        cityName: String,
        wallpaperKey: String,
        isAr: Boolean
    ) {
        unregisterUnlockReceiver()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != Intent.ACTION_USER_PRESENT) return
                unregisterUnlockReceiver()
                if (!isServiceRunning || AzanOverlayActivity.isActivityVisible) return
                if (AzanOverlayHelper.canDrawOverlays(this@AzanOverlayService)) {
                    showWindowOverlay(prayerName, prayerTime, cityName, wallpaperKey, isAr)
                }
            }
        }
        userPresentReceiver = receiver
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, IntentFilter(Intent.ACTION_USER_PRESENT), Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(receiver, IntentFilter(Intent.ACTION_USER_PRESENT))
            }
        } catch (_: Exception) {
            userPresentReceiver = null
        }
    }

    private fun unregisterUnlockReceiver() {
        val r = userPresentReceiver ?: return
        userPresentReceiver = null
        try {
            unregisterReceiver(r)
        } catch (_: Exception) {
        }
    }

    private fun acquireAudioWakeLock(pm: PowerManager) {
        try {
            audioWakeLock?.let { if (it.isHeld) it.release() }
            val wl = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "adhkar_sanctuary:azan_audio")
            wl.setReferenceCounted(false)
            wl.acquire(6 * 60 * 1000L)
            audioWakeLock = wl
        } catch (_: Exception) {
        }
    }

    private fun releaseAudioWakeLock() {
        try {
            audioWakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Exception) {
        }
        audioWakeLock = null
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

    private fun showWindowOverlay(
        prayerName: String,
        prayerTime: String,
        cityName: String,
        wallpaperKey: String,
        isAr: Boolean
    ): Boolean {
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
        refreshOverlayMuteUi = { refreshMuteUi() }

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
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }

        return try {
            wm.addView(view, layoutParams)
            true
        } catch (_: Exception) {
            overlayView = null
            false
        }
    }

    private fun removeOverlayView() {
        refreshOverlayMuteUi = null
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

    private fun startFlipToMute() {
        stopFlipToMute()
        val detector = FlipToMuteDetector(this) {
            mainHandler.post {
                if (isServiceRunning && !isServiceMuted) {
                    muteAudioAndVibration()
                }
            }
        }
        flipDetector = detector
        detector.start()
    }

    private fun stopFlipToMute() {
        flipDetector?.stop()
        flipDetector = null
    }

    private fun muteAudioAndVibration() {
        stopAudioAndVibration()
        isServiceMuted = true
        refreshOverlayMuteUi?.invoke()
        notifyMuteListeners(true)
    }

    private fun requestAlarmAudioFocus() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build()
                    )
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(null, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonAlarmAudioFocus() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
    }

    private fun startAzanSound(soundKey: String) {
        try {
            requestAlarmAudioFocus()
            val player = MediaPlayer()
            player.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )

            if (soundKey == "default") {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                if (uri != null) {
                    player.setDataSource(this, uri)
                } else {
                    val afd = resources.openRawResourceFd(R.raw.takbeer)
                    player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    afd.close()
                }
            } else if (soundKey.startsWith("custom:")) {
                val customFile = java.io.File(soundKey.removePrefix("custom:"))
                if (customFile.exists() && customFile.length() > 0L) {
                    player.setDataSource(customFile.absolutePath)
                } else {
                    val afd = resources.openRawResourceFd(R.raw.azan)
                    player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                    afd.close()
                }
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
                stopFlipToMute()
                stopVibration()
                abandonAlarmAudioFocus()
                releaseAudioWakeLock()
            }
            player.setOnErrorListener { mp, _, _ ->
                mp.release()
                if (mediaPlayer === mp) mediaPlayer = null
                stopVibration()
                abandonAlarmAudioFocus()
                releaseAudioWakeLock()
                true
            }
            player.prepare()
            player.start()
            mediaPlayer = player
        } catch (_: Exception) {
            abandonAlarmAudioFocus()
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
        stopFlipToMute()
        stopVibration()
        try {
            mediaPlayer?.let { mp ->
                if (mp.isPlaying) mp.stop()
                mp.release()
            }
        } catch (_: Exception) {
        }
        mediaPlayer = null
        abandonAlarmAudioFocus()
    }

    private fun stopSelfCleanly() {
        mainHandler.removeCallbacks(autoStopRunnable)
        unregisterUnlockReceiver()
        stopAudioAndVibration()
        removeOverlayView()
        releaseWakeupLock()
        releaseAudioWakeLock()
        isServiceRunning = false
        if (activeInstance === this) activeInstance = null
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
        unregisterUnlockReceiver()
        stopAudioAndVibration()
        removeOverlayView()
        releaseWakeupLock()
        releaseAudioWakeLock()
        isServiceRunning = false
        if (activeInstance === this) activeInstance = null
        super.onDestroy()
    }
}
