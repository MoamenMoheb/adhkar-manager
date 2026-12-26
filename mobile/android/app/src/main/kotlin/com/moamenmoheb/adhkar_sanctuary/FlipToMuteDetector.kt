package com.moamenmoheb.adhkar_sanctuary

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager

/**
 * Detects when the user flips the phone face-down to mute the Azan.
 *
 * Requires the device to have been seen face-up / upright first (z > 2.5 m/s^2)
 * so a phone that is already resting face-down when Azan starts won't mute
 * itself immediately. Requires holding face-down (z < -6.5 m/s^2) briefly to
 * ignore accidental shakes or bumps.
 */
class FlipToMuteDetector(
    context: Context,
    private val onFlipped: () -> Unit
) : SensorEventListener {

    private val sensorManager = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val accelerometer: Sensor? = sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

    private var registered = false
    private var sawNotFaceDown = false
    private var faceDownSinceMs: Long = 0L
    private var triggered = false

    companion object {
        private const val NOT_FACE_DOWN_Z_MIN = 2.5f
        private const val FACE_DOWN_Z_MAX = -6.5f
        private const val HOLD_DURATION_MS = 350L
    }

    fun start() {
        if (registered || accelerometer == null) return
        sawNotFaceDown = false
        faceDownSinceMs = 0L
        triggered = false
        registered = sensorManager.registerListener(
            this,
            accelerometer,
            SensorManager.SENSOR_DELAY_NORMAL
        )
    }

    fun stop() {
        if (!registered) return
        try {
            sensorManager.unregisterListener(this)
        } catch (_: Exception) {
        }
        registered = false
        faceDownSinceMs = 0L
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onSensorChanged(event: SensorEvent) {
        if (triggered || event.sensor.type != Sensor.TYPE_ACCELEROMETER) return
        val z = event.values[2]
        val now = System.currentTimeMillis()

        if (!sawNotFaceDown) {
            if (z > NOT_FACE_DOWN_Z_MIN) {
                sawNotFaceDown = true
            }
            return
        }

        if (z < FACE_DOWN_Z_MAX) {
            if (faceDownSinceMs == 0L) {
                faceDownSinceMs = now
            } else if (now - faceDownSinceMs >= HOLD_DURATION_MS) {
                triggered = true
                stop()
                onFlipped()
            }
        } else {
            faceDownSinceMs = 0L
        }
    }
}
