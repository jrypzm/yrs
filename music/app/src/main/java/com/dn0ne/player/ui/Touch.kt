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

/**
 * What the hand is told, and only where something really happens: music starts or stops, a heart is given, time moves, a
 * song is pulled. Symbols, menus and pages stay silent, or none of it would mean anything. All of it is touch feedback, so
 * the phone's own vibration settings decide if it is felt.
 */
class Haptics(private val view: View) {
    /** A song from a list begins: one firm knock. */
    fun start() = play(Beat(Feel.Click, 0.85f))
    /** The player opens: something heavy slides into place. */
    fun open() = play(Beat(Feel.Soft, 0.9f))
    /** A switch goes on with a snap, and off with less. */
    fun switch(on: Boolean) = if (on) play(Beat(Feel.Tick, 0.7f), Beat(Feel.Click, 0.9f, 50)) else play(Beat(Feel.Tick, 0.8f))
    /** A song in the list moves one place. */
    fun tick() = play(Beat(Feel.Tick, 0.8f))
    /** Something was picked up, or a menu opened under a long press. */
    fun hold() = play(Beat(Feel.Soft, 1f), Beat(Feel.Click, 0.8f, 40))
    /** It is put down again. */
    fun drop() = play(Beat(Feel.Click, 0.7f))
    /** Something is gone for good. */
    fun gone() = play(Beat(Feel.Click, 1f), Beat(Feel.Tick, 0.6f, 60))

    /** The big button goes down under the finger... */
    fun down() = play(Beat(Feel.Click, 1f))
    /** ...and comes back up: bright when the music starts, soft when it stops. */
    fun up(plays: Boolean) = play(if (plays) Beat(Feel.Click, 0.7f) else Beat(Feel.Soft, 0.9f))

    /** A heart beats twice. Taken back, it only lets go. */
    fun love(on: Boolean) = if (on) play(Beat(Feel.Click, 0.75f), Beat(Feel.Click, 1f, 130)) else play(Beat(Feel.Soft, 0.9f))

    /** Two seconds forward climbs, two seconds back falls. */
    fun jump(way: Int) = if (way > 0) play(Beat(Feel.Tick, 0.6f), Beat(Feel.Click, 1f, 55)) else play(Beat(Feel.Click, 1f), Beat(Feel.Tick, 0.6f, 55))

    /** Dragged far enough to skip: let go now and it is the next song. */
    fun caught(yes: Boolean) = play(Beat(Feel.Tick, if (yes) 1f else 0.5f))
    /** Let go: the next song falls into place. */
    fun skip() = play(Beat(Feel.Click, 1f))

    private var at = -1
    private var last = 0L

    /** Let go of the timeline: there it stays. */
    fun release() = play(Beat(Feel.Click, 0.8f))

    /** The finger takes hold of the timeline at [p] (0 to 1). */
    fun grab(p: Float) { at = (p * NOTCHES).roundToInt(); play(Beat(Feel.Soft, 0.9f)) }

    /** Along the timeline there is a fine notch every little way, and a wall at both ends. */
    fun slide(p: Float) {
        val n = (p * NOTCHES).roundToInt()
        if (n == at) return
        val wall = n == 0 || n == NOTCHES
        val now = SystemClock.uptimeMillis()
        // a fast finger would turn the notches into a buzz
        if (!wall && now - last < 32) return
        at = n; last = now
        play(if (wall) Beat(Feel.Click, 1f) else Beat(Feel.Tick, 0.6f))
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
                    }, b.force.coerceIn(0f, 1f), b.gap,
                )
                send(c.compose())
            }
            2 -> if (beats.size == 1 && Build.VERSION.SDK_INT >= 29) beats[0].let { b ->
                // the maker of the phone has tuned these to its motor better than any numbers could
                send(VibrationEffect.createPredefined(when {
                    b.feel == Feel.Click && b.force >= 0.95f -> VibrationEffect.EFFECT_HEAVY_CLICK
                    b.feel == Feel.Tick && b.force < 0.95f -> VibrationEffect.EFFECT_TICK
                    else -> VibrationEffect.EFFECT_CLICK
                }))
            } else {
                val t = LongArray(beats.size * 2); val a = IntArray(beats.size * 2)
                beats.forEachIndexed { i, b ->
                    t[i * 2] = b.gap.toLong()
                    t[i * 2 + 1] = when (b.feel) { Feel.Soft -> 26L; Feel.Tick -> 12L; Feel.Click -> 20L }
                    a[i * 2 + 1] = (70 + 185 * b.force).roundToInt().coerceIn(1, 255)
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

    private companion object { const val NOTCHES = 40 }
}

@Composable
fun rememberHaptics(): Haptics {
    val view = LocalView.current
    return remember(view) { Haptics(view) }
}
