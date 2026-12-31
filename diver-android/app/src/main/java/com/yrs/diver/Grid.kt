// Diver. An album: all of its pictures and videos side by side, small, each with a tick.
package com.yrs.diver

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.view.View
import android.view.ViewGroup

@android.annotation.SuppressLint("ViewConstructor")
class Grid(c: Context, things: List<Found>, private val changed: (Int) -> Unit) : ViewGroup(c) {
    private val tiles: List<Tile> = things.mapIndexed { i, f -> Tile(c, f, i) { tell() }.also { t -> addView(t) } }; private val gap = 6.dp; private val edge = 20.dp
    val chosen: List<Int> get() = tiles.indices.filter { tiles[it].on }
    init { tell() }
    private fun tell() { changed(tiles.count { it.on }) }
    private fun side(w: Int) = (w - 2 * edge - 2 * gap) / 3
    override fun onMeasure(w: Int, h: Int) { val x = MeasureSpec.getSize(w); val s = side(x); val m = MeasureSpec.makeMeasureSpec(s, MeasureSpec.EXACTLY); for (t in tiles) t.measure(m, m); val r = (tiles.size + 2) / 3; setMeasuredDimension(x, 4.dp + r * s + (r - 1) * gap) }
    override fun onLayout(c: Boolean, l: Int, t: Int, r: Int, b: Int) { val s = side(r - l); tiles.forEachIndexed { i, v -> val x = edge + i % 3 * (s + gap); val y = 4.dp + i / 3 * (s + gap); v.layout(x, y, x + s, y + s) } }

    private class Tile(c: Context, private val f: Found, private val n: Int, changed: () -> Unit) : View(c) {
        var on = true; private var art: Bitmap? = null; private var paint: Paint? = null
        init { isClickable = true; isFocusable = true; say(); setOnClickListener { on = !on; say(); animate().alpha(if (on) 1f else 0.4f).setDuration(120).start(); invalidate(); knock(); changed() }; load() }
        private fun say() { contentDescription = "${if (f.photo != null) "Picture" else "Video"} ${n + 1}, ${if (on) "chosen" else "left out"}"; isSelected = on }
        private fun load() = Tube.crew.execute { try {
            val b = Tube.picture(f.song.art) ?: return@execute; val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }; BitmapFactory.decodeByteArray(b, 0, b.size, o); val want = 120.dp; var k = 1; while (minOf(o.outWidth, o.outHeight) / (k * 2) >= want) k *= 2
            val i = BitmapFactory.decodeByteArray(b, 0, b.size, BitmapFactory.Options().apply { inSampleSize = k }); post { art = i; paint = null; invalidate() } } catch (_: Exception) {} }
        override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) { paint = null }
        override fun onDraw(c: Canvas) {
            val s = width.toFloat(); val r = 12f.dp; val b = art
            if (b == null) c.drawRoundRect(0f, 0f, s, s, r, r, none) else { val p = paint ?: Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { val k = s / minOf(b.width, b.height); shader = BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(Matrix().apply { setScale(k, k); postTranslate((s - b.width * k) / 2, (s - b.height * k) / 2) }) } }.also { paint = it }; c.drawRoundRect(0f, 0f, s, s, r, r, p) }
            val x = s - 20f.dp; val y = 20f.dp; if (on) { c.drawCircle(x, y, 12f.dp, blue); c.save(); c.translate(x - 6f.dp, y - 5f.dp); c.drawPath(tick, ink); c.restore() } else { c.drawCircle(x, y, 12f.dp, dark); c.drawCircle(x, y, 11f.dp, ring) }
            if (f.photo == null) { val t = if (f.song.secs > 0) "${f.song.secs / 60}:${(f.song.secs % 60).toString().padStart(2, '0')}" else "Video"; c.drawText(t, 9f.dp, s - 10f.dp, word) }
        }
    }
    private companion object {
        val none by lazy { Look.fill(0xff20262e.toInt()) }; val blue by lazy { Look.fill(Look.BLUE) }; val dark by lazy { Look.fill(0x66000000) }; val ring by lazy { Look.line(0xffffffff.toInt(), 2f, true) }; val ink by lazy { Look.line(Look.INK, 2f, false) }
        val word by lazy { Look.text(13f, 0xffffffff.toInt(), 600, figures = true).apply { setShadowLayer(4f.dp, 0f, 1f.dp, 0xcc000000.toInt()) } }; val tick by lazy { Path().apply { moveTo(1.2f.dp, 5f.dp); lineTo(4.6f.dp, 8.4f.dp); lineTo(10.8f.dp, 1.4f.dp) } }
    }
}
/** The blue button under an album. */
class Go(c: Context) : View(c) {
    var say = ""; set(v) { field = v; contentDescription = v; invalidate() }
    private val p = Look.text(17.5f, Look.INK, 600); private val f = Look.fill(Look.BLUE)
    init { isClickable = true; isFocusable = true }
    override fun setEnabled(on: Boolean) { super.setEnabled(on); alpha = if (on) 1f else 0.4f }
    override fun dispatchSetPressed(on: Boolean) { animate().scaleX(if (on) 0.975f else 1f).scaleY(if (on) 0.975f else 1f).setDuration(if (on) 60 else 180).start() }
    override fun onDraw(c: Canvas) { c.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), 17f.dp, 17f.dp, f); c.drawText(say, (width - p.measureText(say)) / 2, Look.mid(p, height / 2f), p) }
}
