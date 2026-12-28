// Pearl outside the app. What is playing, kept in one small note, so a widget can be drawn also when Pearl itself is not running.
package com.dn0ne.player.out

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import coil3.SingletonImageLoader
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.SongArt
import com.dn0ne.player.ui.art
import com.dn0ne.player.ui.artRequest
import com.dn0ne.player.ui.name
import com.dn0ne.player.ui.who
import kotlin.math.max

data class Now(
    val song: String, val name: String, val who: String, val album: String, val changed: Long, val duration: Long,
    val accent: Int, val playing: Boolean, val loved: Boolean,
    val position: Long, val at: Long = SystemClock.elapsedRealtime(),
) {
    val art get() = SongArt(Uri.parse(song), Uri.parse(album), changed)
    /** What the drawn picture depends on. */
    val look get() = "$song|$changed|$name|$who"

    fun moment(): Long = (if (playing) position + SystemClock.elapsedRealtime() - at else position).coerceIn(0L, duration.coerceAtLeast(0L))
    /** How far, from 0 to 1. */
    fun part(): Float = if (duration <= 0) 0f else (moment().toFloat() / duration).coerceIn(0f, 1f)

    companion object {
        private const val NOTE = "now-playing"

        fun of(t: Track, accent: Int, playing: Boolean, loved: Boolean, position: Long) =
            Now(t.uri.toString(), t.name, t.who, t.coverArtUri.toString(), t.dateModified, t.duration.toLong(), accent, playing, loved, position)

        fun keep(ctx: Context, now: Now) {
            ctx.getSharedPreferences(NOTE, Context.MODE_PRIVATE).edit()
                .putString("song", now.song).putString("name", now.name).putString("who", now.who).putString("album", now.album)
                .putLong("changed", now.changed).putLong("duration", now.duration).putInt("accent", now.accent)
                .putBoolean("loved", now.loved).putLong("position", now.moment()).apply()
        }

        /** The last song. Nothing plays while only this note is left. */
        fun kept(ctx: Context): Now? = ctx.getSharedPreferences(NOTE, Context.MODE_PRIVATE).run {
            Now(
                getString("song", null) ?: return null, getString("name", null).orEmpty(), getString("who", null).orEmpty(), getString("album", null).orEmpty(),
                getLong("changed", 0L), getLong("duration", 0L), getInt("accent", 0xFFF2A27A.toInt()), false, getBoolean("loved", false),
                getLong("position", 0L),
            )
        }
    }
}

/** The song's face with a cover at least [px] dots wide, or without one. Anything but a tiny one comes from the song itself: the phone's own copies are coarse. */
internal suspend fun face(ctx: Context, now: Now, px: Int): Face {
    val result = runCatching { SingletonImageLoader.get(ctx).execute(artRequest(ctx, now.art, if (px > 128) max(px, 640) else px).allowHardware(false).build()) }.getOrNull()
    return Face(now.name, now.who, runCatching { (result as? SuccessResult)?.image?.toBitmap() }.getOrNull())
}
