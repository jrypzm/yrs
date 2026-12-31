package com.yrs.diver

import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.io.RandomAccessFile

/** The real engine against the real YouTube, on a machine with fast internet: what it can do when nothing else is in its way. */
@RunWith(RobolectricTestRunner::class) @Config(manifest = Config.NONE, sdk = [34])
class NetTest {
    private val id = "dQw4w9WgXcQ"
    private fun s(t0: Long) = (System.nanoTime() - t0) / 1e9
    private fun one(k: Kind, f: Found, new: Boolean, a: Int, b: Int): Pair<Double, String> {
        val file = File.createTempFile("net", ".part"); val r = RandomAccessFile(file, "rw"); val t = System.nanoTime(); val w = listOf(Want(k.itag, k.size, 0)); val stop = Stop(); var said = ""; val dog = kotlin.concurrent.thread(isDaemon = true) { try { Thread.sleep(90_000); stop.now() } catch (_: InterruptedException) {} }
        try { if (new) { val g = Fetch(id, f, w, r.channel, stop); try { g.run(a, b) } finally { said = g.story() } } else { val g = OldFetch(id, f, w, r.channel, stop); try { g.run(a) } finally { said = g.notes.toString() } } } catch (e: Exception) { println("MB   failed $e $said"); return 999.0 to said } finally { dog.interrupt(); r.close(); file.delete() }
        return s(t) to said
    }
    @Test fun net() {
        val label = System.getProperty("net") ?: ""; assumeTrue(label.isNotEmpty()); println("== $label"); val t = System.nanoTime(); var f = Tube.look(id).first; println("asked: %.2f".format(s(t)))
        for ((name, itag, n) in listOf(Triple("song", 251, 5), Triple("1080p", 399, 3), Triple("4K", 401, 2))) for (new in listOf(false, true)) {
            Tube.forget(id); Line.clear(); f = Tube.look(id).first; val k = f.kind(itag)!!; val a = (1..n).map { if (itag == 251) Line.clear(); one(k, f, new, if (itag == 251) (if (new) 4 else 3) else if (new) 8 else 10, if (itag == 251) 12 else 20) }; val l = a.map { it.first }.sorted()
            println("MB $name ${k.size shr 20} MB ${if (new) "NEW" else "old"}: %.2f s = %.1f MB/s, slowest %.2f   %s".format(l[l.size / 2], k.size / 1048576.0 / l[l.size / 2], l.last(), a.last().second.take(330)))
        }
    }
}
