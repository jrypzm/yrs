package app.opalin.player

import android.content.Context
import android.media.AudioManager
import android.view.View
import android.view.ViewGroup
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.lifecycle.Lifecycle
import androidx.media3.common.Player
import androidx.media3.common.Timeline
import app.opalin.MainActivity
import app.opalin.ServiceRule
import app.opalin.TestMedia
import app.opalin.container
import app.opalin.core.model.VideoItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** What a person notices about the main player on a phone, played from local files (no network). */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class PlayerBehaviourTest {
    @get:Rule(order = 0) val rule = createAndroidComposeRule<MainActivity>()
    @get:Rule(order = 1) val service = ServiceRule()

    private val c get() = rule.activity.container
    private val exo get() = c.player.exo

    private fun play(id: String) {
        TestMedia.download(rule.activity, id)
        rule.runOnUiThread { c.playerState.open(VideoItem(id, "Local $id")) }
        rule.waitUntil(5_000) { exo.currentMediaItem?.mediaId == id && exo.playWhenReady && exo.playbackState != Player.STATE_IDLE }
    }

    private fun keepsScreenOn(v: View): Boolean =
        v.keepScreenOn || (v is ViewGroup && (0 until v.childCount).any { keepsScreenOn(v.getChildAt(it)) })

    @Test fun switchingVideosNeverEmptiesThePlaylist() {
        play("AAAAAAAAAAA")
        var emptied = 0
        rule.runOnUiThread {
            exo.addListener(object : Player.Listener {
                override fun onTimelineChanged(timeline: Timeline, reason: Int) { if (timeline.isEmpty) emptied++ }
            })
        }
        play("BBBBBBBBBBB")
        assertEquals("an empty playlist removes the notification and loses the foreground service", 0, emptied)
    }

    @Test fun playingKeepsTheScreenOn() {
        // Robolectric plays audio instantly; loop so the clip is still playing when we look.
        rule.runOnUiThread { c.player.changeLoop(true) }
        play("AAAAAAAAAAA")
        rule.waitForIdle()
        assertTrue("state=${exo.playbackState} pwr=${exo.playWhenReady} awake=${c.player.keepAwake} err=${exo.playerError?.errorCodeName} expanded=${c.playerState.expanded}", keepsScreenOn(rule.activity.window.decorView))
        rule.runOnUiThread { exo.pause() }
        rule.waitForIdle()
        assertFalse(keepsScreenOn(rule.activity.window.decorView))
    }

    @Test fun timerSleepsWhileNothingPlays() {
        play("AAAAAAAAAAA")
        rule.waitUntil(5_000) { c.player.tickerActive }
        rule.runOnUiThread { exo.pause() }
        rule.waitUntil(5_000) { !c.player.tickerActive }
    }

    @Test fun logsHowLongPlaybackTookToStart() {
        play("AAAAAAAAAAA")
        rule.waitUntil(5_000) { "ready in" in c.log.dump() }
    }

    @Test fun draggingTheSeekBarScrubsSmoothly() {
        play("AAAAAAAAAAA")
        rule.runOnUiThread { c.player.scrubTo(5_000) }
        assertTrue("scrubbing mode shows frames while dragging", exo.isScrubbingModeEnabled)
        rule.runOnUiThread { c.player.endScrub(6_000) }
        assertFalse(exo.isScrubbingModeEnabled)
        assertEquals(6_000L, c.player.positionMs)
    }

    @Test fun playbackTakesAudioFocus() {
        play("AAAAAAAAAAA")
        val am = rule.activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        // Media3 asks for focus shortly after play(), so wait for it.
        rule.waitUntil(5_000) { shadowOf(am).lastAudioFocusRequest != null }
        assertNotNull("calls, navigation and other apps must pause Opalin", shadowOf(am).lastAudioFocusRequest)
    }

    @Test fun closingPictureInPictureStopsPlayback() {
        play("AAAAAAAAAAA")
        // Closing the PiP window stops the activity while it is still in PiP, then PiP ends.
        rule.activityRule.scenario.moveToState(Lifecycle.State.CREATED)
        rule.activityRule.scenario.onActivity { it.onPictureInPictureModeChanged(false, it.resources.configuration) }
        assertFalse(exo.playWhenReady)
    }

    @Test fun expiredSignInShowsBanner() {
        rule.runOnUiThread { c.auth.onSignedOut?.invoke() }
        rule.waitForIdle()
        rule.onNodeWithText("Your YouTube sign-in ended", substring = true).assertExists()
        assertFalse(c.signedIn.value)
    }
}
