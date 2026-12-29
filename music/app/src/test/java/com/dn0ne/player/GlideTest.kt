package com.dn0ne.player

import android.app.Application
import android.graphics.BitmapFactory
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.glide
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The song's name in the player: sized by its length, and gliding past when it is too long. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h892dp-xxhdpi", application = Application::class)
class GlideTest : Screens() {
    private val long = "Maybe for you there’s a tomorrow (magic by medicine)"
    private fun start(vararg names: String): PlayerViewModel {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val some = tracks(); val all = names.mapIndexed { i, n -> some[i].copy(title = n) }
        val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), outside) { emptyMap() } }
        settle(2200)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(600)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.runOnUiThread { vm.player!!.pause() }; settle(4000)
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1200)
        return vm
    }
    /** The line the name stands in, as pixels. */
    private fun line(file: String): List<Int> {
        val b = BitmapFactory.decodeFile("build/screens/$file.png")
        return (0 until b.width / 2 step 2).flatMap { x -> (b.height * 64 / 100 until b.height * 72 / 100 step 2).map { y -> b.getPixel(x, y) } }
    }

    @Test fun way() {
        val e = glide(10f)
        assertEquals(0f, e.transform(0f), 1e-4f); assertEquals(1f, e.transform(1f), 1e-4f); assertEquals(.5f, e.transform(.5f), 1e-4f)
        var last = 0f; for (i in 1..1000) { val v = e.transform(i / 1000f); assertTrue(v >= last && v - last < .0012f); last = v }
    }

    @Test fun long() {
        start(long)
        shot("G0-rest", 0); val rest = line("G0-rest")
        settle(1700); shot("G1-off", 0)
        settle(3500); shot("G2-along", 0); assertFalse("it moves", rest == line("G2-along"))
        settle(9000); shot("G3-end", 0)
        settle(4000); shot("G4-round", 0)
        settle(3500); shot("G5-home", 0)
        // paused, the whole name goes by once and then stands still
        settle(8000); shot("G6-still", 0); assertEquals("at rest where it began", rest, line("G6-still")); assertEquals(line("G5-home"), line("G6-still"))
        rule.onAllNodesWithText(long).assertCountEquals(3) // the list, the strip, and once in the player
    }

    @Test fun sizes() {
        val vm = start("Rivet Gun", "Motion Picture Soundtrack", "Let Go (feat. Veronika Redd)", "Déjà Vu", "Jjjj", long)
        for (i in 0..5) {
            shot("G7-$i", 0); val a = line("G7-$i")
            settle(5000); shot("G7-$i-later", 0); if (i < 2) {
                // the glow behind it may still be coming up; a letter that moved would change far more
                val most = a.zip(line("G7-$i-later")).maxOf { (p, q) -> maxOf(abs((p shr 16 and 255) - (q shr 16 and 255)), abs((p and 255) - (q and 255))) }
                assertTrue("a name that fits stands still: $most", most < 12)
            }
            rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnSeekToNextClick) }; settle(1200)
        }
    }

    @Test fun right() { start("مقدمة ابن خلدون في التاريخ والعمران البشري الجزء الأول"); shot("G8-right", 0); settle(6000); shot("G8-right-along", 0) }
    @Config(qualifiers = "w360dp-h640dp-xhdpi", fontScale = 1.5f) @Test fun large() { start(long); shot("G9-large", 0); settle(6000); shot("G9-large-along", 0) }
    @Config(qualifiers = "w892dp-h412dp-land-xhdpi") @Test fun side() { start(long); shot("G9-side", 0); settle(6000); shot("G9-side-along", 0) }
}
