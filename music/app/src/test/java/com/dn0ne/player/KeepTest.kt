package com.dn0ne.player

import android.content.Context
import android.net.Uri
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.playback.Queue
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.filterTracks
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.app.domain.track.missing
import com.dn0ne.player.app.domain.track.present
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** What is written down, how often, and whether it still fits a phone whose files have changed since. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class KeepTest {
    private val ctx: Context = RuntimeEnvironment.getApplication()
    private fun song(id: Int, title: String? = "Song $id", path: String = "/storage/emulated/0/Music/$id.mp3", artist: String? = "Someone", changed: Long = 1, long: Int = 180_000 + id * 1000) =
        Uri.parse("content://media/external/audio/media/$id").let { Track(it, mediaItemOf(it), Uri.EMPTY, long, 1000L, changed, path, title, artist) }
    private val folder get() = File(ctx.applicationInfo.dataDir, "shared_prefs")
    private fun settle() { Thread.sleep(300) }

    @Test fun theLongListIsWrittenOnceAndTheMomentByItself() {
        val saved = SavedPlayerState(ctx); val list = (1..2000).map { song(it) }
        val queue = Queue().start(list, 3)
        saved.saveMoment(queue.current!!.uri.toString(), 0L); saved.saveQueue(queue); settle()
        val long = File(folder, "saved-player-state.xml"); val small = File(folder, "saved-moment.xml")
        assertTrue("${long.length()}", long.length() > 80_000)
        long.setLastModified(1000)
        for (i in 1..20) { saved.saveMoment(queue.current!!.uri.toString(), i * 10_000L) }
        saved.saveQueue(queue.reached(4)); saved.saveMoment(list[4].uri.toString(), 5L); settle()
        assertEquals("the list was not touched", 1000L, long.lastModified())
        println("KEEP each note is ${small.length()} bytes now, and was ${long.length()}")
        assertTrue(small.length() < 400)
        val back = SavedPlayerState(ctx).read()!!
        assertEquals(4, back.at); assertEquals(list[4].uri.toString(), back.current); assertEquals(5L, back.position); assertEquals(2000, back.uris.size)
        saved.saveQueue(queue.add(list[900], next = true)); settle()
        assertEquals(setOf(4), SavedPlayerState(ctx).read()!!.picked)
    }

    @Test fun whatTheOldVersionWroteIsStillThere() {
        val old = ctx.getSharedPreferences("saved-player-state", Context.MODE_PRIVATE)
        old.edit().putString("queue", "a\nb\nc").putInt("queue-at", 1).putString("current", "b").putLong("position", 42_000L).putInt("playback-mode", 1).commit()
        SavedPlayerState(ctx).read()!!.let { assertEquals("b", it.current); assertEquals(42_000L, it.position); assertEquals(1, it.at) }
        // also when something is put in line before anything was played
        val s = SavedPlayerState(ctx); s.saveQueue(Queue().start(listOf(song(1), song(2)), 1)); settle()
        s.read()!!.let { assertEquals("b", it.current); assertEquals(42_000L, it.position) }
    }

    @Test fun lovedSongsAreFoundAgain() {
        val moved = song(3, path = "/storage/emulated/0/Music/Old/3.mp3")
        val loved = Playlist("Loved", listOf(song(1), song(2), moved, song(4), song(5), song(1, changed = 9), song(7, title = "null")))
        val now = listOf(
            song(1, title = "Song 1 (new name)", changed = 7),      // its words were changed
            song(20, path = "/storage/emulated/0/Music/2.mp3", title = "Song 2"),   // the phone counted anew
            song(30, title = "Song 3", path = "/storage/emulated/0/Music/New/3.mp3", long = 183_000),   // moved
            song(4, title = "Somebody else's", path = "/storage/emulated/0/Music/other.mp3", long = 1),   // an old number for another song
        )
        val seen = listOf(loved).present(now).single().trackList
        assertEquals(listOf(1, 20, 30), seen.map { it.uri.lastPathSegment!!.toInt() })
        assertEquals("Song 1 (new name)", seen[0].title)
        assertEquals("they wait for their card", listOf(4, 5, 7), loved.trackList.missing(now).map { it.uri.lastPathSegment!!.toInt() })
        assertEquals("nothing twice, or the page falls over", 6, listOf(loved).present(emptyList()).single().trackList.size)
    }

    @Test fun whatIsSeenIsFound() {
        val l = listOf(song(1, "One More Time", artist = "Daft Punk"), song(2, null, "/storage/emulated/0/Music/Voice from home.m4a", null), song(3, "Halo", artist = "Beyoncé"))
        fun f(q: String) = l.filterTracks(q).map { it.uri.lastPathSegment!!.toInt() }
        assertEquals(listOf(1), f("daft time")); assertEquals(listOf(1), f("one more")); assertEquals(listOf(2), f("voice home")); assertEquals(emptyList<Int>(), f("null")); assertEquals(listOf(1, 2, 3), f(" "))
    }
}
