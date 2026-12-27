// Pearl. The glow under a cover in Focus mode: the lower part of the cover, far out of focus, sinking into black.
// Worked out once for a song and kept as one picture, so showing it costs nothing. The iPhone app does the same sums.
package com.dn0ne.player.ui

import kotlin.math.exp

internal const val GLOW_FROM = 32
/** Where on the cover the glow begins to take over; at its lower edge nothing of the cover is left. */
internal const val GLOW_TOP = 0.55f

private const val N = 24
private fun ease(t: Float): Float { val k = t.coerceIn(0f, 1f); return k * k * (3f - 2f * k) }

/**
 * [cover] is the picture shrunk to 32 by 32. [w], [high] and [h] are the widths and heights of the screen's parts, in any
 * one measure: the cover is [w] by [high], the screen ends at [h]. The answer covers what lies below [GLOW_TOP] of the cover.
 */
internal fun glow(cover: IntArray, w: Float, high: Float, h: Float, outW: Int, outH: Int): IntArray {
    val top = high * GLOW_TOP; val tall = h - top
    // the cover upside down from its lower edge, a little wider than the screen
    var a = Array(3) { FloatArray(N * N) }
    for (j in 0 until N) {
        val v = (1f - (j / (N - 1f) * tall) / (h - high * 0.45f) / 2.3f) * (GLOW_FROM - 1)
        for (i in 0 until N) {
            val c = cover[(v + 0.5f).toInt().coerceIn(0, GLOW_FROM - 1) * GLOW_FROM + (i / (N - 1f) * (GLOW_FROM - 1) + 0.5f).toInt()]
            val o = j * N + i
            a[0][o] = (c shr 16 and 255).toFloat(); a[1][o] = (c shr 8 and 255).toFloat(); a[2][o] = (c and 255).toFloat()
        }
    }
    fun blur(from: Array<FloatArray>, sigma: Float, across: Boolean): Array<FloatArray> {
        val r = N - 1; val k = FloatArray(r + 1) { exp(-it * it / (2f * sigma * sigma)) }
        return Array(3) { ch -> FloatArray(N * N) { o ->
            val x = o % N; val y = o / N; var sum = 0f; var all = 0f
            for (s in -r..r) {
                val p = if (across) y * N + (x + s).coerceIn(0, N - 1) else (y + s).coerceIn(0, N - 1) * N + x
                val m = k[if (s < 0) -s else s]; sum += from[ch][p] * m; all += m
            }
            sum / all
        } }
    }
    a = blur(blur(a, 0.2f * w / (1.4f * w / (N - 1)), true), 0.2f * w / (tall / (N - 1)), false)
    for (o in 0 until N * N) {
        val grey = 0.213f * a[0][o] + 0.715f * a[1][o] + 0.072f * a[2][o]
        for (ch in 0..2) a[ch][o] = ((grey + (a[ch][o] - grey) * 1.2f) * 0.85f).coerceIn(0f, 255f)
    }

    val out = IntArray(outW * outH)
    var seed = 20261
    val rgb = IntArray(3)
    for (y in 0 until outH) {
        val at = (y + 0.5f) / outH; val here = top + at * tall
        val dark = 1f - ease((here - high * 0.75f) / (h * 0.99f - high * 0.75f))
        val alpha = (ease((here - top) / (high - top)) * 255f + 0.5f).toInt()
        val gy = at * (N - 1); val y0 = gy.toInt().coerceAtMost(N - 2); val fy = gy - y0
        for (x in 0 until outW) {
            val gx = ((x + 0.5f) / outW + 0.2f) / 1.4f * (N - 1); val x0 = gx.toInt().coerceAtMost(N - 2); val fx = gx - x0
            val o = y0 * N + x0
            for (ch in 0..2) {
                val c = a[ch]
                val v = (c[o] * (1 - fx) + c[o + 1] * fx) * (1 - fy) + (c[o + N] * (1 - fx) + c[o + N + 1] * fx) * fy
                // a grain finer than one step of brightness: without it the dark end would show as stripes
                seed = seed * 1103515245 + 12345
                rgb[ch] = if (dark <= 0f) 0 else (v * dark + (seed ushr 16 and 1023) / 1024f).toInt().coerceAtMost(255)
            }
            out[y * outW + x] = (alpha shl 24) or (rgb[0] shl 16) or (rgb[1] shl 8) or rgb[2]
        }
    }
    return out
}
