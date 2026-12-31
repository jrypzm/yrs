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
    /** How often one link may be asked before YouTube has enough of it. */
    @Test fun limit() {
        assumeTrue((System.getProperty("net") ?: "") == "limit"); println("== limit")
        for ((itag, piece) in listOf(Pair(251, 64 shl 10), Pair(251, 1 shl 20), Pair(399, 1 shl 20), Pair(401, 1 shl 20), Pair(401, 4 shl 20), Pair(401, 9 shl 20))) for (round in 0..1) {
            Tube.forget(id); val f = Tube.look(id).first; val k = f.kind(itag)!!; val u = android.net.Uri.parse(k.url); var l = Line(u.host!!, f.road); val b = ByteArray(256 shl 10); var n = 0; var bytes = 0L; var code = 0; val t = System.nanoTime()
            while (n < 1500 && s(t) < 40) { val from = (n.toLong() * piece) % maxOf(1L, k.size - piece); if (!l.good) l = Line(u.host!!, f.road); val a = l.ask("GET", u.encodedPath + "?" + u.encodedQuery, mapOf("User-Agent" to f.agent, "Range" to "bytes=$from-${from + piece - 1}")); code = a.code; if (code != 206) break; while (true) { val r = a.read(b, 0, b.size); if (r < 0) break; bytes += r }; n++ }
            l.close(); println("MB limit: itag $itag, pieces of ${piece shr 10} KB: $n answers, ${bytes shr 20} MB, ${bytes * 10 / k.size / 10.0} times the file, then $code after %.1f s".format(s(t)))
            // is it only that link, or this whole computer?
            Tube.forget(id); val f2 = Tube.look(id).first; val u2 = android.net.Uri.parse(f2.kind(itag)!!.url); val l2 = Line(u2.host!!, f2.road); println("MB a new link: ${l2.ask("GET", u2.encodedPath + "?" + u2.encodedQuery, mapOf("User-Agent" to f2.agent, "Range" to "bytes=0-65535")).code}"); l2.close()
            val o = android.net.Uri.parse(f.films.first { it.itag != itag }.url); val l3 = Line(o.host!!, f.road); println("MB another file of the old answer: ${l3.ask("GET", o.encodedPath + "?" + o.encodedQuery, mapOf("User-Agent" to f.agent, "Range" to "bytes=0-65535")).code}"); l3.close()
        }
    }
    @Test fun net() {
        val label = System.getProperty("net") ?: ""; assumeTrue(label.isNotEmpty() && label != "limit"); println("== $label"); var t = System.nanoTime(); var f = Tube.look(id).first; println("asked: %.2f".format(s(t))); t = System.nanoTime(); Tube.forget(id); f = Tube.look(id).first; println("asked again: %.2f".format(s(t)))
        val song = f.opus!!; val hd = f.films.first { it.itag == 399 }; val k4 = f.films.first { it.itag == 401 }
        for (n in listOf(1, 3, 6)) { Tube.forget(id); f = Tube.look(id).first; val a = (1..5).map { one(f.opus!!, f, n) }; val l = a.map { it.first }.sorted(); println("song %.1f MB, $n lines: %.2f s, slowest %.2f  %s".format(song.size / 1048576.0, l[2], l[4], a.flatMap { it.second }.take(3))) }
        for (n in listOf(4, 10, 16)) { val a = (1..3).map { one(hd, f, n) }; val l = a.map { it.first }.sorted(); println("1080p %d MB, $n lines: %.2f s = %d MB/s, slowest %.2f  %s".format(hd.size shr 20, l[1], (hd.size / 1048576.0 / l[1]).toInt(), l[2], a.flatMap { it.second }.take(3))) }
        for (n in listOf(4, 10, 16)) { val a = (1..2).map { one(k4, f, n) }; val l = a.map { it.first }.sorted(); println("4K %d MB, $n lines: %.2f s = %d MB/s, slowest %.2f  %s".format(k4.size shr 20, l[0], (k4.size / 1048576.0 / l[0]).toInt(), l[1], a.flatMap { it.second }.take(3))) }
    }
}
