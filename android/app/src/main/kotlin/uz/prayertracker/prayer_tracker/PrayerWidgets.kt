package uz.prayertracker.prayer_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Date
import org.json.JSONObject

// Renders the JSON that Dart saves under kWidgetKey (lib/modules/prayer/widget_sync.dart, PLAN-009 D1/D9).
// Class names must equal kWidgetNames.

class AdaWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) =
      render(context, appWidgetManager, appWidgetIds, widgetData, R.layout.widget_ada, intArrayOf(R.id.ada_row)) {
          v, _, block, now ->
        bindAda(v, context, block, now)
      }
}

class QadaWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) =
      render(context, appWidgetManager, appWidgetIds, widgetData, R.layout.widget_qada, intArrayOf(R.id.qada_row)) {
          v, root, block, _ ->
        bindQada(v, context, root, block.getString("day"))
      }
}

class CombinedWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) =
      render(
          context,
          appWidgetManager,
          appWidgetIds,
          widgetData,
          R.layout.widget_combined,
          intArrayOf(R.id.header, R.id.ada_row, R.id.qada_row),
      ) { v, root, block, now ->
        bindHeader(v, context, root, block, now)
        bindAda(v, context, block, now)
        bindQada(v, context, root, block.getString("day"))
      }
}

private val ACCENT = 0xFF80CBC4.toInt()
private val WHITE = 0xFFFFFFFF.toInt() // the layouts' default text colour

private val ADA = intArrayOf(R.id.ada0, R.id.ada1, R.id.ada2, R.id.ada3, R.id.ada4, R.id.ada5, R.id.ada6)
private val ADA_NAME =
    intArrayOf(
        R.id.ada_name0, R.id.ada_name1, R.id.ada_name2, R.id.ada_name3, R.id.ada_name4, R.id.ada_name5, R.id.ada_name6)
private val ADA_TIME =
    intArrayOf(
        R.id.ada_time0, R.id.ada_time1, R.id.ada_time2, R.id.ada_time3, R.id.ada_time4, R.id.ada_time5, R.id.ada_time6)
private val ADA_CHECK =
    intArrayOf(
        R.id.ada_check0,
        R.id.ada_check1,
        R.id.ada_check2,
        R.id.ada_check3,
        R.id.ada_check4,
        R.id.ada_check5,
        R.id.ada_check6)
private val QADA = intArrayOf(R.id.qada0, R.id.qada1, R.id.qada2, R.id.qada3, R.id.qada4, R.id.qada5)
private val QADA_NAME =
    intArrayOf(R.id.qada_name0, R.id.qada_name1, R.id.qada_name2, R.id.qada_name3, R.id.qada_name4, R.id.qada_name5)

/** One RemoteViews per id; missing or bad data (e.g. before setup) shows the launcher icon. Root click opens the app. */
private fun render(
    ctx: Context,
    mgr: AppWidgetManager,
    ids: IntArray,
    prefs: SharedPreferences,
    layout: Int,
    rows: IntArray,
    bind: (RemoteViews, JSONObject, JSONObject, Long) -> Unit,
) {
  val now = System.currentTimeMillis()
  val data = prefs.getString("data", null)
  for (id in ids) {
    val v =
        try {
          val root = JSONObject(data ?: throw IllegalStateException())
          // D6: after the prayer day ends, show the prepared next day until the app re-syncs.
          val block = if (now >= root.getLong("until")) root.getJSONObject("next") else root
          // The host reapplies onto the old views, so every state set in one branch is reset in the other.
          RemoteViews(ctx.packageName, layout).also {
            it.setViewVisibility(R.id.empty, View.GONE)
            for (r in rows) it.setViewVisibility(r, View.VISIBLE)
            bind(it, root, block, now)
          }
        } catch (e: Exception) {
          RemoteViews(ctx.packageName, layout).also {
            it.setViewVisibility(R.id.empty, View.VISIBLE)
            for (r in rows) it.setViewVisibility(r, View.GONE)
          }
        }
    v.setOnClickPendingIntent(
        android.R.id.background, HomeWidgetLaunchIntent.getActivity(ctx, MainActivity::class.java))
    mgr.updateAppWidget(id, v)
  }
}

private fun tap(ctx: Context, host: String, item: String, day: String) =
    HomeWidgetBackgroundIntent.getBroadcast(
        ctx,
        Uri.Builder()
            .scheme("prayertracker")
            .authority(host)
            .appendQueryParameter("item", item)
            .appendQueryParameter("day", day)
            .build())

private fun time(ctx: Context, o: JSONObject): String =
    if (o.isNull("at")) "" else DateFormat.getTimeFormat(ctx).format(Date(o.getLong("at")))

private fun bindAda(v: RemoteViews, ctx: Context, block: JSONObject, now: Long) {
  val items = block.getJSONArray("items")
  val day = block.getString("day")
  // OQ-2 A, Today's rule: the latest fard (items[0..4]) whose time has come.
  var cur = -1
  for (i in 0 until minOf(5, items.length())) {
    val o = items.getJSONObject(i)
    if (!o.isNull("at") && o.getLong("at") <= now) cur = i
  }
  for (i in ADA.indices) {
    if (i >= items.length()) {
      v.setViewVisibility(ADA[i], View.GONE)
      continue
    }
    val o = items.getJSONObject(i)
    v.setViewVisibility(ADA[i], View.VISIBLE)
    v.setTextViewText(ADA_NAME[i], o.getString("name"))
    v.setTextViewText(ADA_TIME[i], time(ctx, o))
    val color = if (i == cur) ACCENT else WHITE
    v.setTextColor(ADA_NAME[i], color)
    v.setTextColor(ADA_TIME[i], color)
    v.setImageViewResource(
        ADA_CHECK[i],
        if (o.getBoolean("done")) android.R.drawable.checkbox_on_background
        else android.R.drawable.checkbox_off_background)
    v.setContentDescription(ADA[i], o.getString("label"))
    v.setOnClickPendingIntent(ADA[i], tap(ctx, "tick", o.getString("id"), day))
  }
}

private fun bindQada(v: RemoteViews, ctx: Context, root: JSONObject, day: String) {
  val qada = root.getJSONArray("qada")
  for (i in QADA.indices) {
    if (i >= qada.length()) {
      v.setViewVisibility(QADA[i], View.GONE)
      continue
    }
    val o = qada.getJSONObject(i)
    v.setViewVisibility(QADA[i], View.VISIBLE)
    v.setTextViewText(QADA_NAME[i], o.getString("name"))
    v.setContentDescription(QADA[i], o.getString("name"))
    v.setOnClickPendingIntent(QADA[i], tap(ctx, "fill", o.getString("id"), day))
  }
}

private fun bindHeader(v: RemoteViews, ctx: Context, root: JSONObject, block: JSONObject, now: Long) {
  v.setTextViewText(R.id.date, block.getString("date"))
  v.setTextViewText(R.id.total, root.getString("total"))
  val items = block.getJSONArray("items")
  var next: JSONObject? = null
  for (i in 0 until minOf(5, items.length())) {
    val o = items.getJSONObject(i)
    if (!o.isNull("at") && o.getLong("at") > now) {
      next = o
      break
    }
  }
  if (next == null && block === root) next = root.getJSONObject("next").getJSONArray("items").optJSONObject(0)
  if (next == null) {
    v.setViewVisibility(R.id.next_name, View.GONE)
    v.setViewVisibility(R.id.next_time, View.GONE)
  } else {
    v.setViewVisibility(R.id.next_name, View.VISIBLE)
    v.setViewVisibility(R.id.next_time, View.VISIBLE)
    v.setTextViewText(R.id.next_name, next.getString("name"))
    v.setTextViewText(R.id.next_time, time(ctx, next))
  }
}
