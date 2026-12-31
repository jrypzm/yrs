package com.yrs.diver

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.io.RandomAccessFile
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.nio.channels.FileChannel
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.CRC32
import kotlin.concurrent.thread

/** YouTube's servers as a home meets them on a bad day, played here: every download must be right to the last byte, and quick. */
@RunWith(RobolectricTestRunner::class) @Config(manifest = Config.NONE, sdk = [34])
class HomeTest {
    private val big = ByteArray(48 shl 20) { ((it * 2654435761L.toInt()) ushr 13).toByte() }; private val song = big.copyOf(3_400_000)
    /** `each` megabytes a second for one line, `all` for the server; `bad` decides what goes wrong with the n-th answer. */
    private inner class Server(val ip: String, val port: Int, val each: Double, val all: Double = 1e4, val delay: Long = 15, val bad: (Int, Int) -> String = { _, _ -> "" }) {
        val s = ServerSocket().apply { reuseAddress = true; bind(InetSocketAddress(ip, port)) }; val lines = AtomicInteger(); val asked = AtomicInteger(); private var free = System.nanoTime()
        init { thread(isDaemon = true) { try { while (true) { val c = s.accept(); val no = lines.getAndIncrement(); thread(isDaemon = true) { try { serve(c, no) } catch (_: Exception) {}; c.close() } } } catch (_: Exception) {} } }
        private fun pay(n: Int) { val t = synchronized(this) { val now = System.nanoTime(); free = maxOf(free, now) + (n / (all * 1048576) * 1e9).toLong(); free - now }; if (t > 2_000_000) Thread.sleep(t / 1_000_000) }
        private fun serve(c: java.net.Socket, no: Int) {
            c.sendBufferSize = 256 shl 10; val i = c.getInputStream().bufferedReader(Charsets.ISO_8859_1); val o = c.getOutputStream()
            while (true) {
                val l = i.readLine() ?: return; var a = 0; var e = 0; while (true) { val h = i.readLine() ?: return; if (h.isEmpty()) break; if (h.startsWith("Range")) { a = h.substringAfter('=').substringBefore('-').toInt(); e = h.substringAfterLast('-').toInt() } }
                val k = asked.getAndIncrement(); val what = bad(no, k); Thread.sleep(delay); val d = if (l.contains("itag=1&") || l.contains("itag=1 ")) song else big
                if (what == "403") { o.write("HTTP/1.1 403 No\r\nContent-Length: 0\r\n\r\n".toByteArray()); continue }; if (what == "silent") { Thread.sleep(60_000); return }
                o.write("HTTP/1.1 206 OK\r\nContent-Length: ${e - a + 1}\r\n\r\n".toByteArray()); var p = a; val t0 = System.nanoTime(); val half = a + (e - a) / 2
                while (p <= e) { val n = minOf(32768, e + 1 - p); o.write(d, p, n); p += n; pay(n); val ahead = (p - a) / (each * 1048576) - (System.nanoTime() - t0) / 1e9; if (ahead > 0.003) Thread.sleep((ahead * 1000).toLong()); if (p > half && what == "stalls") Thread.sleep(60_000); if (p > half && what == "breaks") return }
            }
        }
    }
    private fun kind(itag: Int, n: Int, host: String) = Kind("https://$host/v?itag=$itag&mn=a,b&fvip=1", itag, "video/mp4", "avc1", n.toLong(), 0, 0, 0, 0, "", null)
    private fun found(host: String, road: Road = Road.FOUR) = Found(Song("x", "x"), kind(1, song.size, host), null, listOf(kind(2, big.size, host)), 0, Long.MAX_VALUE, "", road, 0, road)
    private fun crc(a: ByteArray) = CRC32().apply { update(a) }.value

    private fun run(name: String, servers: List<Server>, itag: Int, most: Double, six: Boolean = false) {
        Line.plain = true; Line.port = servers[0].port; Line.where = { h -> arrayOf(InetAddress.getByName(if (h.startsWith("rr1---b")) servers.getOrNull(1)?.ip ?: "127.0.0.99" else if (h == "six") servers.last().ip else if (h == "main") servers[0].ip else "127.0.0.99")) }
        Tube.asks = { _, r -> if (r == Road.SIX) (if (six) found("six") else null) else found("main") }
        val a = if (itag == 1) song else big; val res = ArrayList<String>()
        for (new in listOf(false, true)) {
            Line.clear(); val file = File.createTempFile("home", ""); val f = RandomAccessFile(file, "rw"); val t = System.nanoTime(); var said = ""; val w = listOf(Want(itag, a.size.toLong(), 0)); val stop = Stop(); val dog = thread(isDaemon = true) { try { Thread.sleep(25_000); stop.now() } catch (_: InterruptedException) {} }
            try { if (new) { val g = Fetch("x", found("main"), w, f.channel, stop); try { g.run(if (itag == 1) 4 else 10, if (itag == 1) 12 else 20) } finally { said = g.story() }; assertEquals("bytes counted", a.size.toLong(), g.bytes) } else { val g = OldFetch("x", found("main"), w, f.channel, stop); g.run(if (itag == 1) 3 else 10) } } catch (e: Exception) { said += " $e"; if (new) throw AssertionError("$name: $said", e) }
            dog.interrupt(); val d = (System.nanoTime() - t) / 1e9; val ok = File(file.path).readBytes().contentEquals(a); f.close(); file.delete(); res.add((if (new) "new " else "old ") + (if (ok) "%.2f s".format(d) else "not finished after %.0f s".format(d))); if (new) { println("HOME  $name: ${res.joinToString(", ")}   $said"); assertTrue("$name is wrong", ok); assertTrue("$name took $d", d < most) }
        }
        servers.forEach { it.s.close() }; Line.where = { InetAddress.getAllByName(it) }; Tube.asks = null; Line.plain = false; Line.port = 443
    }
    /** What the played servers really give, asked by a plain reader. */
    @Test fun trace() {
        for ((each, all) in listOf(Pair(1.0, 1e4), Pair(40.0, 60.0), Pair(8.0, 50.0))) { val q = p(); val sv = Server("127.0.0.1", q, each, all)
            for (n in listOf(1, 4, 10)) { val t = System.nanoTime(); val c0 = java.time.Instant.now(); (1..n).map { thread { val c = java.net.Socket("127.0.0.1", q); c.getOutputStream().write("GET /v?itag=2& HTTP/1.1\r\nRange: bytes=0-2097151\r\n\r\n".toByteArray()); val b = ByteArray(65536); var g = 0; while (g < 2097152) { val r = c.getInputStream().read(b); if (r < 0) break; g += r }; c.close() } }.forEach { it.join() }
                println("HOME server $each/$all, $n lines of 2 MB: %.2f s, by another clock %.2f".format((System.nanoTime() - t) / 1e9, java.time.Duration.between(c0, java.time.Instant.now()).toMillis() / 1e3)) }; sv.s.close() }
    }
    private var port = 20000 + (System.nanoTime() % 20000).toInt()
    private fun p() = ++port
    @Test fun fine() { val q = p(); run("all is well, 48 MB", listOf(Server("127.0.0.1", q, 40.0, 60.0)), 2, 2.5); val z = p(); run("all is well, a song", listOf(Server("127.0.0.1", z, 40.0, 60.0)), 1, 0.5) }
    @Test fun throttled() { val q = p(); run("every line held to 1 MB/s", listOf(Server("127.0.0.1", q, 1.0)), 2, 6.5) }
    @Test fun slow() { val q = p(); run("the server is slow, the second is not", listOf(Server("127.0.0.1", q, 0.4, 3.0), Server("127.0.0.2", q, 12.0, 60.0)), 2, 4.0); val z = p(); run("the other address is faster", listOf(Server("127.0.0.1", z, 0.4, 3.0), Server("127.0.0.2", z, 0.4, 3.0), Server("127.0.0.3", z, 12.0, 60.0)), 2, 4.0, six = true) }
    @Test fun stalls() { val q = p(); run("one line falls silent halfway", listOf(Server("127.0.0.1", q, 8.0, 50.0) { no, _ -> if (no == 1) "stalls" else "" }), 2, 4.0); val z = p(); run("a song, one line falls silent", listOf(Server("127.0.0.1", z, 8.0, 50.0) { no, _ -> if (no == 1) "stalls" else "" }), 1, 1.6); val y = p(); run("a song, one line never answers", listOf(Server("127.0.0.1", y, 8.0, 50.0) { no, _ -> if (no == 2) "silent" else "" }), 1, 1.6) }
    @Test fun breaks() { val q = p(); run("every fifth answer breaks off", listOf(Server("127.0.0.1", q, 8.0, 50.0) { _, k -> if (k % 5 == 4) "breaks" else "" }), 2, 5.0) }
    @Test fun refused() { val q = p(); run("some answers are a 403", listOf(Server("127.0.0.1", q, 8.0, 50.0) { _, k -> if (k in setOf(3, 14, 15, 16)) "403" else "" }), 2, 4.0) }
    @Test fun one() { val q = p(); run("far away, 150 ms", listOf(Server("127.0.0.1", q, 8.0, 50.0, 150)), 2, 5.0); val z = p(); run("a song from far away", listOf(Server("127.0.0.1", z, 8.0, 50.0, 150)), 1, 1.5) }
}
