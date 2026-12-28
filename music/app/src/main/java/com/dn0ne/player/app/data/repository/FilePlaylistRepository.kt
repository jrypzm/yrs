// Pearl. Hearts and playlists, in one small file. It is read once and then kept in mind; every change is written whole,
// beside the old one first, so a phone that dies half way still has a good one.
package com.dn0ne.player.app.data.repository

import android.util.AtomicFile
import android.util.Log
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.emitAll
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/** [old] hands over what the database of earlier versions holds, once; null when there is none. */
class FilePlaylistRepository(private val folder: File, private val old: (() -> List<Playlist>?)? = null, private val moved: (Int) -> Unit = {}) : PlaylistRepository {
    private val file = AtomicFile(File(folder, "playlists.json"))
    private val done = File(folder, "playlists.moved")
    private val one = Mutex()
    private val now = MutableStateFlow<List<Playlist>?>(null)

    override fun getPlaylists(): Flow<List<Playlist>> = flow { ready(); emitAll(now.filterNotNull()) }

    private suspend fun ready() = withContext(Dispatchers.IO) { one.withLock { load() } }

    private fun load(): List<Playlist> {
        now.value?.let { return it }
        var lists = if (!file.baseFile.exists()) emptyList() else try {
            Json.decodeFromString<List<Playlist>>(file.readFully().decodeToString())
        } catch (e: Exception) {
            Log.e("Playlists", "Could not read the file, keeping it aside", e)
            file.baseFile.copyTo(File(folder, "playlists.unreadable.json"), overwrite = true)
            emptyList()
        }
        if (old != null && !done.exists()) try {
            val before = old.invoke().orEmpty()
            // what is in the file already is newer
            val names = lists.mapTo(HashSet()) { it.name }
            lists = lists + before.filter { it.name !in names }
            write(lists)
            check(Json.decodeFromString<List<Playlist>>(file.readFully().decodeToString()).size == lists.size)
            done.writeText("1")
            if (before.isNotEmpty()) moved(before.size)
        } catch (e: Exception) {
            Log.e("Playlists", "Could not take over the old database; tried again next time", e)
        }
        now.value = lists
        return lists
    }

    private fun write(lists: List<Playlist>) {
        val out = file.startWrite()
        try { out.write(Json.encodeToString(lists).encodeToByteArray()); file.finishWrite(out) } catch (e: Exception) { file.failWrite(out); throw e }
    }

    private suspend fun change(step: (List<Playlist>) -> List<Playlist>) = withContext(Dispatchers.IO) {
        one.withLock { val before = load(); val after = step(before); if (after != before) { write(after); now.value = after } }
    }

    /** The newest first. A name exists once: the same name again takes the place of the first. */
    override suspend fun insertPlaylist(playlist: Playlist) = change { all ->
        if (all.any { it.name == playlist.name }) all.map { if (it.name == playlist.name) playlist else it } else listOf(playlist) + all
    }

    override suspend fun updatePlaylistTrackList(playlist: Playlist, trackList: List<Track>) = change { all -> all.map { if (it.name == playlist.name) it.copy(trackList = trackList) else it } }

    override suspend fun renamePlaylist(playlist: Playlist, name: String) = change { all ->
        if (name != playlist.name && all.any { it.name == name }) all else all.map { if (it.name == playlist.name) it.copy(name = name) else it }
    }

    override suspend fun deletePlaylist(playlist: Playlist) = change { all -> all.filter { it.name != playlist.name } }
}
