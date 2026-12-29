// Pearl: the feel of the app. Every touch has its own beat, played by the phone's motor.
package com.dn0ne.player.ui

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalView
import kotlin.math.roundToInt

/** One beat: how it feels, how strong (0 to 1), and the silence before it in ms. */
internal class Beat(val feel: Feel, val force: Float, val gap: Int = 0)

/** [Soft] is round and low, [Tick] is light and thin, [Click] is crisp. */
internal enum class Feel { Soft, Tick, Click }

/** What the hand is told. All of it is touch feedback, so the phone's own vibration settings decide if it is felt. */
class Haptics(private val view: View) {
    /** A small step: a song that moves one place. */
    fun tick() = play(Beat(Feel.Tick, 0.45f))
    /** A word, a symbol or a song that was pressed. */
    fun click() = play(Beat(Feel.Click, 0.5f))
    /** Something was picked up, or a menu opened under a long press. */
    fun hold() = play(Beat(Feel.Soft, 0.9f), Beat(Feel.Click, 0.45f, 30))
    /** Something is gone for good. */
    fun confirm() = play(Beat(Feel.Click, 0.8f))

    /** The big button goes down under the finger... */
    fun down() = play(Beat(Feel.Click, 0.75f))
    /** ...and comes back up: bright when the music starts, soft when it stops. */
    fun up(plays: Boolean) = play(if (plays) Beat(Feel.Click, 0.4f) else Beat(Feel.Soft, 0.6f))

    /** A heart beats twice. Taken back, it only lets go. */
    fun love(on: Boolean) = if (on) play(Beat(Feel.Soft, 0.8f), Beat(Feel.Click, 0.85f, 110)) else play(Beat(Feel.Soft, 0.6f))

    /** Two seconds forward climbs, two seconds back falls. */
    fun jump(way: Int) = if (way > 0) play(Beat(Feel.Tick, 0.4f), Beat(Feel.Click, 0.7f, 45)) else play(Beat(Feel.Click, 0.7f), Beat(Feel.Tick, 0.4f, 45))

    /** Dragged far enough to skip: let go now and it is the next song. */
    fun caught(yes: Boolean) = play(Beat(Feel.Tick, if (yes) 0.75f else 0.3f))

    private var at = -1
    private var last = 0L

    /** The finger takes hold of the timeline at [p] (0 to 1). */
    fun grab(p: Float) { at = (p * NOTCHES).roundToInt(); play(Beat(Feel.Soft, 0.6f)) }

    /** Along the timeline there is a fine notch every little way, and a wall at both ends. */
    fun slide(p: Float) {
        val n = (p * NOTCHES).roundToInt()
        if (n == at) return
        val wall = n == 0 || n == NOTCHES
        val now = SystemClock.uptimeMillis()
        // a fast finger would turn the notches into a buzz
        if (!wall && now - last < 28) return
        at = n; last = now
        play(if (wall) Beat(Feel.Click, 0.85f) else Beat(Feel.Tick, 0.32f))
    }

    private val motor: Vibrator? = if (Build.VERSION.SDK_INT >= 31) view.context.getSystemService(VibratorManager::class.java)?.defaultVibrator
    else @Suppress("DEPRECATION") (view.context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)

    /** The best this phone can do: 3 plays shaped beats, 2 plays strengths, 1 has one buzz for everything. */
    private val can: Int = when {
        motor == null || !motor.hasVibrator() -> 0
        Build.VERSION.SDK_INT >= 30 && motor.areAllPrimitivesSupported(VibrationEffect.Composition.PRIMITIVE_TICK, VibrationEffect.Composition.PRIMITIVE_CLICK) -> 3
        motor.hasAmplitudeControl() -> 2
        else -> 1
    }
    private val low = can == 3 && Build.VERSION.SDK_INT >= 31 && motor!!.areAllPrimitivesSupported(VibrationEffect.Composition.PRIMITIVE_LOW_TICK)

    private fun play(vararg beats: Beat) {
        when (can) {
            3 -> if (Build.VERSION.SDK_INT >= 30) {
                val c = VibrationEffect.startComposition()
                for (b in beats) c.addPrimitive(
                    when {
                        b.feel == Feel.Click -> VibrationEffect.Composition.PRIMITIVE_CLICK
                        b.feel == Feel.Soft && low && Build.VERSION.SDK_INT >= 31 -> VibrationEffect.Composition.PRIMITIVE_LOW_TICK
                        else -> VibrationEffect.Composition.PRIMITIVE_TICK
                    }, b.force, b.gap,
                )
                send(c.compose())
            }
            2 -> {
                val t = LongArray(beats.size * 2); val a = IntArray(beats.size * 2)
                beats.forEachIndexed { i, b ->
                    t[i * 2] = b.gap.toLong()
                    t[i * 2 + 1] = when (b.feel) { Feel.Soft -> 18L; Feel.Tick -> 8L; Feel.Click -> 12L }
                    a[i * 2 + 1] = (b.force * (if (b.feel == Feel.Click) 190 else 120)).roundToInt().coerceIn(1, 255)
                }
                send(VibrationEffect.createWaveform(t, a, -1))
            }
            1 -> view.performHapticFeedback(if (beats.any { it.feel == Feel.Click }) HapticFeedbackConstants.VIRTUAL_KEY else HapticFeedbackConstants.CLOCK_TICK)
        }
    }

    private fun send(e: VibrationEffect) {
        if (Build.VERSION.SDK_INT >= 33) motor?.vibrate(e, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        else @Suppress("DEPRECATION") motor?.vibrate(e, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
    }

    private companion object { const val NOTCHES = 48 }
}

@Composable
fun rememberHaptics(): Haptics {
    val view = LocalView.current
    return remember(view) { Haptics(view) }
}
