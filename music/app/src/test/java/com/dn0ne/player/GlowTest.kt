package com.dn0ne.player

import com.dn0ne.player.ui.glow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GlowTest {
    private val red = IntArray(32 * 32) { if (it % 32 < 16) 0xFFE03020.toInt() else 0xFF101010.toInt() }
    private fun light(p: Int) = (p shr 16 and 255) + (p shr 8 and 255) + (p and 255)

    @Test fun beginsUnseenEndsBlack() {
        val g = glow(red, 412f, 412f, 915f, 200, 334)
        assertTrue("see-through where it begins", g[100] ushr 24 < 3)
        assertEquals("solid where the cover ends", 255, g[334 * 190 / 688 * 200 + 100] ushr 24)
        assertTrue("dark at the bottom", (333 * 200 until 334 * 200).all { light(g[it]) <= 3 })
        assertTrue("the cover's colour", g[120 * 200 + 20].let { (it shr 16 and 255) > 2 * (it shr 8 and 255) })
    }

    /** No streaks and no steps: neighbours are never more than a shade apart. */
    @Test fun smooth() {
        val g = glow(red, 375f, 375f, 667f, 375, 461)
        for (y in 0 until 461) for (x in 1 until 375) {
            val a = g[y * 375 + x - 1]; val b = g[y * 375 + x]
            for (s in listOf(0, 8, 16)) assertTrue("$x $y", kotlin.math.abs((a shr s and 255) - (b shr s and 255)) <= 3)
        }
    }
}
