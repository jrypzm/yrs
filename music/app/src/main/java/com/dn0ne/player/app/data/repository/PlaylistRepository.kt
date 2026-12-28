package com.dn0ne.player.app.data.repository

import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import kotlinx.coroutines.flow.Flow

interface PlaylistRepository {
    fun getPlaylists(): Flow<List<Playlist>>
    suspend fun insertPlaylist(playlist: Playlist)
    suspend fun updatePlaylistTrackList(playlist: Playlist, trackList: List<Track>)
    suspend fun renamePlaylist(playlist: Playlist, name: String)
    suspend fun deletePlaylist(playlist: Playlist)
}

/** Loved is an ordinary playlist with a reserved name, so it travels with the rest. */
suspend fun PlaylistRepository.toggleLoved(track: Track, all: List<Playlist>) {
    val loved = all.firstOrNull { it.name == LOVED }
    when {
        loved == null -> insertPlaylist(Playlist(name = LOVED, trackList = listOf(track)))
        loved.trackList.any { it.uri == track.uri } -> updatePlaylistTrackList(loved, loved.trackList.filter { it.uri != track.uri })
        else -> updatePlaylistTrackList(loved, listOf(track) + loved.trackList)
    }
}
