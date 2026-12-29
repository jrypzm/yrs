package com.dn0ne.player

import android.app.Application
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.Full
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

/** The phone on its side: the words clear of the camera, the picture under it, and landscape mode from its row in the three dots to the swipe out of it. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w891dp-h412dp-land-xxhdpi", application = Application::class)
class SideTest : Screens() {
    @Test fun side() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val long = tracks().let { l -> l.mapIndexed { i, t -> if (i == 1) t.copy(title = "Everything In Its Right Place And All The Rooms Between", artist = "The Very Long Name Orchestra") else t } }
        val (vm, _) = model(long)
        val asked = mutableListOf<Full>()
        val out = object : Outside by outside { override fun full(mode: Full) { asked += mode } }
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), out) { emptyMap() } }
        // a camera in the left edge, 40 dp deep
        rule.runOnUiThread {
            val cut = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.displayCutout(), Insets.of(120, 0, 0, 0))
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, 72, 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, 60))
                .build()
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById(android.R.id.content), cut)
        }
        settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(long.first(), Playlist(null, long))) }
        settle(1500); shot("S1-songs")
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1500); shot("S2-player")
        rule.onAllNodesWithTag("side").assertCountEquals(1)
        rule.onNodeWithContentDescription("Close player").performClick(); settle(1500)
        rule.onAllNodesWithTag("side").assertCountEquals(0)

        rule.onNodeWithContentDescription("More").performClick(); settle(900); shot("S3-menu")
        rule.onNodeWithText("Landscape mode").performClick(); settle(1200); shot("S4-side")
        assertEquals(listOf(Full.Landscape), asked)
        settle(4000); shot("S5-side-later")
        rule.onAllNodesWithContentDescription("Loved. Remove from Loved").onLast().performClick(); settle(600)
        rule.runOnUiThread { assertTrue(vm.playlists.value.first { it.name == LOVED }.trackList.none { it.uri == long.first().uri }) }
        // sideways: the next song
        val before = vm.playbackState.value.currentTrack
        rule.onNodeWithTag("side").performTouchInput { down(Offset(width * .7f, height * .3f)); repeat(10) { moveBy(Offset(-40f, 0f)) }; up() }
        settle(1500); shot("S6-side-next")
        assertTrue(before != vm.playbackState.value.currentTrack)
        // down: out, and the phone is given back
        rule.onNodeWithTag("side").performTouchInput { down(Offset(width * .7f, height * .2f)); repeat(14) { moveBy(Offset(0f, 60f)) }; up() }
        settle(1200); rule.onAllNodesWithTag("side").assertCountEquals(0)
        assertEquals(listOf(Full.Landscape, Full.Off), asked)
        // from the player's own three dots; back leaves, and the player is still open
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1500)
        rule.onNodeWithContentDescription("Song details").performClick(); settle(1000)
        rule.onNodeWithText("Landscape mode").performClick(); settle(1200)
        assertEquals(Full.Landscape, asked.last())
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; settle(900)
        assertEquals(Full.Off, asked.last())
        rule.onNodeWithContentDescription("Close player").assertExists()
    }
}
