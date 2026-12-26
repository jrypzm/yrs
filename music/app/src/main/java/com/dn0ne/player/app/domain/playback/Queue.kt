// Pearl. What plays, and in which order.
package com.dn0ne.player.app.domain.playback

import com.dn0ne.player.app.domain.track.Track

/** A song in line. [picked] songs were put there by hand; the others are just the list that was playing. */
data class Entry(val track: Track, val picked: Boolean)

/**
 * The line of songs, always in the same order as the player holds it.
 *
 * Usually: the list a song was started from, with the picked songs slipped in right after the one playing.
 * Going round ([rest] is set): only the playing song and the picked ones, with the playing song always first.
 * The list that was playing waits in [rest] until the round is over.
 */
data class Queue(val items: List<Entry> = emptyList(), val at: Int = -1, val rest: Rest? = null) {
    data class Rest(val tracks: List<Track>, val anchor: Int)

    val loops: Boolean get() = rest != null
    val current: Track? get() = items.getOrNull(at)?.track

    /** Places in [items] of the songs shown as Up next, in the order they will play. */
    val upcoming: List<Int>
        get() = if (loops) items.indices.filter { it != at } else ((at + 1)..items.lastIndex).filter { items[it].picked }

    val picks: List<Track> get() = upcoming.map { items[it].track }

    /** The list underneath, without anything picked. */
    val base: List<Track> get() = rest?.tracks ?: items.filter { !it.picked }.map { it.track }

    fun has(track: Track): Boolean = upcoming.any { items[it].track.uri == track.uri }

    /** Another song from a list: the picked songs come along and stay right behind it. */
    fun start(list: List<Track>, index: Int): Queue {
        val track = list[index]
        val keep = picks.filter { it.uri != track.uri }
        if (loops) {
            // the song that only happened to be playing gives its place to the new one
            val stay = upcoming.map { items[it] }.filter { it.picked && it.track.uri != track.uri }
            val leaving = items.getOrNull(at)?.takeIf { it.picked && it.track.uri != track.uri }
            val asked = items.any { it.picked && it.track.uri == track.uri }
            return Queue(listOf(Entry(track, asked)) + stay + listOfNotNull(leaving), 0, Rest(list, index))
        }
        return Queue(list.take(index + 1).map { Entry(it, false) } + keep.map { Entry(it, true) } + list.drop(index + 1).map { Entry(it, false) }, index)
    }

    /** At the end of the picked songs, or right after the one playing when [next]. */
    fun add(track: Track, next: Boolean = false): Queue {
        if (current?.uri == track.uri || at < 0) return this
        val without = if (has(track)) remove(upcoming.first { items[it].track.uri == track.uri }) else this
        val place = if (next) without.at + 1 else (without.upcoming.lastOrNull() ?: without.at) + 1
        return without.copy(items = without.items.toMutableList().apply { add(place, Entry(track, true)) })
    }

    fun remove(index: Int): Queue {
        if (index == at || index !in items.indices) return this
        return copy(items = items.toMutableList().apply { removeAt(index) }, at = if (index < at) at - 1 else at)
    }

    fun move(from: Int, to: Int): Queue {
        if (from == at || to == at || from !in items.indices || to !in items.indices) return this
        return copy(items = items.toMutableList().apply { add(to, removeAt(from)) })
    }

    /** Only this song and the picked ones, round and round. */
    fun loop(): Queue {
        if (loops || at < 0) return this
        val list = base
        // the last song of the list that has played: that is where the list goes on afterwards
        val anchor = items.take(at + 1).count { !it.picked } - 1
        return Queue(listOf(items[at]) + upcoming.map { items[it] }, 0, Rest(list, anchor))
    }

    /** Out of the round: what is still in line plays once more, then the list goes on where it was. */
    fun unloop(): Queue {
        val rest = rest ?: return this
        val now = items.getOrNull(at) ?: return Queue()
        val before = rest.tracks.take(rest.anchor + 1)
        val onList = before.lastOrNull()?.uri == now.track.uri
        val left = upcoming.map { items[it].copy(picked = true) }.filter { !onList || it.track.uri != now.track.uri }
        val head = (if (onList) before.dropLast(1) else before).map { Entry(it, false) }
        return Queue(head + Entry(now.track, !onList) + left + rest.tracks.drop(rest.anchor + 1).map { Entry(it, false) }, head.size)
    }

    fun clear(): Queue = (if (loops) unloop() else this).let { q ->
        val drop = q.upcoming.toHashSet()
        q.copy(items = q.items.filterIndexed { i, _ -> i !in drop })
    }

    /** The player moved on to [index]. In a round, everything before it goes to the bottom. */
    fun reached(index: Int): Queue = when {
        index !in items.indices -> this
        loops -> copy(items = items.drop(index) + items.take(index), at = 0)
        // round the end of a list set to Repeat: songs picked once do not come by a second time
        index == 0 && at == items.lastIndex && items.size > 2 ->
            copy(items = items.filterIndexed { i, e -> i == 0 || !e.picked }, at = 0)
        else -> copy(at = index)
    }
}
