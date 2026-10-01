package de.dominikkuenkele.seldon

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PasskeyChannel(this).attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}
