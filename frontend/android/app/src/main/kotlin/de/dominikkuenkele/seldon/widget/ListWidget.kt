package de.dominikkuenkele.seldon.widget

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.Action
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextDecoration
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import de.dominikkuenkele.seldon.MainActivity
import de.dominikkuenkele.seldon.R
import es.antonborri.home_widget.HomeWidgetGlanceState
import es.antonborri.home_widget.HomeWidgetGlanceStateDefinition
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.actionStartActivity as actionOpenApp
import kotlinx.coroutines.delay

private val black = ColorProvider(Color(0xFF000000))
private val white = ColorProvider(Color(0xFFFFFFFF))
private val textGray = ColorProvider(Color(0xFF616161))
private val lineGray = ColorProvider(Color(0xFFE0E0E0))

private val itemKey = ActionParameters.Key<String>("item")

private fun serif(
    size: TextUnit,
    color: ColorProvider = black,
    weight: FontWeight = FontWeight.Normal,
    align: TextAlign = TextAlign.Start,
) = TextStyle(color = color, fontSize = size, fontWeight = weight, fontFamily = FontFamily.Serif, textAlign = align)

private sealed interface ListRow {
    class Entry(val item: ListWidgetContent.Item, val hasBottomLine: Boolean) : ListRow
    object UnsortedDivider : ListRow
}

private val rowHeight = 56f
private val lineHeight = 1f
private val dividerHeight = 32f
private val barHeight = 76f

// Glance draws at most 10 children per container, and only direct children of fixed
// height keep theirs when the list is taller than the widget.
private const val maxRows = 10

// In the shop's order, as drawn upwards like the app: lines run below each row except
// the first unsorted one, which sits on the divider.
private fun rows(content: ListWidgetContent): List<ListRow> {
    val divided = content.showsUnsortedDivider
    return content.items.flatMapIndexed { index, item ->
        val firstUnsorted = divided && index == content.sortedCount
        val entry = ListRow.Entry(item, hasBottomLine = !firstUnsorted)
        if (firstUnsorted) listOf(ListRow.UnsortedDivider, entry) else listOf(entry)
    }
}

class ListWidget : GlanceAppWidget() {
    override val stateDefinition = HomeWidgetGlanceStateDefinition()

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(id)
        provideContent {
            val preferences = currentState<HomeWidgetGlanceState>().preferences
            Content(context, widgetId, ListWidgetContent.read(preferences, widgetId))
        }
    }

    @Composable
    private fun Content(context: Context, widgetId: Int, content: ListWidgetContent?) {
        val open = actionOpenApp<MainActivity>(context, content?.openUri())
        fun popup(show: String) = actionStartActivity(
            Intent(context, WidgetPopupActivity::class.java)
                .setData(ListWidgetContent.popupUri(widgetId, show)),
        )
        Column(
            modifier = GlanceModifier.fillMaxSize().appWidgetBackground()
                .background(ImageProvider(R.drawable.widget_background)).clickable(open),
        ) {
            if (content == null) {
                Box(
                    modifier = GlanceModifier.defaultWeight().fillMaxWidth().clickable(open),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(context.getString(R.string.list_widget_loading), style = serif(14.sp, textGray))
                }
            } else {
                Box(
                    modifier = GlanceModifier.defaultWeight().fillMaxWidth(),
                    contentAlignment = Alignment.TopEnd,
                ) {
                    if (content.items.isEmpty()) {
                        EmptyState(content.emptyText, open)
                    } else {
                        // Bottom-aligned, so what doesn't fit is cut off at the far end.
                        Column(
                            modifier = GlanceModifier.fillMaxSize().clickable(open),
                            verticalAlignment = Alignment.Bottom,
                        ) {
                            rows(content).take(maxRows).asReversed().forEach { row ->
                                when (row) {
                                    is ListRow.Entry -> ItemRow(context, row, open)
                                    ListRow.UnsortedDivider -> UnsortedDivider(content.unsortedLabel)
                                }
                            }
                        }
                    }
                    RefreshButton(context, content)
                }
                BottomBar(content, ::popup)
            }
        }
    }

    @Composable
    private fun EmptyState(text: String, open: Action) {
        Column(
            modifier = GlanceModifier.fillMaxSize().padding(horizontal = 20.dp).clickable(open),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Image(
                provider = ImageProvider(R.drawable.widget_mark),
                contentDescription = null,
                modifier = GlanceModifier.width(77.dp).height(96.dp),
            )
            Spacer(modifier = GlanceModifier.height(12.dp))
            Text(text, style = serif(14.sp, textGray, align = TextAlign.Center))
        }
    }

    @Composable
    private fun ItemRow(context: Context, row: ListRow.Entry, open: Action) {
        val item = row.item
        val height = rowHeight + if (row.hasBottomLine) lineHeight else 0f
        Column(modifier = GlanceModifier.fillMaxWidth().height(height.dp)) {
            Row(
                modifier = GlanceModifier.fillMaxWidth().height(rowHeight.dp).padding(start = 8.dp, end = 12.dp)
                    .clickable(open),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = GlanceModifier.fillMaxHeight().padding(horizontal = 12.dp)
                        .clickable(actionRunCallback<TickOff>(actionParametersOf(itemKey to item.id))),
                    contentAlignment = Alignment.Center,
                ) {
                    Image(
                        provider = ImageProvider(
                            if (item.ticked) R.drawable.widget_circle_ticked else R.drawable.widget_circle,
                        ),
                        contentDescription = context.getString(R.string.list_widget_tick),
                        modifier = GlanceModifier.size(24.dp),
                    )
                }
                Text(
                    text = item.name,
                    style = serif(16.sp).copy(
                        textDecoration = if (item.ticked) TextDecoration.LineThrough else TextDecoration.None,
                    ),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                )
                if (item.amount.isNotEmpty()) {
                    Box(modifier = GlanceModifier.padding(start = 8.dp)) {
                        Text(
                            text = item.amount,
                            style = serif(13.sp),
                            modifier = GlanceModifier.background(ImageProvider(R.drawable.widget_amount))
                                .padding(horizontal = 8.dp, vertical = 2.dp),
                        )
                    }
                }
                Box(
                    modifier = GlanceModifier.fillMaxHeight().width(40.dp)
                        .semantics { contentDescription = context.getString(R.string.list_widget_delete) }
                        .clickable(actionRunCallback<Delete>(actionParametersOf(itemKey to item.id))),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("×", style = serif(22.sp, textGray, align = TextAlign.Center))
                }
            }
            if (row.hasBottomLine) Line()
        }
    }

    @Composable
    private fun RefreshButton(context: Context, content: ListWidgetContent) {
        Box(modifier = GlanceModifier.padding(top = 2.dp, end = 10.dp)) {
            Row(
                modifier = GlanceModifier.background(white).padding(horizontal = 4.dp, vertical = 4.dp)
                    .clickable(actionRunCallback<Refresh>()),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (!content.refreshing) {
                    Image(
                        provider = ImageProvider(R.drawable.widget_refresh),
                        contentDescription = context.getString(R.string.list_widget_refresh),
                        modifier = GlanceModifier.size(14.dp),
                    )
                }
                val label = if (content.refreshing) context.getString(R.string.list_widget_refreshing) else content.asOf
                if (label.isNotEmpty()) {
                    Text(label, style = serif(11.sp, textGray), modifier = GlanceModifier.padding(start = 4.dp))
                }
            }
        }
    }

    @Composable
    private fun UnsortedDivider(label: String) {
        Row(
            modifier = GlanceModifier.fillMaxWidth().height(dividerHeight.dp).padding(horizontal = 20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(modifier = GlanceModifier.defaultWeight()) { Line() }
            Spacer(modifier = GlanceModifier.width(8.dp))
            UpArrow()
            Text(label, style = serif(11.sp, textGray), modifier = GlanceModifier.padding(horizontal = 4.dp))
            UpArrow()
            Spacer(modifier = GlanceModifier.width(8.dp))
            Box(modifier = GlanceModifier.defaultWeight()) { Line() }
        }
    }

    // Centred on the row, the arrow sits a little above the capitals' middle.
    @Composable
    private fun UpArrow() {
        Box(modifier = GlanceModifier.padding(top = 1.dp)) {
            Image(
                provider = ImageProvider(R.drawable.widget_arrow_up),
                contentDescription = null,
                modifier = GlanceModifier.size(11.dp),
            )
        }
    }

    @Composable
    private fun Line() {
        Spacer(modifier = GlanceModifier.fillMaxWidth().height(lineHeight.dp).background(lineGray))
    }

    @Composable
    private fun BottomBar(content: ListWidgetContent, popup: (String) -> Action) {
        Box(
            modifier = GlanceModifier.fillMaxWidth().height(barHeight.dp).padding(horizontal = 16.dp, vertical = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Pill(content.basketName, R.drawable.widget_basket, iconFirst = true, popup("basket"), GlanceModifier.defaultWeight())
                Spacer(modifier = GlanceModifier.width(8.dp))
                Pill(content.shopName, R.drawable.widget_store, iconFirst = false, popup("shop"), GlanceModifier.defaultWeight())
            }
            Box(
                modifier = GlanceModifier.size(64.dp).background(ImageProvider(R.drawable.widget_fab))
                    .clickable(popup("add")),
                contentAlignment = Alignment.Center,
            ) {
                Text("+", style = serif(28.sp, white, align = TextAlign.Center))
            }
        }
    }

    // The add button covers the pills' inner ends, so their text stops before it.
    @Composable
    private fun Pill(label: String, icon: Int, iconFirst: Boolean, action: Action, modifier: GlanceModifier) {
        Row(
            modifier = modifier.height(52.dp).background(ImageProvider(R.drawable.widget_pill))
                .padding(start = if (iconFirst) 16.dp else 36.dp, end = if (iconFirst) 36.dp else 16.dp)
                .clickable(action),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (iconFirst) {
                Image(ImageProvider(icon), contentDescription = null, modifier = GlanceModifier.size(18.dp))
                Spacer(modifier = GlanceModifier.width(8.dp))
            }
            Text(
                text = label,
                style = serif(14.sp, weight = FontWeight.Medium, align = if (iconFirst) TextAlign.Start else TextAlign.End),
                maxLines = 1,
                modifier = GlanceModifier.defaultWeight(),
            )
            if (!iconFirst) {
                Spacer(modifier = GlanceModifier.width(8.dp))
                Image(ImageProvider(icon), contentDescription = null, modifier = GlanceModifier.size(18.dp))
            }
        }
    }
}

/** Shows the item ticked, then takes it off; the Dart callback records the purchase. */
class TickOff : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val item = parameters[itemKey] ?: return
        val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(glanceId)
        val preferences = HomeWidgetPlugin.getData(context)
        val content = ListWidgetContent.read(preferences, widgetId) ?: return
        if (content.items.none { it.id == item && !it.ticked }) return
        ListWidgetContent.markTicked(preferences, widgetId, item)
        ListWidget().update(context, glanceId)
        WidgetCallback.send(
            context,
            Uri.parse("seldon-widget://consume?widget=$widgetId&item=${Uri.encode(item)}"),
        )
        delay(800)
        ListWidgetContent.withoutItem(preferences, widgetId, item)
        ListWidget().update(context, glanceId)
    }
}

class Delete : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val item = parameters[itemKey] ?: return
        val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(glanceId)
        val preferences = HomeWidgetPlugin.getData(context)
        val content = ListWidgetContent.read(preferences, widgetId) ?: return
        if (content.items.none { it.id == item && !it.ticked }) return
        ListWidgetContent.withoutItem(preferences, widgetId, item)
        ListWidget().update(context, glanceId)
        WidgetCallback.send(
            context,
            Uri.parse("seldon-widget://remove?widget=$widgetId&item=${Uri.encode(item)}"),
        )
    }
}

/** Shows that it's updating until Dart publishes again, whether the sync worked or not. */
class Refresh : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(glanceId)
        val preferences = HomeWidgetPlugin.getData(context)
        if (!WidgetCallback.ready(context)) return
        if (ListWidgetContent.read(preferences, widgetId)?.refreshing != false) return
        ListWidgetContent.markRefreshing(preferences, widgetId)
        ListWidget().update(context, glanceId)
        WidgetCallback.send(context, Uri.parse("seldon-widget://refresh"))
    }
}
