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
    private fun one(k: Kind, f: Found, lanes: Int): Pair<Double, List<String>> {
        val file = File.createTempFile("net", ".part"); val r = RandomAccessFile(file, "rw"); val t = System.nanoTime(); val g = Fetch(id, f, listOf(Want(k.itag, k.size, 0)), r.channel, Stop())
        try { g.run(lanes) } catch (e: Exception) { println("   failed $e ${g.notes}"); return 999.0 to g.notes } finally { r.close(); file.delete() }
        return s(t) to g.notes
    }
    @Test fun net() {
        val label = System.getProperty("net") ?: ""; assumeTrue(label.isNotEmpty()); println("== $label"); var t = System.nanoTime(); var f = Tube.look(id).first; println("asked: %.2f".format(s(t))); t = System.nanoTime(); Tube.forget(id); f = Tube.look(id).first; println("asked again: %.2f".format(s(t)))
        val song = f.opus!!; val hd = f.films.first { it.itag == 399 }; val k4 = f.films.first { it.itag == 401 }
        for (n in listOf(1, 3, 6)) { val a = (1..9).map { one(song, f, n) }; val l = a.map { it.first }.sorted(); println("song %.1f MB, $n lines: %.2f s, slowest %.2f  %s".format(song.size / 1048576.0, l[4], l[8], a.flatMap { it.second }.take(3))) }
        for (n in listOf(4, 10, 16)) { val a = (1..3).map { one(hd, f, n) }; val l = a.map { it.first }.sorted(); println("1080p %d MB, $n lines: %.2f s = %d MB/s, slowest %.2f  %s".format(hd.size shr 20, l[1], (hd.size / 1048576.0 / l[1]).toInt(), l[2], a.flatMap { it.second }.take(3))) }
        for (n in listOf(4, 10, 16, 24)) { val a = (1..2).map { one(k4, f, n) }; val l = a.map { it.first }.sorted(); println("4K %d MB, $n lines: %.2f s = %d MB/s, slowest %.2f  %s".format(k4.size shr 20, l[0], (k4.size / 1048576.0 / l[0]).toInt(), l[1], a.flatMap { it.second }.take(3))) }
    }
}
