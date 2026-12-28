package com.dn0ne.player.app.presentation

import com.dn0ne.player.app.domain.sort.SortOrder
import com.dn0ne.player.app.domain.sort.TrackSort
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track

sealed interface PlayerScreenEvent {
    data class OnTrackClick(val track: Track, val playlist: Playlist): PlayerScreenEvent

    data object OnPlayClick: PlayerScreenEvent
    data object OnPauseClick: PlayerScreenEvent
    data object OnSeekToNextClick: PlayerScreenEvent
    data object OnSeekToPreviousClick: PlayerScreenEvent
    data class OnSeekTo(val position: Long): PlayerScreenEvent

    data class OnTrackSortChange(
        val sort: TrackSort? = null,
        val order: SortOrder? = null
    ): PlayerScreenEvent

    data class OnCreatePlaylistClick(val name: String): PlayerScreenEvent
    data class OnRenamePlaylistClick(val name: String, val playlist: Playlist): PlayerScreenEvent
    data class OnDeletePlaylistClick(val playlist: Playlist): PlayerScreenEvent
    data class OnAddToPlaylist(val tracks: List<Track>, val playlist: Playlist): PlayerScreenEvent
    data class OnRemoveFromPlaylist(val tracks: List<Track>, val playlist: Playlist): PlayerScreenEvent
    data class OnPlaylistReorder(val trackList: List<Track>, val playlist: Playlist): PlayerScreenEvent

}