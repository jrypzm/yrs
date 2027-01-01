package com.dn0ne.player.app.presentation

import android.net.Uri
import androidx.compose.ui.util.fastFilter
import androidx.compose.ui.util.fastFirstOrNull
import androidx.compose.ui.util.fastForEach
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import com.dn0ne.player.R
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.SavedQueue
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.playback.Entry
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.playback.Queue
import com.dn0ne.player.app.domain.sort.sortedBy
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.PlayerScreenEvent.*
import com.dn0ne.player.app.presentation.components.playback.PlaybackState
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarController
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarEvent
import com.dn0ne.player.core.data.MusicScanner
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.app.data.repository.toggleLoved
import com.dn0ne.player.app.domain.track.missing
import com.dn0ne.player.app.domain.track.present
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

const val LOVED = "Loved"

class PlayerViewModel(
    private val savedPlayerState: SavedPlayerState,
    private val trackRepository: TrackRepository,
    private val playlistRepository: PlaylistRepository,
    val settings: Settings,
    private val musicScanner: MusicScanner,
) : ViewModel() {
    private val _player = MutableStateFlow<Player?>(null)
    private var over = false
    var player: Player?
        get() = _player.value
        // it may come so late that nobody waits for it any more
        set(value) { if (over) (value as? MediaController)?.release() else _player.value = value }

    /** The screen is gone for good, and with it the wire to the player. Left behind, it would keep the player in memory for ever. */
    override fun onCleared() { over = true; (player as? MediaController)?.release(); _player.value = null }

    // declared first: the library loop started in init waits on it
    private val _reread = Channel<Unit>(Channel.CONFLATED)
    private val _visible = MutableStateFlow(true)

    private val _trackSort = MutableStateFlow(settings.trackSort)
    val trackSort = _trackSort.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = _trackSort.value
    )

    private val _trackSortOrder = MutableStateFlow(settings.trackSortOrder)
    val trackSortOrder = _trackSortOrder.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = _trackSortOrder.value
    )

    private val _trackList = MutableStateFlow(emptyList<Track>())
    val trackList = _trackList.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = emptyList()
    )

    val albumPlaylists = _trackList.map {
        it.groupBy { it.album }.entries.map {
            Playlist(
                name = it.key,
                trackList = it.value
            )
        }
    }.flowOn(Dispatchers.Default).stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = emptyList()
    )
    /** The lists as they were written down, also with songs that are not on the phone at the moment, such as those on a card that is out. */
    private val kept = playlistRepository.getPlaylists().stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val playlists = combine(playlistRepository.getPlaylists(), _trackList) { lists, library -> lists.present(library) }.flowOn(Dispatchers.Default).stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5000L),
        initialValue = emptyList()
    )

    private val _playbackState = MutableStateFlow(PlaybackState())
    val playbackState = _playbackState
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5000L),
            initialValue = PlaybackState()
        )

    private var positionUpdateJob: Job? = null

    private val _pendingTrackUris = Channel<Uri>()

    init {
        viewModelScope.launch(Dispatchers.IO) {
            readTracks()
            // yrs. music: read again only when the phone says something changed, or when asked
            // (after setup, a folder change or a scan). The pause gathers a burst into one read.
            merge(_reread.receiveAsFlow().map { 400L }, trackRepository.changes().map { 1_200L }).conflate().collect { pause ->
                delay(pause)
                // other apps save sounds all day: that is soon enough when somebody looks again
                _visible.first { it }
                readTracks()
            }
        }

        viewModelScope.launch {
            val player = _player.filterNotNull().first()
            setPlaybackMode(savedPlayerState.playbackMode)
            player.addListener(listener)
            wakeUp(player)
        }

        viewModelScope.launch {
            _pendingTrackUris.receiveAsFlow().collectLatest { uri ->
                _player.filterNotNull().first()
                withTimeoutOrNull(3_000) { _trackList.first { it.isNotEmpty() } }
                val library = _trackList.value
                val track = withContext(Dispatchers.IO) { runCatching { trackRepository.opened(uri, library) }.getOrNull() }
                track?.let {
                    // a song from outside the chosen folders plays by itself
                    val among = library.fastFirstOrNull { t -> t.uri == it.uri } != null
                    onEvent(OnTrackClick(track = it, playlist = Playlist(name = null, trackList = if (among) library else listOf(it))))
                } ?: run {
                    SnackbarController.sendEvent(
                        SnackbarEvent(
                            message = R.string.track_is_not_found_in_media_store
                        )
                    )
                }
            }
        }
    }

    private val listener = object : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            _playbackState.update { it.copy(isPlaying = isPlaying, position = player?.currentPosition ?: it.position) }
            startPositionUpdate()
        }

        override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
            if (!changing) follow()
        }

        // also moved from outside, on the phone's own player or a headset, while it is paused
        override fun onPositionDiscontinuity(from: Player.PositionInfo, to: Player.PositionInfo, reason: Int) {
            if (!changing && (reason == Player.DISCONTINUITY_REASON_SEEK || reason == Player.DISCONTINUITY_REASON_SEEK_ADJUSTMENT)) _playbackState.update { it.copy(position = to.positionMs) }
        }

        // the service steps over the file; this only says why the song changed
        override fun onPlayerError(error: PlaybackException) {
            viewModelScope.launch { SnackbarController.sendEvent(SnackbarEvent(message = R.string.song_cannot_be_played)) }
        }
    }

    /** True while this class itself rearranges the player, so half-finished steps are not mistaken for news. */
    private var changing = false

    /** Read off the player which song it is on, and in a round send the finished ones to the bottom. */
    private fun follow() {
        val player = player ?: return
        val now = player.currentMediaItem
        val index = player.currentMediaItemIndex
        val before = _playbackState.value.queue
        val queue = when {
            now == null || player.mediaItemCount == 0 -> Queue()
            before.items.getOrNull(index)?.track?.mediaItem?.mediaId == now.mediaId -> before.reached(index)
            else -> before.reached(before.items.indexOfFirst { it.track.mediaItem.mediaId == now.mediaId })
        }
        if (queue.loops && index > 0) quietly { player.moveMediaItems(0, index, player.mediaItemCount - index) }
        if (!queue.loops && queue.items.size < before.items.size && now != null) arrange(queue)
        _playbackState.update { it.copy(queue = queue, currentTrack = queue.current, position = player.currentPosition) }
        if (queue != before) saveQueue()
        startPositionUpdate()
    }

    private inline fun quietly(steps: () -> Unit) {
        changing = true
        try { steps() } finally { changing = false }
    }

    /** Bring the player to [queue] with the fewest steps, without a gap in the song that is playing. */
    private fun arrange(queue: Queue) {
        val player = player ?: return
        val want = queue.items.map { it.track.mediaItem }
        quietly {
            val at = player.currentMediaItemIndex
            val same = player.mediaItemCount > 0 && player.currentMediaItem?.mediaId == want.getOrNull(queue.at)?.mediaId
            if (!same) {
                player.setMediaItems(want, queue.at.coerceAtLeast(0), 0L)
            } else {
                val have = List(player.mediaItemCount) { player.getMediaItemAt(it).mediaId }
                val ids = want.map { it.mediaId }
                patch(player, have.subList(at + 1, have.size), ids.subList(queue.at + 1, ids.size), want.subList(queue.at + 1, want.size), at + 1)
                patch(player, have.subList(0, at), ids.subList(0, queue.at), want.subList(0, queue.at), 0)
            }
        }
        _playbackState.update { it.copy(queue = queue, currentTrack = queue.current) }
        saveQueue()
    }

    /** Swap only the stretch that differs, on one side of the playing song. */
    private fun patch(player: Player, have: List<String>, ids: List<String>, items: List<MediaItem>, start: Int) {
        var head = 0
        while (head < have.size && head < ids.size && have[head] == ids[head]) head++
        var tail = 0
        while (tail < have.size - head && tail < ids.size - head && have[have.size - 1 - tail] == ids[ids.size - 1 - tail]) tail++
        if (head < have.size - tail) player.removeMediaItems(start + head, start + have.size - tail)
        if (head < ids.size - tail) player.addMediaItems(start + head, items.subList(head, ids.size - tail))
    }

    // ---------- up next ----------

    fun pick(track: Track, next: Boolean = false) {
        val queue = _playbackState.value.queue
        // nothing is playing yet: the first song picked is the one that starts
        if (queue.at < 0) onEvent(OnTrackClick(track, Playlist(null, listOf(track)))) else arrange(queue.add(track, next))
    }

    fun pickAll(tracks: List<Track>) {
        val queue = _playbackState.value.queue
        if (tracks.isEmpty()) return
        if (queue.at < 0) playAll(Playlist(null, tracks)) else arrange(tracks.fold(queue) { q, t -> q.add(t) })
    }

    fun unpick(track: Track) {
        val queue = _playbackState.value.queue
        queue.upcoming.firstOrNull { queue.items[it].track.uri == track.uri }?.let { arrange(queue.remove(it)) }
    }

    fun movePick(from: Int, to: Int) = arrange(_playbackState.value.queue.move(from, to))

    /** Tapped in Up next: it plays now, and the others stay in line. */
    fun playPick(track: Track) {
        val player = player ?: return
        val queue = _playbackState.value.queue
        val from = queue.upcoming.firstOrNull { queue.items[it].track.uri == track.uri } ?: return
        if (queue.loops) player.seekTo(from, 0L)
        else {
            arrange(queue.move(from, queue.at + 1))
            player.seekTo(queue.at + 1, 0L)
        }
        if (player.playbackState == Player.STATE_IDLE) player.prepare()
        player.play()
    }

    fun clearUpNext() {
        if (_playbackState.value.queue.loops) loopUpNext(false)
        arrange(_playbackState.value.queue.clear())
    }

    /** The playing song and Up next, round and round, until switched off, cleared, or Repeat one. */
    fun loopUpNext(on: Boolean) {
        val queue = _playbackState.value.queue
        if (on == queue.loops) return
        if (on) {
            // the round replaces Repeat one, also for afterwards
            if (savedPlayerState.playbackMode == PlaybackMode.RepeatOne) savedPlayerState.playbackMode = PlaybackMode.Repeat
            arrange(queue.loop())
            setPlayerPlaybackMode(PlaybackMode.Repeat)
        } else {
            arrange(queue.unloop())
            setPlayerPlaybackMode(savedPlayerState.playbackMode)
        }
        _playbackState.update { it.copy(playbackMode = if (on) PlaybackMode.Repeat else savedPlayerState.playbackMode) }
    }

    /** Pick up where the last visit ended: the same queue, the same song, the same moment. */
    private suspend fun wakeUp(player: Player) {
        val saved = withContext(Dispatchers.IO) { savedPlayerState.read() }
        val library = _trackList.first { it.isNotEmpty() }
        // a song was chosen while the library was still being read
        if (_playbackState.value.queue.at >= 0) return
        val byUri = HashMap<String, Track>(library.size * 2)
        library.fastForEach { byUri[it.uri.toString()] = it }

        if (player.mediaItemCount == 0) {
            val queue = saved?.let { rebuild(it, byUri) } ?: return
            val song = queue.current ?: return
            val position = if (song.uri.toString() == saved.current) saved.position.coerceIn(0L, song.duration.toLong()) else 0L
            _playbackState.update { it.copy(queue = queue, currentTrack = song, position = position) }
            quietly { player.setMediaItems(queue.items.map { it.track.mediaItem }, queue.at, position) }
        } else {
            // the music kept going without the screen: follow the player, and use the note only for what was picked
            val uris = saved?.uris.orEmpty()
            val picked = saved?.picked.orEmpty()
            val exact = uris == List(player.mediaItemCount) { player.getMediaItemAt(it).mediaId } && uris.all { it in byUri }
            val flags = uris.filterIndexed { i, _ -> i in picked }.toHashSet()
            val byId = library.associateBy { it.mediaItem.mediaId }
            quietly { for (i in player.mediaItemCount - 1 downTo 0) if (player.getMediaItemAt(i).mediaId !in byId) player.removeMediaItem(i) }
            val items = List(player.mediaItemCount) { i -> byId.getValue(player.getMediaItemAt(i).mediaId).let { Entry(it, if (exact) i in picked else it.uri.toString() in flags) } }
            val rest = saved?.rest?.mapNotNull { byUri[it] }?.let { Queue.Rest(it, saved.anchor.coerceIn(-1, it.lastIndex)) }
            _playbackState.update { it.copy(queue = Queue(items, player.currentMediaItemIndex, rest), isPlaying = player.isPlaying) }
            follow()
        }
        if (_playbackState.value.queue.loops) {
            setPlayerPlaybackMode(PlaybackMode.Repeat)
            _playbackState.update { it.copy(playbackMode = PlaybackMode.Repeat) }
        }
    }

    /** Songs that are gone from the phone drop out; everything else keeps its place. */
    private fun rebuild(saved: SavedQueue, library: Map<String, Track>): Queue? {
        val at = saved.at.takeIf { saved.uris.getOrNull(it) == saved.current } ?: saved.uris.indexOf(saved.current).coerceAtLeast(0)
        var place = 0
        val items = saved.uris.mapIndexedNotNull { i, uri ->
            library[uri]?.let { Entry(it, i in saved.picked) }.also { if (it != null && i < at) place++ }
        }
        if (items.isEmpty()) return null
        val rest = saved.rest?.let { all ->
            val tracks = all.mapNotNull { library[it] }
            Queue.Rest(tracks, all.take(saved.anchor + 1).count { it in library } - 1)
        }
        val queue = Queue(items, place.coerceAtMost(items.lastIndex), rest)
        return if (rest != null) queue.reached(queue.at) else queue
    }

    private var saveJob: Job? = null

    /** Moving a song sends many small steps; the queue is written once they stop. */
    private fun saveQueue() {
        saveJob?.cancel()
        saveJob = viewModelScope.launch {
            delay(500)
            val queue = _playbackState.value.queue
            withContext(Dispatchers.IO) { savedPlayerState.saveQueue(queue) }
        }
    }

    /** Nobody is looking: stop following the song's position. */
    fun setVisible(value: Boolean) { _visible.value = value }

    /** Read the library again now. */
    fun rereadLibrary() { _reread.trySend(Unit) }

    private fun readTracks() {
        val tracks = trackRepository.getTracks()
        val now = _trackList.value
        val known = HashMap<Uri, Track>(now.size * 2)
        now.fastForEach { known[it.uri] = it }
        if (now.size == tracks.size && tracks.all { known[it.uri] == it }) return
        _trackList.update { tracks.sortedBy(_trackSort.value, _trackSortOrder.value) }
    }

    fun onEvent(event: PlayerScreenEvent) {

        when (event) {
            is OnTrackClick -> {
                player?.let { player ->
                    val index = event.playlist.trackList.indexOfFirst { it.uri == event.track.uri }
                    if (index < 0) return
                    val queue = _playbackState.value.queue.start(event.playlist.trackList, index)
                    _playbackState.update { it.copy(position = 0) }
                    // already there: only step to it, so a long list starts without a hitch
                    val old = _playbackState.value.queue
                    if (!queue.loops && player.mediaItemCount == old.items.size && old.items == queue.items) {
                        _playbackState.update { it.copy(queue = queue, currentTrack = queue.current) }
                        player.seekTo(queue.at, 0L)
                    } else {
                        quietly { player.setMediaItems(queue.items.map { it.track.mediaItem }, queue.at, 0L) }
                        _playbackState.update { it.copy(queue = queue, currentTrack = queue.current) }
                    }
                    player.prepare()
                    player.play()
                    savedPlayerState.saveMoment(event.track.uri.toString(), 0L)
                    saveQueue()
                }
            }

            OnPauseClick -> {
                player?.run {
                    pause()
                }
            }

            OnPlayClick -> {
                player?.let { player ->
                    if (player.currentMediaItem == null) return

                    // after a restart, an unplayable file or the end of the queue there is nothing loaded
                    if (player.playbackState == Player.STATE_IDLE) player.prepare()
                    if (player.playbackState == Player.STATE_ENDED) player.seekToDefaultPosition()
                    player.play()
                }
            }

            OnSeekToNextClick -> {
                player?.let { player ->
                    if (!player.hasNextMediaItem()) return

                    player.seekToNextMediaItem()
                }
            }

            OnSeekToPreviousClick -> {
                player?.let { player ->
                    if (settings.jumpToBeginning && player.currentPosition >= 3000) {
                        player.seekTo(0)
                        _playbackState.update {
                            it.copy(
                                position = 0
                            )
                        }
                    } else {
                        player.seekToPreviousMediaItem()
                    }
                }
            }

            is OnSeekTo -> {
                player?.let { player ->
                    if (player.currentMediaItem == null) return

                    player.seekTo(event.position)
                    _playbackState.update {
                        it.copy(
                            position = event.position
                        )
                    }
                }
            }


            is OnTrackSortChange -> {
                event.sort?.let { sort ->
                    settings.trackSort = sort
                    _trackSort.update {
                        sort
                    }
                }

                event.order?.let { order ->
                    settings.trackSortOrder = order
                    _trackSortOrder.update {
                        order
                    }
                }

                _trackList.update {
                    it.sortedBy(
                        sort = _trackSort.value,
                        order = _trackSortOrder.value
                    )
                }
            }

            is OnCreatePlaylistClick -> {
                viewModelScope.launch {
                    if (playlists.value.map { it.name }.contains(event.name)) return@launch
                    playlistRepository.insertPlaylist(
                        Playlist(
                            name = event.name,
                            trackList = emptyList()
                        )
                    )
                }
            }

            is OnRenamePlaylistClick -> {
                viewModelScope.launch {
                    if (playlists.value.map { it.name }.contains(event.name)) return@launch
                    playlistRepository.renamePlaylist(
                        playlist = event.playlist,
                        name = event.name
                    )
                }
            }

            is OnDeletePlaylistClick -> {
                viewModelScope.launch {
                    playlistRepository.deletePlaylist(
                        playlist = event.playlist
                    )
                }
            }

            is OnAddToPlaylist -> {
                viewModelScope.launch {
                    val there = event.playlist.trackList.mapTo(HashSet()) { it.uri }
                    if (event.tracks.any { it.uri in there }) {
                        SnackbarController.sendEvent(
                            SnackbarEvent(
                                message = R.string.track_is_already_on_playlist
                            )
                        )
                    }

                    val newTrackList =
                        (event.playlist.trackList + event.tracks).distinctBy { it.uri } + away(event.playlist)
                    playlistRepository.updatePlaylistTrackList(
                        playlist = event.playlist,
                        trackList = newTrackList
                    )
                }
            }

            is OnRemoveFromPlaylist -> {
                viewModelScope.launch {
                    val out = event.tracks.mapTo(HashSet()) { it.uri }
                    val newTrackList = event.playlist.trackList.filter { it.uri !in out } + away(event.playlist)

                    playlistRepository.updatePlaylistTrackList(
                        playlist = event.playlist,
                        trackList = newTrackList
                    )
                }
            }

            is OnPlaylistReorder -> {
                if (event.playlist.trackList != event.trackList) {
                    viewModelScope.launch {
                        playlistRepository.updatePlaylistTrackList(
                            playlist = event.playlist,
                            trackList = event.trackList + away(event.playlist)
                        )
                    }
                }
            }

        }
    }

    fun playTrackFromUri(uri: Uri) {
        viewModelScope.launch {
            _pendingTrackUris.send(uri)
        }
    }

    fun onFolderPicked(path: String) {
        if (settings.isScanModeInclusive.value) {
            settings.updateExtraScanFolders(settings.extraScanFolders.value + path)
        } else {
            settings.updateExcludedScanFolders(settings.excludedScanFolders.value + path)
        }
        rereadLibrary()
    }

    private fun startPositionUpdate() {
        positionUpdateJob?.cancel()
        val player = player ?: return
        if (!player.isPlaying) return
        positionUpdateJob = viewModelScope.launch {
            while (player.isPlaying) {
                _visible.first { it }
                _playbackState.update { it.copy(position = player.currentPosition) }
                // the screen has a clock of its own that runs on between two of these
                delay(1_000)
            }
        }
    }

    private fun setPlayerPlaybackMode(playbackMode: PlaybackMode) {
        player?.shuffleModeEnabled = false
        player?.repeatMode = when (playbackMode) {
            PlaybackMode.RepeatOne -> Player.REPEAT_MODE_ONE
            PlaybackMode.Off, PlaybackMode.RetiredShuffleOnce -> Player.REPEAT_MODE_OFF
            PlaybackMode.Repeat, PlaybackMode.RetiredShuffle -> Player.REPEAT_MODE_ALL
        }
    }

    fun toggleLoved(track: Track, all: List<Playlist>) {
        viewModelScope.launch { playlistRepository.toggleLoved(track, all.map { if (it.name == LOVED) it.copy(trackList = it.trackList + away(it)) else it }) }
    }

    /** What a list holds that cannot be seen now. It stays in the list. */
    private fun away(list: Playlist): List<Track> {
        val all = kept.value.fastFirstOrNull { it.name == list.name }?.trackList ?: return emptyList()
        return all.missing(_trackList.value)
    }

    /** Play a list from the top. */
    fun playAll(playlist: Playlist) {
        val first = playlist.trackList.firstOrNull() ?: return
        onEvent(OnTrackClick(first, playlist))
    }

    fun setPlaybackMode(mode: PlaybackMode) {
        savedPlayerState.playbackMode = mode
        // any other choice ends the round
        if (_playbackState.value.queue.loops && mode != PlaybackMode.Repeat) loopUpNext(false)
        setPlayerPlaybackMode(mode)
        _playbackState.update { it.copy(playbackMode = mode) }
    }

    /** Looking through the whole phone: where it is, or what came of it. */
    data class Search(val running: Boolean, val folder: String = "", val number: Int = 0, val of: Int = 0, val found: Int = 0, val fresh: Set<String> = emptySet())

    private val _search = MutableStateFlow<Search?>(null)
    val search = _search.asStateFlow()
    private var searchJob: Job? = null

    fun searchPhone() {
        if (searchJob?.isActive == true) return
        _search.value = Search(true)
        searchJob = viewModelScope.launch {
            suspend fun folders() = withContext(Dispatchers.IO) { runCatching { trackRepository.getFoldersWithAudio() }.getOrDefault(emptyMap()) }
            val before = folders()
            try {
                musicScanner.searchEverywhere { folder, number, of -> _search.update { it?.copy(folder = folder, number = number, of = of) } }
            } finally {
                withContext(NonCancellable) {
                    val after = folders()
                    _search.value = Search(false, found = (after.values.sum() - before.values.sum()).coerceAtLeast(0), fresh = after.keys - before.keys)
                    rereadLibrary()
                }
            }
        }
    }

    fun stopSearch() { searchJob?.cancel() }

    fun refreshLibrary() {
        viewModelScope.launch {
            musicScanner.refreshMedia()
            rereadLibrary()
        }
    }

    fun parseM3U(playlistName: String, fileContent: String) {
        viewModelScope.launch {
            val paths = fileContent.lines().fastFilter { it.startsWith("/") }
            val tracks = paths.map { path ->
                _trackList.value.fastFirstOrNull { path == it.data }
            }.filterNotNull()
            val name = playlistName.filter { it.isDigit() || it.isLetter() || it.isWhitespace() }

            playlistRepository.insertPlaylist(
                Playlist(
                    name = name,
                    trackList = tracks
                )
            )

            SnackbarController.sendEvent(
                SnackbarEvent(
                    message = R.string.imported_successfully
                )
            )
        }
    }
}
