// Pearl. The song outside the app: the picture on a widget and on the notification. The same parts as the player,
// drawn by hand, because a home screen can use neither Compose nor the app's own letters.
package com.dn0ne.player.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import com.dn0ne.player.R
import kotlin.math.ceil
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt

private const val CELLS = 40                                        // the cover's side on the grid the light is worked out on

/**
 * The light a cover throws on the black around it: [w] by [h] dots, the cover [s] wide at [x], [y].
 * [reach] is how far it carries. Worked out small, where it is soft anyway, then smoothed to every dot.
 */
internal fun shine(cover: IntArray, side: Int, w: Int, h: Int, x: Int, y: Int, s: Int, reach: Float): IntArray {
    val cell = s.toFloat() / CELLS
    val pad = ceil(CELLS * 0.34f * reach * 2.2f).toInt()
    val gw = ceil(w / cell).toInt() + 2 * pad + 2; val gh = ceil(h / cell).toInt() + 2 * pad + 2
    val from = FloatArray(gw * gh * 3)
    val ox = pad + x / cell; val oy = pad + y / cell                // where the cover starts on the grid
    for (cy in 0 until CELLS) for (cx in 0 until CELLS) {
        val x0 = cx * side / CELLS; val x1 = max(x0 + 1, (cx + 1) * side / CELLS)
        val y0 = cy * side / CELLS; val y1 = max(y0 + 1, (cy + 1) * side / CELLS)
        var r = 0; var g = 0; var b = 0
        for (v in y0 until min(y1, side)) for (u in x0 until min(x1, side)) { val c = cover[v * side + u]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255 }
        val n = 255f * (min(y1, side) - y0) * (min(x1, side) - x0)
        val lr = (r / n).pow(2.2f); val lg = (g / n).pow(2.2f); val lb = (b / n).pow(2.2f)
        val m = (lr + lg + lb) / 3f                                 // a little richer than the cover, as light on black looks
        val o = ((oy + cy).roundToInt().coerceIn(0, gh - 1) * gw + (ox + cx).roundToInt().coerceIn(0, gw - 1)) * 3
        from[o] = max(0f, m + (lr - m) * 1.35f); from[o + 1] = max(0f, m + (lg - m) * 1.35f); from[o + 2] = max(0f, m + (lb - m) * 1.35f)
    }
    fun blur(sigma: Float): FloatArray {
        val r = ceil(sigma * 3f).toInt(); val k = FloatArray(2 * r + 1) { exp(-((it - r) * (it - r)) / (2f * sigma * sigma)) }
        val all = k.sum(); val mid = FloatArray(from.size); val out = FloatArray(from.size)
        for (py in 0 until gh) for (px in 0 until gw) { val o = (py * gw + px) * 3
            for (d in -r..r) { val q = px + d; if (q < 0 || q >= gw) continue; val i = (py * gw + q) * 3; val m = k[d + r] / all; mid[o] += from[i] * m; mid[o + 1] += from[i + 1] * m; mid[o + 2] += from[i + 2] * m } }
        for (py in 0 until gh) for (d in -r..r) { val q = py + d; if (q < 0 || q >= gh) continue; val m = k[d + r] / all
            for (o in 0 until gw * 3) out[py * gw * 3 + o] += mid[q * gw * 3 + o] * m }
        return out
    }
    val near = blur(CELLS * 0.13f * reach); val far = blur(CELLS * 0.34f * reach)
    // as an eye sees it, and down to real black before the card ends
    val glow = FloatArray(from.size) { max(0f, (min(1f, (0.62f * near[it] + 0.55f * far[it]) * 0.59f)).pow(1f / 2.2f) - 0.035f) / 0.965f * 255f }

    val tx = Taps(w, gw, true) { pad + (it + 0.5f) / cell - 0.5f }
    val ty = Taps(h, gh, true) { pad + (it + 0.5f) / cell - 0.5f }
    val out = IntArray(w * h); val row = FloatArray(gw * 3); var seed = 88172645
    for (py in 0 until h) {
        row.fill(0f)
        for (j in 0..3) { val i = ty.i[py * 4 + j] * gw * 3; val m = ty.k[py * 4 + j]; for (o in row.indices) row[o] += glow[i + o] * m }
        for (px in 0 until w) {
            var r = 0f; var g = 0f; var b = 0f
            for (q in px * 4..px * 4 + 3) { val i = tx.i[q] * 3; val m = tx.k[q]; r += row[i] * m; g += row[i + 1] * m; b += row[i + 2] * m }
            // spread evenly between two steps of brightness, so no step can be seen; true black stays black
            seed = seed xor (seed shl 13); seed = seed xor (seed ushr 17); seed = seed xor (seed shl 5)
            val n = seed; val k = 1f / 32f
            fun dot(v: Float, a: Int, c: Int) = if (v < 0.02f) 0 else (v + ((n ushr a and 31) + (n ushr c and 31)) * k - 0.47f).toInt().coerceIn(0, 255)
            out[py * w + px] = (255 shl 24) or (dot(r, 0, 5) shl 16) or (dot(g, 10, 15) shl 8) or dot(b, 20, 25)
        }
    }
    return out
}

/** What a card needs to know about a song. */
class Face(val name: String, val who: String, val cover: Bitmap?)

/** The middle square of a picture, [px] wide. */
internal fun square(b: Bitmap, px: Int): Bitmap {
    val s = min(b.width, b.height)
    val cut = if (b.width == b.height) b else Bitmap.createBitmap(b, (b.width - s) / 2, (b.height - s) / 2, s, s)
    return if (s == px) cut else Bitmap.createScaledBitmap(cut, px, px, true)
}

/** Where the parts of a widget sit, in dp. What is not drawn into the picture, the buttons, follows the same numbers. */
class Plan(val w: Float, val h: Float) {
    val wide = h < w * 0.86f
    private val edge = if (wide) (if (h < 130f) 12f else 20f) else 22f
    val m = edge
    val cover = if (wide) min(h - 2 * edge, w * 0.33f) else min(w - 2 * edge, h - 156f)
    val x = if (wide) edge else (w - cover) / 2f
    val y = if (wide) (h - cover) / 2f else edge + max(0f, (h - 156f - cover) / 2f)
    /** Where the words start. */
    val left = if (wide) edge + cover + 20f else edge
    val right = w - edge - (if (wide) 2f else 0f)
    /** Too low for the row of words: the name, the line and the pause stay. */
    val words = !wide || cover >= 104f
}

class Painter(private val ctx: Context) {
    private val dp = ctx.resources.displayMetrics.density
    private val bold = ResourcesCompat.getFont(ctx, R.font.interdisplay_bold)
    private val medium = ResourcesCompat.getFont(ctx, R.font.inter_medium)

    private fun paint(size: Float, isBold: Boolean, ink: Int) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        typeface = if (isBold) bold else medium; textSize = size * dp; color = ink; letterSpacing = if (isBold) -0.026f else 0f
    }

    /** Fits by getting a little smaller first, and only then loses its end. Words hang from the left edge of their first letter. */
    private fun Canvas.words(s: String, x: Float, base: Float, room: Float, size: Float, least: Float, isBold: Boolean, ink: Int) {
        var z = size; var p = paint(z, isBold, ink)
        while (z > least && p.measureText(s) > room) { z -= 0.5f; p = paint(z, isBold, ink) }
        val t = if (p.measureText(s) <= room) s else s.take(p.breakText(s, true, room - p.measureText("…"), null)).trimEnd() + "…"
        val box = android.graphics.Rect(); p.getTextBounds(t, 0, t.length, box)
        drawText(t, x - box.left.coerceIn(0, (3 * dp).toInt()), base, p)
    }

    private fun Canvas.art(face: Face, x: Float, y: Float, s: Float, r: Float) {
        val px = s.roundToInt(); val box = RectF(x, y, x + px, y + px)
        val p = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        val cover = face.cover
        if (cover == null) {
            p.color = 0xFF111113.toInt(); drawRoundRect(box, r, r, p)
            val t = paint(s / dp * 0.42f, true, 0xFF3A3A3C.toInt()).apply { textAlign = Paint.Align.CENTER }
            drawText(face.name.firstOrNull { it.isLetterOrDigit() }?.uppercase() ?: "♪", box.centerX(), box.centerY() - (t.ascent() + t.descent()) / 2f, t)
        } else {
            p.shader = BitmapShader(square(cover, px), Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(android.graphics.Matrix().apply { setTranslate(x, y) }) }
            drawRoundRect(box, r, r, p)
        }
        val hair = dp * 0.7f
        drawRoundRect(RectF(x + hair / 2, y + hair / 2, x + px - hair / 2, y + px - hair / 2), r, r, Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = hair; color = 0x14FFFFFF })
    }

    private fun lit(face: Face, w: Int, h: Int, x: Int, y: Int, s: Int, reach: Float): Bitmap {
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val cover = face.cover ?: return out.apply { eraseColor(0xFF000000.toInt()) }
        val small = square(cover, 160); val p = IntArray(160 * 160); small.getPixels(p, 0, 160, 0, 0, 160, 160)
        out.setPixels(shine(p, 160, w, h, x, y, s, reach), 0, w, 0, 0, w, h)
        return out
    }

    /** Everything on a widget that stays as it is for the length of a song. */
    fun widget(face: Face, plan: Plan): Bitmap {
        val w = (plan.w * dp).roundToInt(); val h = (plan.h * dp).roundToInt(); val s = plan.cover * dp
        val x = (plan.x * dp).roundToInt(); val y = (plan.y * dp).roundToInt()
        val b = lit(face, w, h, x, y, s.roundToInt(), if (plan.wide) 1f else 0.55f)
        Canvas(b).apply {
            art(face, x.toFloat(), y.toFloat(), s, (if (plan.wide) min(14f, plan.cover * 0.115f) else 16f) * dp)
            val room = (plan.right - plan.left - (if (plan.wide) 34f else 98f)) * dp
            if (plan.wide) {
                val top = if (plan.words) plan.y + 22f else plan.y + 14f
                words(face.name, plan.left * dp, top * dp, room, if (plan.words) 20f else 18f, 16f, true, WHITE)
                words(face.who, plan.left * dp, (top + if (plan.words) 21f else 18.5f) * dp, room, if (plan.words) 14.5f else 13.5f, 13f, false, SOFT)
            } else {
                words(face.name, plan.left * dp, (plan.h - 94f) * dp, room, 27f, 20f, true, WHITE)
                words(face.who, plan.left * dp, (plan.h - 67f) * dp, room, 16.5f, 14f, false, SOFT)
            }
        }
        return b
    }

    /** Before the first song: Pearl itself. */
    fun nobody(): Face {
        val b = Bitmap.createBitmap(480, 480, Bitmap.Config.ARGB_8888)
        Canvas(b).apply {
            drawColor(0xFF030408.toInt())
            ResourcesCompat.getDrawable(ctx.resources, R.mipmap.ic_launcher_foreground, null)?.run { setBounds(-120, -120, 600, 600); draw(this@apply) }
        }
        return Face("Pearl", "Choose a song", b)
    }

    /** The left of the notification: the cover in its light. [cover], [w] and [h] in dp. Two dots for three: light has no edges. */
    fun light(face: Face, w: Float, h: Float, x: Float, y: Float, cover: Float): Bitmap {
        val k = dp * 0.5f
        val b = lit(face, (w * k).roundToInt(), (h * k).roundToInt(), (x * k).roundToInt(), (y * k).roundToInt(), (cover * k).roundToInt(), 0.85f)
        // the light has to be over before its picture is: a soft oval of it stays, short where the card ends soon
        val p = IntArray(b.width * b.height); b.getPixels(p, 0, b.width, 0, 0, b.width, b.height)
        val x0 = (x + 6f) * k; val y0 = (y + 6f) * k; val x1 = (x + cover - 6f) * k; val y1 = (y + cover - 6f) * k
        for (v in 0 until b.height) for (u in 0 until b.width) {
            val dx = if (u < x0) (x0 - u) / x0 else max(0f, (u - x1) / (b.width - x1)); val dy = if (v < y0) (y0 - v) / y0 else max(0f, (v - y1) / (b.height - y1))
            val t = 1f - min(1f, dx * dx + dy * dy); if (t >= 1f) continue
            val m = t * t * (3f - 2f * t); val c = p[v * b.width + u]
            p[v * b.width + u] = (255 shl 24) or (((c shr 16 and 255) * m).toInt() shl 16) or (((c shr 8 and 255) * m).toInt() shl 8) or ((c and 255) * m).toInt()
        }
        b.setPixels(p, 0, b.width, 0, 0, b.width, b.height)
        return b
    }

    fun cover(face: Face, s: Float, r: Float): Bitmap {
        val px = (s * dp).roundToInt()
        return Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888).also { Canvas(it).art(face, 0f, 0f, px.toFloat(), r * dp) }
    }

    /** The name over the artist, as one picture no wider than [room]. */
    fun title(face: Face, room: Float, size: Float, sub: Float, gap: Float): Bitmap {
        val b = Bitmap.createBitmap((room * dp).roundToInt(), ((size * 0.98f + gap + sub * 0.3f) * dp).roundToInt(), Bitmap.Config.ARGB_8888)
        Canvas(b).apply {
            words(face.name, 0f, size * 0.98f * dp - dp, b.width.toFloat(), size, size * 0.8f, true, WHITE)
            words(face.who, 0f, (size * 0.98f + gap) * dp - dp, b.width.toFloat(), sub, sub * 0.9f, false, SOFT)
        }
        return b
    }

    /** One of the words that are buttons. */
    fun word(s: String, ink: Int, size: Float = 15f): Bitmap {
        val p = paint(size, false, ink)
        val b = Bitmap.createBitmap(max(1, ceil(p.measureText(s) + dp).toInt()), (20f * dp).roundToInt(), Bitmap.Config.ARGB_8888)
        Canvas(b).drawText(s, 0f, 15f * dp, p)
        return b
    }

    companion object {
        const val WHITE = 0xFFFFFFFF.toInt()
        const val SOFT = 0x94FFFFFF.toInt()
        const val OFF = 0xFF7C7C80.toInt()
    }
}
