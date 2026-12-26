package com.dn0ne.player

import android.app.Application
import android.content.Context
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Names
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
            assertTrue("frame $i moved ${shown - before} ms", shown - before in 5..12)
            before = shown
        }
        assertEquals("still on time", now / 1e6, before.toDouble(), 80.0)
        // a real seek lands at once, both ways
        clock.report(90_000, now); assertEquals(90_000L, clock.frame(now))
        clock.report(5_000, now); assertEquals(5_000L, clock.frame(now))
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
        saved.saveQueue(Playlist(null, all.drop(3)))
        saved.saveMoment(all[5].uri.toString(), 61_000L)

        val (vm, _) = model(all)
        rule.setContent { MusicApp(vm, Pins(ctx), outside) { emptySet() } }
        settle(1500)
        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(2500)

        val s = vm.playbackState.value
        assertEquals(all[5].uri, s.currentTrack?.uri)
        assertEquals(61_000L, s.position)
        assertEquals(all.size - 3, s.playlist?.trackList?.size)
        rule.runOnUiThread {
            assertEquals(2, vm.player!!.currentMediaItemIndex)
            assertEquals(61_000L, vm.player!!.currentPosition)
        }

        // moving a song many steps is remembered once it stops, in the new order
        rule.runOnUiThread { for (i in 5 downTo 4) vm.onEvent(PlayerScreenEvent.OnReorderingQueue(i, i - 1)) }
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
        assertEquals("Mix", q.name)
        assertEquals(PlaybackMode.Repeat, saved.playbackMode)

        saved.saveQueue(Playlist("Mix", all.reversed()))
        assertEquals(all.reversed().map { it.uri.toString() }, saved.read()!!.uris)
        saved.saveQueue(null)
        assertNull(saved.read())
        assertTrue("old copy cleared", !ctx.getSharedPreferences("saved-player-state", Context.MODE_PRIVATE).contains("playlist"))
    }
}
