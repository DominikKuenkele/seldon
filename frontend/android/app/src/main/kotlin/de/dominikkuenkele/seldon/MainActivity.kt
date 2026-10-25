package de.dominikkuenkele.seldon

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var location: LocationChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PasskeyChannel(this).attach(flutterEngine.dartExecutor.binaryMessenger)
        location = LocationChannel(this).also { it.attach(flutterEngine.dartExecutor.binaryMessenger) }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        location?.onPermissionResult(requestCode, grantResults)
    }
}
