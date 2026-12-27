package com.dn0ne.player

import com.dn0ne.player.ui.melt
import kotlin.math.abs
import org.junit.Assert.assertTrue
import org.junit.Test

class GlowTest {
    private val s = 200
    private val cover = IntArray(s * s) { if (it % s < s / 2) 0xFFE03020.toInt() else 0xFF101010.toInt() }

    private fun check(w: Int, high: Int, h: Int) {
        val g = melt(cover, s, w, high, h)
        fun at(x: Int, y: Int, shift: Int) = g[y * w + x] shr shift and 255
        assertTrue("solid", g.all { it ushr 24 == 255 })
        assertTrue("the cover is untouched at the top", abs(at(w / 4, high / 4, 16) - 0xE0) <= 1 && abs(at(w * 3 / 4, high / 4, 16) - 0x10) <= 1)
        assertTrue("black at the bottom", (0 until w).all { g[(h - 1) * w + it] and 0xFFFFFF == 0 })
        assertTrue("its colour in between", at(w / 5, high + (h - high) / 5, 16) > 2 * at(w / 5, high + (h - high) / 5, 8))
        // below the cover no two neighbours are a visible step apart, so there is nothing to see but the glow
        for (y in high until h) for (x in 1 until w) for (k in listOf(0, 8, 16)) assertTrue("$x $y", abs(at(x, y, k) - at(x - 1, y, k)) <= 3)
    }

    @Test fun phone() = check(1080, 1080, 2340)
    @Test fun wide() = check(900, 620, 1000)
}
