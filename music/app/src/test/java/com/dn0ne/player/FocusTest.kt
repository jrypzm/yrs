package com.dn0ne.player

import android.app.Application
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.Full
import com.dn0ne.player.ui.Ink
import com.dn0ne.player.ui.Light
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pins
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Focus mode, from the player's three dots to the swipe out of it. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class FocusTest : Screens() {
    @Test fun focus() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks().filter { it.artist == "Oceanic" || it.artist == "Juno Park" }.reversed()
            .mapIndexed { i, t -> if (i == 1) t.copy(title = "Everything In Its Right Place And All The Rooms Between") else t }
        val (vm, _) = model(all)
        val asked = mutableListOf<Full>()
        val out = object : Outside by outside { override fun full(mode: Full) { asked += mode } }
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), out) { emptyMap() } }
        settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }
        settle(1500)
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1500)
        rule.onNodeWithContentDescription("Song details").performClick(); settle(1000); shot("F0-dots")
        rule.onNodeWithText("Focus mode").performClick(); settle(5000); shot("F1-paused")
        assertEquals(listOf(Full.Focus), asked)

        // hold: love, and again: not
        fun isLoved(): Boolean { var r = false; rule.runOnUiThread { r = vm.playlists.value.first { it.name == LOVED }.trackList.any { it.uri == all.first().uri } }; return r }
        val was = isLoved()
        rule.onNodeWithTag("focus").performTouchInput { longClick(Offset(width / 2f, height * .2f)) }; settle(700); shot("F2-love")
        assertEquals(!was, isLoved())
        rule.onNodeWithTag("focus").performTouchInput { longClick(Offset(width / 2f, height * .2f)) }; settle(700)
        assertEquals(was, isLoved())

        // sideways: the next song, with a name that needs two lines
        val before = vm.playbackState.value.currentTrack
        rule.onNodeWithTag("focus").performTouchInput { down(Offset(width * .8f, height * .3f)); repeat(10) { moveBy(Offset(-40f, 0f)) }; up() }
        settle(5000); shot("F3-next")
        assertTrue(before != vm.playbackState.value.currentTrack)

        // down: back in the player, and the phone gets its bars again
        rule.onNodeWithTag("focus").performTouchInput { down(Offset(width * .5f, height * .2f)); repeat(12) { moveBy(Offset(0f, 40f)) }; up() }
        settle(1200); rule.onAllNodesWithTag("focus").assertCountEquals(0)
        assertEquals(listOf(Full.Focus, Full.Off), asked)
        rule.onNodeWithContentDescription("Close player").performClick(); settle(1200)

        // from the list's three dots, and out with back
        rule.onNodeWithContentDescription("More").performClick(); settle(900)
        rule.onNodeWithText("Focus mode").performClick(); settle(1200)
        rule.onAllNodesWithTag("focus").assertCountEquals(1)
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; settle(900)
        rule.onAllNodesWithTag("focus").assertCountEquals(0)
    }

    /** Over the lock screen: the time in the dark part, the heart beside the pause, and a swipe up to open the phone. */
    @Test fun locked() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val art = cover("sunset")
        val all = tracks().filter { it.artist == "Mara Vell" }.map { it.copy(coverArtUri = art) }
        val (vm, _) = model(all)
        var shut = true; var opened = 0
        val out = object : Outside by outside { override fun locked() = shut; override fun unlock() { opened++ } }
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), out) { emptyMap() } }
        settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }
        settle(1500)
        rule.onNodeWithContentDescription("More").performClick(); settle(900)
        rule.onNodeWithText("Focus mode").performClick(); settle(6000); shot("K1-locked")
        rule.onNodeWithContentDescription("Remove from Loved").performClick(); settle(600)
        rule.onNodeWithContentDescription("Love").assertExists()
        rule.onNodeWithTag("focus").performTouchInput { down(Offset(width * .5f, height * .7f)); repeat(8) { moveBy(Offset(0f, -90f), 8) }; up() }
        settle(600); assertEquals(1, opened)
        rule.onAllNodesWithTag("focus").assertCountEquals(1)
    }

    /** The glow while playing and paused, on a shorter phone, on the iPhone's shape, and for a song without a cover. */
    @Test fun light() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val t = tracks().first { it.title == "Night Swim" }
        var on by mutableStateOf(true)
        var n by mutableIntStateOf(0)
        rule.setContent {
            Box(Modifier.fillMaxSize().background(Ink.Black)) {
                key(n) { Light(if (n == 2) t.copy(uri = android.net.Uri.parse("content://media/external/audio/media/9999"), coverArtUri = android.net.Uri.EMPTY) else t, 1236, if (n == 1) 2100 else 2745, on) }
            }
        }
        settle(1500); shot("L1-start")
        rule.runOnUiThread { on = false }; settle(1000); shot("L2-paused")
        rule.runOnUiThread { on = true; n = 1 }; settle(1500); shot("L3-short")
        rule.runOnUiThread { n = 2 }; settle(1500); shot("L4-none")
    }
}
