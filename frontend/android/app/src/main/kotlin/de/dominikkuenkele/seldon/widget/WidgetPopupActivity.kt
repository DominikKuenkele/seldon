package de.dominikkuenkele.seldon.widget

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode

class WidgetPopupActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName() = "widgetPopupMain"

    override fun getDartEntrypointArgs() = listOf(intent.dataString.orEmpty())

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun shouldHandleDeeplinking() = false

    // Its own task: closing it would otherwise play the task animation, which slides the shade away.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            overrideActivityTransition(OVERRIDE_TRANSITION_OPEN, 0, 0)
            overrideActivityTransition(OVERRIDE_TRANSITION_CLOSE, 0, 0)
        }
    }

    override fun finish() {
        super.finish()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            @Suppress("DEPRECATION")
            overridePendingTransition(0, 0)
        }
    }
}
