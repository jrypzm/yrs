package com.dn0ne.player

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.BitmapFactory
import android.view.View
import android.view.View.MeasureSpec
import android.widget.FrameLayout
import android.widget.ProgressBar
import com.dn0ne.player.out.Now
import com.dn0ne.player.out.Press
import com.dn0ne.player.out.Widgets
import com.dn0ne.player.out.press
import com.dn0ne.player.out.pressed
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.Painter
import com.dn0ne.player.ui.Plan
import com.dn0ne.player.ui.pick
import com.dn0ne.player.ui.square
import androidx.compose.ui.graphics.toArgb
import java.io.File
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The widgets, drawn as the phone draws them. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class CardTest {
    private val ctx = RuntimeEnvironment.getApplication()
    private val dp = ctx.resources.displayMetrics.density
    private val painter = Painter(ctx)
    private fun art(n: String): Bitmap = BitmapFactory.decodeStream(javaClass.getResourceAsStream("/covers/$n.jpg"))
    private fun song(n: String, name: String = "Lantern Hours", playing: Boolean = true, cover: Bitmap? = art(n)): Pair<Now, Face> {
        val a = cover?.let { pick(square(it, 64)).toArgb() } ?: 0xFFF2A27A.toInt()
        return Now("content://media/external/audio/media/1", name, "Mara Vell", "", 1, 187_000, a, playing, 62_000) to Face(name, "Mara Vell", cover)
    }

    private fun draw(v: View, w: Float, h: Float?, file: String): Bitmap {
        val px = (w * dp).roundToInt()
        v.measure(MeasureSpec.makeMeasureSpec(px, MeasureSpec.EXACTLY), if (h == null) MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED) else MeasureSpec.makeMeasureSpec((h * dp).roundToInt(), MeasureSpec.EXACTLY))
        v.layout(0, 0, v.measuredWidth, v.measuredHeight)
        val b = Bitmap.createBitmap(v.measuredWidth, v.measuredHeight, Bitmap.Config.ARGB_8888)
        v.draw(Canvas(b).apply { drawColor(0xFF3A3038.toInt()) })
        File("build/screens").mkdirs(); File("build/screens/$file.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return b
    }

    private fun widget(file: String, w: Float, h: Float, s: Pair<Now, Face>?) =
        Plan(w, h).let { p -> draw(Widgets.views(ctx, s?.first, painter.widget(s?.second ?: painter.nobody(), p), p).apply(ctx, FrameLayout(ctx)), w, h, file) }

    @Test fun widgets() {
        widget("W1-big", 364f, 476f, song("sunset")); widget("W2-wide", 364f, 164f, song("sunset"))
        widget("W3-big-paused", 340f, 420f, song("ocean", "Everything In Its Right Place And All The Rooms", false))
        widget("W4-wide-long", 340f, 180f, song("bloom", "Everything In Its Right Place", false))
        widget("W8-snow", 364f, 476f, song("snow")); widget("W9-snow-wide", 364f, 164f, song("snow")); widget("W10-square", 364f, 330f, song("bloom"))
        widget("W5-low", 364f, 84f, song("sunset")); widget("W6-none", 364f, 164f, null); widget("W7-no-cover", 364f, 476f, song("", cover = null))
    }

    @Test fun shell() { draw(android.widget.ImageView(ctx).apply { setBackgroundColor(-0x1000000); setImageResource(R.drawable.ic_shell) }, 96f, 96f, "N0-shell") }

    /** The piece of line that grows by itself: starts where the line ends, as fast as the song, and stops with it. */
    @Test fun glide() {
        val p = Plan(364f, 476f); val (now, face) = song("ocean")
        val v = Widgets.views(ctx, now.copy(position = 62_000, at = android.os.SystemClock.elapsedRealtime()), painter.widget(face, p), p).apply(ctx, FrameLayout(ctx))
        draw(v, 364f, 476f, "W11-glide")
        val on = listOf(R.id.card_glide_a, R.id.card_glide_b).map { v.findViewById<ProgressBar>(it) }.single { it.visibility == View.VISIBLE }
        val line = v.findViewById<ProgressBar>(R.id.card_line); val track = v.findViewById<View>(R.id.card_track)
        assertEquals(track.width, line.max); assertEquals(line.progress, on.left); assertEquals(62f / 187f, on.left.toFloat() / track.width, 0.004f)
        assertEquals(20f / 187f, on.width.toFloat() / track.width, 0.004f)
        assertTrue(on.indeterminateDrawable is android.graphics.drawable.Animatable)
        assertEquals("on the line, not beside it", line.top + line.height / 2, on.top + on.height / 2)
        // the next piece is always the other one, and takes over where the song is by then
        Widgets.views(ctx, now.copy(position = 67_000, at = android.os.SystemClock.elapsedRealtime()), painter.widget(face, p), p).reapply(ctx, v)
        draw(v, 364f, 476f, "W12-glide-on")
        val then = listOf(R.id.card_glide_a, R.id.card_glide_b).map { v.findViewById<ProgressBar>(it) }.single { it.visibility == View.VISIBLE }
        assertTrue(then !== on); assertEquals(line.progress, then.left); assertEquals(67f / 187f, then.left.toFloat() / track.width, 0.004f)
        val still = Widgets.views(ctx, now.copy(playing = false), painter.widget(face, p), p).apply(ctx, FrameLayout(ctx))
        assertEquals(View.GONE, still.findViewById<View>(R.id.card_glide_a).visibility); assertEquals(View.GONE, still.findViewById<View>(R.id.card_glide_b).visibility)
    }

    /** The switch: it turns by itself, tells Pearl which way, and never turns because it is told what it already shows. */
    @Test fun button() {
        for (plan in listOf(Plan(364f, 164f), Plan(364f, 476f))) {
            val (now, face) = song("ocean"); val pic = painter.widget(face, plan)
            val v = Widgets.views(ctx, now, pic, plan, 7).apply(ctx, FrameLayout(ctx)); draw(v, plan.w, plan.h, if (plan.wide) "W13-button" else "W14-button-big")
            val turn = v.findViewById<android.widget.CheckBox>(R.id.card_switch)
            assertEquals(View.VISIBLE, turn.visibility); assertEquals(View.GONE, v.findViewById<View>(R.id.card_play).visibility)
            assertTrue(turn.isChecked); assertEquals("Pause", turn.contentDescription)
            val sent = shadowOf(ctx as android.app.Application); while (sent.nextStartedService != null) Unit
            turn.performClick(); assertTrue(!turn.isChecked)
            val told = sent.nextStartedService; assertEquals(Press.Play, pressed(told)); assertEquals(false, com.dn0ne.player.out.wanted(told)); assertEquals(7, com.dn0ne.player.out.from(told))
            // what the player says back is what it shows: nothing is sent again
            Widgets.views(ctx, now.copy(playing = false), pic, plan, 7).reapply(ctx, v); assertTrue(!turn.isChecked); assertEquals("Play", turn.contentDescription); assertEquals(null, sent.nextStartedService)
            // just turned by hand, it does not listen to what the player still reports
            turn.performClick(); assertTrue(turn.isChecked); while (sent.nextStartedService != null) Unit
            Widgets.hold(7); Widgets.views(ctx, now.copy(playing = false), pic, plan, 7).reapply(ctx, v); assertTrue("held", turn.isChecked)
            android.os.SystemClock.setCurrentTimeMillis(System.currentTimeMillis()); shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(Widgets.HOLD + 50))
            Widgets.views(ctx, now.copy(playing = false), pic, plan, 7).reapply(ctx, v); assertTrue("then the truth", !turn.isChecked)
        }
        // before the first song there is nothing to switch: it opens Pearl
        val none = Widgets.views(ctx, null, painter.widget(painter.nobody(), Plan(364f, 164f)), Plan(364f, 164f)).apply(ctx, FrameLayout(ctx))
        assertEquals(View.GONE, none.findViewById<View>(R.id.card_switch).visibility); assertEquals(View.VISIBLE, none.findViewById<View>(R.id.card_play).visibility)
    }

    @Test fun presses() {
        for (p in Press.entries) {
            val i = shadowOf(press(ctx, p)).savedIntent
            assertEquals(p, pressed(i))
        }
        assertEquals(null, pressed(android.content.Intent("something.else")))
    }

    @Test fun note() {
        val n = song("ocean").first
        Now.keep(ctx, n); val k = Now.kept(ctx)!!
        assertEquals(n.name, k.name); assertEquals(false, k.playing); assertEquals(n.accent, k.accent)
        assertEquals(0.331f, n.copy(playing = false).part(), 0.001f)
    }
}
