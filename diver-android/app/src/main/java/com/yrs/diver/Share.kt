// Diver. Shared from another app: a small card over that app, and nothing else. "Diver" takes the sound at once, "Diver Video" asks how good.
package com.yrs.diver

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Outline
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewOutlineProvider
import android.view.WindowInsets
import android.widget.FrameLayout

class Share : Activity() {
    private lateinit var root: FrameLayout; private var card: FrameLayout? = null; private var row: Row? = null; private var sheet: Sheet? = null; private var job: Job? = null; private var top = 0; private var low = 0; private val stop = Stop(); private var leaving = false
    private val heard: () -> Unit = { look() }

    override fun onCreate(b: Bundle?) {
        super.onCreate(b); Look.open(this); Jobs.open(this)
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false); if (Build.VERSION.SDK_INT < 35) @Suppress("DEPRECATION") { window.statusBarColor = 0; window.navigationBarColor = 0 }; window.isNavigationBarContrastEnforced = false
        root = FrameLayout(this); setContentView(root); root.setOnClickListener { away() }
        root.setOnApplyWindowInsetsListener { _, i ->
            if (Build.VERSION.SDK_INT >= 30) { val x = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()); top = x.top; low = x.bottom } else @Suppress("DEPRECATION") { top = i.systemWindowInsetTop; low = i.systemWindowInsetBottom }
            sheet?.edge(top, low); card?.let { (it.layoutParams as FrameLayout.LayoutParams).bottomMargin = maxOf(low + 10.dp, 24.dp); it.requestLayout() }; i }
        val film = intent.component?.className?.endsWith("Film") == true; val t = listOf(intent.getStringExtra(Intent.EXTRA_TEXT), intent.getStringExtra(Intent.EXTRA_SUBJECT), intent.dataString).joinToString(" ") { it ?: "" }; val id = Sites.find(t)
        val s = Sheet(this, if (film) 0x99000000.toInt() else 0x66000000); s.away = ::away; sheet = s; root.addView(s, FrameLayout.LayoutParams(-1, -1))
        if (id == null) { s.word(if (t.contains("youtu")) "Share one video, not a list" else "Diver doesn’t know that link"); return }
        s.word(if (film) "One moment" else "Downloading", true)
        Tube.crew.execute {
            try { val f = Sites.look(id, stop); val other = f.site != Site.YOUTUBE; if (other) Sites.measure(f, stop); runOnUiThread { if (!leaving) { val one = f.sole; val l = if (f.films.isEmpty()) emptyList() else Play.picks(f)
                if (one != null) take(Jobs.get(f.song, one, if (one == PICS) "picture" else "", if (one == PICS) listOf(0) else emptyList())) else if (f.things.isNotEmpty()) s.album(f) { x -> take(Jobs.get(f.song, PICS, f.said(x), x)) }
                else if (!film && !(other && f.aac == null && f.films.all { it.mute })) take(Jobs.get(f.song, 0)) else if (other && l.size == 1) take(Jobs.get(f.song, l[0].kind.itag, l[0].label)) else s.show(f, false) { itag, label -> take(Jobs.get(f.song, itag, label)) } } } }
            catch (e: Exception) { if (!stop.asked) runOnUiThread { s.word(why(e)) } }
        }
    }
    /** From here on it goes by itself; the card only shows it. */
    private fun take(j: Job) {
        job = j; Jobs.heard.add(heard); val s = sheet; val c = FrameLayout(this); card = c; val r = Row(this, 20f, 22f, 96); row = r; r.saved = "Saved"; r.job = j; r.isClickable = true; r.open = { if (j.state == State.WRONG) Jobs.again(j) else if (j.state == State.DONE) { play(j); finish() } }
        c.setBackgroundColor(0xff111418.toInt()); c.clipToOutline = true; c.outlineProvider = object : ViewOutlineProvider() { override fun getOutline(v: View, o: Outline) = o.setRoundRect(0, 0, v.width, v.height, 26f.dp) }; c.addView(r, FrameLayout.LayoutParams(-1, 96.dp))
        root.addView(c, FrameLayout.LayoutParams(-1, 96.dp, Gravity.BOTTOM).apply { setMargins(12.dp, 0, 12.dp, maxOf(low + 10.dp, 24.dp)) }); c.alpha = 0f; c.animate().alpha(1f).setDuration(140).start()
        s?.leave {}; sheet = null; shade(0x66, 140); look()
        // a video takes longer than anybody wants to look at a card
        root.postDelayed({ if (job?.state != State.WRONG) away() }, if (j.film || j.pics && j.picks.size > 4) 3500 else 9000)
    }
    private fun shade(to: Int, ms: Long) { val from = root.background?.alpha ?: 0; val d = android.graphics.drawable.ColorDrawable(0xff000000.toInt()).apply { alpha = from }; root.background = d; android.animation.ValueAnimator.ofInt(from, to).setDuration(ms).apply { addUpdateListener { d.alpha = it.animatedValue as Int } }.start() }
    private var over = false
    private fun look() { row?.look(); if (job?.state == State.DONE && !over) { over = true; row?.knock(); root.postDelayed({ away() }, 1000) } }
    private fun away() {
        if (leaving) return; leaving = true; if (job == null) stop.now(); val c = card; if (c != null) shade(0, 180)
        if (c != null) c.animate().translationY(c.height + 60f.dp + low).setDuration(200).setInterpolator(android.view.animation.AccelerateInterpolator(1.4f)).withEndAction { finish(); still() }.start() else sheet?.leave { finish(); still() } ?: finish()
    }
    @Suppress("DEPRECATION") private fun still() { if (Build.VERSION.SDK_INT >= 34) overrideActivityTransition(OVERRIDE_TRANSITION_CLOSE, 0, 0) else overridePendingTransition(0, 0) }
    override fun onDestroy() { super.onDestroy(); Jobs.heard.remove(heard); if (job == null) stop.now() }
}
