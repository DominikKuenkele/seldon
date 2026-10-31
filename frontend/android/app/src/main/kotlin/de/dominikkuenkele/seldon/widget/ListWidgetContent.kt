package de.dominikkuenkele.seldon.widget

import android.content.SharedPreferences
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject

class ListWidgetContent(
    private val json: JSONObject,
    val basketId: String,
    val shopId: String,
    val basketName: String,
    val shopName: String,
    val items: List<Item>,
    val sortedCount: Int,
    val emptyText: String,
    val unsortedLabel: String,
    val asOf: String,
    val refreshing: Boolean,
) {
    class Item(val id: String, val name: String, val amount: String, val ticked: Boolean)

    val showsUnsortedDivider get() = sortedCount in 1 until items.size

    fun openUri(): Uri = Uri.parse(
        "seldon-widget://open?basket=${Uri.encode(basketId)}&shop=${Uri.encode(shopId)}",
    )

    companion object {
        private fun key(widgetId: Int) = "widget_$widgetId"

        fun popupUri(widgetId: Int, show: String): Uri =
            Uri.parse("seldon-widget://popup?widget=$widgetId&show=$show")

        fun read(preferences: SharedPreferences, widgetId: Int): ListWidgetContent? {
            val raw = preferences.getString(key(widgetId), null) ?: return null
            val json = runCatching { JSONObject(raw) }.getOrNull() ?: return null
            val items = json.optJSONArray("items") ?: JSONArray()
            return ListWidgetContent(
                json = json,
                basketId = json.optString("basketId"),
                shopId = json.optString("shopId"),
                basketName = json.optString("basketName"),
                shopName = json.optString("shopName"),
                items = (0 until items.length()).map { index ->
                    val item = items.getJSONObject(index)
                    Item(
                        item.optString("id"),
                        item.optString("name"),
                        item.optString("amount"),
                        item.optBoolean("ticked"),
                    )
                },
                sortedCount = json.optInt("sortedCount"),
                emptyText = json.optString("emptyText"),
                unsortedLabel = json.optString("unsortedLabel"),
                asOf = json.optString("asOf"),
                refreshing = json.optBoolean("refreshing"),
            )
        }

        fun markTicked(preferences: SharedPreferences, widgetId: Int, itemId: String) =
            editItems(preferences, widgetId) { items ->
                for (index in 0 until items.length()) {
                    val item = items.getJSONObject(index)
                    if (item.optString("id") == itemId) item.put("ticked", true)
                }
            }

        fun markRefreshing(preferences: SharedPreferences, widgetId: Int) =
            editItems(preferences, widgetId) { put("refreshing", true) }

        fun withoutItem(preferences: SharedPreferences, widgetId: Int, itemId: String) =
            editItems(preferences, widgetId) { items ->
                val index = (0 until items.length()).firstOrNull { items.getJSONObject(it).optString("id") == itemId }
                if (index != null) {
                    items.remove(index)
                    if (index < optInt("sortedCount")) put("sortedCount", optInt("sortedCount") - 1)
                }
            }

        private fun editItems(
            preferences: SharedPreferences,
            widgetId: Int,
            edit: JSONObject.(JSONArray) -> Unit,
        ) {
            val content = read(preferences, widgetId) ?: return
            val items = content.json.optJSONArray("items") ?: return
            content.json.edit(items)
            preferences.edit().putString(key(widgetId), content.json.toString()).apply()
        }
    }
}
