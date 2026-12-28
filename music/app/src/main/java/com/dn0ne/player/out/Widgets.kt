// Pearl outside the app. The two widgets: the cover from edge to edge, going out of focus into black, one tall and one low.
package com.dn0ne.player.out

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.dn0ne.player.PlaybackService
import com.dn0ne.player.R
import com.dn0ne.player.ui.Painter
import com.dn0ne.player.ui.Plan
import java.util.concurrent.ConcurrentHashMap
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
    /** Pictures made before they are needed: the next song's, for every widget there is. */
    @Volatile private var ready = emptyMap<String, Bitmap>()
    private fun key(now: Now, p: Plan) = "${now.look}|${p.w}x${p.h}"

    fun ids(ctx: Context): IntArray {
        val m = AppWidgetManager.getInstance(ctx) ?: return IntArray(0)
        return listOf(BigWidget::class.java, WideWidget::class.java).flatMap { m.getAppWidgetIds(ComponentName(ctx, it)).toList() }.toIntArray()
    }

    private fun plans(ctx: Context, ids: IntArray): Map<Int, Plan> {
        val m = AppWidgetManager.getInstance(ctx) ?: return emptyMap()
        return ids.toList().associateWith { plan(ctx, m.getAppWidgetOptions(it), m.getAppWidgetInfo(it)?.provider?.className == BigWidget::class.java.name) }
    }

    /** Everything new: another song, or another size. */
    suspend fun draw(ctx: Context, now: Now?, ids: IntArray = ids(ctx)) {
        if (ids.isEmpty()) return
        val m = AppWidgetManager.getInstance(ctx) ?: return
        one.withLock {
            val painter = Painter(ctx); val plans = plans(ctx, ids); val made = ready
            val late = plans.values.filter { now != null && key(now, it) !in made }
            // one good look at the cover serves them all
            val face = if (now == null || late.isEmpty()) null else face(ctx, now, wide(ctx, late))
            for ((id, plan) in plans) runCatching {
                val picture = now?.let { made[key(it, plan)] } ?: painter.widget(face ?: painter.nobody(), plan)
                m.updateAppWidget(id, views(ctx, now, picture, plan, id))
            }
        }
    }

    private fun wide(ctx: Context, plans: Collection<Plan>) = (plans.maxOf { it.w } * ctx.resources.displayMetrics.density * 1.2f).roundToInt()

    /** The song that comes after this one, so that it is there the moment it starts. */
    suspend fun prepare(ctx: Context, next: Now) {
        val plans = plans(ctx, ids(ctx)).values.distinctBy { key(next, it) }
        if (plans.isEmpty()) { ready = emptyMap(); return }
        if (plans.all { key(next, it) in ready }) return
        val face = face(ctx, next, wide(ctx, plans)); val painter = Painter(ctx)
        ready = plans.associate { key(next, it) to painter.widget(face, it) }
    }

    fun forget() { ready = emptyMap() }

    /** The same song, and only something small about it: playing or not, how far. Costs next to nothing. */
    fun touch(ctx: Context, now: Now, ids: IntArray = ids(ctx)) {
        val m = AppWidgetManager.getInstance(ctx) ?: return
        for ((id, plan) in plans(ctx, ids)) {
            val v = RemoteViews(ctx.packageName, if (plan.wide) R.layout.card_wide else R.layout.card_big)
            state(ctx, v, now, plan, id)
            runCatching { m.partiallyUpdateAppWidget(id, v) }
        }
    }

    private fun plan(ctx: Context, o: Bundle, big: Boolean): Plan {
        val upright = ctx.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        // newer phones say exactly how large it is; older ones only between what
        @Suppress("DEPRECATION")
        val exact = if (Build.VERSION.SDK_INT < 31) null else o.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            ?.filter { it.width > 0 && it.height > 0 }?.let { l -> if (upright) l.maxByOrNull { it.height } else l.maxByOrNull { it.width } }
        val w = exact?.width ?: o.getInt(if (upright) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH).toFloat()
        val h = exact?.height ?: o.getInt(if (upright) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT).toFloat()
        return Plan((if (w > 0) w else 364f).coerceAtLeast(180f), (if (h > 0) h else if (big) 476f else 164f).coerceAtLeast(64f))
    }

    internal fun views(ctx: Context, now: Now?, picture: Bitmap, plan: Plan, id: Int = 0): RemoteViews {
        val v = RemoteViews(ctx.packageName, if (plan.wide) R.layout.card_wide else R.layout.card_big)
        v.setImageViewBitmap(R.id.card_picture, picture)
        v.setOnClickPendingIntent(android.R.id.background, open(ctx))
        v.setContentDescription(android.R.id.background, if (now == null) "Pearl" else "${now.name}, ${now.who}")
        v.setViewVisibility(R.id.card_track, if (now != null) View.VISIBLE else View.GONE)
        v.setOnClickPendingIntent(R.id.card_button, if (now != null) press(ctx, Press.Play) else open(ctx))
        if (now != null) {
            // everything is told anew, so the button starts at rest
            shapes.remove(id)
            tint(v, now.accent); state(ctx, v, now, plan, id)
        }
        return v
    }

    private val turns = ConcurrentHashMap<Int, Boolean>()

    /**
     * The line. A widget can't be drawn sixty times a second from here, so from where the song is now a second piece of line
     * grows on by itself, at the song's own speed, for [GLIDE] seconds. Before that is over the next call starts the next piece,
     * always on the other of two, because a piece only starts anew when it comes into view.
     */
    private fun line(ctx: Context, v: RemoteViews, now: Now, plan: Plan, id: Int) {
        val dp = ctx.resources.displayMetrics.density; val whole = plan.line * dp
        val done = (now.part() * whole).roundToInt()
        v.setProgressBar(R.id.card_line, whole.roundToInt(), done, false)
        if (Build.VERSION.SDK_INT < 31) return
        val pace = pace(ctx)
        if (!now.playing || pace <= 0f || now.duration <= 0) { v.setViewVisibility(R.id.card_glide_a, View.GONE); v.setViewVisibility(R.id.card_glide_b, View.GONE); return }
        val turn = turns[id] != true; turns[id] = turn
        val a = if (turn) R.id.card_glide_a else R.id.card_glide_b; val b = if (turn) R.id.card_glide_b else R.id.card_glide_a
        v.setViewLayoutMargin(a, RemoteViews.MARGIN_LEFT, done.toFloat(), TypedValue.COMPLEX_UNIT_PX)
        v.setViewLayoutWidth(a, (whole * GLIDE * 1000f * pace / now.duration).coerceAtLeast(1f), TypedValue.COMPLEX_UNIT_PX)
        v.setViewVisibility(a, View.VISIBLE); v.setViewVisibility(b, View.GONE)
    }

    /** Some people let every animation on their phone run faster or slower, or not at all. */
    private fun pace(ctx: Context) = Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)

    /** How often the line has to be told where it is. */
    fun step(ctx: Context) = if (Build.VERSION.SDK_INT >= 31 && pace(ctx) > 0f) GLIDE * 500L else 1_000L

    private fun state(ctx: Context, v: RemoteViews, now: Now, plan: Plan, id: Int) {
        button(ctx, v, now.playing, id)
        line(ctx, v, now, plan, id)
    }

    fun move(ctx: Context, now: Now, ids: IntArray) {
        val m = AppWidgetManager.getInstance(ctx) ?: return
        for ((id, plan) in plans(ctx, ids)) {
            val v = RemoteViews(ctx.packageName, if (plan.wide) R.layout.card_wide else R.layout.card_big)
            line(ctx, v, now, plan, id)
            runCatching { m.partiallyUpdateAppWidget(id, v) }
        }
    }

    private class Shape(val playing: Boolean, val still: Boolean)
    private val shapes = ConcurrentHashMap<Int, Shape>()

    /**
     * Pause and play lean into each other, as in the app. The two that move do so once, the moment they come into view;
     * [settle] then puts the still one back, so nothing moves again when you only come back to the home screen.
     */
    private fun button(ctx: Context, v: RemoteViews, playing: Boolean, id: Int, settle: Boolean = false) {
        val before = shapes[id]
        val still = settle || before == null || before.playing == playing && before.still || pace(ctx) <= 0f
        // in the middle of its move it is left alone
        if (!settle && before != null && before.playing == playing && !before.still) return
        shapes[id] = Shape(playing, still)
        v.setImageViewResource(R.id.card_play, if (playing) R.drawable.card_pause else R.drawable.card_play)
        v.setViewVisibility(R.id.card_play, if (still) View.VISIBLE else View.INVISIBLE)
        v.setViewVisibility(R.id.card_to_pause, if (!still && playing) View.VISIBLE else View.GONE)
        v.setViewVisibility(R.id.card_to_play, if (!still && !playing) View.VISIBLE else View.GONE)
        v.setContentDescription(R.id.card_button, ctx.getString(if (playing) R.string.pause else R.string.play))
    }

    /** True while a button still has to be put to rest. */
    fun moving(ids: IntArray) = ids.any { shapes[it]?.still == false }

    fun settle(ctx: Context, ids: IntArray) {
        val m = AppWidgetManager.getInstance(ctx) ?: return
        for ((id, plan) in plans(ctx, ids)) {
            val s = shapes[id]?.takeIf { !it.still } ?: continue
            val v = RemoteViews(ctx.packageName, if (plan.wide) R.layout.card_wide else R.layout.card_big)
            button(ctx, v, s.playing, id, settle = true)
            runCatching { m.partiallyUpdateAppWidget(id, v) }
        }
    }

    /** The line in the song's colour. Before Android 12 a widget could not be told one, and it stays white. */
    private fun tint(v: RemoteViews, color: Int) {
        if (Build.VERSION.SDK_INT < 31) return
        val c = ColorStateList.valueOf(color)
        v.setColorStateList(R.id.card_line, "setProgressTintList", c)
        for (g in listOf(R.id.card_glide_a, R.id.card_glide_b)) v.setColorStateList(g, "setIndeterminateTintList", c)
    }

    /** Seconds; the same as in card_glide.xml. */
    private const val GLIDE = 10
}
