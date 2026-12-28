package com.dn0ne.player

import android.app.Application
import android.app.KeyguardManager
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
import com.dn0ne.player.out.Buttons
import com.dn0ne.player.out.Notice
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
        startKoin { modules(module { single<TrackRepository> { library }; single<PlaylistRepository> { lists }; single { saved }; single { Settings(ctx) }; single { EqualizerController(ctx) } }) }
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
        until("follows the player") { service.front.now?.song == songs[1].uri.toString() }
        val now = service.front.now!!
        assertEquals("Song 2", now.name); assertEquals(PlaybackMode.Repeat, now.mode); assertFalse(now.loved)

        // the word Repeat: this song, off, everything
        for (m in listOf(PlaybackMode.RepeatOne, PlaybackMode.Off, PlaybackMode.Repeat)) {
            Buttons().onReceive(ctx, intent(Press.Repeat)); until("mode $m") { service.front.now!!.mode == m }
            assertEquals(m, saved.playbackMode); assertEquals(m, service.front.now!!.mode)
        }
        // open: Pearl's card. Locked: the phone's own. Without leave to post: also the phone's own.
        until("a card") { service.front.notice.own() }
        val keys = shadowOf(ctx.getSystemService(KeyguardManager::class.java))
        keys.setKeyguardLocked(true); assertFalse(service.front.notice.own())
        keys.setKeyguardLocked(false); assertTrue(service.front.notice.own())
        notes.setNotificationsEnabled(false); assertFalse(service.front.notice.own()); notes.setNotificationsEnabled(true)

        val at = player.currentMediaItemIndex
        service.onStartCommand(intent(Press.Next), 0, 2); assertEquals((at + 1) % 3, player.currentMediaItemIndex)
        c.destroy()
        assertEquals(null, PlaybackService.running)
        assertFalse("the note says paused", Now.kept(ctx)!!.playing)
    }

    @Test fun heartWithoutPlayer() {
        Now.keep(ctx, Now.of(songs[0], 0, false, false, PlaybackMode.Off, 0))
        val i = intent(Press.Love)
        for (on in listOf(true, false)) {
            ctx.registerReceiver(Buttons(), android.content.IntentFilter(i.action), Context.RECEIVER_NOT_EXPORTED).let { }
            ctx.sendBroadcast(Intent(i.action).setPackage(ctx.packageName)); until("loved $on") { Now.kept(ctx)!!.loved == on }
            assertEquals(on, songs[0].uri in loved()); assertEquals(on, Now.kept(ctx)!!.loved)
            shadowOf(ctx).registeredReceivers.map { it.broadcastReceiver }.filterIsInstance<Buttons>().forEach { ctx.unregisterReceiver(it) }
        }
        val r = intent(Press.Repeat); Buttons().let { b -> ctx.registerReceiver(b, android.content.IntentFilter(r.action), Context.RECEIVER_NOT_EXPORTED) }
        ctx.sendBroadcast(Intent(r.action).setPackage(ctx.packageName)); until("repeat") { saved.playbackMode != PlaybackMode.Repeat }
        assertEquals(PlaybackMode.RepeatOne, saved.playbackMode)
    }
}
