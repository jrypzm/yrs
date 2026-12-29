package com.dn0ne.player

import android.app.Application
import android.os.VibrationAttributes
import android.os.VibrationEffect.Composition
import android.os.Vibrator
import android.view.View
import androidx.activity.ComponentActivity
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.Haptics
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Pins
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowVibrator

/** Every touch has its own beat, and there is one for a phone of any kind. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class TouchTest : Screens() {
    private fun motor(): ShadowVibrator = shadowOf(rule.activity.getSystemService(android.os.VibratorManager::class.java).defaultVibrator)
    private fun fine() = motor().setSupportedPrimitives(listOf(Composition.PRIMITIVE_TICK, Composition.PRIMITIVE_CLICK, Composition.PRIMITIVE_LOW_TICK))
    private fun beats() = motor().primitiveSegmentsInPrimitiveEffects.map { it.toString() }

    @Test fun shapes() {
        fine()
        val h = Haptics(View(rule.activity))
        h.love(true); val two = beats(); println("LOVE $two"); assertEquals(2, two.size)
        h.love(false); assertEquals(1, beats().size)
        h.jump(1); val on = beats(); h.jump(-1); assertTrue(on != beats())
        h.up(true); val start = beats(); h.up(false); assertTrue(start != beats())
        assertEquals(VibrationAttributes.USAGE_TOUCH, motor().vibrationAttributesFromLastVibration.let { (it as VibrationAttributes).usage })
    }

    @Test fun plain() {
        motor().setSupportedPrimitives(emptyList()); motor().setHasAmplitudeControl(true)
        val h = Haptics(View(rule.activity)); h.love(true); assertTrue(motor().isVibrating || motor().pattern != null || motor().milliseconds > 0)
        motor().setHasAmplitudeControl(false); Haptics(View(rule.activity)).love(true)
        motor().setHasVibrator(false); Haptics(View(rule.activity)).love(true)
    }

    @Test fun player() {
        fine()
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks(); val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(rule.activity.applicationContext), outside) { emptyMap() } }
        settle(2500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }; settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }; settle(1500)
        rule.onNodeWithContentDescription("Now playing", substring = true).performTouchInput { click() }; settle(1600)

        // the big button: one beat going down, another coming up
        val button = rule.onAllNodes(androidx.compose.ui.test.hasContentDescription("Play").or(androidx.compose.ui.test.hasContentDescription("Pause")))[1]
        button.performTouchInput { down(center) }; settle(150); val down = beats(); println("DOWN $down"); assertEquals(1, down.size)
        button.performTouchInput { up() }; settle(400); val up = beats(); println("UP $up"); assertTrue(up != down)

        // the first song is loved already: let it go with one beat, love it again with two
        rule.onNodeWithContentDescription("Loved", substring = true).performTouchInput { click() }; settle(500); assertEquals(1, beats().size)
        rule.onNodeWithContentDescription("Love").performTouchInput { click() }; settle(500); println("HEART ${beats()}"); assertEquals(2, beats().size)

        // along the timeline: notches, then the wall
        val line = rule.onNodeWithContentDescription("Timeline")
        line.performTouchInput { down(Offset(width * .4f, center.y)); moveBy(Offset(60f, 0f)) }; settle(100)
        line.performTouchInput { moveBy(Offset(width * .1f, 0f)) }; settle(100); val notch = beats(); println("NOTCH $notch")
        line.performTouchInput { moveBy(Offset(width.toFloat(), 0f)) }; settle(100); println("WALL ${beats()}"); assertTrue(notch != beats())
        line.performTouchInput { up() }; settle(400)
    }
}
