package com.dn0ne.player

import android.app.Application
import android.graphics.Bitmap
import android.net.Uri
import android.view.View
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.assertCountEquals
import androidx.media3.exoplayer.ExoPlayer
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.remote.OfflineMetadataProvider
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.core.data.MusicScanner
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.Welcome
import com.dn0ne.player.ui.WelcomeUi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Real renders of every screen at a tall phone's size, driven through the real view model. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
abstract class Screens {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private val albums = listOf(
        Triple("Slow Weather", "Mara Vell", "fog") to listOf("Lantern Hours", "Porch Light", "Slow Weather", "The Long Way", "Paper Moons", "Northbound", "Glass Harbour", "Undertow", "Small Hours", "Kept", "Afterglow"),
        Triple("Bloom", "Juno Park", "bloom") to listOf("Open Window", "Petals", "Sunday Again", "Bloom"),
        Triple("Concrete Gardens", "The Low Hours", "concrete") to listOf("Grey Rooms", "Overpass", "Weeds"),
        Triple("Dunes", "Sol Arden", "dunes") to listOf("Heat Lines", "Mirage", "Caravan"),
        Triple("Embers", "Kite & Coast", "ember") to listOf("Kindling", "Slow Burn", "Ash Road"),
        Triple("Fern Hollow", "Ada Lowe", "fern") to listOf("Underleaf", "Rain on Moss"),
        Triple("Night Swim", "Oceanic", "ocean") to listOf("Tidepool", "Night Swim", "Salt"),
        Triple("Moonrise", "Mara Vell", "moon") to listOf("Moonrise", "Silver"),
        Triple("Snowfield", "Halden", "snow") to listOf("White Out", "Breath"),
        Triple("Haze", "Lumen Drift", "haze") to listOf("Haze", "Soft Focus"),
    )

    protected fun cover(name: String): Uri {
        val f = File.createTempFile(name, ".jpg")
        javaClass.getResourceAsStream("/covers/$name.jpg")!!.use { i -> f.outputStream().use { i.copyTo(it) } }
        return Uri.fromFile(f)
    }

    protected fun tracks(): List<Track> {
        var id = 0
        return albums.flatMap { (a, titles) ->
            val art = cover(a.third)
            titles.mapIndexed { i, t ->
                id++
                val uri = Uri.parse("content://media/external/audio/media/$id")
                Track(
                    uri = uri, mediaItem = mediaItemOf(uri), coverArtUri = art,
                    duration = 150_000 + (id * 37_000) % 170_000, size = 30_000_000L, dateModified = 1_700_000_000L + id,
                    data = "/storage/emulated/0/Music/${a.first}/${i + 1} $t.${if (id % 3 == 0) "mp3" else "flac"}",
                    title = t, artist = a.second, album = a.first, albumArtist = a.second, year = "2024", trackNumber = "${i + 1}",
                )
            }
        }
    }

    protected class Fakes(val all: List<Track>) : TrackRepository, PlaylistRepository {
        val lists = MutableStateFlow(
            listOf(
                Playlist(LOVED, all.filterIndexed { i, _ -> i % 5 == 0 }),
                Playlist("Late drives", all.filterIndexed { i, _ -> i % 3 == 1 }),
                Playlist("Morning", all.filterIndexed { i, _ -> i % 4 == 2 }),
            )
        )
        override fun getTracks() = all
        override fun getFoldersWithAudio() = mapOf("/storage/emulated/0/Music/Sade" to 1204, "/storage/emulated/0/Download" to 58, "/storage/emulated/0/Download/Albums/Bloom" to 12, "/storage/emulated/0/Recordings" to 4)
        override fun getPlaylists() = lists
        override suspend fun insertPlaylist(playlist: Playlist) = lists.update { it + playlist }
        override suspend fun updatePlaylistTrackList(playlist: Playlist, trackList: List<Track>) = lists.update { l -> l.map { if (it.name == playlist.name) it.copy(trackList = trackList) else it } }
        override suspend fun renamePlaylist(playlist: Playlist, name: String) = lists.update { l -> l.map { if (it.name == playlist.name) it.copy(name = name) else it } }
        override suspend fun deletePlaylist(playlist: Playlist) = lists.update { l -> l.filter { it.name != playlist.name } }
    }

    protected val outside = object : Outside {
        override fun pickFolder() {}
        override fun pickPlaylist() {}
        override fun askForMusic() {}
    }

    protected fun model(all: List<Track>): Pair<PlayerViewModel, Fakes> {
        val ctx = rule.activity.applicationContext
        val f = Fakes(all)
        val settings = Settings(ctx)
        val vm = PlayerViewModel(
            savedPlayerState = SavedPlayerState(ctx), trackRepository = f, metadataProvider = OfflineMetadataProvider(),
            playlistRepository = f,
            unsupportedArtworkEditFormats = emptyList(), settings = settings, musicScanner = MusicScanner(ctx, settings),
            equalizerController = EqualizerController(ctx),
        )
        return vm to f
    }

    protected fun settle(ms: Long = 900) {
        var left = ms
        while (left > 0) {
            rule.mainClock.advanceTimeBy(50)
            shadowOf(android.os.Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(50))
            Thread.sleep(8)
            left -= 50
        }
    }

    protected fun shot(name: String, wait: Long = 300) {
        settle(wait)
        val v: View = rule.activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        v.draw(android.graphics.Canvas(b))
        File("build/screens").mkdirs()
        File("build/screens/$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
}

/** The whole app with a library: every page, the player, lyrics, menus and sheets. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class ScreensTest : Screens() {
    @Test fun screens() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val all = tracks()
        val (vm, f) = model(all)
        val pins = Pins(rule.activity.applicationContext)
        rule.setContent { MusicApp(vm, pins, outside) { f.getFoldersWithAudio() } }
        settle(2500)
        shot("01-songs")

        rule.runOnUiThread { vm.player = ExoPlayer.Builder(rule.activity).setUsePlatformDiagnostics(false).build() }
        settle(800)
        rule.runOnUiThread { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))) }
        settle(1500)
        shot("02-songs-playing")

        rule.onNodeWithContentDescription("Now playing", substring = true).performClick()
        settle(100); shot("05a-opening", 0)
        settle(1500); shot("05-player")

        // two taps on a side of the cover: two seconds that way
        rule.runOnUiThread { vm.player!!.pause(); vm.onEvent(PlayerScreenEvent.OnSeekTo(30_000L)) }; settle(600)
        fun twice(x: Float) { rule.onRoot().performTouchInput { doubleClick(androidx.compose.ui.geometry.Offset(width * x, height * 0.3f)) }; settle(150) }
        twice(0.8f); shot("05b-forward", 0); settle(900)
        rule.runOnUiThread { org.junit.Assert.assertEquals(32_000L, vm.player!!.currentPosition) }
        twice(0.2f); settle(900); twice(0.2f); settle(900)
        rule.runOnUiThread { org.junit.Assert.assertEquals(28_000L, vm.player!!.currentPosition) }

        // what was taken out stays out
        listOf("Lyrics", "Shuffle").forEach { rule.onAllNodesWithText(it).assertCountEquals(0) }

        rule.onNodeWithText("Up next").performClick(); settle(1200); shot("06-up-next-empty")
        rule.onNodeWithText("Add songs").performClick(); settle(1200)
        listOf("Bloom", "Caravan").forEach { rule.onAllNodesWithText(it).onLast().performClick(); settle(300) }
        shot("06b-add")
        rule.onNodeWithContentDescription("Search").performTextInput("mara"); settle(900)
        rule.onAllNodesWithText("Moonrise").onLast().performClick(); settle(300); shot("06c-add-search")
        rule.onNodeWithText("Done").performClick(); settle(1200)
        rule.onAllNodesWithContentDescription("Repeat, off").onLast().performClick(); settle(600); shot("06d-up-next")
        rule.runOnUiThread { vm.player!!.seekToNextMediaItem() }; settle(1200); shot("06e-went-round")
        rule.onNodeWithText("Clear").performClick(); settle(900)
        rule.onNodeWithContentDescription("Close up next").performClick(); settle(900)
        rule.onNodeWithContentDescription("Repeat, on").performClick(); settle(600)
        rule.onNodeWithText("Repeat one").assertExists()
        rule.onNodeWithContentDescription("Song details").performClick(); settle(1200); shot("08-details")
        rule.onNodeWithText("Quality").assertExists()
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; settle(900)
        rule.onNodeWithContentDescription("Close player").performClick(); settle(1500)

        // the header leaves on the way down and is back on the way up
        rule.onNodeWithTag("songs").performTouchInput { down(center); repeat(12) { moveBy(androidx.compose.ui.geometry.Offset(0f, -60f)) }; up() }; settle(1200); shot("08b-scrolled-down")
        rule.onNodeWithText("Search").assertIsNotDisplayed()
        rule.onNodeWithTag("songs").performTouchInput { down(center); repeat(6) { moveBy(androidx.compose.ui.geometry.Offset(0f, 60f)) }; up() }; settle(1200); shot("08c-scrolled-up")
        rule.onNodeWithText("Search").assertIsDisplayed()

        rule.onNodeWithContentDescription("More").performClick(); settle(900); shot("09-menu")
        rule.onNodeWithText("Sort by").performClick(); settle(1200); shot("10-sort")
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; settle(900)
        rule.onNodeWithContentDescription("More").performClick(); settle(900)
        rule.onNodeWithText("Loved").performClick(); settle(1500); shot("11-loved")
        rule.onNodeWithText("Edit").performClick(); settle(900); shot("12-loved-edit")
        rule.onNodeWithText("Done").performClick(); settle(600)
        rule.onNodeWithContentDescription("Back").performClick(); settle(900)

        rule.onNodeWithContentDescription("More").performClick(); settle(600)
        rule.onNodeWithText("Settings").performClick(); settle(1200); shot("13-settings")
        rule.onNodeWithText("About").performClick(); settle(1200); shot("13b-about")
        rule.onRoot().performTouchInput { down(center); repeat(12) { moveBy(androidx.compose.ui.geometry.Offset(0f, -100f)) }; up() }; settle(1500); shot("13c-about-end")
        rule.onRoot().performTouchInput { down(center); repeat(12) { moveBy(androidx.compose.ui.geometry.Offset(0f, 100f)) }; up() }; settle(1500)
        rule.onNodeWithContentDescription("Back").performClick(); settle(900)
        rule.onNodeWithText("Folders").performClick(); settle(1500); shot("14-folders")
        rule.onNodeWithContentDescription("Back").performClick(); settle(900)
        rule.onNodeWithContentDescription("Back").performClick(); settle(900)

        rule.onNodeWithText("Search").performClick(); settle(900); shot("15-search")
        rule.onNodeWithContentDescription("Search").performTextInput("mara"); settle(1200); shot("15b-search-results")
        rule.onNodeWithContentDescription("Back").performClick(); settle(900)

        rule.onAllNodesWithText("Afterglow").onFirst().performTouchInput { longClick() }; settle(1200); shot("16-song-sheet")
        assertTrue(File("build/screens/16-song-sheet.png").exists())
    }
}

/** No music yet: the calm empty pages. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class EmptyTest : Screens() {
    @Test fun empty() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        val (vm, _) = model(emptyList())
        val pins = Pins(rule.activity.applicationContext)
        rule.setContent { MusicApp(vm, pins, outside) { emptyMap() } }
        settle(2600); shot("20-empty")
        assertTrue(File("build/screens/20-empty.png").exists())
    }
}

/** First open. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class WelcomeTest : Screens() {
    @Test fun welcome() {
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread { rule.activity.actionBar?.hide() }
        rule.setContent { Welcome(WelcomeUi(false, {}, {}) {}) {} }
        settle(800); shot("23-welcome")
    }
}
