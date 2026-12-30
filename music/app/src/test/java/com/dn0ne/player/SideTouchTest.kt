package com.dn0ne.player

import android.app.Application
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Pins
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The phone on its side: a real finger on the button, the line and the heart has to reach them, also after the small things have left. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w892dp-h412dp-land-xhdpi", application = Application::class)
class SideTouchTest : Screens() {
    @Test fun pressed() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks(); val (vm, fakes) = model(all)
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), outside) { emptyMap() } }
        settle(2200)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(600)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1500)
        fun wants() = vm.player!!.playWhenReady
        fun tap(name: String, x: Float = .5f) { rule.onNode(hasContentDescription(name, substring = true) and hasAnyAncestor(hasTestTag("side"))).performTouchInput { click(Offset(width * x, height / 2f)) }; settle(500) }
        rule.runOnUiThread { vm.player!!.pause() }; settle(600)
        assertEquals(false, wants()); tap("Play"); assertEquals("play plays", true, wants())
        // these songs have no sound, so the button goes on offering to play; after a while it still has to answer
        rule.runOnUiThread { vm.player!!.pause() }; settle(5000)
        tap("Play"); assertEquals("and after a while", true, wants())
        val was = vm.player!!.currentPosition
        tap("Timeline", .8f); assertTrue("the line jumps: $was to ${vm.player!!.currentPosition}", vm.player!!.currentPosition > was + 10_000)
        tap("Close player"); settle(1500)
        shot("Z1-side-closed")
    }
}
