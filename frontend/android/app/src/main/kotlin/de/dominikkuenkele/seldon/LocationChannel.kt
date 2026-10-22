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
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * One position fix at a time from the system's `LocationManager`, without Google Play
 * Services. Nothing runs in the background: every read is a single request made while
 * the app is open, and only with the runtime permission.
 */
class LocationChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val locationManager = activity.getSystemService(LocationManager::class.java)
    private val mainThread = ContextCompat.getMainExecutor(activity)
    private var pendingPermission: MethodChannel.Result? = null

    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "seldon/location").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasPermission())
            "requestPermission" -> requestPermission(result)
            "currentPosition" -> currentPosition(result)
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

    private fun currentPosition(result: MethodChannel.Result) {
        val provider = enabledProvider()
        if (!hasPermission() || provider == null) return result.success(null)

        var answered = false
        val cancellation = CancellationSignal()
        val handler = Handler(Looper.getMainLooper())
        fun answer(location: Location?) {
            if (answered) return
            answered = true
            handler.removeCallbacksAndMessages(null)
            cancellation.cancel()
            result.success(location?.let { mapOf("latitude" to it.latitude, "longitude" to it.longitude) })
        }
        handler.postDelayed({ answer(null) }, FIX_TIMEOUT_MS)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                locationManager.getCurrentLocation(provider, cancellation, mainThread) { answer(it) }
            } else {
                @Suppress("DEPRECATION")
                locationManager.requestSingleUpdate(provider, object : LocationListener {
                    override fun onLocationChanged(location: Location) = answer(location)

                    // Abstract before API 30.
                    @Deprecated("Deprecated in Java")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

                    override fun onProviderEnabled(provider: String) {}

                    override fun onProviderDisabled(provider: String) {}
                }, Looper.getMainLooper())
            }
        } catch (_: SecurityException) {
            answer(null)
        }
    }

    // GPS only with fine permission; the network provider otherwise.
    private fun enabledProvider(): String? {
        val candidates = buildList {
            if (isGranted(Manifest.permission.ACCESS_FINE_LOCATION)) add(LocationManager.GPS_PROVIDER)
            add(LocationManager.NETWORK_PROVIDER)
        }
        return candidates.firstOrNull { locationManager.isProviderEnabled(it) }
    }

    private companion object {
        const val PERMISSION_REQUEST = 7301
        const val FIX_TIMEOUT_MS = 15_000L
    }
}
