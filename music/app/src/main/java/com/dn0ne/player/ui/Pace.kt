// Pearl. How fast the screen should run: flat out only while something big is moving.
package com.dn0ne.player.ui

import android.os.SystemClock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

enum class Pace {
    /** Nothing is moving: no wish at all, so the screen may slow down as far as it can. */
    Rest,
    /** Settings, menus and small things: 60 a second. */
    Steady,
    /** Scrolling, and the player growing out of the strip: the fastest the screen has. */
    Fast,
}

class Pacer(private val scope: CoroutineScope, private val now: () -> Long = SystemClock::uptimeMillis, private val set: (Pace) -> Unit) {
    private var fastUntil = 0L
    private var steadyUntil = 0L
    private var last = Pace.Rest
    private var job: Job? = null

    val pace: Pace
        get() = now().let { t -> if (t < fastUntil) Pace.Fast else if (t < steadyUntil) Pace.Steady else Pace.Rest }

    fun fast() { fastUntil = now() + LINGER; follow() }
    fun steady() { steadyUntil = now() + LINGER; follow() }

    /** Changing speed is itself a small interruption, so it happens once going up and once coming to rest. */
    private fun follow() {
        apply()
        if (job?.isActive == true) return
        job = scope.launch {
            while (pace != Pace.Rest) {
                delay(((if (pace == Pace.Fast) fastUntil else steadyUntil) - now()).coerceAtLeast(1L))
                apply()
            }
        }
    }

    private fun apply() {
        val p = pace
        if (p != last) { last = p; set(p) }
    }

    companion object { const val LINGER = 800L }
}
