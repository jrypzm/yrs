package com.dn0ne.player

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.HandlerThread
import android.util.Log
import android.view.FrameMetrics
import android.view.Window
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.animateScrollBy
import androidx.test.platform.app.InstrumentationRegistry
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.core.data.MusicScanner
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pins
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.launch
import org.junit.Assert.assertTrue
import org.junit.Test

/** How much work Pearl has with every picture while a long list goes by. What the graphics chip does is not counted: the test phone has none. */
class ScrollTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val ctx = ins.targetContext

    @Test fun scrolls() {
        val a = ins.startActivitySync(Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) as ComponentActivity; Thread.sleep(3000)
        val art = listOf("fog", "bloom", "dunes").map { n -> File(ctx.cacheDir, "$n.jpg").also { f -> ins.context.assets.open("$n.jpg").use { i -> f.outputStream().use { i.copyTo(it) } } }.let(Uri::fromFile) }
        val words = "Lantern Petals Heat Lines Tomorrow Haze Mirage Dunes Kindling Embers Golden Velvet Ocean Silver Paper Moon".split(" ")
        val all = List(600) { i -> val u = Uri.parse("file:///data/none/$i.flac"); Track(uri = u, mediaItem = mediaItemOf(u), coverArtUri = art[i % 3], duration = 60_000 + i * 700, size = 1, dateModified = 1, data = u.path!!, title = "${words[i % words.size]} ${words[i * 7 % words.size]} $i", artist = "Mara ${words[i * 3 % words.size]}", album = "Album ${i / 9}", albumArtist = "Mara") }
        lateinit var ui: com.dn0ne.player.ui.Ui
        ins.runOnMainSync {
            val f = LightFilm.Fakes(all); val set = Settings(ctx)
            val vm = PlayerViewModel(savedPlayerState = SavedPlayerState(ctx), trackRepository = f, playlistRepository = f, settings = set, musicScanner = MusicScanner(ctx, set))
            com.dn0ne.player.ui.seen = { ui = it }
            a.setContent { MusicApp(vm, Pins(ctx), object : Outside { override fun pickFolder() {}; override fun pickPlaylist() {}; override fun askForMusic() {} }) { emptyMap() } }
        }
        Thread.sleep(3500)
        val aside = HandlerThread("frames").apply { start() }
        fun watch(name: String, go: suspend () -> Unit): Float {
            val cost = ArrayList<Float>(); val done = CountDownLatch(1)
            val l = Window.OnFrameMetricsAvailableListener { _, m, _ ->
                val c = m.getMetric(FrameMetrics.INPUT_HANDLING_DURATION) + m.getMetric(FrameMetrics.ANIMATION_DURATION) + m.getMetric(FrameMetrics.LAYOUT_MEASURE_DURATION) + m.getMetric(FrameMetrics.DRAW_DURATION)
                synchronized(cost) { cost += c / 1e6f }
            }
            ins.runOnMainSync { a.window.addOnFrameMetricsAvailableListener(l, Handler(aside.looper)); ui.scope.launch { go(); done.countDown() } }
            assertTrue(done.await(60, TimeUnit.SECONDS)); Thread.sleep(300)
            ins.runOnMainSync { a.window.removeOnFrameMetricsAvailableListener(l) }
            val s = synchronized(cost) { cost.sorted() }
            Log.i("FILM", "$name: ${s.size} pictures; work for each: middle %.1f ms, 95 of 100 under %.1f, longest %.1f; over 8 ms %d, over 16 ms %d".format(s[s.size / 2], s[s.size * 95 / 100], s.last(), s.count { it > 8f }, s.count { it > 16f }))
            return s[s.size / 2]
        }
        // the first round warms everything up, as a day of use does
        repeat(2) { ui.songs.let { l -> watch("warming") { l.animateScrollBy(24_000f, tween(4000, easing = LinearEasing)) }; watch("warming back") { l.animateScrollBy(-24_000f, tween(4000, easing = LinearEasing)) } } }
        repeat(2) { ui.songs.let { l -> watch("list, slowly") { l.animateScrollBy(6_000f, tween(5000, easing = LinearEasing)) }; watch("list, fast") { l.animateScrollBy(30_000f, tween(5000, easing = LinearEasing)) }; watch("list, back") { l.animateScrollBy(-36_000f, tween(5000, easing = LinearEasing)) } } }
        a.finish(); com.dn0ne.player.ui.seen = {}
    }
}
