// Diver. Its colours, its letters, and its measures, taken from the drawing.
package com.yrs.diver

import android.content.Context
import android.graphics.Paint
import android.graphics.Typeface
import android.text.TextPaint
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.animation.PathInterpolator

object Look {
    const val BLUE = 0xff2bb6ff.toInt(); const val INK = 0xff00131f.toInt(); const val GREY = 0xff878e98.toInt(); const val QUIET = 0xff7d848e.toInt(); const val PANEL = 0xff14181d.toInt(); const val BEST = 0xff1b2129.toInt(); const val RED = 0xffff6961.toInt(); const val DARKRED = 0xff3a0f12.toInt()
    var dp = 1f; private set
    private lateinit var normal: Typeface; private lateinit var medium: Typeface; private lateinit var bold: Typeface; private var made = false
    val soft = PathInterpolator(0.2f, 0.8f, 0.2f, 1f)
    fun open(c: Context) { dp = c.resources.displayMetrics.density; if (made) return; made = true; normal = c.resources.getFont(R.font.inter_regular); medium = c.resources.getFont(R.font.inter_medium); bold = c.resources.getFont(R.font.inter_semibold) }
    fun text(size: Float, colour: Int, weight: Int = 400, figures: Boolean = false) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply { textSize = size * dp; color = colour; typeface = if (weight >= 600) bold else if (weight >= 500) medium else normal; if (figures) fontFeatureSettings = "tnum" }
    fun fill(colour: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colour }
    fun line(colour: Int, w: Float, round: Boolean) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = colour; style = Paint.Style.STROKE; strokeWidth = w * dp; strokeCap = if (round) Paint.Cap.ROUND else Paint.Cap.SQUARE; strokeJoin = if (round) Paint.Join.ROUND else Paint.Join.MITER }
    /** Where a line of text stands so that it is in the middle of `y`. */
    fun mid(p: Paint, y: Float) = y - (p.ascent() + p.descent()) / 2
}
val Int.dp get() = (this * Look.dp + 0.5f).toInt()
val Float.dp get() = this * Look.dp
fun View.knock() { performHapticFeedback(if (android.os.Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY) }
fun View.thump() { performHapticFeedback(HapticFeedbackConstants.LONG_PRESS) }
