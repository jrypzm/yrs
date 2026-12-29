// Pearl. The picture behind the player and Focus mode: a cover that goes further and further out of focus on its way down, until only
// a glow of its colours is left, and that sinks into black. Every dot of the screen is worked out for itself, once for
// a song: nothing is stretched, so nothing can look coarse. The iPhone app does the same sums.
package com.dn0ne.player.ui

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.tanh

// how far out of focus each of the soft pictures is, in screen widths. The player goes there in smaller steps and over a longer way
private val SOFT = floatArrayOf(0.010f, 0.026f, 0.065f, 0.19f)
private val FINE = floatArrayOf(0.0035f, 0.008f, 0.018f, 0.040f, 0.088f, 0.19f)

private fun ease(t: Float): Float { val k = t.coerceIn(0f, 1f); return k * k * k * (k * (k * 6f - 15f) + 10f) }
internal fun ease3(t: Float): Float { val k = t.coerceIn(0f, 1f); return k * k * (3f - 2f * k) }
/** Past an edge the picture is seen as in a mirror. */
internal fun mirror(i: Int, n: Int): Int { val p = Math.floorMod(i, 2 * n); return if (p < n) p else 2 * n - 1 - p }

/** Four neighbours and their say, for a place between dots. [soft] rounds everything off, otherwise edges stay crisp. */
private class Taps(val count: Int, val from: Int, soft: Boolean, at: (Int) -> Float) {
    val i = IntArray(count * 4); val k = FloatArray(count * 4)
    init {
        for (o in 0 until count) {
            val p = at(o); val f = floor(p).toInt(); val t = p - f
            for (j in 0..3) {
                val x = abs(t - (j - 1)); i[o * 4 + j] = mirror(f + j - 1, from)
                k[o * 4 + j] = when {
                    soft -> if (x < 1f) (3f * x * x * x - 6f * x * x + 4f) / 6f else if (x < 2f) (2f - x).let { it * it * it } / 6f else 0f
                    x < 1f -> (7f * x * x * x - 12f * x * x + 16f / 3f) / 6f
                    x < 2f -> (-7f / 3f * x * x * x + 12f * x * x - 20f * x + 32f / 3f) / 6f
                    else -> 0f
                }
            }
        }
    }
}

private fun grey(r: Float, g: Float, b: Float) = 0.213f * r + 0.715f * g + 0.072f * b

/**
 * [cover] is a square, [s] by [s], shown [w] wide and [high] tall at the top of a screen [w] by [h].
 *
 * [even]: for the player, where words lie on the glow. Below the cover only its colour is left, on one even slope of light
 * from the middle of the cover down into black, never so bright that a word could not be read, whatever the cover is.
 */
internal fun melt(cover: IntArray, s: Int, w: Int, high: Int, h: Int, even: Boolean = false, side: Boolean = false): IntArray {
    // beside the cover there is less room than below it: more of it stays sharp, and the light reaches to the very edge
    val from = if (side) 0.54f else 0.42f
    val SOFT = if (even) FINE else SOFT
    val N = if (even) 160 else 96                                   // the grid the soft pictures live on
    val cut = (1f - high.toFloat() / w) / 2f                        // a very wide screen shows the middle of it
    val tall = 1f - 2f * cut

    // the part that is shown, small: each dot the average of all it stands for
    val base = FloatArray(N * N * 3)
    for (y in 0 until N) for (x in 0 until N) {
        val x0 = x * s / N; val x1 = maxOf(x0 + 1, (x + 1) * s / N)
        val y0 = ((cut + tall * y / N) * s).toInt().coerceIn(0, s - 1); val y1 = maxOf(y0 + 1, ((cut + tall * (y + 1) / N) * s).toInt()).coerceAtMost(s)
        var r = 0; var g = 0; var b = 0
        for (v in y0 until y1) for (u in x0 until min(x1, s)) { val c = cover[v * s + u]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255 }
        val n = ((y1 - y0) * (min(x1, s) - x0)).toFloat(); val o = (y * N + x) * 3
        base[o] = r / n; base[o + 1] = g / n; base[o + 2] = b / n
    }
    fun blur(from: FloatArray, sigma: Float, across: Boolean): FloatArray {
        val r = min(ceil(sigma * 3f).toInt(), N * 2); val k = FloatArray(r + 1) { exp(-it * it / (2f * sigma * sigma)) }
        val all = k[0] + 2f * (1..r).sumOf { k[it].toDouble() }.toFloat(); val out = FloatArray(from.size)
        for (y in 0 until N) for (x in 0 until N) {
            var a = 0f; var b = 0f; var c = 0f
            for (d in -r..r) {
                val p = (if (across) y * N + mirror(x + d, N) else mirror(y + d, N) * N + x) * 3; val m = k[abs(d)]
                a += from[p] * m; b += from[p + 1] * m; c += from[p + 2] * m
            }
            val o = (y * N + x) * 3; out[o] = a / all; out[o + 1] = b / all; out[o + 2] = c / all
        }
        return out
    }
    val soft = Array(SOFT.size) { blur(blur(base, SOFT[it] * N, true), SOFT[it] * N * w / high, false) }

    val fine = Taps(w, s, false) { (it + 0.5f) * s / w - 0.5f }
    val fineY = Taps(high, s, false) { (cut + tall * (it + 0.5f) / high) * s - 0.5f }
    val wide = Taps(w, N, true) { (it + 0.5f) * N / w - 0.5f }
    // below its edge the cover comes back up, more slowly, as in still water
    val deep = Taps(h, N, true) { y -> (if (y < high) (y + 0.5f) / high else 1f - (y + 0.5f - high) / (h - high) * 0.45f) * N - 0.5f }

    val out = IntArray(w * h)
    val rows = Array(4) { FloatArray(w * 3) }; val held = IntArray(4) { -1 }     // the cover's own lines, widened, reused
    val near = FloatArray(N * 3); val far = FloatArray(N * 3)
    val start = high * (if (even) from else 0.60f)
    // how light the slope begins, and how much the top gives way to the phone's clock and Pearl's own symbols
    fun mean(from: Int, to: Int): Float { var t = 0f; for (o in from * N until to * N) t += grey(base[o * 3], base[o * 3 + 1], base[o * 3 + 2]); return t / ((to - from) * N) }
    val low = mean(N * 3 / 4, N)
    val first = if (even) low.coerceAtLeast(min(mean(0, N) * 0.55f, 46f)).coerceAtMost(66f) else 0f
    val top = if (even && !side) min(0.84f, 112f / mean(0, N / 7).coerceAtLeast(1f)) else 1f
    val haze = FloatArray(N * 3)
    // the light goes down along one soft curve from the middle of the cover to the glow: a dark or a bright strip on the way is evened out
    val each = FloatArray(N) { y ->
        val v = FloatArray(N) { x -> val o = (y * N + x) * 3; grey(base[o], base[o + 1], base[o + 2]) }.apply { sort() }
        var a = 0f; for (i in N / 4 until N * 3 / 4) a += v[i]; a / (N / 2)         // a few bright letters do not count
    }
    var middle = 0f; for (i in N * 2 / 5 until N * 3 / 5) middle += each[i] / (N * 3 / 5 - N * 2 / 5)
    val calm = FloatArray(N) { y ->
        val q = N * 0.075f; val reach = (q * 3f).toInt(); var a = 0f; var k = 0f
        for (o in -reach..reach) { val e = exp(-o * o / (2f * q * q)); a += each[mirror(y + o, N)] * e; k += e }
        a / k
    }
    var seed = 88172645
    for (y in 0 until h) {
        val t = (y + 0.5f - start) / (high * (if (even) from + 0.68f else 1.2f) - start)
        val level = if (t <= 0f) 0f else if (even) min(t, 1f).pow(1.45f) * SOFT.size else min(t, 1f).let { 1f - (1f - it) * (1f - it) * (1f - 0.35f * it) } * SOFT.size  // 0 sharp, then further and further out
        val lo = level.toInt().coerceAtMost(SOFT.size - 1); val mix = level - lo
        val slope = if (even) 1f - ease3((y + 0.5f - high * 1.02f) / (h * (if (side) 1.02f else 0.875f) - high * 1.02f)) else 0f
        val dark = if (even) (if (slope <= 0.0004f) 0f else 1f) else 1f - ease((y + 0.5f - high * 0.62f) / (h * 0.985f - high * 0.62f))
        val shade = if (even) 1f - (1f - top) * (1f - ease3((y + 0.5f) / (high * 0.24f))) else 1f
        val want = middle + (first - middle) * ease3(((y + 0.5f) / high - from) / (if (side) 0.90f else 0.84f))
        val left = if (even) ease3(((y + 0.5f) / high - from - 0.08f) / 0.61f) else 0f      // how much only the colour is left
        val calmer = if (side) ease3(((y + 0.5f) / high - 0.80f) / 0.55f) else 0f
        if (dark <= 0f) { out.fill(0xFF000000.toInt(), y * w, h * w); break }
        val rich = if (even) 1f else 1f + 0.18f * t.coerceIn(0f, 1f)
        // the lines this one is made of
        val crisp = lo == 0
        val line = arrayOfNulls<FloatArray>(4); val say = FloatArray(4)
        if (crisp) for (j in 0..3) {
            val v = fineY.i[y * 4 + j]; say[j] = fineY.k[y * 4 + j]
            var at = held.indexOf(v)
            if (at < 0) {
                val need = IntArray(4) { fineY.i[y * 4 + it] }
                at = held.indexOfFirst { it !in need }; held[at] = v
                val r = rows[at]
                for (x in 0 until w) {
                    var a = 0f; var b = 0f; var c = 0f
                    for (q in x * 4..x * 4 + 3) { val p = cover[v * s + fine.i[q]]; val m = fine.k[q]; a += (p shr 16 and 255) * m; b += (p shr 8 and 255) * m; c += (p and 255) * m }
                    r[x * 3] = a; r[x * 3 + 1] = b; r[x * 3 + 2] = c
                }
            }
            line[j] = rows[at]
        }
        fun fold(p: FloatArray, into: FloatArray) {
            val a = deep.i[y * 4] * N * 3; val b = deep.i[y * 4 + 1] * N * 3; val c = deep.i[y * 4 + 2] * N * 3; val d = deep.i[y * 4 + 3] * N * 3
            val ka = deep.k[y * 4]; val kb = deep.k[y * 4 + 1]; val kc = deep.k[y * 4 + 2]; val kd = deep.k[y * 4 + 3]
            for (o in into.indices) into[o] = p[a + o] * ka + p[b + o] * kb + p[c + o] * kc + p[d + o] * kd
        }
        if (level > 0f) { fold(soft[lo], far); if (!crisp) fold(soft[lo - 1], near) }
        if (left > 0f) {
            fold(soft[SOFT.size - 1], haze)
            var all = 0f
            for (o in 0 until N) all += grey(haze[o * 3], haze[o * 3 + 1], haze[o * 3 + 2])
            all = (all / N).coerceAtLeast(0.5f)
            val light = want * slope.pow(0.62f)
            for (o in 0 until N) {
                val q = grey(haze[o * 3], haze[o * 3 + 1], haze[o * 3 + 2]).coerceAtLeast(0.5f)
                val k = light * (q / all).pow(0.5f) / q
                // pale colours are made a little stronger, strong ones stay as they are
                val top3 = maxOf(haze[o * 3], haze[o * 3 + 1], haze[o * 3 + 2]).coerceAtLeast(1f); val low3 = minOf(haze[o * 3], haze[o * 3 + 1], haze[o * 3 + 2])
                val more = 1f + 0.4f * low3 / top3
                for (c in o * 3..o * 3 + 2) haze[c] = ((q + (haze[c] - q) * more) * k).coerceAtLeast(0f)
            }
        }
        val lift = if (!even || level <= 0f) 1f else {
            var own = 0f; for (j in y * 4..y * 4 + 3) own += calm[deep.i[j]] * deep.k[j]
            1f + ((want / own.coerceAtLeast(1f)).coerceIn(0.45f, 1.9f) - 1f) * ease3(((y + 0.5f) / high - from - 0.02f) / 0.47f)
        }
        for (x in 0 until w) {
            var r = 0f; var g = 0f; var b = 0f
            if (crisp) {
                val o = x * 3
                for (j in 0..3) { val l = line[j]!!; val m = say[j]; r += l[o] * m; g += l[o + 1] * m; b += l[o + 2] * m }
            }
            if (level > 0f) {
                var r1 = 0f; var g1 = 0f; var b1 = 0f; var r0 = r; var g0 = g; var b0 = b
                if (!crisp) { r0 = 0f; g0 = 0f; b0 = 0f }
                for (q in x * 4..x * 4 + 3) {
                    val o = wide.i[q] * 3; val m = wide.k[q]
                    r1 += far[o] * m; g1 += far[o + 1] * m; b1 += far[o + 2] * m
                    if (!crisp) { r0 += near[o] * m; g0 += near[o + 1] * m; b0 += near[o + 2] * m }
                }
                r = r0 + (r1 - r0) * mix; g = g0 + (g1 - g0) * mix; b = b0 + (b1 - b0) * mix
                val grey = grey(r, g, b)
                r = (grey + (r - grey) * rich) * dark; g = (grey + (g - grey) * rich) * dark; b = (grey + (b - grey) * rich) * dark
            }
            if (lift != 1f) { r *= lift; g *= lift; b *= lift }
            if (left > 0f) {
                var hr = 0f; var hg = 0f; var hb = 0f
                for (q in x * 4..x * 4 + 3) { val o = wide.i[q] * 3; val m = wide.k[q]; hr += haze[o] * m; hg += haze[o + 1] * m; hb += haze[o + 2] * m }
                r += (hr - r) * left; g += (hg - g) * left; b += (hb - b) * left
            }
            if (calmer > 0f) {
                // words lie on nearly all of it here: a little darker, and the colours a little deeper
                val y0 = ((r + g + b) / 3f * 0.8f).coerceAtLeast(0.01f); val y1 = 84f * tanh(y0 / 84f); val more = y1 / y0 * 1.38f
                r += ((y1 + (r * 0.8f - y0) * more).coerceAtLeast(0f) - r) * calmer; g += ((y1 + (g * 0.8f - y0) * more).coerceAtLeast(0f) - g) * calmer; b += ((y1 + (b * 0.8f - y0) * more).coerceAtLeast(0f) - b) * calmer
            }
            if (shade < 1f) { r *= shade; g *= shade; b *= shade }
            // two throws of a die for each colour: what falls between two steps of brightness is spread so evenly that no step can be seen
            seed = seed xor (seed shl 13); seed = seed xor (seed ushr 17); seed = seed xor (seed shl 5)
            val n = seed; val k = 1f / 32f
            val ir = (r + ((n and 31) + (n ushr 5 and 31)) * k - 0.47f).toInt().coerceIn(0, 255)
            val ig = (g + ((n ushr 10 and 31) + (n ushr 15 and 31)) * k - 0.47f).toInt().coerceIn(0, 255)
            val ib = (b + ((n ushr 20 and 31) + (n ushr 25 and 31)) * k - 0.47f).toInt().coerceIn(0, 255)
            out[y * w + x] = (255 shl 24) or (ir shl 16) or (ig shl 8) or ib
        }
    }
    return out
}
