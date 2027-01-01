// Pearl outside the app. Lives beside the player: hears what changes, and brings the widgets along.
package com.dn0ne.player.out

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.media3.common.C
import androidx.media3.common.Player
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.Ear
import com.dn0ne.player.rests
import com.dn0ne.player.ui.Saver
import com.dn0ne.player.ui.Names
import com.dn0ne.player.ui.pick
import com.dn0ne.player.ui.square
import androidx.compose.ui.graphics.toArgb
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class Front(
    private val ctx: Context, private val player: Player, private val library: TrackRepository,
    private val settings: Settings, private val repost: () -> Unit,
) {
    private val scope: CoroutineScope = MainScope()
    private val hand = Handler(Looper.getMainLooper())
    private val keys = ctx.getSystemService(KeyguardManager::class.java)
    private val power = ctx.getSystemService(PowerManager::class.java)
    @Volatile var now: Now? = Now.kept(ctx)
        private set

    private var known = ""                                          // the song whose colour has been found
    private var shown = ""                                          // what the widgets' pictures were made for
    private var job: Job? = null
    private var early: Job? = null
    private val accents = ConcurrentHashMap<String, Int>()

    private fun locked() = !power.isInteractive || keys.isKeyguardLocked

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { swap(); if (locked()) hand.removeCallbacks(walk) else catchUp() }
    }

    /** Locked, with only Pearl's own widget wanted there: the phone's player has to go for that long. */
    fun quiet() = !settings.phonePlayerWhenLocked && locked()
    private var wasQuiet = false
    private fun swap() { val q = quiet(); if (q != wasQuiet) { wasQuiet = q; repost() } }

    fun start() {
        ContextCompat.registerReceiver(ctx, screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_USER_PRESENT)
        }, ContextCompat.RECEIVER_NOT_EXPORTED)
        scope.launch { combine(settings.cleanNames, settings.useAlbumArtColor) { clean, _ -> Names.clean = clean }.collect { known = ""; shown = ""; accents.clear(); Widgets.forget(); follow() } }
        scope.launch { settings.batterySaver.collect { Saver.on = it; Ear.deaf = it; rests(player, it) } }
        // if Pearl was stopped in the middle of a song, the widgets may still say it plays
        // (not at once: it may be that very widget that has just woken it)
        hand.postDelayed({ if (player.mediaItemCount == 0) truth.run() }, 700)
        player.addListener(object : Player.Listener {
            override fun onEvents(p: Player, events: Player.Events) {
                if (events.containsAny(Player.EVENT_IS_PLAYING_CHANGED, Player.EVENT_PLAY_WHEN_READY_CHANGED, Player.EVENT_PLAYBACK_STATE_CHANGED, Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_POSITION_DISCONTINUITY, Player.EVENT_REPEAT_MODE_CHANGED, Player.EVENT_TIMELINE_CHANGED)) follow()
            }
        })
    }

    fun stop() {
        runCatching { ctx.unregisterReceiver(screen) }
        hand.removeCallbacksAndMessages(null)
        // the note says paused; the widgets should too
        now?.copy(position = now!!.moment(), playing = false)?.let { Now.keep(ctx, it); Widgets.touch(ctx, it, Widgets.ids(ctx)) }
        scope.cancel()
        Widgets.forget()
    }

    /** Already so while the song is still being opened: the button answers the finger. */
    private fun playing() = player.playWhenReady && (player.playbackState == Player.STATE_READY || player.playbackState == Player.STATE_BUFFERING)

    private fun Now.live() = copy(playing = playing(), position = player.currentPosition, at = SystemClock.elapsedRealtime())

    /** Reads the player; what costs time is done aside, and only for a new song. */
    private fun follow() {
        val id = player.currentMediaItem?.mediaId ?: return
        val before = now
        if (before?.song == id) show(before.live())
        if (known == id) return
        job?.cancel()
        job = scope.launch {
            val fresh = read(id) ?: return@launch
            if (player.currentMediaItem?.mediaId != id) return@launch
            known = id
            show(fresh.live())
            ahead()
        }
    }

    private suspend fun read(id: String): Now? = withContext(Dispatchers.IO) {
        val plain = Now.of(library.find(id) ?: return@withContext null, PLAIN, false, 0L)
        val accent = if (!settings.useAlbumArtColor.value) PLAIN else accents.getOrPut(id) { face(ctx, plain, 128).cover?.let { pick(square(it, 64)).toArgb() } ?: PLAIN }
        plain.copy(accent = accent)
    }

    /** The next song's picture, while this one has just begun and nobody is waiting. */
    private fun ahead() {
        early?.cancel()
        early = scope.launch {
            delay(1_200)
            val i = player.nextMediaItemIndex
            if (i == C.INDEX_UNSET || Widgets.ids(ctx).isEmpty()) return@launch
            val id = player.getMediaItemAt(i).mediaId
            if (id == player.currentMediaItem?.mediaId) return@launch
            val next = read(id) ?: return@launch
            withContext(Dispatchers.IO) { Widgets.prepare(ctx, next) }
        }
    }

    private fun key(n: Now) = "${n.look}|${n.accent}"

    private fun show(n: Now) {
        val same = now?.song == n.song
        now = n
        Now.keep(ctx, n)
        val ids = Widgets.ids(ctx)
        if (ids.isNotEmpty()) {
            if (same) Widgets.touch(ctx, n, ids)
            if (shown != key(n)) { shown = key(n); scope.launch(Dispatchers.IO) { Widgets.busy().let { if (it > 0) delay(it + 60) }; Widgets.draw(ctx, now, ids) } }
        }
        hand.removeCallbacks(walk)
        if (n.playing && !locked() && !covered) hand.postDelayed(walk, pace())
    }

    /** A widget's switch was turned: it is left alone for a moment, and then told how things really are. */
    fun turned(id: Int) {
        Widgets.hold(id)
        hand.removeCallbacks(truth); hand.postDelayed(truth, Widgets.HOLD + 30)
    }

    /** How long until the line has moved by a dot. The battery saver lets it stand for longer. */
    private fun pace() = Widgets.step(ctx).let { if (Saver.on) maxOf(it, 20_000L) else it }

    private val truth = Runnable { now?.let { n -> Widgets.touch(ctx, if (player.currentMediaItem?.mediaId == n.song) n.live() else n.copy(playing = playing()), Widgets.ids(ctx)) } }

    /** Somebody may be looking at the widgets again. */
    private fun catchUp() { hand.removeCallbacks(walk); if (now?.playing == true && !locked()) walk.run() }

    /** Pearl itself is on the screen: whatever lies under it need not move. */
    fun covered(on: Boolean) { hand.post { if (covered != on) { covered = on; if (on) hand.removeCallbacks(walk) else catchUp() } } }
    private var covered = inFront

    /** A widget was just put on the screen: from now on there is a line to move. */
    fun appeared() { hand.post { hand.removeCallbacks(walk); if (now?.playing == true && !locked() && !covered) hand.postDelayed(walk, pace()) } }

    private val walk = object : Runnable { override fun run() { step(); if (now?.playing == true && !locked() && !covered && Widgets.ids(ctx).isNotEmpty()) hand.postDelayed(this, pace()) } }

    /** The line moves on, but only while someone could be looking. */
    private fun step() {
        val n = now ?: return
        if (!n.playing || locked()) return
        val ids = Widgets.ids(ctx)
        if (ids.isNotEmpty()) Widgets.move(ctx, n, ids)
    }

    companion object {
        private const val PLAIN = 0xFFF2A27A.toInt()
        /** Is Pearl's own screen in front? Also known before there is a player. */
        @Volatile var inFront = false
    }
}
