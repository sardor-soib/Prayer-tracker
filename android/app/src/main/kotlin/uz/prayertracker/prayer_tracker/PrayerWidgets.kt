package uz.prayertracker.prayer_tracker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Date
import org.json.JSONObject

// Renders the JSON that Dart saves under kWidgetKey (lib/modules/prayer/widget_sync.dart, PLAN-009 D1/D9).
// Class names must equal kWidgetNames. Look: docs/superpowers/specs/2026-12-05-widget-redesign-design.md.

/** Re-renders on resize, so the squares follow the new size. */
abstract class SquaresWidget : HomeWidgetProvider() {
  override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, options: Bundle) {
    super.onAppWidgetOptionsChanged(ctx, mgr, id, options)
    onUpdate(ctx, mgr, intArrayOf(id))
  }
}

class AdaWidget : SquaresWidget() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) =
      render(
          context, appWidgetManager, appWidgetIds, widgetData, R.layout.widget_ada, intArrayOf(R.id.header, R.id.ada_row)) {
          v, root, block, now, size ->
        bindHeader(v, context, root, block, now)
        bindAda(v, context, block, now, size.side(block.getJSONArray("items").length(), CHROME_ONE, 1))
      }
}

class QadaWidget : SquaresWidget() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) =
      render(context, appWidgetManager, appWidgetIds, widgetData, R.layout.widget_qada, intArrayOf(R.id.qada_block)) {
          v, root, block, _, size ->
        bindQada(v, context, root, block.getString("day"), size.side(root.getJSONArray("qada").length(), CHROME_ONE, 1))
      }
}

class CombinedWidget : SquaresWidget() {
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
          intArrayOf(R.id.header, R.id.ada_row, R.id.divider, R.id.qada_block),
      ) { v, root, block, now, size ->
        bindHeader(v, context, root, block, now)
        bindAda(v, context, block, now, size.side(block.getJSONArray("items").length(), CHROME_TWO, 2))
        bindQada(v, context, root, block.getString("day"), size.side(root.getJSONArray("qada").length(), CHROME_TWO, 2))
      }
}

// dp outside the button rows: root padding 12 + one text line ~22 (+ divider 9 and a second line ~22 for two rows).
private const val CHROME_ONE = 34
private const val CHROME_TWO = 65
private const val CELL_MARGIN = 4 // 2dp on each side of a cell

/** Widget size in dp (portrait: min width, max height); 0 when the launcher gave none. */
private class Size(val width: Int, val height: Int) {
  /** Square side in dp for a row of [n] cells, capped so [rows] rows fit the height; null = keep the layout's 48dp. */
  fun side(n: Int, chrome: Int, rows: Int): Int? {
    if (width <= 0 || n <= 0) return null
    val byWidth = (width - 12) / n - CELL_MARGIN
    val byHeight = if (height > 0) (height - chrome) / rows - CELL_MARGIN else byWidth
    return minOf(byWidth, byHeight).coerceAtLeast(1) // no floor above what fits: a bigger one would cut the row (review W-2)
  }
}

private val ADA = intArrayOf(R.id.ada0, R.id.ada1, R.id.ada2, R.id.ada3, R.id.ada4, R.id.ada5, R.id.ada6)
private val ADA_NAME =
    intArrayOf(
        R.id.ada_name0, R.id.ada_name1, R.id.ada_name2, R.id.ada_name3, R.id.ada_name4, R.id.ada_name5, R.id.ada_name6)
private val ADA_TIME =
    intArrayOf(
        R.id.ada_time0, R.id.ada_time1, R.id.ada_time2, R.id.ada_time3, R.id.ada_time4, R.id.ada_time5, R.id.ada_time6)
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
    bind: (RemoteViews, JSONObject, JSONObject, Long, Size) -> Unit,
) {
  val now = System.currentTimeMillis()
  val data = prefs.getString("data", null)
  for (id in ids) {
    val o = mgr.getAppWidgetOptions(id)
    val size =
        Size(o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH), o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT))
    val v =
        try {
          val root = JSONObject(data ?: throw IllegalStateException())
          // Past the next day too (app not opened for 2 days): stale, so show the empty state; a tap opens the app.
          if (now >= root.optLong("nextUntil", Long.MAX_VALUE)) throw IllegalStateException()
          // D6: after the prayer day ends, show the prepared next day until the app re-syncs.
          val block = if (now >= root.getLong("until")) root.getJSONObject("next") else root
          // The host reapplies onto the old views, so every state set in one branch is reset in the other.
          RemoteViews(ctx.packageName, layout).also {
            it.setViewVisibility(R.id.empty, View.GONE)
            for (r in rows) it.setViewVisibility(r, View.VISIBLE)
            bind(it, root, block, now, size)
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

/** Row height = square side (Android 12+ only; older phones keep the layout's fixed 48dp). */
private fun sizeRow(v: RemoteViews, row: Int, side: Int?) {
  if (side != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
    v.setViewLayoutHeight(row, (side + CELL_MARGIN).toFloat(), TypedValue.COMPLEX_UNIT_DIP)
  }
}

/** Background + text colour of one cell; the colour follows the phone's dark mode on Android 12+. */
private fun paint(v: RemoteViews, ctx: Context, cell: Int, texts: IntArray, on: Boolean, current: Boolean = false) {
  v.setInt(
      cell,
      "setBackgroundResource",
      when {
        on -> R.drawable.wg_btn_on
        current -> R.drawable.wg_btn_current
        else -> R.drawable.wg_btn_off
      })
  val color = if (on) R.color.wg_on_primary else R.color.wg_on_surface
  for (t in texts) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      v.setColorStateList(t, "setTextColor", color)
    } else {
      v.setTextColor(t, ctx.getColor(color)) // shortcut: Android 7-11 keep the colour of the last refresh after a theme switch, fine until the next sync
    }
  }
}

private fun bindAda(v: RemoteViews, ctx: Context, block: JSONObject, now: Long, side: Int?) {
  val items = block.getJSONArray("items")
  val day = block.getString("day")
  // OQ-2 A, Today's rule: the latest fard (items[0..4]) whose time has come.
  var cur = -1
  for (i in 0 until minOf(5, items.length())) {
    val o = items.getJSONObject(i)
    if (!o.isNull("at") && o.getLong("at") <= now) cur = i
  }
  sizeRow(v, R.id.ada_row, side)
  for (i in ADA.indices) {
    if (i >= items.length()) {
      v.setViewVisibility(ADA[i], View.GONE)
      continue
    }
    val o = items.getJSONObject(i)
    v.setViewVisibility(ADA[i], View.VISIBLE)
    v.setTextViewText(ADA_NAME[i], o.getString("name"))
    v.setTextViewText(ADA_TIME[i], time(ctx, o))
    paint(v, ctx, ADA[i], intArrayOf(ADA_NAME[i], ADA_TIME[i]), o.getBoolean("done"), i == cur)
    v.setContentDescription(ADA[i], o.getString("label"))
    v.setOnClickPendingIntent(ADA[i], tap(ctx, "tick", o.getString("id"), day))
  }
}

private fun bindQada(v: RemoteViews, ctx: Context, root: JSONObject, day: String, side: Int?) {
  val qada = root.getJSONArray("qada")
  v.setTextViewText(R.id.qada_title, root.getString("qadaTitle"))
  sizeRow(v, R.id.qada_row, side)
  for (i in QADA.indices) {
    if (i >= qada.length()) {
      v.setViewVisibility(QADA[i], View.GONE)
      continue
    }
    val o = qada.getJSONObject(i)
    v.setViewVisibility(QADA[i], View.VISIBLE)
    v.setTextViewText(QADA_NAME[i], o.getString("name"))
    paint(v, ctx, QADA[i], intArrayOf(QADA_NAME[i]), o.getBoolean("made")) // green once the newest missed one is made up (owner choice)
    v.setContentDescription(QADA[i], o.getString("name"))
    v.setOnClickPendingIntent(QADA[i], tap(ctx, "fill", o.getString("id"), day))
  }
}

private fun bindHeader(v: RemoteViews, ctx: Context, root: JSONObject, block: JSONObject, now: Long) {
  v.setTextViewText(R.id.date, block.getString("date"))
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
