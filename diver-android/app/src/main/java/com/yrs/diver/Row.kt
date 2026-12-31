// Diver. One download. While it is on its way its cover lies under blue water, and comes up as the download does.
package com.yrs.diver

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Shader
import android.os.Bundle
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.util.LruCache
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo

class Row(c: Context, private val left: Float = 24f, private val right: Float = 24f, private val high: Int = 78) : View(c) {
    /** What stands there, without a download: a song somebody still chooses something of. */
    var song: Song? = null; set(v) { if (field?.id != v?.id) { field = v; job = null; load() }; field = v; look() }
    var job: Job? = null; set(v) { if (field !== v) { val same = field?.song?.id == v?.song?.id; field = v; asked = false; seen = if (v?.state == State.DONE) 1f else v?.part?.toFloat() ?: 0f; if (!same || art == null) load() }; look() }
    /** The line for a finished one; the share card says it is saved. */
    var saved: String? = null; var open: (() -> Unit)? = null; var off: (() -> Unit)? = null; var hold: (() -> Boolean)? = null
    var asked = false; set(v) { if (field != v) { field = v; words(); invalidate() } }
    var shrink = 1f; set(v) { field = v; requestLayout() }

    private var art: Bitmap? = null; private var dry: Paint? = null; private var wet: Paint? = null; private var seen = 0f; private var name = ""; private var who = ""; private var side = ""; private var two: StaticLayout? = null; private var cut = ""; private var cut2 = ""; private var press = false; private var x0 = 0f; private var last = 0L
    private val key get() = job?.song?.id ?: song?.id

    init { isClickable = true; isLongClickable = true; isFocusable = true; setOnClickListener { if (asked && x0 > width - 116f.dp) off?.invoke() else open?.invoke() }; setOnLongClickListener { hold?.invoke() ?: false } }

    // ---- the cover ----

    private fun load() {
        val k = key; art = k?.let { kept.get(it) }; paint(); if (k == null || art != null) return
        val j = job; val s = j?.song ?: song!!
        Tube.crew.execute {
            val f = Jobs.small("$k-"); val b = try { if (f.exists()) BitmapFactory.decodeFile(f.path) else (Tube.picture(s.cover(224))?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }?.let { Jobs.square(it, 224) }) } catch (_: Exception) { null }
            if (b != null) { kept.put(k, b); post { if (key == k) { art = b; paint(); invalidate() } } }
        }
    }
    private fun paint() {
        val b = art; if (b == null) { dry = null; wet = null; return }
        val s = 56f.dp; val m = Matrix().apply { setScale(s / b.width, s / b.height) }; dry = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { shader = BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(m) } }
        wet = if (job?.state == State.DONE || job == null) null else sunk(b)
    }
    /** The same cover under water: blue, and only every other line of it. */
    private fun sunk(b: Bitmap): Paint {
        val n = 56.dp; val o = Bitmap.createBitmap(n, n, Bitmap.Config.ARGB_8888); val c = Canvas(o); c.drawRect(0f, 0f, n.toFloat(), n.toFloat(), dry!!)
        c.drawRect(0f, 0f, n.toFloat(), n.toFloat(), Paint().apply { shader = LinearGradient(0f, 0f, 0f, n.toFloat(), 0xff17a9ff.toInt(), 0xff0a3cf0.toInt(), Shader.TileMode.CLAMP); xfermode = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY) })
        val k = Look.fill(0xff000000.toInt()); var y = 5; while (y < 56) { c.drawRect(0f, y.toFloat().dp, n.toFloat(), (y + 3f).dp, k); y += 8 }
        return Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = BitmapShader(o, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP) }
    }

    // ---- what is said ----

    /** What was said last, and when: the screen is drawn only when something on it is different. Drawn all the time, it takes the processor from the download, and halves its speed. */
    private var drawn: Any? = null; private var told = 0L
    fun look() {
        val j = job; val s = j?.song ?: song ?: return; val m = listOf(j, j?.state, j?.why, j?.size, s, saved, art); val t = System.nanoTime()
        if (m == drawn) { if (j?.state != State.GO) return; val far = Math.abs(j.part.toFloat() - seen) * 56f.dp; if (far >= 5f) invalidate(); if (t - told < 250_000_000) return; if (far >= 1f) invalidate() }
        drawn = m; told = t; val a = who + side; name = s.name; side = ""; two = null
        val by = listOf(s.artist, if (j == null) "" else s.album).filter { it.isNotEmpty() }.joinToString(", ")
        who = when (j?.state) {
            null -> if (Site.of(s.id) != Site.YOUTUBE) listOf(by, Site.of(s.id).says).filter { it.isNotEmpty() }.joinToString(", ") else by; State.WAIT -> "Waiting"
            State.GO -> if (j.pics) { side = "${(j.part * 100).toInt()}%"; "${j.site.says}, " + if (j.picks.size > 1) "${j.got.size} of ${j.picks.size}" else j.label.ifEmpty { "picture" } } else { side = "${(j.part * 100).toInt()}%"; val b = j.fetch?.bytes ?: 0; if (j.film) "Video, ${j.label}" + (if (b > 0) ", ${(b shr 20)} of ${size(j.size)}" else "") else if (j.size > 12 shl 20 && b > 0) "${b shr 20} of ${size(j.size)}" else "Downloading" }
            State.DONE -> saved ?: if (j.pics) "${j.site.says}, ${j.label}" else if (j.film && j.site != Site.YOUTUBE) "${j.site.says}, " + (if (j.label.isEmpty() || j.label == "Video") "video" else "video ${j.label}") else if (j.site != Site.YOUTUBE) by.ifEmpty { j.site.says } else if (j.film) listOf(s.artist, "video ${j.label}").filter { it.isNotEmpty() }.joinToString(", ") else by
            State.WRONG -> j.why + ". Tap to try again"
        }
        if (j != null && j.state != State.DONE && wet == null && art != null) paint()
        if (j?.state == State.GO && a == who + side) return
        words(); contentDescription = listOf(name, who, side, if (j?.state == State.DONE) "downloaded" else "").filter { it.isNotEmpty() }.joinToString(", "); invalidate()
    }
    private fun words() {
        if (width == 0) return; val room = width - (left + 72).dp - (if (asked) 116f else right + if (job == null) 0f else 52f).dp
        cut = TextUtils.ellipsize(name, big, room, TextUtils.TruncateAt.END).toString(); cut2 = TextUtils.ellipsize(who, small, room, TextUtils.TruncateAt.END).toString()
        two = if (job?.state == State.WRONG && !asked) StaticLayout.Builder.obtain(who, 0, who.length, small, (width - (left + 72 + right).dp).toInt()).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END).setAlignment(Layout.Alignment.ALIGN_NORMAL).build() else null
    }
    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) { words() }
    override fun onMeasure(w: Int, h: Int) { setMeasuredDimension(MeasureSpec.getSize(w), (high.dp * shrink).toInt()) }

    override fun onDraw(c: Canvas) {
        val h = high.dp.toFloat(); val j = job; val x = left.dp; val y = (h - 56f.dp) / 2; val s = 56f.dp; val r = 9f.dp
        // the cover, and the water over it
        val to = if (j == null || j.state == State.DONE) 1f else j.part.toFloat(); val now = System.nanoTime(); val dt = ((now - last) / 1e9f).coerceIn(0f, 0.05f); last = now
        if (seen < to) { seen = if ((to - seen) * s < 5f) to else seen + (to - seen) * (1 - Math.exp(-dt * 9.0).toFloat()).coerceAtLeast(0.01f) } else seen = to
        c.save(); c.translate(x, y); if (j?.state == State.WAIT) c.saveLayerAlpha(0f, 0f, s, s, 153)
        val d = dry; if (d == null) c.drawRoundRect(0f, 0f, s, s, r, r, none) else if (seen >= 1f || wet == null) c.drawRoundRect(0f, 0f, s, s, r, r, d) else {
            val e = seen * s; c.save(); c.clipRect(0f, 0f, s, e); c.drawRoundRect(0f, 0f, s, s, r, r, d); c.restore(); c.save(); c.clipRect(0f, e, s, s); c.drawRoundRect(0f, 0f, s, s, r, r, wet!!); c.restore() }
        if (j?.state == State.WAIT) c.restore(); c.restore()
        // its names
        val dim = if (asked) 115 else if (press) 153 else 255; big.alpha = dim; small.alpha = dim; val tx = x + 72f.dp; val t = two
        c.drawText(cut, tx, h / 2 - (if (t != null && t.lineCount > 1) 14f else 5.5f).dp, big)
        if (t != null) { c.save(); c.translate(tx, h / 2 + (if (t.lineCount > 1) -7f else 2f).dp); t.draw(c); c.restore() } else c.drawText(cut2, tx, h / 2 + 16f.dp, small)
        big.alpha = 255; small.alpha = 255
        // how far it is
        val e = width - right.dp
        if (asked) { val w = 86f.dp; val l = width - 18f.dp - w; c.drawRoundRect(l, h / 2 - 22f.dp, l + w, h / 2 + 22f.dp, 12f.dp, 12f.dp, bad); val k = if (j?.state == State.WAIT || j?.state == State.GO) "Cancel" else "Delete"; c.drawText(k, l + w / 2, Look.mid(del, h / 2), del) }
        else if (j?.state == State.GO) c.drawText(side, e, Look.mid(num, h / 2), num)
        else if (j?.state == State.DONE) { c.save(); c.translate(e - 20f.dp, h / 2 - 8f.dp); c.drawPath(tick, mark); c.restore() }
        if (seen < to) postInvalidateOnAnimation()
    }

    @android.annotation.SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean { x0 = e.x; val p = e.actionMasked == MotionEvent.ACTION_DOWN || (press && e.actionMasked == MotionEvent.ACTION_MOVE); if (p != press) { press = p; invalidate() }; return super.onTouchEvent(e) }
    override fun onInitializeAccessibilityNodeInfo(i: AccessibilityNodeInfo) { super.onInitializeAccessibilityNodeInfo(i); if (off != null && job != null) i.addAction(AccessibilityNodeInfo.AccessibilityAction(R.id.off, if (job?.state == State.GO || job?.state == State.WAIT) "Cancel" else "Delete")) }
    override fun performAccessibilityAction(a: Int, b: Bundle?): Boolean { if (a == R.id.off) { off?.invoke(); return true }; return super.performAccessibilityAction(a, b) }

    companion object {
        private val kept = LruCache<String, Bitmap>(80)
        fun forget(id: String) { kept.remove(id) }
        private val big: TextPaint by lazy { Look.text(16.5f, 0xffffffff.toInt(), 500) }; private val small by lazy { Look.text(14f, Look.GREY) }
        private val num by lazy { Look.text(14f, Look.BLUE, figures = true).apply { textAlign = Paint.Align.RIGHT } }; private val del by lazy { Look.text(15.5f, Look.RED, 600).apply { textAlign = Paint.Align.CENTER } }
        private val bad by lazy { Look.fill(Look.DARKRED) }; private val none by lazy { Look.fill(0xff0b0e13.toInt()) }; private val mark by lazy { Look.line(Look.BLUE, 2.6f, false) }
        private val tick by lazy { Path().apply { moveTo(2f.dp, 8f.dp); lineTo(7f.dp, 13f.dp); lineTo(18f.dp, 2f.dp) } }
    }
}
