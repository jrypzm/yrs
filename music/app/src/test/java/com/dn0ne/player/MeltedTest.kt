package com.dn0ne.player

import android.app.Application
import android.graphics.BitmapFactory
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.melt
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The player on phones of several shapes: the cover from edge to edge, melting into black, and everything on it readable. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h892dp-xxhdpi", application = Application::class)
class MeltedTest : Screens() {
    private fun start(all: List<Track>): PlayerViewModel {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), outside) { emptyMap() } }
        settle(2200)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(600)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.runOnUiThread { vm.player!!.pause(); vm.onEvent(PlayerScreenEvent.OnSeekTo(62_000L)) }; settle(3500)
        return vm
    }
    /** From sharp to soft to black there is no line anywhere: going down, no small step of the way changes the light much, and it never turns back up. */
    @Test fun dissolves() {
        val s = 600; val w = 412; val h = 892
        fun cover(at: (Float) -> Int) = IntArray(s * s) { val g = at((it / s) / s.toFloat()); (255 shl 24) or (g shl 16) or (g shl 8) or g }
        val covers = mapOf(
            "white" to cover { 255 }, "grey" to cover { 120 },
            "dark foot" to cover { if (it > .8f) 14 else 170 }, "light foot" to cover { if (it > .8f) 250 else 60 }, "strip" to cover { if (it in .86f..0.94f) 240 else 40 },
        )
        for ((n, c) in covers) {
            val o = melt(c, s, w, w, h, true)
            val rows = FloatArray(h) { y -> var t = 0f; for (x in 0 until w) t += o[y * w + x] and 255; t / w }
            val under = (w until h - 6 step 6).toList()
            val steepest = (w * 95 / 100 until h - 6).maxOf { kotlin.math.abs(rows[it + 6] - rows[it]) }
            val back = under.maxOf { rows[it + 6] - rows[it] }
            println("dissolve $n: steepest $steepest, back up $back")
            assertTrue("$n has a line below: $steepest", steepest < 9f)
            assertTrue("$n gets lighter again: $back", back < 2.5f)
        }
    }

    private fun light(file: String, x: Float, y: Float): Int { val b = BitmapFactory.decodeFile("build/screens/$file.png"); val p = b.getPixel((b.width * x).toInt(), (b.height * y).toInt()); return maxOf(p shr 16 and 255, p shr 8 and 255, p and 255) }

    @Test fun covers() {
        val all = tracks().distinctBy { it.album }
        val vm = start(all)
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick()
        repeat(6) { settle(50); shot("P0-open-$it", 0) }
        settle(5000)
        all.forEachIndexed { i, t ->
            if (i > 0) { rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnSeekToNextClick) }; settle(150); if (i == 2) shot("P1-between", 0); settle(4500) }
            val n = "P-%02d-%s".format(i, t.album!!.lowercase().replace(' ', '-')); shot(n)
            assertTrue("$n is black at the bottom", light(n, .03f, .985f) <= 2 && light(n, .97f, .985f) <= 2)
            assertTrue("$n: words can be read", light(n, .02f, .70f) < 110)
        }
        // pulled aside, no edge shows
        rule.onRoot().performTouchInput { down(Offset(width * .8f, height * .3f)); repeat(8) { moveBy(Offset(-30f, 0f)) } }; settle(200); shot("P2-pulled", 0)
        assertTrue(light("P2-pulled", .995f, .3f) > 3 || light("P2-pulled", .995f, .2f) > 3)
        rule.onRoot().performTouchInput { up() }; settle(1500)
        rule.onRoot().performTouchInput { doubleClick(Offset(width * .8f, height * .3f)) }; settle(200); shot("P3-two-seconds", 0)
    }

    @Config(qualifiers = "w360dp-h640dp-xhdpi") @Test fun small() { start(tracks()); rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(5000); shot("P4-small") }
    @Config(qualifiers = "w800dp-h1180dp-xhdpi") @Test fun tablet() { start(tracks()); rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(5000); shot("P5-tablet") }
    @Config(qualifiers = "w892dp-h412dp-land-xhdpi") @Test fun side() { start(tracks()); rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(5000); shot("P6-side") }
}
