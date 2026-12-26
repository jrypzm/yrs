package com.dn0ne.player

import android.app.Application
import android.content.Context
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.playback.Entry
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.playback.Queue
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Names
import com.dn0ne.player.ui.Pace
import com.dn0ne.player.ui.Pacer
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.SmoothClock
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

class NamesTest {
    @Test fun titles() {
        fun t(raw: String, who: String? = null) = Names.title(raw, who)
        assertEquals("Elephant", t("Tame Impala - Elephant", "Tame Impala"))
        assertEquals("About You", t("The 1975 - About You (Official)", "The 1975"))
        assertEquals("Paper Moons", t("Paper Moons [Official Music Video]"))
        assertEquals("another name for the artist: kept", "Tame Impala – Elephant", t("Tame Impala - Elephant", "TameImpalaVEVO"))
        assertEquals("Nafeesisboujee – Stephanie", t("Nafeesisboujee - Nafeesisboujee - Stephanie", null))
        assertEquals("Aasa kooda – sai abhyankkar [Edit]", t("Aasa kooda - sai abhyankkar [Edit]", "AFORK"))
        assertEquals("“This Is Dexter” it’s", t("\"This Is Dexter\" it's"))
        // nothing to tidy, or nothing would be left: untouched
        assertEquals("Pearls", t("Pearls", "Sade"))
        assertEquals("Twenty-One", t("Twenty-One"))
        assertEquals("(Official Video)", t("(Official Video)"))
        assertEquals("Sade -", t("Sade - ", "Sade"))
    }

    @Test fun artists() {
        assertEquals("SonySoundtracks", Names.artist("SonySoundtracksVEVO"))
        assertEquals("Sade", Names.artist("Sade - Topic"))
        assertEquals("VEVO", Names.artist("VEVO"))
    }

    @Test fun modes() {
        // saved by position on phones already in use
        assertEquals(PlaybackMode.Repeat, PlaybackMode.saved(0))
        assertEquals(PlaybackMode.RepeatOne, PlaybackMode.saved(1))
        assertEquals("shuffle, repeat all", PlaybackMode.Repeat, PlaybackMode.saved(2))
        assertEquals(PlaybackMode.Off, PlaybackMode.saved(3))
        assertEquals("shuffle once", PlaybackMode.Off, PlaybackMode.saved(4))
        assertEquals(PlaybackMode.Repeat, PlaybackMode.saved(99))
        assertEquals(PlaybackMode.Off, PlaybackMode.Off.next.next.next)
    }
}

/** The timeline: even steps on every frame, whatever the player's reports are like. */
class SmoothClockTest {
    @Test fun neverHesitates() {
        val clock = SmoothClock(); val frame = 8_333_333L
        clock.hold(0, 0)
        val late = java.util.Random(7)
        var before = 0L; var now = 0L
        for (i in 1..1200) {
            now += frame
            // four reports a second, each up to 60 ms off
            if (i % 30 == 0) clock.report(now / 1_000_000 + late.nextInt(121) - 60, now)
            val shown = clock.frame(now)
            assertTrue("frame $i moved ${shown - before} ms", shown - before in 7..10)
            before = shown
        }
        assertEquals("still on time", now / 1e6, before.toDouble(), 80.0)
        // a real seek lands at once, both ways
        clock.report(90_000, now); assertEquals(90_000L, clock.frame(now))
        clock.report(5_000, now); assertEquals(5_000L, clock.frame(now))
    }
}

/** Full speed only while something big moves, then all the way down. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class PaceTest {
    @Test fun upAndDown() {
        val main = org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper())
        fun wait(ms: Long) = main.idleFor(java.time.Duration.ofMillis(ms))
        val said = mutableListOf<Pace>()
        val pacer = Pacer(kotlinx.coroutines.MainScope()) { said += it }
        repeat(60) { pacer.fast(); wait(16) }
        assertEquals("one change for a whole scroll", listOf(Pace.Fast), said)
        wait(1000)
        assertEquals(listOf(Pace.Fast, Pace.Rest), said)
        pacer.steady(); wait(100); pacer.fast(); wait(3000)
        assertEquals(listOf(Pace.Fast, Pace.Rest, Pace.Steady, Pace.Fast, Pace.Rest), said)
    }
}

/** Every cover gives its own colour, always readable on black. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = Application::class)
class ColourTest {
    private fun of(vararg colours: Int) = com.dn0ne.player.ui.pick(
        android.graphics.Bitmap.createBitmap(IntArray(64 * 64) { colours[it * colours.size / (64 * 64)] }, 64, 64, android.graphics.Bitmap.Config.ARGB_8888)
    )
    private fun hue(c: androidx.compose.ui.graphics.Color) = FloatArray(3).also { android.graphics.Color.colorToHSV(android.graphics.Color.rgb(c.red, c.green, c.blue), it) }[0]
    private val white = 0xFFFFFFFF.toInt(); private val black = 0xFF000000.toInt()

    @Test fun followsTheCover() {
        assertTrue(hue(of(0xFF0B4FA8.toInt(), white)) in 200f..235f)
        assertTrue(hue(of(0xFFB01818.toInt(), black)).let { it < 25f || it > 340f })
        assertTrue(hue(of(0xFF1E6B3A.toInt(), black)) in 120f..165f)
        // mostly white with a little warm skin, like Love Deluxe
        assertTrue(hue(of(white, white, white, 0xFF5A3D35.toInt())) in 5f..40f)
        // black and white stays black and white
        assertEquals(com.dn0ne.player.ui.Silver, of(white, black, 0xFF808080.toInt()))
    }

    @Test fun alwaysReadable() {
        for (h in 0 until 360 step 5) {
            val c = of(android.graphics.Color.HSVToColor(floatArrayOf(h.toFloat(), 0.8f, 0.6f)))
            fun l(v: Float) = if (v <= 0.04045f) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
            val contrast = (0.2126 * l(c.red) + 0.7152 * l(c.green) + 0.0722 * l(c.blue) + 0.05) / 0.05
            assertTrue("hue $h: $contrast", contrast > 7.0)
        }
    }
}

/** Closing the app and coming back: same queue, same song, same moment. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class ResumeTest : Screens() {
    @Test fun comesBackToTheSameMoment() {
        rule.mainClock.autoAdvance = false
        val ctx = rule.activity.applicationContext
        val all = tracks()
        val saved = SavedPlayerState(ctx)
        saved.saveQueue(Queue(all.drop(3).map { Entry(it, false) }, 2))
        saved.saveMoment(all[5].uri.toString(), 61_000L)

        val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(ctx), outside) { emptyMap() } }
        settle(1500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(2500)

        val s = vm.playbackState.value
        assertEquals(all[5].uri, s.currentTrack?.uri)
        assertEquals(61_000L, s.position)
        assertEquals(all.size - 3, s.queue.items.size)
        rule.runOnUiThread {
            assertEquals(2, vm.player!!.currentMediaItemIndex)
            assertEquals(61_000L, vm.player!!.currentPosition)
        }

        // moving a song many steps is remembered once it stops, in the new order
        rule.runOnUiThread { for (i in 5 downTo 4) vm.movePick(i, i - 1) }
        settle(1500)
        Thread.sleep(200)
        assertEquals(all[8].uri.toString(), saved.read()!!.uris[3])
    }
}

/** The old way of remembering, written by the version before this one, still opens. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class UpgradeTest : Screens() {
    @Test fun readsTheOldQueue() {
        val ctx = rule.activity.applicationContext
        val all = tracks().take(4)
        ctx.getSharedPreferences("saved-player-state", Context.MODE_PRIVATE).edit()
            .putString("playlist", Json.encodeToString<Playlist?>(Playlist("Mix", all)))
            .putString("track", Json.encodeToString(all[2]))
            .putInt("playback-mode", 2)
            .commit()
        val saved = SavedPlayerState(ctx)
        val q = saved.read()!!
        assertEquals(all.map { it.uri.toString() }, q.uris)
        assertEquals(all[2].uri.toString(), q.current)
        assertEquals(PlaybackMode.Repeat, saved.playbackMode)

        saved.saveQueue(Queue(all.reversed().map { Entry(it, false) }, 0))
        assertEquals(all.reversed().map { it.uri.toString() }, saved.read()!!.uris)
        saved.saveQueue(Queue())
        assertNull(saved.read())
        assertTrue("old copy cleared", !ctx.getSharedPreferences("saved-player-state", Context.MODE_PRIVATE).contains("playlist"))
    }
}

/** Up next: songs picked by hand, played once, or round and round. Checked against the real player. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class UpNextTest : Screens() {
    @Test fun pickedSongs() {
        rule.mainClock.autoAdvance = false
        val ctx = rule.activity.applicationContext
        val all = tracks()
        val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(ctx), outside) { emptyMap() } }
        settle(1500)
        val player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build()
        rule.runOnUiThread { vm.player = player }
        fun act(step: () -> Unit) { rule.runOnUiThread(step); settle(300) }
        fun line() = List(player.mediaItemCount) { i -> all.indexOfFirst { it.mediaItem.mediaId == player.getMediaItemAt(i).mediaId } }
        fun picks() = vm.playbackState.value.queue.picks.map { all.indexOf(it) }
        fun now() = all.indexOf(vm.playbackState.value.currentTrack)
        fun check() {
            assertEquals(line(), vm.playbackState.value.queue.items.map { all.indexOf(it.track) })
            assertEquals(player.currentMediaItemIndex, vm.playbackState.value.queue.at)
        }

        act { vm.onEvent(PlayerScreenEvent.OnTrackClick(all[2], Playlist(null, all))) }
        assertEquals("a list is not Up next", emptyList<Int>(), picks())
        act { vm.pick(all[10]); vm.pick(all[7]); vm.pick(all[20]); vm.pick(all[10]) }
        assertEquals(listOf(7, 20, 10), picks()); check()
        act { vm.pick(all[15], next = true) }
        assertEquals(listOf(15, 7, 20, 10), picks())
        act { vm.unpick(all[15]) }
        // another song from the list keeps them right behind it
        act { vm.onEvent(PlayerScreenEvent.OnTrackClick(all[4], Playlist(null, all))) }
        assertEquals(listOf(7, 20, 10), picks()); check()

        // round and round, the finished song at the bottom
        act { vm.loopUpNext(true) }
        assertEquals(listOf(4, 7, 20, 10), line()); check()
        assertEquals(androidx.media3.common.Player.REPEAT_MODE_ALL, player.repeatMode)
        act { player.seekToNextMediaItem() }
        assertEquals(listOf(7, 20, 10, 4), line()); assertEquals(7, now()); check()
        repeat(3) { act { player.seekToNextMediaItem() } }
        assertEquals("came round again", listOf(4, 7, 20, 10), line())
        act { player.seekToPreviousMediaItem() }
        assertEquals(listOf(10, 4, 7, 20), line()); check()
        act { vm.pick(all[25]) }
        assertEquals(listOf(4, 7, 20, 25), picks())
        act { vm.playPick(all[20]) }
        assertEquals(listOf(20, 25, 10, 4, 7), line()); check()

        // the note on disk brings the same round back
        settle(1200); Thread.sleep(200)
        val note = SavedPlayerState(ctx).read()!!
        assertEquals(5, note.uris.size); assertEquals(all.size, note.rest!!.size); assertEquals(4, note.anchor)

        // Repeat one ends the round; the list goes on where it was
        act { vm.setPlaybackMode(PlaybackMode.RepeatOne) }
        assertEquals(androidx.media3.common.Player.REPEAT_MODE_ONE, player.repeatMode)
        assertEquals(false, vm.playbackState.value.queue.loops)
        assertEquals(20, now()); check()
        assertEquals(listOf(25, 10, 4, 7), picks())
        act { vm.clearUpNext() }
        assertEquals(emptyList<Int>(), picks()); check()
        assertEquals(20, now())
        assertEquals("then the rest of the list", 5, line()[player.currentMediaItemIndex + 1])

        // clearing a round ends it too
        act { vm.pick(all[9]); vm.loopUpNext(true) }
        act { vm.clearUpNext() }
        assertEquals(false, vm.playbackState.value.queue.loops); check()

        // a picked song plays once: a list on Repeat does not bring it back
        act { vm.setPlaybackMode(PlaybackMode.Repeat); vm.onEvent(PlayerScreenEvent.OnTrackClick(all[1], Playlist(null, all.take(3)))) }
        act { vm.clearUpNext(); vm.pick(all[9]) }
        repeat(3) { act { player.seekToNextMediaItem() } }
        assertEquals(listOf(0, 1, 2), line()); assertEquals(0, now()); check()
        rule.runOnUiThread { player.release() }
    }
}

/** Where a search goes, and which folders are shown for it. */
class FolderTest {
    @Test fun looksEverywhere() {
        val root = java.nio.file.Files.createTempDirectory("phone").toFile()
        listOf("DCIM/Camera", "Zed", "Music/Sade", "Android/data/x", "Android/media/com.whatsapp", ".hidden", "Download").forEach { java.io.File(root, it).mkdirs() }
        java.io.File(root, "loose.mp3").createNewFile()
        assertEquals(listOf("Music", "Download", "com.whatsapp", "Zed", "DCIM"), com.dn0ne.player.core.data.MusicScanner.foldersOf(root).map { it.name })
        assertEquals(emptyList<java.io.File>(), com.dn0ne.player.core.data.MusicScanner.foldersOf(java.io.File(root, "none")))
        val a = listOf("/p/Music", "/p/Music/Sade", "/p/Musical", "/p/Music").map { java.io.File(it) }
        assertEquals(listOf("/p/Music", "/p/Musical"), com.dn0ne.player.core.data.MusicScanner.outermost(a).map { it.path })
    }

    @Test fun showsEachSongOnce() {
        val found = mapOf("/p/Music/Sade" to 9, "/p/Download" to 3, "/p/Download/New" to 5, "/p/Zed" to 4)
        fun show(vararg on: String) = com.dn0ne.player.ui.foldersToShow(found, on.toSet(), "/p/Music")
        assertEquals(listOf("/p/Download/New" to 5, "/p/Zed" to 4, "/p/Download" to 3), show())
        assertEquals(listOf("/p/Download" to 8, "/p/Zed" to 4), show("/p/Download"))
    }
}
