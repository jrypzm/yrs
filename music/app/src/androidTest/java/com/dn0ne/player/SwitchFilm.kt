package com.dn0ne.player

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Rect
import android.os.Handler
import android.os.SystemClock
import android.view.Choreographer
import android.view.PixelCopy
import android.view.View
import android.view.ViewGroup
import android.widget.CheckBox
import android.widget.FrameLayout
import android.widget.RemoteViews
import androidx.test.platform.app.InstrumentationRegistry
import com.dn0ne.player.out.Now
import com.dn0ne.player.out.Widgets
import com.dn0ne.player.ui.Plan
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertTrue
import org.junit.Test

/** Films the widget's button on a real Android, frame by frame, the old one and the switch, and says what each frame shows. */
class SwitchFilm {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val ctx = ins.targetContext
    private val dir = File(ctx.getExternalFilesDir(null), "film").apply { mkdirs() }

    /** 0 is the play triangle, 1 the two bars: how much of the shape's corners at the top right is white. */
    private fun shape(b: Bitmap): Float {
        var on = 0; var all = 0
        for (y in 0 until b.height / 8) for (x in b.width * 82 / 100 until b.width) { all++; if (Color.red(b.getPixel(x, y)) > 128) on++ }
        return on.toFloat() / all
    }

    private fun film(a: Activity, of: View, name: String, act: () -> Unit): List<Pair<Long, Float>> {
        val shots = ArrayList<Pair<Long, Bitmap>>(); val done = CountDownLatch(1)
        ins.runOnMainSync {
            val at = IntArray(2); of.getLocationInWindow(at); val box = Rect(at[0], at[1], at[0] + of.width, at[1] + of.height)
            val aside = android.os.HandlerThread("copy").apply { start() }; val copy = Handler(aside.looper)
            val t0 = SystemClock.uptimeMillis(); act()
            // the screen waits until each picture is taken, so none is missed
            Choreographer.getInstance().postFrameCallback(object : Choreographer.FrameCallback {
                override fun doFrame(n: Long) {
                    val b = Bitmap.createBitmap(of.width, of.height, Bitmap.Config.ARGB_8888); val t = SystemClock.uptimeMillis() - t0; val got = CountDownLatch(1); var ok = false
                    PixelCopy.request(a.window, box, b, { r -> ok = r == PixelCopy.SUCCESS; got.countDown() }, copy)
                    got.await(2, TimeUnit.SECONDS); if (ok) shots += t to b
                    if (t < 1500) Choreographer.getInstance().postFrameCallback(this) else { aside.quitSafely(); done.countDown() }
                }
            })
        }
        done.await(20, TimeUnit.SECONDS)
        shots.forEachIndexed { i, (t, b) -> File(dir, "$name-%02d-%04d.png".format(i, t)).outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) } }
        return shots.map { (t, b) -> t to shape(b) }.also { android.util.Log.i("FILM", "$name " + it.joinToString(" ") { (t, s) -> "$t:%.2f".format(s) }) }
    }

    @Test fun film() {
        val a = ins.startActivitySync(Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); Thread.sleep(4000)
        lateinit var room: FrameLayout; lateinit var card: View; lateinit var old: View
        val now = Now("content://media/external/audio/media/1", "Song", "Someone", "", 1, 187_000, Color.MAGENTA, true, 62_000)
        val plan = Plan(364f, 164f); val dp = ctx.resources.displayMetrics.density
        val pic = Bitmap.createBitmap(364, 164, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLACK) }
        ins.runOnMainSync {
            room = FrameLayout(a).apply { setBackgroundColor(Color.BLACK); isClickable = true }
            a.addContentView(room, ViewGroup.LayoutParams(-1, -1))
            card = Widgets.views(ctx, now, pic, plan, 7).apply(ctx, room); room.addView(card, FrameLayout.LayoutParams((364 * dp).toInt(), (164 * dp).toInt()).apply { topMargin = (80 * dp).toInt() })
            old = RemoteViews(ins.context.packageName, com.dn0ne.player.test.R.layout.old_button).apply(ctx, room); room.addView(old, FrameLayout.LayoutParams((50 * dp).toInt(), (52 * dp).toInt()).apply { topMargin = (300 * dp).toInt() })
        }
        Thread.sleep(1200)
        val id = com.dn0ne.player.test.R.id.old_play; val toPlay = old.findViewById<View>(com.dn0ne.player.test.R.id.old_to_play); val toPause = old.findViewById<View>(com.dn0ne.player.test.R.id.old_to_pause); val still = old.findViewById<View>(id)
        fun was(plays: Boolean) { still.visibility = View.INVISIBLE; toPause.visibility = if (plays) View.VISIBLE else View.GONE; toPlay.visibility = if (plays) View.GONE else View.VISIBLE }
        for (i in 1..6) { film(a, still, "old$i") { was(i % 2 == 0) }; Thread.sleep(400) }

        val turn = card.findViewById<CheckBox>(R.id.card_switch); val l = (5.12f * dp).toInt(); val t = (12.28f * dp).toInt()
        val glass = View(ctx); ins.runOnMainSync { (turn.parent as FrameLayout).addView(glass, FrameLayout.LayoutParams((22.88f * dp).toInt(), (27.44f * dp).toInt()).apply { leftMargin = l; topMargin = t }) }; Thread.sleep(300)
        val films = (1..6).map { i -> val f = film(a, glass, "new$i") { turn.performClick() }; Thread.sleep(400); i to f }
        // pressed again in the middle of the move, and told by the player what it shows already
        film(a, glass, "twice") { turn.performClick(); turn.postDelayed({ turn.performClick() }, 110) }
        film(a, glass, "told") { turn.performClick(); val says = Widgets.views(ctx, now.copy(playing = turn.isChecked), pic, plan, 7); turn.postDelayed({ says.reapply(ctx, card) }, 90) }
        // at twice the time the move takes 480 ms. A borrowed phone sometimes stands still, so the best of three counts
        fun half(up: Boolean) = films.filter { (i, _) -> (i % 2 == 0) == up }.minOf { (_, f) -> f.first { (_, v) -> (if (up) v else 1f - v) > 0.3f }.first }
        assertTrue("both ways start at once: ${half(true)} ${half(false)}", half(true) < 460 && half(false) < 460)
        for ((i, f) in films) {
            val up = i % 2 == 0       // it begins as pause: the first press makes it play
            val way = f.map { if (up) it.second else 1f - it.second }
            assertTrue("new$i ends right: ${way.last()}", way.last() > 0.99f)
            way.zipWithNext().forEach { (p, q) -> assertTrue("new$i never goes back: $way", q >= p - 0.06f) }
        }
    }
}
