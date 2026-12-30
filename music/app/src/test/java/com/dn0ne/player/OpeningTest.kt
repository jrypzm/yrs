package com.dn0ne.player

import android.app.Application
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Opener
import com.dn0ne.player.ui.Opening
import com.dn0ne.player.ui.Pins
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The lily: when it shows, how it looks on the way, and that it always gets out of the way. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w384dp-h832dp-600dpi", application = Application::class)
class OpeningTest : Screens() {
    @Test fun lily() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val (vm, _) = model(tracks())
        val pins = Pins(rule.activity.applicationContext)
        val opener = Opener()
        rule.setContent { Box { MusicApp(vm, pins, outside) { emptyMap() }; Opening(opener) } }
        settle(2600)
        rule.onAllNodesWithTag("opening").assertCountEquals(0)

        rule.runOnUiThread { opener.started(); opener.uncover() }
        shot("L1", 50); shot("L2", 150); shot("L3", 850); shot("L4", 350)
        settle(600); rule.onAllNodesWithTag("opening").assertCountEquals(0)

        rule.runOnUiThread { opener.hidden(turning = false, screenOn = true); opener.shown(); opener.returned() }
        shot("L5", 100); shot("L6", 200); shot("L7", 750); shot("L8", 100); shot("L9", 100)
        settle(900); rule.onAllNodesWithTag("opening").assertCountEquals(0)

        // a touch sends it off early
        rule.runOnUiThread { opener.hidden(turning = false, screenOn = true); opener.shown() }
        settle(200); rule.onNodeWithTag("opening").performTouchInput { down(center); up() }
        settle(350); rule.onAllNodesWithTag("opening").assertCountEquals(0)
    }

    @Test fun whenItShows() {
        val o = Opener()
        fun trip(turning: Boolean = false, screenOn: Boolean = true) { o.hidden(turning, screenOn); o.shown(); o.returned() }
        o.shown(); o.returned(); assertEquals(0, o.times)
        o.started(); o.shown(); o.returned(); assertEquals(1, o.times)
        trip(); assertEquals(2, o.times)
        trip(screenOn = false); assertEquals("only the screen was off", 2, o.times)
        o.sentAway(); trip(); assertEquals("back from the folder picker", 2, o.times)
        trip(); assertEquals(3, o.times)
    }
}
