package com.dn0ne.player

import android.app.Application
import androidx.compose.runtime.CompositionLocalProvider
import androidx.media3.common.C
import com.dn0ne.player.ui.Light
import com.dn0ne.player.ui.LocalPulse
import com.dn0ne.player.ui.Pulse
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sin
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The living light: it hears the bass at the right moment, never jerks, and leaves the cover alone. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h892dp-xhdpi", application = Application::class)
class PulseTest : Screens() {
    /** Four seconds: a bass note every second for a third of it, and high notes all the time. */
    private fun song(rate: Int, bytes: Int): ByteBuffer {
        val b = ByteBuffer.allocateDirect(rate * 4 * 2 * bytes).order(ByteOrder.nativeOrder())
        for (i in 0 until rate * 4) {
            val t = i / rate.toDouble(); val on = (t % 1.0) < 0.33
            val v = 0.25 * sin(2 * PI * 3000 * t) + if (on) 0.5 * sin(2 * PI * 60 * t) else 0.0
            repeat(2) { when (bytes) { 2 -> b.putShort((v * 32000).toInt().toShort()); 3 -> { val n = (v * 8_000_000).toInt(); b.put(n.toByte()); b.put((n shr 8).toByte()); b.put((n shr 16).toByte()) }; else -> b.putFloat(v.toFloat()) } }
        }
        b.flip(); return b
    }

    @Test fun hears() {
        for ((rate, bytes, kind) in listOf(Triple(44100, 2, C.ENCODING_PCM_16BIT), Triple(96000, 3, C.ENCODING_PCM_24BIT), Triple(192000, 4, C.ENCODING_PCM_FLOAT))) {
            Ear.format(rate, 2, kind)
            val all = song(rate, bytes); val piece = rate / 50 * 2 * bytes; var us = 5_000_000L
            // in pieces, as a player hands them over, half a second before they are heard
            for (k in 0 until all.limit() / piece) { val b = all.duplicate().order(ByteOrder.nativeOrder()); b.position(k * piece).limit((k + 1) * piece); Ear.hear(b, us); us += 20_000 }
            fun at(sec: Double): Float { Ear.at(5_000_000L + (sec * 1e6).toLong(), 0L); return Ear.level(0L) }
            for (s in 1..3) { assertTrue("$rate bass at $s", at(s + 0.18) > 0.7f); assertTrue("$rate quiet at $s: ${at(s + 0.7)}", at(s + 0.7) in 0f..0.12f) }
            // between two reports of the player the clock runs on by itself
            Ear.at(5_000_000L + 1_950_000L, 1_000L); assertTrue(Ear.level(1_000L + 230_000_000L) > 0.7f)
            Ear.clear(); assertTrue(at(1.2) < 0f)
        }
    }

    @Test fun neverJerks() {
        val p = Pulse(); var now = 1L; var was = 0f; var speed = 0f; var seen = 0f
        fun run(sec: Float, playing: Boolean, level: (Float) -> Float) {
            for (i in 0 until (sec * 60).toInt()) {
                // now and then the phone is late; the light must not leap
                now += if (i % 97 == 50) 200_000_000L else 16_666_667L
                p.step(now, playing, playing, level(i / 60f))
                val v = p.bass - was
                assertTrue("a leap of $v", abs(v) < 0.1f); assertTrue("a jerk of ${v - speed}", abs(v - speed) < 0.05f)
                speed = v; was = p.bass; seen = maxOf(seen, p.bass)
            }
        }
        run(6f, true) { t -> if (t % 0.7f < 0.2f) 1f else 0.05f }
        assertTrue("it does move: $seen", seen > 0.5f); assertTrue(p.live > 0.99f)
        run(5f, false) { 0f }
        assertEquals(0f, p.live, 0.003f); assertFalse(p.step(now + 16_666_667L, false, false, 0f)); assertEquals(0f, p.live, 0f)
        // never heard: it breathes by itself
        seen = 0f; run(8f, true) { -1f }; assertTrue(seen in 0.3f..0.55f)
    }

    private fun light(name: String, side: Boolean) {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val p = Pulse(); val t = tracks()
        val w = rule.activity.resources.displayMetrics.widthPixels; val h = rule.activity.resources.displayMetrics.heightPixels
        rule.setContent { CompositionLocalProvider(LocalPulse provides p) { Light(t.first(), w, h, true, even = true, side = side) } }
        repeat(6) { Thread.sleep(700); settle(500) }
        shot("$name-0", 0)
        var now = 1L
        fun go(sec: Float, level: Float) { rule.runOnUiThread { repeat((sec * 60).toInt()) { now += 16_666_667L; p.step(now, true, true, level) } }; settle(100) }
        go(4f, 0f); shot("$name-1", 0); go(0.6f, 1f); shot("$name-2", 0); go(5f, 0.6f); shot("$name-3", 0)
        val a = android.graphics.BitmapFactory.decodeFile("build/screens/$name-0.png"); val b = android.graphics.BitmapFactory.decodeFile("build/screens/$name-2.png")
        fun sum(m: android.graphics.Bitmap, x: Int, y: Int) = m.getPixel(x, y).let { (it shr 16 and 255) + (it shr 8 and 255) + (it and 255) }
        // the cover: to the last dot the same. the glow: another light
        val cover = if (side) (h * 0.7f).toInt() else (w * 0.7f).toInt()
        for (i in 0 until cover step 7) for (j in 0 until minOf(w, h) step 7) { val x = i; val y = j; if (side) assertEquals(a.getPixel(x, y), b.getPixel(x, y)) else assertEquals(a.getPixel(y, x), b.getPixel(y, x)) }
        var moved = 0; val far = if (side) (h * 1.45f).toInt() else (w * 1.45f).toInt()
        for (j in 0 until minOf(w, h) step 5) moved += abs(if (side) sum(b, far, j) - sum(a, far, j) else sum(b, j, far) - sum(a, j, far))
        assertTrue("the glow moves: $moved", moved > minOf(w, h) / 5 * 6)
    }
    // the test machine has no graphics chip, so it draws the light of an older Android; the living one is filmed on a real one
    @Config(sdk = [31]) @Test fun upright() = light("L-up", false)
    @Config(sdk = [31], qualifiers = "w892dp-h412dp-land-xhdpi") @Test fun lying() = light("L-side", true)
}
