package de.dominikkuenkele.seldon

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Position fixes from the system's `LocationManager`, without Google Play Services.
 * Nothing runs in the background: the app only listens while in the foreground, and
 * only with the runtime permission.
 */
class LocationChannel(private val activity: Activity) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val locationManager = activity.getSystemService(LocationManager::class.java)
    private val mainThread = ContextCompat.getMainExecutor(activity)
    private var pendingPermission: MethodChannel.Result? = null
    private var updates: LocationListener? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "seldon/location").setMethodCallHandler(this)
        EventChannel(messenger, "seldon/location/updates").setStreamHandler(this)
    }

    // Both providers: network answers fast but roughly, GPS later and precisely.
    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        if (!hasPermission()) return
        val listener = listener { events.success(fix(it)) }
        try {
            for (provider in enabledProviders()) {
                locationManager.requestLocationUpdates(
                    provider,
                    UPDATE_INTERVAL_MS,
                    0f,
                    listener,
                    Looper.getMainLooper(),
                )
            }
            updates = listener
        } catch (_: SecurityException) {
            locationManager.removeUpdates(listener)
        }
    }

    override fun onCancel(arguments: Any?) {
        updates?.let { locationManager.removeUpdates(it) }
        updates = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasPermission())
            "requestPermission" -> requestPermission(result)
            "currentPosition" -> currentPosition(call.argument<Double>("accurateTo"), result)
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        pendingPermission?.success(grantResults.any { it == PackageManager.PERMISSION_GRANTED })
        pendingPermission = null
    }

    private fun isGranted(permission: String) =
        ContextCompat.checkSelfPermission(activity, permission) == PackageManager.PERMISSION_GRANTED

    private fun hasPermission() =
        isGranted(Manifest.permission.ACCESS_FINE_LOCATION) ||
            isGranted(Manifest.permission.ACCESS_COARSE_LOCATION)

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) return result.success(true)
        if (pendingPermission != null) return result.success(false)
        pendingPermission = result
        activity.requestPermissions(
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ),
            PERMISSION_REQUEST,
        )
    }

    // Every provider at once: indoors GPS often finds nothing, while the network does. The
    // network usually answers first but too roughly, so only an accurate fix ends the wait.
    private fun currentPosition(accurateTo: Double?, result: MethodChannel.Result) {
        val providers = enabledProviders()
        if (!hasPermission() || providers.isEmpty()) return result.success(null)

        var answered = false
        var pending = providers.size
        var best: Location? = null
        val cancellation = CancellationSignal()
        val handler = Handler(Looper.getMainLooper())
        val singleUpdates = mutableListOf<LocationListener>()
        fun answer(location: Location?) {
            if (answered) return
            answered = true
            handler.removeCallbacksAndMessages(null)
            cancellation.cancel()
            singleUpdates.forEach { locationManager.removeUpdates(it) }
            result.success(location?.let { fix(it) })
        }
        fun received(location: Location?) {
            pending--
            if (location != null && (best == null || accuracyOf(location) < accuracyOf(best!!))) best = location
            val accurate = best?.let { accurateTo == null || accuracyOf(it) <= accurateTo } ?: false
            if (accurate || pending == 0) answer(best)
        }
        handler.postDelayed({ answer(best) }, FIX_TIMEOUT_MS)
        try {
            for (provider in providers) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    locationManager.getCurrentLocation(provider, cancellation, mainThread, ::received)
                } else {
                    val listener = listener(::received)
                    singleUpdates += listener
                    @Suppress("DEPRECATION")
                    locationManager.requestSingleUpdate(provider, listener, Looper.getMainLooper())
                }
            }
        } catch (_: SecurityException) {
            answer(null)
        }
    }

    private fun accuracyOf(location: Location) =
        if (location.hasAccuracy()) location.accuracy.toDouble() else Double.MAX_VALUE

    private fun listener(onFix: (Location) -> Unit) = object : LocationListener {
        override fun onLocationChanged(location: Location) = onFix(location)

        // Abstract before API 30.
        @Deprecated("Deprecated in Java")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

        override fun onProviderEnabled(provider: String) {}

        override fun onProviderDisabled(provider: String) {}
    }

    private fun fix(location: Location) = mapOf(
        "latitude" to location.latitude,
        "longitude" to location.longitude,
        "accuracy" to if (location.hasAccuracy()) location.accuracy.toDouble() else null,
    )

    // GPS first, only with fine permission; then the network provider.
    private fun enabledProviders(): List<String> = buildList {
        if (isGranted(Manifest.permission.ACCESS_FINE_LOCATION)) add(LocationManager.GPS_PROVIDER)
        add(LocationManager.NETWORK_PROVIDER)
    }.filter { locationManager.isProviderEnabled(it) }

    private companion object {
        const val PERMISSION_REQUEST = 7301
        const val FIX_TIMEOUT_MS = 15_000L
        const val UPDATE_INTERVAL_MS = 1_000L
    }
}
