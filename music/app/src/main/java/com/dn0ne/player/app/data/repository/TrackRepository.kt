package com.dn0ne.player.app.data.repository

import android.net.Uri
import com.dn0ne.player.app.domain.track.Track
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

interface TrackRepository {
    fun getTracks(): List<Track>
    /** One song by its address, also one outside the chosen folders. */
    fun find(uri: String): Track? = getTracks().firstOrNull { it.uri.toString() == uri }
    /** The song another app asked to be opened: one of the [library], or one made for the occasion. Null when it cannot be read. */
    fun opened(uri: Uri, library: List<Track>): Track? = library.firstOrNull { it.uri == uri }
    /** Every folder that holds sound files, and how many. */
    fun getFoldersWithAudio(): Map<String, Int>
    /** Emits whenever the phone's music may have changed. */
    fun changes(): Flow<Unit> = emptyFlow()
}
