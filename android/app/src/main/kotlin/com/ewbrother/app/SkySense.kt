package com.ewbrother.app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.view.Surface
import io.flutter.plugin.common.EventChannel

/**
 * For the Tonight page: where the phone points (its rotation sensor, no permission) and roughly
 * where it is (approximate location, only while the page asks). Nothing is stored here.
 * Called on the main thread only.
 */
class SkySense(private val activity: Activity) : EventChannel.StreamHandler, SensorEventListener {

    private val sensors = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private val matrix = FloatArray(9)
    private val turn = FloatArray(4)
    private var declination = 0.0
    private var unsure = false

    /** Arguments: "lat" and "lon", for the difference between compass north and true north. */
    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        if (sensor == null || !sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)) {
            events.error("none", "This phone can't tell where it points", null)
            return
        }
        val at = arguments as? Map<*, *>
        val lat = (at?.get("lat") as? Number)?.toFloat() ?: 0f
        val lon = (at?.get("lon") as? Number)?.toFloat() ?: 0f
        declination = GeomagneticField(lat, lon, 0f, System.currentTimeMillis()).declination.toDouble()
        unsure = false
        sink = events
    }

    override fun onCancel(arguments: Any?) = stop()

    fun stop() {
        sensors.unregisterListener(this)
        sink = null
    }

    /**
     * Sends the way the back of the phone looks and the way the top of the screen points, both as
     * east, north, up; then the declination and 1 when the compass is unsure.
     */
    override fun onSensorChanged(event: SensorEvent) {
        val out = sink ?: return
        if (event.values.size < 3) return
        // Some phones send more numbers than getRotationMatrixFromVector takes.
        val n = if (event.values.size >= 4) 4 else 3
        System.arraycopy(event.values, 0, turn, 0, n)
        SensorManager.getRotationMatrixFromVector(matrix, if (n == 4) turn else turn.copyOf(3))
        @Suppress("DEPRECATION")
        val screen = activity.windowManager.defaultDisplay.rotation
        // The phone's side that is on top now: its x axis or its y axis, forwards or backwards.
        val (axis, sign) = when (screen) {
            Surface.ROTATION_90 -> 0 to 1.0
            Surface.ROTATION_180 -> 1 to -1.0
            Surface.ROTATION_270 -> 0 to -1.0
            else -> 1 to 1.0
        }
        out.success(
            doubleArrayOf(
                -matrix[2].toDouble(), -matrix[5].toDouble(), -matrix[8].toDouble(),
                sign * matrix[axis], sign * matrix[3 + axis], sign * matrix[6 + axis],
                declination, if (unsure) 1.0 else 0.0,
            ),
        )
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        unsure = accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE || accuracy == SensorManager.SENSOR_STATUS_ACCURACY_LOW
    }

    fun mayLocate(): Boolean =
        activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /**
     * About where the phone is: "status" is "ok" (with "lat" and "lon"), "off" (location is switched
     * off) or "none" (not found in time). [mayLocate] must be true.
     */
    @SuppressLint("MissingPermission")
    fun locate(done: (Map<String, Any>) -> Unit) {
        val places = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val last = places.allProviders
            .mapNotNull { runCatching { places.getLastKnownLocation(it) }.getOrNull() }
            .maxByOrNull { it.time }
        // An hour in a train moves the sky by about a degree: a few hours old is good enough.
        if (last != null && System.currentTimeMillis() - last.time < FRESH_MS) return done(found(last))
        val on = runCatching { places.getProviders(true) }.getOrDefault(emptyList())
        val provider = listOf("fused", LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER).firstOrNull { it in on }
        if (provider == null) return done(if (last != null) found(last) else mapOf("status" to "off"))

        val main = Handler(Looper.getMainLooper())
        val cancel = CancellationSignal()
        var open = true
        var listener: LocationListener? = null
        fun finish(l: Location?) {
            if (!open) return
            open = false
            main.removeCallbacksAndMessages(null)
            listener?.let { places.removeUpdates(it) }
            val best = l ?: last
            done(if (best != null) found(best) else mapOf("status" to "none"))
        }
        main.postDelayed({
            cancel.cancel()
            finish(null)
        }, WAIT_MS)
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                places.getCurrentLocation(provider, cancel, activity.mainExecutor) { finish(it) }
            } else {
                // Every method written out: older Android calls them all.
                val once = object : LocationListener {
                    override fun onLocationChanged(location: Location) = finish(location)
                    override fun onProviderEnabled(provider: String) = Unit
                    override fun onProviderDisabled(provider: String) = Unit

                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
                }
                listener = once
                @Suppress("DEPRECATION")
                places.requestSingleUpdate(provider, once, Looper.getMainLooper())
            }
        } catch (e: Exception) {
            finish(null)
        }
    }

    private fun found(l: Location): Map<String, Any> = mapOf("status" to "ok", "lat" to l.latitude, "lon" to l.longitude)

    private companion object {
        const val FRESH_MS = 3L * 60 * 60 * 1000
        const val WAIT_MS = 15_000L
    }
}
