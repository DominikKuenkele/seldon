package de.dominikkuenkele.seldon.widget

import android.content.Context
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetPlugin

object WidgetCallback {
    // Before the app's first start no Dart callback is registered: the plugin's job would
    // fail, and every job it appends to that chain afterwards too.
    fun ready(context: Context) = HomeWidgetPlugin.getDispatcherHandle(context) != 0L

    fun send(context: Context, uri: Uri) {
        if (!ready(context)) return
        HomeWidgetBackgroundIntent.getBroadcast(context, uri).send()
    }
}
