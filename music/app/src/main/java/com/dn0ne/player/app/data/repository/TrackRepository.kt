package com.dn0ne.player.app.data.repository

import com.dn0ne.player.app.domain.track.Track
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.emptyFlow

interface TrackRepository {
    fun getTracks(): List<Track>
    fun getFoldersWithAudio(): Set<String>
    /** Emits whenever the phone's music may have changed. */
    fun changes(): Flow<Unit> = emptyFlow()
}
