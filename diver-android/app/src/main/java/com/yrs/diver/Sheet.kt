// Diver. What comes up from below: a video, and what one can have of it.
package com.yrs.diver

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Outline
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView

/** One line of the sheet. */
class Choice(c: Context, private val name: String, private val more: String, private val best: Boolean, private val side: String) : View(c) {
    init { isClickable = true; isFocusable = true; contentDescription = listOf(name, more, if (best) "best" else "", side).filter { it.isNotEmpty() }.joinToString(", ") }
    override fun onMeasure(w: Int, h: Int) = setMeasuredDimension(MeasureSpec.getSize(w), 56.dp)
    override fun drawableStateChanged() { super.drawableStateChanged(); invalidate() }
    override fun onDraw(c: Canvas) {
        val y = height / 2f; if (isPressed) c.drawColor(0xff27303b.toInt()) else if (best) c.drawColor(Look.BEST)
        var x = 24f.dp; c.drawText(name, x, Look.mid(big, y), big); x += big.measureText(name) + 12f.dp; val b = Look.mid(big, y)
        if (more.isNotEmpty()) { c.drawText(more, x, b, small); x += small.measureText(more) + 12f.dp }; if (best) c.drawText("Best", x, b, blue)
        c.drawText(side, width - 24f.dp - num.measureText(side), b, num)
    }
    companion object { private val big by lazy { Look.text(18f, 0xffffffff.toInt(), 500) }; private val small by lazy { Look.text(14f, Look.GREY) }; private val blue by lazy { Look.text(14f, Look.BLUE, 500) }; private val num by lazy { Look.text(14.5f, Look.GREY, figures = true) } }
}

@SuppressLint("ViewConstructor")
class Sheet(c: Context, private val dim: Int) : FrameLayout(c) {
    private val back = View(c); private val box = LinearLayout(c); private val list = LinearLayout(c); private val scroll = ScrollView(c); private val row = Row(c, 24f, 24f, 84); private val say = Say(c)
    /** Somebody touched beside it. */
    var away: (() -> Unit)? = null; private var low = 0; var gone = false; private set

    init {
        back.setBackgroundColor(dim); back.alpha = 0f; back.setOnClickListener { away?.invoke() }; back.contentDescription = "Close"; addView(back, LayoutParams(-1, -1))
        box.orientation = LinearLayout.VERTICAL; box.setBackgroundColor(Look.PANEL); box.isClickable = true; box.clipToOutline = true; box.outlineProvider = object : ViewOutlineProvider() { override fun getOutline(v: View, o: Outline) = o.setRoundRect(0, 0, v.width, v.height, 28f.dp) }
        list.orientation = LinearLayout.VERTICAL; scroll.isVerticalScrollBarEnabled = false; scroll.overScrollMode = OVER_SCROLL_NEVER; row.isClickable = false; row.isLongClickable = false
        box.addView(say, LinearLayout.LayoutParams(-1, 96.dp)); scroll.addView(list); addView(box, LayoutParams(-1, -2, Gravity.BOTTOM).apply { setMargins(12.dp, 24.dp, 12.dp, 32.dp) })
        box.visibility = INVISIBLE; box.post { box.translationY = box.height + 40f.dp + low; box.visibility = VISIBLE; box.animate().translationY(0f).setDuration(260).setInterpolator(Look.soft).start(); back.animate().alpha(1f).setDuration(200).start() }
    }
    fun edge(top: Int, bottom: Int) { low = bottom; (box.layoutParams as LayoutParams).apply { bottomMargin = maxOf(bottom + 10.dp, 24.dp); topMargin = top + 12.dp }; box.requestLayout() }

    fun word(s: String, busy: Boolean = false) { say.set(s, busy) }
    /** The song, and everything there is of it. */
    fun show(f: Found, sound: Boolean, take: (Int, String) -> Unit) {
        val was = box.height; box.removeAllViews(); list.removeAllViews(); row.song = f.song; box.setPadding(0, 8.dp, 0, 10.dp); box.addView(row, LinearLayout.LayoutParams(-1, 84.dp)); box.addView(scroll, LinearLayout.LayoutParams(-1, -2, 1f))
        fun add(v: Choice, itag: Int, label: String) { v.setOnClickListener { if (!gone) { v.knock(); take(itag, label) } }; list.addView(v) }
        val own = f.opus ?: f.aac; if (sound && (own != null || f.films.any { !it.mute })) add(Choice(context, "Sound", "", false, if (own != null) size(own.size) else if (f.song.secs > 0) size(f.song.secs * 16_000L) else ""), 0, "")
        Play.picks(f).forEachIndexed { i, p -> add(Choice(context, p.name, p.more, i == 0, size(p.kind.size + (if (p.kind.whole) 0 else f.aac?.size ?: 0))), p.kind.itag, p.label) }
        // it grows from what it was to what it is
        box.post { val d = (box.height - was).toFloat(); if (d > 0 && box.translationY < d) { box.animate().cancel(); box.translationY = d; box.animate().translationY(0f).setDuration(260).setInterpolator(Look.soft).start() } }
    }
    /** Everything in an album, chosen already; a touch leaves one out. */
    fun album(f: Found, take: (List<Int>) -> Unit) {
        val was = box.height; box.removeAllViews(); list.removeAllViews(); row.song = f.song; box.setPadding(0, 8.dp, 0, 10.dp); box.addView(row, LinearLayout.LayoutParams(-1, 88.dp)); box.addView(scroll, LinearLayout.LayoutParams(-1, -2, 1f))
        val go = Go(context); val grid = Grid(context, f.things) { n -> go.say = if (n == 0) "Choose at least one" else if (n == 1) "Save 1" else "Save $n"; go.isEnabled = n > 0 }; list.addView(grid, LinearLayout.LayoutParams(-1, -2)); go.setOnClickListener { if (!gone) { go.knock(); take(grid.chosen) } }
        box.addView(go, LinearLayout.LayoutParams(-1, 56.dp).apply { setMargins(20.dp, 16.dp, 20.dp, 10.dp) }); box.post { val d = (box.height - was).toFloat(); if (d > 0 && box.translationY < d) { box.animate().cancel(); box.translationY = d; box.animate().translationY(0f).setDuration(260).setInterpolator(Look.soft).start() } }
    }
    fun leave(end: () -> Unit) {
        if (gone) return; gone = true; back.animate().alpha(0f).setDuration(180).start()
        box.animate().translationY(box.height + 40f.dp + low).setDuration(200).setInterpolator(android.view.animation.AccelerateInterpolator(1.4f)).withEndAction { (parent as? ViewGroup)?.removeView(this); end() }.start()
    }
    override fun onInterceptTouchEvent(e: MotionEvent) = gone

    /** A word while there is nothing to choose from yet; three small waves say that it is at work. */
    private class Say(c: Context) : View(c) {
        private var s = ""; private var busy = false; private val p = Look.text(16.5f, 0xffffffff.toInt(), 500); private val w = Look.line(Look.BLUE, 2.4f, true); private val t0 = System.nanoTime(); private var lines: android.text.StaticLayout? = null
        fun set(x: String, b: Boolean) { s = x; busy = b; lines = null; contentDescription = x; invalidate() }
        override fun onDraw(c: Canvas) {
            val l = lines ?: android.text.StaticLayout.Builder.obtain(s, 0, s.length, p, width - (if (busy) 88 else 48).dp).setMaxLines(2).build().also { lines = it }
            c.save(); c.translate(24f.dp, (height - l.height) / 2f); l.draw(c); c.restore()
            if (busy) { val t = (System.nanoTime() - t0) / 1e9; for (i in 0..2) { val x = width - (62f - 14 * i).dp; val y = height / 2f + Math.sin(t * 5 - i * 0.9).toFloat() * 4f.dp; c.drawLine(x, y, x + 8f.dp, y, w) }; postInvalidateOnAnimation() }
        }
    }
}
