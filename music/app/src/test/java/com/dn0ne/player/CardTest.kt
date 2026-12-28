package com.dn0ne.player

import android.app.Application
import android.app.Notification
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.BitmapFactory
import android.view.View
import android.view.View.MeasureSpec
import android.widget.FrameLayout
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.out.Notice
import com.dn0ne.player.out.Now
import com.dn0ne.player.out.Press
import com.dn0ne.player.out.Widgets
import com.dn0ne.player.out.press
import com.dn0ne.player.out.pressed
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.Painter
import com.dn0ne.player.ui.Plan
import com.dn0ne.player.ui.pick
import com.dn0ne.player.ui.shine
import com.dn0ne.player.ui.square
import androidx.compose.ui.graphics.toArgb
import java.io.File
import kotlin.math.abs
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The widgets and the notification, drawn as the phone draws them: the notification inside Android's own frame. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class CardTest {
    private val ctx = RuntimeEnvironment.getApplication()
    private val dp = ctx.resources.displayMetrics.density
    private val painter = Painter(ctx)
    private fun art(n: String): Bitmap = BitmapFactory.decodeStream(javaClass.getResourceAsStream("/covers/$n.jpg"))
    private fun song(n: String, name: String = "Lantern Hours", playing: Boolean = true, mode: PlaybackMode = PlaybackMode.Repeat, cover: Bitmap? = art(n)): Pair<Now, Face> {
        val a = cover?.let { pick(square(it, 64)).toArgb() } ?: 0xFFF2A27A.toInt()
        return Now("content://media/external/audio/media/1", name, "Mara Vell", "", 1, 187_000, a, playing, playing, mode, 62_000) to Face(name, "Mara Vell", cover)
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
        draw(Widgets.views(ctx, painter, s?.first, s?.second, Plan(w, h)).apply(ctx, FrameLayout(ctx)), w, h, file)

    private fun weight(v: android.widget.RemoteViews) = (android.widget.RemoteViews::class.java.getMethod("estimateMemoryUsage").invoke(v) as Number).toInt().also { println("weight $it") }

    @Test fun widgets() {
        widget("W1-big", 364f, 476f, song("sunset")); widget("W2-wide", 364f, 164f, song("sunset"))
        widget("W3-big-paused", 340f, 420f, song("ocean", "Everything In Its Right Place And All The Rooms", false, PlaybackMode.Off))
        widget("W4-wide-long", 340f, 180f, song("bloom", "Everything In Its Right Place", false, PlaybackMode.RepeatOne))
        widget("W5-low", 364f, 84f, song("sunset")); widget("W6-none", 364f, 164f, null); widget("W7-no-cover", 364f, 476f, song("", cover = null))
    }

    @Test fun notification() {
        for ((n, s) in listOf("N1-playing" to song("sunset"), "N2-paused" to song("ocean", "Everything In Its Right Place", false, PlaybackMode.Off))) {
            val card = Notice.card(ctx, s.first, Notice.parts(ctx, painter, s.first, s.second))
            // Android gives a picture up when the card weighs more than five megabytes
            assertTrue(weight(card.bigContentView) < 2_000_000 && weight(card.contentView) < 2_000_000)
            card.flags = card.flags or Notification.FLAG_FOREGROUND_SERVICE
            val b = Notification.Builder.recoverBuilder(ctx, card)
            draw(b.createBigContentView().apply(ctx, FrameLayout(ctx)), 380f, null, n)
            draw(b.createContentView().apply(ctx, FrameLayout(ctx)), 380f, null, "$n-low")
            assertNotEquals(Notification.MediaStyle::class.java.name, card.extras.getString(Notification.EXTRA_TEMPLATE))
        }
    }

    @Test fun shell() { draw(android.widget.ImageView(ctx).apply { setBackgroundColor(-0x1000000); setImageResource(R.drawable.ic_shell) }, 96f, 96f, "N0-shell") }

    @Test fun glow() {
        val s = 160; val cover = IntArray(s * s) { 0xFFE03020.toInt() }
        val w = 600; val h = 300; val g = shine(cover, s, w, h, 30, 60, 180, 1f)
        fun at(x: Int, y: Int, k: Int) = g[y * w + x] shr k and 255
        assertTrue("its colour beside it", at(215, 150, 16) > 40 && at(215, 150, 16) > 2 * at(215, 150, 8))
        assertTrue("black far away", (0 until h).all { g[it * w + w - 1] and 0xFFFFFF == 0 })
        for (y in 0 until h) for (x in 1 until w) for (k in listOf(0, 8, 16)) assertTrue("$x $y", abs(at(x, y, k) - at(x - 1, y, k)) <= 6)
    }

    @Test fun presses() {
        for (p in Press.entries) {
            val i = shadowOf(press(ctx, p)).savedIntent
            assertEquals(p, pressed(i))
            assertEquals(p == Press.Love || p == Press.Repeat, shadowOf(press(ctx, p)).isBroadcast)
        }
        assertEquals(null, pressed(android.content.Intent("something.else")))
    }

    @Test fun note() {
        val n = song("ocean").first
        Now.keep(ctx, n); val k = Now.kept(ctx)!!
        assertEquals(n.name, k.name); assertEquals(false, k.playing); assertEquals(n.mode, k.mode); assertEquals(n.accent, k.accent)
        assertEquals(331, n.copy(playing = false).thousandths())
    }
}
