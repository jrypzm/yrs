package com.dn0ne.player.app.domain.track

import androidx.compose.ui.util.fastAll
import androidx.compose.ui.util.fastFilter
import com.dn0ne.player.ui.name
import com.dn0ne.player.ui.who

/** Every word of [query], in any order, somewhere in what is shown or what the file says about itself. */
fun List<Track>.filterTracks(query: String): List<Track> {
    val words = query.split(' ').filter { it.isNotBlank() }
    if (words.isEmpty()) return this
    return fastFilter { t ->
        val all = listOfNotNull(t.name, t.who, t.title, t.artist, t.album, t.albumArtist, t.genre, t.year).joinToString(" ")
        words.fastAll { all.contains(it, ignoreCase = true) }
    }
}
