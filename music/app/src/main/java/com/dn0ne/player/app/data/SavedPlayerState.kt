// yrs. music: modified from Lotus by dn0ne (GPL-3.0). What was playing, and where in the song.
package com.dn0ne.player.app.data

import android.content.Context
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.playback.Queue
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import kotlinx.serialization.json.Json

/** The queue as addresses only: the songs themselves are read from the library again. */
data class SavedQueue(
    val uris: List<String>, val current: String?, val position: Long, val at: Int = -1,
    val picked: Set<Int> = emptySet(), val rest: List<String>? = null, val anchor: Int = -1,
)

class SavedPlayerState(context: Context) {
    private val prefs = context.getSharedPreferences("saved-player-state", Context.MODE_PRIVATE)
    /** Written every little while. By itself, because Android writes such a file whole each time, and the list can be thousands of songs. */
    private val moment = context.getSharedPreferences("saved-moment", Context.MODE_PRIVATE)
    private var written: Queue? = null

    /** Up to 1.0.32 everything lay in one file. */
    private fun move() {
        if (moment.contains(CURRENT) || !prefs.contains(CURRENT)) return
        moment.edit().putString(CURRENT, prefs.getString(CURRENT, null)).putLong(POSITION, prefs.getLong(POSITION, 0L)).putInt(AT, prefs.getInt(AT, -1)).apply()
    }

    @Synchronized fun saveQueue(queue: Queue) {
        move()
        moment.edit().putInt(AT, queue.at).apply()
        // the next song of the same list: nothing else has changed
        written?.let { if (it.items === queue.items && it.rest === queue.rest) return }
        written = queue
        prefs.edit().apply {
            if (queue.items.isEmpty()) remove(QUEUE)
            else putString(QUEUE, queue.items.joinToString("\n") { it.track.uri.toString() })
            remove(AT); remove(CURRENT); remove(POSITION)
            putString(PICKED, queue.items.indices.filter { queue.items[it].picked }.joinToString(","))
            val rest = queue.rest
            if (rest == null) { remove(REST); remove(ANCHOR) }
            else { putString(REST, rest.tracks.joinToString("\n") { it.uri.toString() }); putInt(ANCHOR, rest.anchor) }
            remove(OLD_PLAYLIST); remove(OLD_TRACK); remove("queue-name")
        }.apply()
    }

    /** The song and the moment in it. */
    fun saveMoment(uri: String?, position: Long) {
        val at = position.coerceAtLeast(0L)
        if (moment.getString(CURRENT, null) == uri && moment.getLong(POSITION, -1L) == at) return
        moment.edit().putString(CURRENT, uri).putLong(POSITION, at).apply()
    }

    /** Reads what was saved. Slow the first time after an update (the old form held every detail of every song). */
    fun read(): SavedQueue? {
        move()
        prefs.getString(QUEUE, null)?.let { q ->
            return SavedQueue(
                q.split('\n').filter { it.isNotEmpty() }, moment.getString(CURRENT, null), moment.getLong(POSITION, 0L), moment.getInt(AT, -1),
                prefs.getString(PICKED, null).orEmpty().split(',').mapNotNull { it.toIntOrNull() }.toSet(),
                prefs.getString(REST, null)?.split('\n')?.filter { it.isNotEmpty() }, prefs.getInt(ANCHOR, -1),
            )
        }
        val old = prefs.getString(OLD_PLAYLIST, null) ?: return null
        val list = runCatching { Json.decodeFromString<Playlist?>(old) }.getOrNull() ?: return null
        val track = prefs.getString(OLD_TRACK, null)?.let { runCatching { Json.decodeFromString<Track?>(it) }.getOrNull() }
        return SavedQueue(list.trackList.map { it.uri.toString() }, track?.uri?.toString(), 0L)
    }

    var playbackMode: PlaybackMode
        get() = PlaybackMode.saved(prefs.getInt(MODE, 0))
        set(value) { prefs.edit().putInt(MODE, value.ordinal).apply() }

    private companion object {
        const val QUEUE = "queue"
        const val AT = "queue-at"
        const val PICKED = "queue-picked"
        const val REST = "queue-rest"
        const val ANCHOR = "queue-anchor"
        const val CURRENT = "current"
        const val POSITION = "position"
        const val MODE = "playback-mode"
        const val OLD_PLAYLIST = "playlist"
        const val OLD_TRACK = "track"
    }
}
