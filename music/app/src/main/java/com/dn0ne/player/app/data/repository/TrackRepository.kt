package com.dn0ne.player.app.data.repository

import com.dn0ne.player.app.domain.track.Track
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

interface TrackRepository {
    fun getTracks(): List<Track>
    /** Every folder that holds sound files, and how many. */
    fun getFoldersWithAudio(): Map<String, Int>
    /** Emits whenever the phone's music may have changed. */
    fun changes(): Flow<Unit> = emptyFlow()
}
