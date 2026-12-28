// Pearl outside the app. The two widgets: the whole player with a large cover, and the song with its buttons beside it.
package com.dn0ne.player.out

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import com.dn0ne.player.PlaybackService
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.Painter
import com.dn0ne.player.ui.Plan
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.math.roundToInt

class BigWidget : PearlWidget()
class WideWidget : PearlWidget()

abstract class PearlWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = redraw(context, ids)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = redraw(context, intArrayOf(id))

    private fun redraw(context: Context, ids: IntArray) {
        val hold = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try { Widgets.draw(context, PlaybackService.running?.front?.now ?: Now.kept(context), ids) } finally { hold.finish() }
        }
    }
}

object Widgets {
    private val one = Mutex()

    fun ids(ctx: Context): IntArray {
        val m = AppWidgetManager.getInstance(ctx) ?: return IntArray(0)
        return listOf(BigWidget::class.java, WideWidget::class.java).flatMap { m.getAppWidgetIds(ComponentName(ctx, it)).toList() }.toIntArray()
    }

    /** Everything new: another song, another size, another word. */
    suspend fun draw(ctx: Context, now: Now?, ids: IntArray = ids(ctx)) {
        if (ids.isEmpty()) return
        val m = AppWidgetManager.getInstance(ctx) ?: return
        one.withLock {
            val painter = Painter(ctx); val dp = ctx.resources.displayMetrics.density
            val plans = ids.toList().associateWith { plan(ctx, m.getAppWidgetOptions(it), m.getAppWidgetInfo(it)?.provider?.className == BigWidget::class.java.name) }
            // one good look at the cover serves them all
            val face = if (now == null) null else face(ctx, now, plans.values.maxOf { (it.cover * dp).roundToInt() })
            for ((id, plan) in plans) runCatching { m.updateAppWidget(id, views(ctx, painter, now, face, plan)) }
        }
    }

    /** The same song, and only something small about it: playing or not, loved or not, how far. */
    fun touch(ctx: Context, now: Now, ids: IntArray) {
        val m = AppWidgetManager.getInstance(ctx) ?: return
        val v = RemoteViews(ctx.packageName, R.layout.card_wide)     // both layouts call the same things by the same names
        state(ctx, v, now)
        runCatching { m.partiallyUpdateAppWidget(ids, v) }
    }

    fun move(ctx: Context, now: Now, ids: IntArray) {
        val m = AppWidgetManager.getInstance(ctx) ?: return
        val v = RemoteViews(ctx.packageName, R.layout.card_wide)
        v.setProgressBar(R.id.card_line, 1000, now.thousandths(), false)
        runCatching { m.partiallyUpdateAppWidget(ids, v) }
    }

    private fun plan(ctx: Context, o: Bundle, big: Boolean): Plan {
        val upright = ctx.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        val w = o.getInt(if (upright) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH)
        val h = o.getInt(if (upright) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
        return Plan((if (w > 0) w else 364).toFloat().coerceAtLeast(180f), (if (h > 0) h else if (big) 476 else 164).toFloat().coerceAtLeast(64f))
    }

    internal fun views(ctx: Context, painter: Painter, now: Now?, face: Face?, plan: Plan): RemoteViews {
        val dp = ctx.resources.displayMetrics.density
        val v = RemoteViews(ctx.packageName, if (plan.wide) R.layout.card_wide else R.layout.card_big)
        v.setImageViewBitmap(R.id.card_picture, painter.widget(face ?: painter.nobody(), plan))
        v.setOnClickPendingIntent(android.R.id.background, open(ctx))
        v.setContentDescription(android.R.id.background, if (now == null) "Pearl" else "${now.name}, ${now.who}")
        fun px(d: Float) = (d * dp).roundToInt()
        v.setViewPadding(R.id.card_area, px(plan.left), if (plan.wide) px(plan.y) else 0, px(plan.w - plan.right), if (plan.wide) px(plan.y) else 0)
        if (plan.wide) {
            v.setViewPadding(R.id.card_line_box, 0, 0, 0, px(if (plan.words) 42f else 0f))
            v.setViewVisibility(R.id.card_words, if (plan.words && now != null) View.VISIBLE else View.GONE)
            v.setImageViewBitmap(R.id.card_next, painter.word("Next", Painter.WHITE))
            if (now != null) {
                v.setImageViewBitmap(R.id.card_repeat, painter.word(word(now.mode), if (now.mode == PlaybackMode.Off) Painter.OFF else now.accent))
                v.setContentDescription(R.id.card_repeat, said(now.mode))
            }
            v.setOnClickPendingIntent(R.id.card_next, press(ctx, Press.Next))
            v.setOnClickPendingIntent(R.id.card_repeat, press(ctx, Press.Repeat))
        }
        val small = if (now != null && (!plan.wide || plan.words)) View.VISIBLE else View.GONE
        v.setViewVisibility(R.id.card_love, small)
        v.setViewVisibility(R.id.card_line, if (now != null) View.VISIBLE else View.INVISIBLE)
        v.setOnClickPendingIntent(R.id.card_love, press(ctx, Press.Love))
        v.setOnClickPendingIntent(R.id.card_play, if (now != null) press(ctx, Press.Play) else open(ctx))
        if (now != null) { state(ctx, v, now); tint(v, now.accent) }
        return v
    }
}

internal fun word(mode: PlaybackMode) = if (mode == PlaybackMode.RepeatOne) "Repeat one" else "Repeat"
internal fun said(mode: PlaybackMode) = word(mode) + if (mode == PlaybackMode.Off) ", off" else ", on"

internal fun state(ctx: Context, v: RemoteViews, now: Now) {
    v.setImageViewResource(R.id.card_play, if (now.playing) R.drawable.card_pause else R.drawable.card_play)
    v.setContentDescription(R.id.card_play, ctx.getString(if (now.playing) R.string.pause else R.string.play))
    v.setImageViewResource(R.id.card_love, if (now.loved) R.drawable.card_loved else R.drawable.card_heart)
    v.setContentDescription(R.id.card_love, ctx.getString(if (now.loved) R.string.unlove else R.string.love))
    v.setProgressBar(R.id.card_line, 1000, now.thousandths(), false)
}

/** The line in the song's colour. Before Android 12 a widget could not be told one, and it stays white. */
internal fun tint(v: RemoteViews, color: Int) {
    if (Build.VERSION.SDK_INT >= 31) v.setColorStateList(R.id.card_line, "setProgressTintList", ColorStateList.valueOf(color))
}
