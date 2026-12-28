// Pearl outside the app. Lives beside the player: hears what changes, and brings the notification and the widgets along.
package com.dn0ne.player.out

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.core.content.ContextCompat
import androidx.media3.common.Player
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.Names
import com.dn0ne.player.ui.Painter
import com.dn0ne.player.ui.pick
import com.dn0ne.player.ui.square
import androidx.compose.ui.graphics.toArgb
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class Front(
    private val ctx: Context, private val player: Player, private val library: TrackRepository, private val lists: PlaylistRepository,
    private val settings: Settings, private val post: () -> Unit,
) {
    private val scope: CoroutineScope = MainScope()
    private val hand = Handler(Looper.getMainLooper())
    private val keys = ctx.getSystemService(KeyguardManager::class.java)
    private val power = ctx.getSystemService(PowerManager::class.java)
    val notice = Notice(ctx, { now }, ::locked)
    @Volatile var now: Now? = Now.kept(ctx)
        private set

    private var tracks: Map<String, Track> = emptyMap()
    private var loved: Set<String> = emptySet()
    private var face: Face? = null
    private var drawn = ""                                          // what the notification's pictures were made for
    private var shown = ""                                          // what the widgets' pictures were made for
    private var job: Job? = null

    private fun locked() = !power.isInteractive || keys.isKeyguardLocked

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) { swap(); if (i.action != Intent.ACTION_SCREEN_OFF) step() }
    }

    fun start() {
        ContextCompat.registerReceiver(ctx, screen, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_USER_PRESENT)
        }, ContextCompat.RECEIVER_NOT_EXPORTED)
        scope.launch { lists.getPlaylists().collect { all -> loved = all.firstOrNull { it.name == LOVED }?.trackList?.mapTo(HashSet()) { it.uri.toString() }.orEmpty(); follow() } }
        scope.launch { combine(settings.cleanNames, settings.useAlbumArtColor) { clean, _ -> Names.clean = clean }.collect { drawn = ""; shown = ""; follow() } }
        scope.launch { library.changes().collect { tracks = emptyMap() } }
        // if Pearl was stopped in the middle of a song, the widgets may still say it plays
        if (player.mediaItemCount == 0) now?.let { n -> Widgets.ids(ctx).takeIf { it.isNotEmpty() }?.let { Widgets.touch(ctx, n, it) } }
        player.addListener(object : Player.Listener {
            override fun onEvents(p: Player, events: Player.Events) {
                if (events.containsAny(Player.EVENT_IS_PLAYING_CHANGED, Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_POSITION_DISCONTINUITY, Player.EVENT_REPEAT_MODE_CHANGED, Player.EVENT_TIMELINE_CHANGED)) follow()
            }
        })
    }

    fun stop() {
        runCatching { ctx.unregisterReceiver(screen) }
        hand.removeCallbacksAndMessages(null)
        // the note says paused; the widgets should too
        now?.copy(position = now!!.moment(), playing = false)?.let { Now.keep(ctx, it); Widgets.touch(ctx, it, Widgets.ids(ctx)) }
        scope.cancel()
    }

    /** The phone was locked or opened: the other card. */
    private fun swap() {
        if (player.mediaItemCount == 0) return
        post()
        // with the old one still up for a breath, the song never disappears in between
        hand.postDelayed({ notice.tidy() }, 400)
    }

    private fun mode() = when (player.repeatMode) { Player.REPEAT_MODE_ONE -> PlaybackMode.RepeatOne; Player.REPEAT_MODE_ALL -> PlaybackMode.Repeat; else -> PlaybackMode.Off }

    /** Reads the player; what costs time is done aside, and only for a new song. */
    private fun follow() {
        val id = player.currentMediaItem?.mediaId ?: return
        val before = now
        if (before?.song == id && face != null) {
            show(before.copy(playing = player.isPlaying, loved = id in loved, mode = mode(), position = player.currentPosition, at = android.os.SystemClock.elapsedRealtime()))
            if (drawn == key(now!!)) return
        }
        job?.cancel()
        job = scope.launch {
            val track = withContext(Dispatchers.IO) {
                if (id !in tracks) tracks = library.getTracks().associateBy { it.uri.toString() }
                tracks[id]
            } ?: return@launch
            val fresh = Now.of(track, now?.accent ?: 0, player.isPlaying, id in loved, mode(), player.currentPosition)
            val px = (100 * ctx.resources.displayMetrics.density).toInt()
            val (f, accent, parts) = withContext(Dispatchers.IO) {
                val f = face(ctx, fresh, px)
                val c = if (settings.useAlbumArtColor.value) f.cover?.let { pick(square(it, 64)).toArgb() } else null
                val a = c ?: 0xFFF2A27A.toInt()
                Triple(f, a, Notice.parts(ctx, Painter(ctx), fresh.copy(accent = a), f))
            }
            if (player.currentMediaItem?.mediaId != id) return@launch
            val ready = fresh.copy(accent = accent, playing = player.isPlaying, loved = id in loved, mode = mode(), position = player.currentPosition, at = android.os.SystemClock.elapsedRealtime())
            face = f; notice.dress(parts); drawn = key(ready)
            show(ready)
            post()
            hand.postDelayed({ notice.tidy() }, 400)
        }
    }

    private fun key(n: Now) = "${n.look}|${n.accent}|${n.mode}"

    private fun show(n: Now) {
        val before = now
        now = n
        Now.keep(ctx, n)
        val ids = Widgets.ids(ctx)
        if (ids.isNotEmpty()) {
            if (shown != key(n)) { shown = key(n); scope.launch(Dispatchers.IO) { Widgets.draw(ctx, now, ids) } }
            else Widgets.touch(ctx, n, ids)
        }
        // the player itself reports starting and stopping; a heart or a jump in the song it does not
        if (before != null && before.song == n.song && notice.own()) post()
        hand.removeCallbacks(walk)
        if (n.playing) hand.postDelayed(walk, STEP)
    }

    private var steps = 0
    private val walk = object : Runnable { override fun run() { step(); if (now?.playing == true) hand.postDelayed(this, STEP) } }

    /** The line moves on, but only while someone could be looking. */
    private fun step() {
        val n = now ?: return
        if (!n.playing || locked()) return
        val ids = Widgets.ids(ctx)
        if (ids.isNotEmpty()) Widgets.move(ctx, n, ids)
        if (steps++ % 2 == 0 && notice.own()) post()
    }

    private companion object { const val STEP = 2_000L }
}
