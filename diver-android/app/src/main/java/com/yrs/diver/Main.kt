// Diver. One screen: the name, one button, and the downloads.
package com.yrs.diver

import android.animation.ValueAnimator
import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Path
import android.os.Build
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.widget.AbsListView
import android.widget.BaseAdapter
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.ListView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher

class Main : Activity() {
    private lateinit var root: FrameLayout; private lateinit var home: Home; private var sheet: Sheet? = null; private var top = 0; private var low = 0; private var asking: Stop? = null
    private val heard = { home.look() }; private var back: Any? = null

    override fun onCreate(b: Bundle?) {
        val t0 = System.nanoTime(); super.onCreate(b); Look.open(this); Jobs.open(this)
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false); if (Build.VERSION.SDK_INT < 35) @Suppress("DEPRECATION") { window.statusBarColor = 0; window.navigationBarColor = 0 }; window.isNavigationBarContrastEnforced = false
        root = FrameLayout(this); home = Home(this, ::paste, ::speed); root.addView(home, FrameLayout.LayoutParams(-1, -1)); setContentView(root)
        root.setOnApplyWindowInsetsListener { _, i ->
            if (Build.VERSION.SDK_INT >= 30) { val x = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()); top = x.top; low = x.bottom } else @Suppress("DEPRECATION") { top = i.systemWindowInsetTop; low = i.systemWindowInsetBottom }
            home.edge(top, low); sheet?.edge(top, low); i }
        Tube.crew.execute { offer(this) }
        made = (System.nanoTime() - t0) / 1_000_000; Probe.start(this, intent)
    }
    companion object { internal var made = 0L }
    override fun onNewIntent(i: Intent) { super.onNewIntent(i); Probe.start(this, i) }
    override fun onStart() { super.onStart(); Jobs.heard.add(heard); Jobs.back(); home.fill() }
    override fun onStop() { super.onStop(); Jobs.heard.remove(heard) }
    override fun onResume() { super.onResume(); Tube.warm() }

    /** What was copied, if it is a link; then what can be had of it. */
    fun paste() {
        val c = getSystemService(ClipboardManager::class.java).primaryClip; val t = if (c != null && c.itemCount > 0) c.getItemAt(0).coerceToText(this)?.toString() ?: "" else ""; val id = Sites.find(t)
        if (id == null) { home.thump(); home.note(if (t.isBlank()) "Copy a link first" else if (t.contains("youtu") && t.contains("list=")) "That is a playlist. Copy one video’s link" else "Diver doesn’t know that link"); return }
        home.knock(); choose(id)
    }
    private fun choose(id: String) {
        if (sheet != null) return; val s = Sheet(this, 0xaa000000.toInt()); sheet = s; s.edge(top, low); s.word("One moment", true); s.away = ::shut; root.addView(s, FrameLayout.LayoutParams(-1, -1)); catchBack(true); val stop = Stop(); asking = stop
        Tube.crew.execute {
            try { val f = Sites.look(id, stop); if (f.site != Site.YOUTUBE) Sites.measure(f, stop); runOnUiThread { if (sheet === s && !s.gone) {
                fun take(itag: Int, label: String, picks: List<Int> = emptyList()) { Jobs.get(f.song, itag, label, picks); home.top(); shut() }
                val one = f.sole; if (one != null) { home.knock(); take(one, if (one == PICS) "picture" else "", if (one == PICS) listOf(0) else emptyList()) } else if (f.things.isNotEmpty()) s.album(f) { l -> take(PICS, f.said(l), l) } else { Jobs.early(f); s.show(f, true) { itag, label -> take(itag, label) } } } } }
            catch (e: Exception) { if (!stop.asked) runOnUiThread { s.word(why(e)) } }
        }
    }
    /** Held at the top: why is it slow? */
    private fun speed() {
        if (sheet != null) return; val s = Sheet(this, 0xaa000000.toInt()); sheet = s; s.edge(top, low); s.word("Testing your internet", true); s.away = ::shut; root.addView(s, FrameLayout.LayoutParams(-1, -1)); catchBack(true)
        Tube.crew.execute { val t = try { Speed.run(this) { x -> runOnUiThread { s.word(x, !x.contains("Copied")) } } } catch (e: Exception) { "Diver: $e".also { runOnUiThread { s.word(why(e)) } } }; android.util.Log.i("diver", t); runOnUiThread { getSystemService(ClipboardManager::class.java).setPrimaryClip(android.content.ClipData.newPlainText("Diver", t)) } }
    }
    private fun shut() { val s = sheet ?: return; asking?.now(); asking = null; Jobs.notEarly(); catchBack(false); s.leave { if (sheet === s) sheet = null }; sheet = null }

    // back closes the sheet first
    private fun catchBack(on: Boolean) {
        if (Build.VERSION.SDK_INT < 33) return
        if (on) { val c = OnBackInvokedCallback { shut() }; back = c; onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, c) } else { (back as? OnBackInvokedCallback)?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }; back = null }
    }
    @Deprecated("for older phones") override fun onBackPressed() { if (sheet != null) shut() else @Suppress("DEPRECATION") super.onBackPressed() }
}
/** Both ways of sharing stand in Android's share menu by themselves, not behind one Diver. */
fun offer(c: Context) {
    try {
        val m = c.getSystemService(android.content.pm.ShortcutManager::class.java); val i = Intent(Intent.ACTION_MAIN).setClassName(c, "com.yrs.diver.Main")
        fun one(id: String, name: String, n: Int) = android.content.pm.ShortcutInfo.Builder(c, id).setShortLabel(name).setIcon(android.graphics.drawable.Icon.createWithResource(c, R.mipmap.icon)).setCategories(setOf("com.yrs.diver.$id")).setIntent(i).setRank(n).setLongLived(true).build()
        m.dynamicShortcuts = listOf(one("SOUND", "Diver Sound", 0), one("FILM", "Diver Video", 1))
    } catch (e: Exception) { android.util.Log.w("diver", "share menu: $e") }
}
fun why(e: Exception) = when (e) { is Trouble -> e.message ?: "It didn’t work"; is NoRoad -> "No internet"; is java.io.IOException -> "No answer. Try again"; else -> "It didn’t work" }
fun Activity.play(j: Job) {
    val u = j.uri ?: return
    try { startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(u, contentResolver.getType(u) ?: if (j.pics) "image/*" else if (j.film) "video/mp4" else "audio/*").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
}

/** The big blue button. */
class Paste(c: Context) : View(c) {
    private val p = Look.text(18f, Look.INK, 600); private val l = Look.line(Look.INK, 1.85f, true); private val f = Look.fill(Look.BLUE)
    private val chain = Path().apply { val k = 20f / 24; fun m(x: Float, y: Float) = moveTo((x * k).dp, (y * k).dp)
        fun t(x: Float, y: Float) = lineTo((x * k).dp, (y * k).dp)
        fun arc(cx: Float, cy: Float, from: Float) = arcTo(((cx - 4.95f) * k).dp, ((cy - 4.95f) * k).dp, ((cx + 4.95f) * k).dp, ((cy + 4.95f) * k).dp, from, 180f, false)
        m(9f, 15f); t(15f, 9f); m(10.5f, 6.5f); t(12.5f, 4.5f); arc(16f, 8f, 225f); t(17.5f, 13.5f); m(13.5f, 17.5f); t(11.5f, 19.5f); arc(8f, 16f, 45f); t(6.5f, 10.5f) }
    init { isClickable = true; isFocusable = true; contentDescription = "Paste link" }
    override fun dispatchSetPressed(on: Boolean) { animate().scaleX(if (on) 0.975f else 1f).scaleY(if (on) 0.975f else 1f).alpha(if (on) 0.85f else 1f).setDuration(if (on) 60 else 180).start() }
    override fun onDraw(c: Canvas) {
        c.drawRoundRect(0f, 0f, width.toFloat(), height.toFloat(), 18f.dp, 18f.dp, f); val t = "Paste link"; val w = 30f.dp + p.measureText(t); val x = (width - w) / 2
        c.save(); c.translate(x, height / 2f - 10f.dp); c.drawPath(chain, l); c.restore(); c.drawText(t, x + 30f.dp, Look.mid(p, height / 2f), p)
    }
}

class Home(private val a: Activity, paste: () -> Unit, speed: () -> Unit) : ViewGroup(a) {
    private val word = ImageView(a); private val button = Paste(a); private val say = TextView(a); private val clear = TextView(a); private val list = ListView(a); private var up = 0; private var low = 0; private var note: String? = null; private var open: Job? = null; private var shown = ArrayList<Job>()
    private val rows = object : BaseAdapter() {
        override fun getCount() = shown.size; override fun getItem(p: Int) = shown[p]; override fun getItemId(p: Int) = shown[p].key.hashCode().toLong(); override fun hasStableIds() = true
        override fun getView(p: Int, v: View?, g: ViewGroup): View = ((v as? Row) ?: Row(a)).also { r -> val j = shown[p]; r.shrink = 1f; r.alpha = 1f; r.job = j; r.asked = open === j
            r.open = { if (open != null) shut() else if (j.state == State.WRONG) { r.knock(); Jobs.again(j) } else if (j.state == State.DONE) a.play(j) }
            r.hold = { shut(); open = j; r.asked = true; r.thump(); true }; r.off = { r.knock(); remove(j, r) } }
    }
    init {
        setBackgroundColor(0xff000000.toInt()); word.setImageResource(R.drawable.word); word.scaleType = ImageView.ScaleType.FIT_XY; word.contentDescription = "Diver"; word.setOnLongClickListener { word.thump(); speed(); true }
        say.typeface = Look.text(14f, 0).typeface; say.textSize = 14f; say.setTextColor(Look.QUIET); say.gravity = 16; clear.typeface = say.typeface; clear.textSize = 14f; clear.setTextColor(0xff9aa2ad.toInt()); clear.text = "Clear"; clear.gravity = 21; clear.setOnClickListener { clear.knock(); shut(); Jobs.clear() }
        list.divider = null; list.selector = android.graphics.drawable.ColorDrawable(0); list.isVerticalScrollBarEnabled = false; list.clipToPadding = false; list.adapter = rows; list.itemsCanFocus = true
        list.setOnScrollListener(object : AbsListView.OnScrollListener { override fun onScrollStateChanged(l: AbsListView, s: Int) { if (s == 1) shut() }; override fun onScroll(l: AbsListView, a: Int, b: Int, c: Int) {} })
        button.setOnClickListener { paste() }; for (v in listOf(list, word, button, say, clear)) addView(v); fill()
    }
    fun edge(t: Int, b: Int) { up = t; low = b; list.setPadding(0, 0, 0, b + 24.dp); requestLayout() }
    override fun onMeasure(w: Int, h: Int) {
        val x = MeasureSpec.getSize(w); val y = MeasureSpec.getSize(h); setMeasuredDimension(x, y); fun m(v: View, a: Int, b: Int) = v.measure(MeasureSpec.makeMeasureSpec(a, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(b, MeasureSpec.EXACTLY))
        val lw = minOf((x * 0.86f).toInt(), 380.dp); m(word, lw, lw * 272 / 864); m(button, minOf(x - 40.dp, 520.dp), 60.dp); m(say, x - 48.dp - 80.dp, 40.dp); m(clear, 80.dp, 44.dp); m(list, x, (y - from()).coerceAtLeast(0))
    }
    private fun from() = up + 20.dp + word.measuredHeight + 26.dp + 60.dp + 40.dp
    override fun onLayout(c: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val w = r - l; fun p(v: View, x: Int, y: Int) = v.layout(x, y, x + v.measuredWidth, y + v.measuredHeight)
        val y = up + 20.dp
        p(word, (w - word.measuredWidth) / 2, y); val z = y + word.measuredHeight + 26.dp; p(button, (w - button.measuredWidth) / 2, z); p(say, 24.dp, z + 64.dp); p(clear, w - 24.dp - 80.dp, z + 62.dp); p(list, 0, z + 100.dp)
    }

    fun fill() { shown = ArrayList(Jobs.list); rows.notifyDataSetChanged(); tell() }
    fun top() { list.setSelection(0) }
    fun look() { if (shown != Jobs.list) { if (open != null && open !in Jobs.list) open = null; fill() } else { for (i in 0 until list.childCount) (list.getChildAt(i) as? Row)?.look(); tell() } }
    fun note(s: String) { note = s; tell(); say.announceForAccessibility(s); removeCallbacks(quiet); postDelayed(quiet, 3500) }
    private val quiet = Runnable { note = null; tell() }
    private fun tell() {
        val n = Jobs.going; val t = note ?: if (n > 0) "Downloading $n" else if (shown.isEmpty()) "Copy a link, then paste it here" else "Latest"
        if (say.text.toString() != t) say.text = t; say.setTextColor(if (note != null) 0xffffffff.toInt() else Look.QUIET); val v = if (note == null && shown.any { it.state == State.DONE || it.state == State.WRONG }) VISIBLE else INVISIBLE; if (clear.visibility != v) clear.visibility = v
    }
    private fun shut() { if (open == null) return; open = null; for (i in 0 until list.childCount) (list.getChildAt(i) as? Row)?.asked = false }
    private fun remove(j: Job, r: Row) {
        open = null; r.asked = false
        ValueAnimator.ofFloat(1f, 0f).apply { duration = 200; interpolator = Look.soft; addUpdateListener { r.shrink = (it.animatedValue as Float).coerceAtLeast(0.01f); r.alpha = it.animatedValue as Float }; addListener(object : android.animation.AnimatorListenerAdapter() { override fun onAnimationEnd(a: android.animation.Animator) { Jobs.delete(j); fill() } }) }.start()
    }
    override fun onInterceptTouchEvent(e: MotionEvent): Boolean = false
}
