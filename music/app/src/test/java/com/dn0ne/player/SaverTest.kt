package com.dn0ne.player

import android.app.Application
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.Full
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pace
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.Saver
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Pearl's battery saver: a boxed cover on black in every player, no glow made, never faster than sixty, and back again. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class SaverTest : Screens() {
    @After fun off() { Saver.on = false; Ear.deaf = false }

    @Test fun upright() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks(); val (vm, _) = model(all); val paces = mutableListOf<Pace>()
        val out = object : Outside by outside { override fun pace(pace: Pace) { paces += pace } }
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), out) { emptyMap() } }; settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.onNodeWithContentDescription("More").performClick(); settle(900); shot("P1-menu")
        rule.onNodeWithText("Battery saver").performClick(); settle(900)
        assertTrue(Saver.on); assertTrue(vm.settings.batterySaver.value); paces.clear()
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(2500); shot("P2-player")
        assertFalse("never faster than sixty: $paces", Pace.Fast in paces)
        val v = rule.activity.window.decorView
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnSeekToNextClick) }; settle(3000)
        assertEquals("no glow is made", null, com.dn0ne.player.ui.Melted.get(vm.playbackState.value.currentTrack!!, v.width, v.height, true, false))
        rule.onNodeWithContentDescription("Song details").performClick(); settle(1000)
        rule.onNodeWithText("Focus mode").performClick(); settle(1500); shot("P3-focus")
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; settle(900)
        // and back: the living player is there at once
        rule.onNodeWithContentDescription("Song details").performClick(); settle(1000); shot("P4-details")
        rule.onNodeWithText("Battery saver").performClick(); settle(3500); assertFalse(Saver.on); shot("P5-back")
    }
}

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w891dp-h412dp-land-xxhdpi", application = Application::class)
class SaverSideTest : Screens() {
    @After fun off() { Saver.on = false; Ear.deaf = false }

    @Test fun side() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks(); val (vm, _) = model(all)
        vm.settings.updateBatterySaver(true)
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), outside) { emptyMap() } }; settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.onNodeWithContentDescription("Now playing", substring = true).performClick(); settle(1500); shot("P6-side")
        rule.onAllNodesWithTag("side").assertCountEquals(1)
        vm.settings.updateBatterySaver(false)
    }
}
