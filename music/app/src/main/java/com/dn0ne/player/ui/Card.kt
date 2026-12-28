// Pearl. The song on a home screen: the picture on a widget, as in Focus mode. Drawn by hand, because a home screen can
// use neither Compose nor the app's own letters.
package com.dn0ne.player.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
import android.text.TextPaint
import androidx.core.content.res.ResourcesCompat
import com.dn0ne.player.R
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** What a card needs to know about a song. */
class Face(val name: String, val who: String, val cover: Bitmap?)

/** The middle square of a picture, [px] wide. */
internal fun square(b: Bitmap, px: Int): Bitmap {
    val s = min(b.width, b.height)
    val cut = if (b.width == b.height) b else Bitmap.createBitmap(b, (b.width - s) / 2, (b.height - s) / 2, s, s)
    return if (s == px) cut else Bitmap.createScaledBitmap(cut, px, px, true)
}

/** How a widget of this size, in dp, is laid out. Everything hangs from the bottom edge, as in the two layouts. */
class Plan(val w: Float, val h: Float) {
    val wide = h < w * 0.86f
    val m = if (wide) 22f else 24f
    /** How much of the height the cover takes before it is gone. */
    val high = if (wide) h * 0.67f else min(w, h * 0.77f)
    /** The word Next needs a widget that is not too narrow. */
    val next = wide && w >= 280f
    val room = w - m - if (!wide) 107f else if (next) 146f else 88f
    val line = w - 2 * m
}

class Painter(private val ctx: Context) {
    private val dp = ctx.resources.displayMetrics.density
    private val bold = ResourcesCompat.getFont(ctx, R.font.interdisplay_bold)
    private val medium = ResourcesCompat.getFont(ctx, R.font.inter_medium)

    private fun paint(size: Float, isBold: Boolean, ink: Int) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        typeface = if (isBold) bold else medium; textSize = size; color = ink; letterSpacing = if (isBold) -0.026f else 0f
    }

    /** Fits by getting a little smaller first, and only then loses its end. Words hang from the left edge of their first letter. */
    private fun Canvas.words(s: String, x: Float, base: Float, room: Float, size: Float, least: Float, isBold: Boolean, ink: Int) {
        var z = size; var p = paint(z, isBold, ink)
        while (z > least && p.measureText(s) > room) { z -= dp * 0.5f; p = paint(z, isBold, ink) }
        val t = if (p.measureText(s) <= room) s else s.take(p.breakText(s, true, room - p.measureText("…"), null)).trimEnd() + "…"
        val box = Rect(); p.getTextBounds(t, 0, t.length, box)
        drawText(t, x - box.left.coerceIn(0, (3 * dp).toInt()), base, p)
    }

    /** The whole widget but its buttons: the cover from edge to edge, going out of focus and into black, and the names on it. */
    fun widget(face: Face, plan: Plan): Bitmap {
        val z = dp * finer(plan)
        val w = (plan.w * z).roundToInt(); val h = (plan.h * z).roundToInt(); val high = (plan.high * z).roundToInt().coerceIn(1, w)
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val cover = face.cover
        if (cover == null) out.eraseColor(0xFF111113.toInt()) else {
            val s = min(min(cover.width, cover.height), w)
            val p = IntArray(s * s); square(cover, s).getPixels(p, 0, s, 0, 0, s, s)
            out.setPixels(melt(p, s, w, high, h), 0, w, 0, 0, w, h)
        }
        Canvas(out).apply {
            // a low widget has little room to get dark in, and the names must be readable on any cover
            val (from, to, dark) = when {
                plan.wide -> Triple(if (plan.h < 120f) -0.2f * h else 0.30f * h, if (plan.h < 120f) 0.6f * h else 0.82f * h, 0.86f)
                else -> Triple(h - 215f * z, h - 85f * z, if (plan.h > plan.w * 1.2f) 0.5f else 0.7f)
            }
            val night = IntArray(17) { val t = it / 16f; ((t * t * (3f - 2f * t) * dark * 255f).roundToInt() shl 24) }
            drawRect(0f, 0f, w.toFloat(), h.toFloat(), Paint().apply { isDither = true; shader = LinearGradient(0f, from, 0f, to, night, null, Shader.TileMode.CLAMP) })
            if (cover == null) {
                val t = paint(plan.high * 0.42f * z, true, 0xFF3A3A3C.toInt()).apply { textAlign = Paint.Align.CENTER }
                drawText(face.name.firstOrNull { it.isLetterOrDigit() }?.uppercase() ?: "♪", w / 2f, high * 0.42f - (t.ascent() + t.descent()) / 2f, t)
            }
            val base = h - (if (plan.wide) 55f else 92f) * z
            words(face.name, plan.m * z, base, plan.room * z, (if (plan.wide) 22f else 30f) * z, (if (plan.wide) 17f else 22f) * z, true, WHITE)
            words(face.who, plan.m * z, base + (if (plan.wide) 21f else 27f) * z, plan.room * z, (if (plan.wide) 14.5f else 16.5f) * z, 13.5f * z, false, SOFT)
        }
        return out
    }

    /** Drawn a fifth finer than the widget is said to be: a home screen that enlarges it a little then still has every dot. */
    private fun finer(plan: Plan): Float {
        val m = ctx.resources.displayMetrics
        val most = m.widthPixels.toFloat() * m.heightPixels * 1.1f        // Android allows one and a half screens
        return min(1.2f, sqrt(most / (plan.w * plan.h * dp * dp))).coerceAtLeast(0.5f)
    }

    /** Before the first song: Pearl itself. */
    fun nobody(): Face {
        val b = Bitmap.createBitmap(480, 480, Bitmap.Config.ARGB_8888)
        Canvas(b).apply {
            drawColor(0xFF030408.toInt())
            ResourcesCompat.getDrawable(ctx.resources, R.mipmap.ic_launcher_foreground, null)?.run { setBounds(130, 130, 350, 350); draw(this@apply) }
        }
        return Face("Pearl", "Choose a song", b)
    }

    /** The word that is a button. */
    fun word(s: String): Bitmap {
        val p = paint(15.5f * dp, false, WHITE)
        val b = Bitmap.createBitmap(max(1, ceil(p.measureText(s) + dp).toInt()), (20f * dp).roundToInt(), Bitmap.Config.ARGB_8888)
        Canvas(b).drawText(s, 0f, 15f * dp, p)
        return b
    }

    companion object {
        const val WHITE = 0xFFFFFFFF.toInt()
        const val SOFT = 0xB3FFFFFF.toInt()
    }
}
