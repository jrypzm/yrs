package com.dn0ne.player

import android.app.Application
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Looper
import androidx.media3.common.Player
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.playback.Entry
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.playback.Queue
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.out.Now
import com.dn0ne.player.out.Press
import com.dn0ne.player.out.press
import java.time.Duration
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.startKoin
import org.koin.core.context.stopKoin
import org.koin.dsl.module
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The buttons outside the app, against the real player service, starting from a phone where Pearl is not running. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w412dp-h915dp-xxhdpi", application = Application::class)
class ServiceTest {
    private val ctx: Application = RuntimeEnvironment.getApplication()
    private val songs = (1..3).map { i ->
        val uri = Uri.parse("content://media/external/audio/media/$i")
        Track(uri, mediaItemOf(uri), Uri.EMPTY, 180_000, 1, 1, "/storage/emulated/0/Music/$i.flac", title = "Song $i", artist = "Someone")
    }
    private val lists = object : PlaylistRepository {
        val all = MutableStateFlow(listOf(Playlist(LOVED, emptyList())))
        override fun getPlaylists() = all
        override suspend fun insertPlaylist(playlist: Playlist) = all.update { it + playlist }
        override suspend fun updatePlaylistTrackList(playlist: Playlist, trackList: List<Track>) = all.update { l -> l.map { if (it.name == playlist.name) it.copy(trackList = trackList) else it } }
        override suspend fun renamePlaylist(playlist: Playlist, name: String) {}
        override suspend fun deletePlaylist(playlist: Playlist) {}
    }
    private val library = object : TrackRepository { override fun getTracks() = songs; override fun getFoldersWithAudio() = emptyMap<String, Int>() }
    private val saved = SavedPlayerState(ctx)
    private val notes get() = shadowOf(ctx.getSystemService(NotificationManager::class.java))

    @Before fun begin() {
        startKoin { modules(module { single<TrackRepository> { library }; single<PlaylistRepository> { lists }; single { saved }; single { Settings(ctx) } }) }
        saved.saveQueue(Queue(songs.map { Entry(it, false) }, 1, null)); saved.saveMoment(songs[1].uri.toString(), 42_000); saved.playbackMode = PlaybackMode.Repeat
    }
    @After fun end() = stopKoin()

    private fun pass(ms: Long = 1500) { var t = ms; while (t > 0) { shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(50)); Thread.sleep(10); t -= 50 } }
    private fun until(what: String, ok: () -> Boolean) { repeat(150) { if (ok()) return; pass(100); Thread.sleep(40) }; throw AssertionError(what) }
    private fun intent(p: Press) = shadowOf(press(ctx, p)).savedIntent
    private fun loved() = lists.all.value.first { it.name == LOVED }.trackList.map { it.uri }

    @Test fun buttons() {
        val c = Robolectric.buildService(PlaybackService::class.java, intent(Press.Play)).create()
        val service = c.get()
        val player = PlaybackService::class.java.getDeclaredField("mediaSession").apply { isAccessible = true }.get(service).let { (it as androidx.media3.session.MediaSession).player }
        assertEquals(0, player.mediaItemCount)

        // play, from nothing: the last list, the last song, the last moment, and a sign to Android at once
        service.onStartCommand(intent(Press.Play), 0, 1)
        assertEquals(3, player.mediaItemCount); assertEquals(1, player.currentMediaItemIndex); assertTrue(player.playWhenReady)
        assertEquals(42_000L, player.currentPosition); assertEquals(Player.REPEAT_MODE_ALL, player.repeatMode)
        assertNotNull("comes forward", shadowOf(service).lastForegroundNotification)
        // these songs have no files, so the player steps through them until it gives up; Pearl goes along
        until("follows the player") { service.front.now != null && service.front.now?.song == player.currentMediaItem?.mediaId }
        val now = service.front.now!!
        assertEquals(songs.first { it.uri.toString() == now.song }.title, now.name)

        // one card only, and it is the phone's own music card
        val cards = notes.allNotifications
        assertEquals(1, cards.size); assertTrue(cards[0].extras.getString(android.app.Notification.EXTRA_TEMPLATE)!!.endsWith("MediaStyle"))
        assertEquals(null, cards[0].bigContentView)

        // locked: no music card for Samsung to show, only a sign nobody sees; open again: the card is back
        val keys = shadowOf(ctx.getSystemService(android.app.KeyguardManager::class.java))
        fun card() = shadowOf(service).lastForegroundNotification?.extras?.getString(android.app.Notification.EXTRA_TEMPLATE)?.endsWith("MediaStyle") == true
        fun screen(action: String) { ctx.sendBroadcast(Intent(action)); pass(300) }
        until("ready") { if (player.playbackState == Player.STATE_IDLE) player.prepare(); player.playbackState != Player.STATE_IDLE }
        keys.setKeyguardLocked(true); screen(Intent.ACTION_SCREEN_ON)
        assertTrue(service.front.quiet()); assertFalse(card())
        // pressed on the lock screen, still none
        service.onStartCommand(intent(Press.Play), 0, 3); pass(300); assertFalse(card())
        keys.setKeyguardLocked(false); screen(Intent.ACTION_USER_PRESENT); assertFalse(service.front.quiet())
        Settings(ctx).phonePlayerWhenLocked = true; keys.setKeyguardLocked(true); assertFalse("asked for", service.front.quiet())
        c.destroy()
        assertEquals(null, PlaybackService.running)
        assertFalse("the note says paused", Now.kept(ctx)!!.playing)
    }
}
