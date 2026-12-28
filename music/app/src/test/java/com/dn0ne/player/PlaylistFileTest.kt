package com.dn0ne.player

import android.app.Application
import android.net.Uri
import com.dn0ne.player.app.data.repository.FilePlaylistRepository
import com.dn0ne.player.app.data.repository.toggleLoved
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.app.presentation.LOVED
import java.io.File
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Hearts and playlists must survive everything: the move out of the old database, a restart, a broken file. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PlaylistFileTest {
    @get:Rule val tmp = TemporaryFolder()
    private lateinit var dir: File
    private val songs = (1..400).map { i ->
        val uri = Uri.parse("content://media/external/audio/media/$i")
        Track(uri, mediaItemOf(uri), Uri.parse("content://media/external/audio/albumart/$i"), 180_000 + i, 1, 1, "/storage/emulated/0/Music/\"$i\" été 夜.flac", title = "Song $i", artist = if (i % 2 == 0) null else "Someone")
    }
    private val old = listOf(Playlist(LOVED, songs.take(300)), Playlist("Late drives", songs.takeLast(20)), Playlist("Empty", emptyList()))

    @Before fun begin() { dir = tmp.newFolder() }
    private fun lists(r: FilePlaylistRepository) = runBlocking { r.getPlaylists().first() }

    @Test fun move() = runBlocking {
        var asked = 0; var told = 0
        fun open() = FilePlaylistRepository(dir, { asked++; old }) { told += it }
        assertEquals(old, lists(open())); assertEquals(1, asked); assertEquals(3, told)
        // only once, and everything is still there after a restart, also without the old database
        val again = open(); assertEquals(old, lists(again)); assertEquals(1, asked)
        again.toggleLoved(songs[399], lists(again))
        assertEquals(301, lists(FilePlaylistRepository(dir)).first { it.name == LOVED }.trackList.size)
    }

    @Test fun moveFailsThenWorks() = runBlocking {
        val first = FilePlaylistRepository(dir, { error("locked") })
        assertEquals(emptyList<Playlist>(), lists(first))
        first.insertPlaylist(Playlist("New", songs.take(1)))
        // the next start tries again, and what was made meanwhile stays
        assertEquals(listOf("New", LOVED, "Late drives", "Empty"), lists(FilePlaylistRepository(dir, { old })).map { it.name })
        assertTrue(File(dir, "playlists.moved").exists())
    }

    @Test fun changes() = runBlocking {
        val r = FilePlaylistRepository(dir)
        assertEquals(emptyList<Playlist>(), lists(r))
        r.toggleLoved(songs[0], lists(r)); r.insertPlaylist(Playlist("A", songs.take(3))); r.insertPlaylist(Playlist("B", emptyList()))
        assertEquals(listOf("B", "A", LOVED), lists(r).map { it.name })
        r.renamePlaylist(Playlist("A", emptyList()), "C"); r.renamePlaylist(Playlist("C", emptyList()), "B")
        assertEquals(listOf("B", "C", LOVED), lists(r).map { it.name }); assertEquals(3, lists(r)[1].trackList.size)
        r.updatePlaylistTrackList(Playlist("C", emptyList()), songs.take(1)); r.deletePlaylist(Playlist("B", emptyList())); r.toggleLoved(songs[0], lists(r))
        val after = lists(FilePlaylistRepository(dir))
        assertEquals(listOf("C", LOVED), after.map { it.name }); assertEquals(1, after[0].trackList.size); assertEquals(0, after[1].trackList.size)
    }

    @Test fun brokenFile() {
        File(dir, "playlists.json").writeText("[{\"name\":")
        assertEquals(emptyList<Playlist>(), lists(FilePlaylistRepository(dir)))
        assertTrue("kept aside", File(dir, "playlists.unreadable.json").exists())
        assertFalse(File(dir, "playlists.moved").exists())
    }
}
