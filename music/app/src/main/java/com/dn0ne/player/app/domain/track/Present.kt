// Pearl. A list remembers songs as they were the day they were put in. Since then a file may have been moved, renamed or given a
// better cover, and the phone may have counted its songs anew. This finds them again among the songs there are now.
package com.dn0ne.player.app.domain.track

private class Known(library: List<Track>) {
    val byUri = HashMap<String, Track>(library.size * 2)
    val byPath = HashMap<String, Track>(library.size * 2)
    val byWords = HashMap<String, Track>(library.size * 2)
    init {
        for (t in library) { byUri[t.uri.toString()] = t; byPath[t.data] = t }
        // two songs that say the same about themselves are no proof of anything
        val twice = HashSet<String>()
        for (t in library) words(t)?.let { if (byWords.put(it, t) != null) twice += it }
        byWords -= twice
    }

    private fun words(t: Track): String? = t.title?.takeIf { it.isNotBlank() && it != "null" }?.let { "${it.lowercase()}|${t.artist.orEmpty().lowercase()}|${t.duration / 1000}" }

    fun find(t: Track): Track? {
        val same = byUri[t.uri.toString()]
        // the phone may have given the old number to another song
        if (same != null && (same.data == t.data || words(same) == words(t))) return same
        return byPath[t.data] ?: words(t)?.let { byWords[it] } ?: same?.takeIf { words(t) == null }
    }
}

/** Every list with the songs as they are now, each once, and without those that are not there. */
fun List<Playlist>.present(library: List<Track>): List<Playlist> {
    // nothing has been read yet: what was written down is the best there is
    if (library.isEmpty()) return map { it.copy(trackList = it.trackList.distinctBy { t -> t.uri }) }
    val known = Known(library)
    return map { p -> p.copy(trackList = p.trackList.mapNotNull { known.find(it) }.distinctBy { it.uri }) }
}

/** The songs of a list that are not on the phone now. */
fun List<Track>.missing(library: List<Track>): List<Track> {
    if (library.isEmpty()) return emptyList()
    val known = Known(library)
    return filter { known.find(it) == null }.distinctBy { it.uri }
}
