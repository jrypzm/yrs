package com.dn0ne.player

import android.net.Uri
import android.os.SystemClock
import android.util.Log
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import kotlin.math.abs
import org.junit.Assert.assertTrue
import org.junit.Test

/** How much the phone is woken for a FLAC song, the usual way and Pearl's, and whether anything is lost by it. */
class RestTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val ctx = ins.targetContext
    private fun song(name: String): Uri { val f = File(ctx.cacheDir, name); ins.context.assets.open("tune.flac").use { i -> f.outputStream().use { i.copyTo(it) } }; return Uri.fromFile(f) }
    private fun <T> main(what: () -> T): T { var r: T? = null; ins.runOnMainSync { r = what() }; @Suppress("UNCHECKED_CAST") return r as T }

    private class Woken(val times: Long, val ms: Float)
    /** Everything this app's threads have done so far, and the playing thread by itself. */
    private fun count(): Pair<Woken, Woken> {
        var all = 0L; var ns = 0L; var one = 0L; var oneNs = 0L
        File("/proc/self/task").listFiles()?.forEach { t ->
            runCatching {
                val woken = File(t, "status").readLines().first { it.startsWith("voluntary") }.filter { it.isDigit() }.toLong()
                val ran = File(t, "schedstat").readText().trim().split(" ")[0].toLong()
                all += woken; ns += ran
                if (File(t, "comm").readText().startsWith("ExoPlayer:Play")) { one += woken; oneNs += ran }
            }
        }
        return Woken(all, ns / 1e6f) to Woken(one, oneNs / 1e6f)
    }

    private fun play(name: String, punctual: Boolean, make: () -> ExoPlayer): FloatArray {
        val e = main { make() }; val p: Player = if (punctual) Punctual(e) else e; var under = 0; var changed = 0L
        val a = song("a.flac"); val b = song("b.flac")
        main {
            e.addAnalyticsListener(object : AnalyticsListener { override fun onAudioUnderrun(e: AnalyticsListener.EventTime, size: Int, ms: Long, since: Long) { under++ } })
            p.addListener(object : Player.Listener { override fun onMediaItemTransition(m: MediaItem?, reason: Int) { if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) changed = SystemClock.elapsedRealtime() } })
            p.setMediaItems(listOf(MediaItem.fromUri(a), MediaItem.fromUri(b))); p.prepare(); p.play()
        }
        fun at() = main { p.currentPosition }
        fun begins(from: Long): Long { val t = SystemClock.elapsedRealtime(); while (at() <= from + 20 && SystemClock.elapsedRealtime() - t < 5000) Thread.sleep(5); return SystemClock.elapsedRealtime() - t }
        val start = begins(0); Thread.sleep(4000)
        val (all0, one0) = count(); val t0 = SystemClock.elapsedRealtime(); val p0 = at()
        Thread.sleep(24_000)
        val (all1, one1) = count(); val sec = (SystemClock.elapsedRealtime() - t0) / 1000f; val gone = (at() - p0) / 1000f
        // read sixty times a second, it goes on as evenly as a clock
        var worst = 0L; val s0 = SystemClock.elapsedRealtime(); val q0 = at()
        repeat(180) { Thread.sleep(16); val t = SystemClock.elapsedRealtime(); worst = maxOf(worst, abs((at() - q0) - (t - s0))) }
        // pausing, jumping
        val before = at(); main { p.pause() }; val told = at(); Thread.sleep(300); val held = at(); Thread.sleep(700); val still = abs(at() - held)
        main { p.play() }; Thread.sleep(500); main { p.seekTo(33_000) }; val jump = begins(33_000)
        // the song ends when it ends
        val left = 40_000 - at(); val t1 = SystemClock.elapsedRealtime(); while (changed == 0L && SystemClock.elapsedRealtime() - t1 < 12_000) Thread.sleep(10)
        val off = changed - t1 - left
        Thread.sleep(2500); val after = at(); val since = SystemClock.elapsedRealtime() - changed
        main { p.release() }
        Log.i("FILM", "$name: playing thread woken %.1f times a second, busy %.1f ms a second; whole app %.1f times, %.1f ms; %.2f s played in %.2f s; %d gaps; at most %d ms beside the clock; paused at %d, told %d, was %d; starts in %d ms, jumps in %d ms, pause drifts %d ms, next song %d ms off, then at %d ms after %d ms".format(
            (one1.times - one0.times) / sec, (one1.ms - one0.ms) / sec, (all1.times - all0.times) / sec, (all1.ms - all0.ms) / sec, gone, sec, under, worst, held, told, before, start, jump, still, off, after, since))
        return floatArrayOf((one1.times - one0.times) / sec, (one1.ms - one0.ms) / sec, abs(gone - sec), under.toFloat(), start.toFloat(), jump.toFloat(), abs(off).toFloat(), still.toFloat(), abs(after - since).toFloat(), worst.toFloat(), abs(told - held).toFloat())
    }

    @Test fun rests() {
        val usual = play("usual", false) { ExoPlayer.Builder(ctx, DefaultRenderersFactory(ctx)).experimentalSetDynamicSchedulingEnabled(false).build() }
        val pearl = play("pearl", true) { player(ctx) }
        assertTrue("woken less: ${usual[0]} ${pearl[0]}", pearl[0] < usual[0] / 4)
        assertTrue("keeps time ${pearl[2]}", pearl[2] < 0.15f); assertTrue("no gaps", pearl[3] == 0f)
        assertTrue("starts and jumps at once ${pearl[4]} ${pearl[5]}", pearl[4] < usual[4] + 700 && pearl[5] < usual[5] + 700)
        assertTrue("the next song on time ${pearl[6]}", pearl[6] < 500 && pearl[8] < 500); assertTrue("pause holds", pearl[7] < 60)
        assertTrue("an even clock ${pearl[9]}", pearl[9] < 90); assertTrue("pausing never jumps ${pearl[10]}", pearl[10] < 90)
    }
}
