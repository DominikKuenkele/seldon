package de.dominikkuenkele.seldon.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.net.Uri
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetGlanceWidgetReceiver

class ListWidgetReceiver : HomeWidgetGlanceWidgetReceiver<ListWidget>() {
    override val glanceAppWidget = ListWidget()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetSyncWorker.schedule(context)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        WidgetSyncWorker.schedule(context)
        // Only for a widget Dart hasn't drawn yet: publishing updates every widget again.
        val preferences = HomeWidgetPlugin.getData(context)
        if (appWidgetIds.any { ListWidgetContent.read(preferences, it) == null }) {
            WidgetCallback.send(context, Uri.parse("seldon-widget://publish"))
        }
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        WidgetSyncWorker.cancel(context)
    }
}
