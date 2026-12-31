package com.yrs.diver

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.net.ServerSocket
import kotlin.concurrent.thread

/** The line against a server in the same machine: is every byte right, and how fast could it be? */
class LineTest {
    private fun serve(s: ServerSocket, big: ByteArray) = thread(isDaemon = true) { while (true) { val c = s.accept(); thread(isDaemon = true) { try {
        val i = c.getInputStream().bufferedReader(Charsets.ISO_8859_1); val o = c.getOutputStream()
        while (true) { val l = i.readLine() ?: break; while (i.readLine()!!.isNotEmpty()) { /* the rest of it */ }
            when (l.split(' ')[1]) { "/big" -> { o.write("HTTP/1.1 206 OK\r\nContent-Length: ${big.size}\r\n\r\n".toByteArray()); o.write(big) }
                "/chunks" -> { o.write("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n7;x=1\r\n, diver\r\n0\r\n\r\n".toByteArray()) }
                "/none" -> o.write("HTTP/1.1 302 Moved\r\nLocation: https://x/\r\nContent-Length: 0\r\n\r\n".toByteArray())
                "/cut" -> { o.write("HTTP/1.1 206 OK\r\nContent-Length: 100\r\n\r\nabc".toByteArray()); c.close() } }; o.flush() } } catch (_: Exception) {} } } }
    @Test fun line() {
        val big = ByteArray(64 shl 20) { (it * 31 shr 3).toByte() }; val s = ServerSocket(0); serve(s, big); Line.plain = true; Line.port = s.localPort; val l = Line("127.0.0.1", Road.FOUR)
        repeat(3) { assertEquals("hello, diver", String(l.ask("GET", "/chunks", emptyMap()).all())); assert(l.good); assertEquals("https://x/", l.ask("GET", "/none", emptyMap()).also { it.all() }.head["location"]); assert(l.good) }
        val b = ByteArray(256 shl 10); val got = ByteArray(big.size); var n = 0; val t = System.nanoTime(); val a = l.ask("GET", "/big", emptyMap()); while (true) { val r = a.read(b, 0, b.size); if (r < 0) break; System.arraycopy(b, 0, got, n, r); n += r }
        println("one line could do ${(64 / ((System.nanoTime() - t) / 1e9)).toInt()} MB/s"); assertArrayEquals(big, got); assert(l.good)
        try { l.ask("GET", "/cut", emptyMap()).all(); throw AssertionError("a cut answer was taken for a whole one") } catch (e: java.io.IOException) { assert(!l.good) }
        val stop = Stop(); val m = Line("127.0.0.1", null, stop); stop.now(); try { m.ask("GET", "/big", emptyMap()).all(); throw AssertionError("it went on") } catch (_: Gone) {}
    }
}
