package com.dn0ne.player

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.Choreographer
import android.view.PixelCopy
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.media3.exoplayer.ExoPlayer
import androidx.test.platform.app.InstrumentationRegistry
import com.dn0ne.player.app.data.SavedPlayerState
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
import com.dn0ne.player.ui.Full
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pins
import java.io.DataOutputStream
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.sin
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.junit.Assert.assertTrue
import org.junit.Test

/** The whole app on a real Android, playing real sound: does the light hear it, does it move evenly, and what does it look like. */
class LightFilm {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val ctx = ins.targetContext
    private val dir = File(ctx.getExternalFilesDir(null), "film").apply { mkdirs() }

    /** A drum every second, for a fifth of it, over a quiet high tone. */
    private fun song(name: String): Uri {
        val rate = 44100; val n = rate * 60; val f = File(ctx.cacheDir, name)
        val pcm = ByteArray(n * 4)
        for (i in 0 until n) { val t = i / rate.toDouble(); val u = t % 1.0; val v = ((0.6 * sin(2 * PI * 55 * t) * exp(-u * 9) + 0.05 * sin(2 * PI * 880 * t)) * 30000).toInt(); for (c in 0..1) { pcm[i * 4 + c * 2] = v.toByte(); pcm[i * 4 + c * 2 + 1] = (v shr 8).toByte() } }
        fun le(v: Int, b: Int) = ByteArray(b) { (v shr (8 * it)).toByte() }
        DataOutputStream(f.outputStream().buffered()).use { o -> o.writeBytes("RIFF"); o.write(le(36 + pcm.size, 4)); o.writeBytes("WAVEfmt "); o.write(le(16, 4)); o.write(le(1, 2)); o.write(le(2, 2)); o.write(le(rate, 4)); o.write(le(rate * 4, 4)); o.write(le(4, 2)); o.write(le(16, 2)); o.writeBytes("data"); o.write(le(pcm.size, 4)); o.write(pcm) }
        return Uri.fromFile(f)
    }
    private fun cover(name: String): Uri { val f = File(ctx.cacheDir, "$name.jpg"); ins.context.assets.open("$name.jpg").use { i -> f.outputStream().use { i.copyTo(it) } }; return Uri.fromFile(f) }

    private class Fakes(val all: List<Track>) : TrackRepository, PlaylistRepository {
        val lists = MutableStateFlow(listOf(Playlist(LOVED, all.take(1))))
        override fun getTracks() = all
        override fun getFoldersWithAudio() = emptyMap<String, Int>()
        override fun getPlaylists() = lists
        override suspend fun insertPlaylist(playlist: Playlist) {}
        override suspend fun updatePlaylistTrackList(playlist: Playlist, trackList: List<Track>) {}
        override suspend fun renamePlaylist(playlist: Playlist, name: String) {}
        override suspend fun deletePlaylist(playlist: Playlist) {}
    }

    private fun shot(a: Activity, name: String): Bitmap {
        val v = a.window.decorView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); val got = CountDownLatch(1)
        val aside = HandlerThread("copy").apply { start() }
        PixelCopy.request(a.window, b, { got.countDown() }, Handler(aside.looper)); got.await(5, TimeUnit.SECONDS); aside.quitSafely()
        File(dir, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        return b
    }
    private fun light(b: Bitmap, side: Boolean): Float {
        var t = 0L; var n = 0
        for (y in 0 until b.height step 23) for (x in 0 until b.width step 23) if (if (side) x > b.height * 1.25f && y < b.height * 0.4f else y > b.width * 1.2f && y < b.width * 1.32f) { val c = b.getPixel(x, y); t += (c shr 16 and 255) + (c shr 8 and 255) + (c and 255); n++ }
        return t / n.toFloat()
    }

    @Test fun film() {
        com.dn0ne.player.ui.which = InstrumentationRegistry.getArguments().getString("light") ?: "new"
        com.dn0ne.player.ui.shines = InstrumentationRegistry.getArguments().getString("light") != "off"
        Log.i("FILM", "start, light ${com.dn0ne.player.ui.which}")
        val a = ins.startActivitySync(Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) as ComponentActivity; Thread.sleep(3500)
        Log.i("FILM", "open")
        val names = listOf("Maybe for you there’s a tomorrow (magic by medicine)" to "fog", "Petals" to "bloom", "Heat Lines" to "dunes")
        val all = names.mapIndexed { i, (n, c) -> val u = song("$i.wav"); Track(uri = u, mediaItem = mediaItemOf(u), coverArtUri = cover(c), duration = 60_000, size = 1, dateModified = 1, data = u.path!!, title = n, artist = "whatlill", album = "One", albumArtist = "whatlill") }
        lateinit var vm: PlayerViewModel; lateinit var ui: com.dn0ne.player.ui.Ui
        ins.runOnMainSync {
            val f = Fakes(all); val set = Settings(ctx)
            vm = PlayerViewModel(savedPlayerState = SavedPlayerState(ctx), trackRepository = f, playlistRepository = f, settings = set, musicScanner = MusicScanner(ctx, set))
            val out = object : Outside {
                override fun pickFolder() {}; override fun pickPlaylist() {}; override fun askForMusic() {}
                override fun full(mode: Full) { a.requestedOrientation = if (mode == Full.Landscape) android.content.pm.ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE else android.content.pm.ActivityInfo.SCREEN_ORIENTATION_PORTRAIT }
            }
            com.dn0ne.player.ui.seen = { ui = it }
            a.setContent { MusicApp(vm, Pins(ctx), out) { emptyMap() } }
        }
        Log.i("FILM", "app"); Thread.sleep(2500)
        ins.runOnMainSync { vm.player = ExoPlayer.Builder(a, Heard(ctx)).build() }; Thread.sleep(600)
        ins.runOnMainSync { vm.onEvent(PlayerScreenEvent.OnTrackClick(all.first(), Playlist(null, all))); vm.player!!.repeatMode = androidx.media3.common.Player.REPEAT_MODE_ONE }; Thread.sleep(2500)
        Log.i("FILM", "plays")
        // made ahead, while nothing else is going on: this phone has to draw everything by hand
        val big = a.window.decorView
        kotlinx.coroutines.runBlocking {
            for ((t, side) in listOf(all[1] to true, all[0] to true, all[0] to false)) {
                val t0 = System.nanoTime(); com.dn0ne.player.ui.Melted.make(ctx, t, if (side) big.height else big.width, if (side) big.width else big.height, true, side)
                Log.i("FILM", "made ${t.title} on its side $side in ${(System.nanoTime() - t0) / 1_000_000} ms")
            }
        }
        ins.runOnMainSync { ui.scope.launch { ui.expand.snapTo(1f) } }; Thread.sleep(4000)

        // what is heard, against where the song is
        fun follow(name: String): Pair<Float, Float> {
            val done = CountDownLatch(1); val seen = ArrayList<FloatArray>(); val t0 = System.nanoTime()
            ins.runOnMainSync {
                Choreographer.getInstance().postFrameCallback(object : Choreographer.FrameCallback {
                    override fun doFrame(n: Long) {
                        seen += floatArrayOf((n - t0) / 1e9f, (vm.player!!.currentPosition % 1000) / 1000f, Ear.level(System.nanoTime()))
                        if (n - t0 < 6_000_000_000L) Choreographer.getInstance().postFrameCallback(this) else done.countDown()
                    }
                })
            }
            done.await(20, TimeUnit.SECONDS)
            val heard = seen.filter { it[2] >= 0f }
            val on = heard.filter { it[1] in 0.04f..0.14f }.map { it[2] }.average().toFloat(); val off = heard.filter { it[1] in 0.6f..0.95f }.map { it[2] }.average().toFloat()
            val gaps = seen.zipWithNext { p, q -> q[0] - p[0] }.sorted()
            Log.i("FILM", "$name heard ${heard.size} of ${seen.size}; on the drum $on, between $off; frames: middle ${gaps[gaps.size / 2] * 1000} ms, 95 of 100 under ${gaps[gaps.size * 95 / 100] * 1000} ms, longest ${gaps.last() * 1000} ms")
            Log.i("FILM", "$name by tenths of a second after the drum: " + (0..9).joinToString(" ") { k -> "%.2f".format(heard.filter { (it[1] * 10).toInt() == k }.map { it[2] }.average()) })
            assertTrue("$name: hears it: $on $off", heard.size > seen.size * 0.8f && on > 0.3f && on > off * 3)
            return on to off
        }
        // the borrowed phone draws without a graphics chip and is very slow: wait for the glow, however long it takes
        fun glow(name: String, t: Track, side: Boolean) {
            val v = a.window.decorView; val t0 = System.nanoTime()
            while (com.dn0ne.player.ui.Melted.get(t, v.width, v.height, true, side) == null && System.nanoTime() - t0 < 150_000_000_000L) Thread.sleep(200)
            Log.i("FILM", "$name glow after ${(System.nanoTime() - t0) / 1_000_000} ms at ${v.width}x${v.height}"); Thread.sleep(2500)
        }
        fun moves(name: String, side: Boolean) {
            val l = (0 until 8).map { i -> val b = shot(a, "$name-$i"); Thread.sleep(170); light(b, side) }
            Log.i("FILM", "$name light " + l.joinToString(" ") { "%.1f".format(it) })
            assertTrue("$name: the light moves: $l", l.max() - l.min() > 2f)
        }
        // taking pictures is what kills the borrowed phone: only as many as asked for
        val many = InstrumentationRegistry.getArguments().getString("many") != null
        glow("upright", all[0], false); follow("upright"); if (many) moves("upright", false)
        for (i in 1..12) { Thread.sleep(5000); val m = android.os.Debug.MemoryInfo(); android.os.Debug.getMemoryInfo(m); Log.i("FILM", "upright for ${i * 5} s, graphics ${m.getMemoryStat("summary.graphics")} KB, native ${m.getMemoryStat("summary.native-heap")} KB, java ${m.getMemoryStat("summary.java-heap")} KB") }
        ins.runOnMainSync { ui.scope.launch { ui.lie() } }; Thread.sleep(5500)
        val v = a.window.decorView; assertTrue("lies", v.width > v.height)
        glow("lying", all[0], true); follow("lying"); if (many) moves("lying", true)
        ins.runOnMainSync { vm.onEvent(PlayerScreenEvent.OnSeekToNextClick) }
        if (many) for (i in 0..5) { shot(a, "next-$i"); Thread.sleep(60) }; glow("next", all[1], true); shot(a, "next-9")
        Log.i("FILM", "pause"); ins.runOnMainSync { vm.onEvent(PlayerScreenEvent.OnPauseClick) }; Thread.sleep(15_000)
        val p = light(shot(a, "paused-0"), true); Thread.sleep(700); val q = light(shot(a, "paused-1"), true)
        Log.i("FILM", "paused $p $q"); assertTrue("paused it rests: $p $q", abs(p - q) < 0.4f)
        ins.runOnMainSync { ui.scope.launch { ui.rise() } }; Thread.sleep(9000); assertTrue("back upright", a.window.decorView.height > a.window.decorView.width); Log.i("FILM", "back upright"); shot(a, "back")
    }
}
