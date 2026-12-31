// Diver. One line to a server, and questions over it one after another.
//
// YouTube ties a link to the address that asked for it. A phone has two, an old kind (4) and a new kind (6), and Android picks one anew for
// every line; asked with one and fetched with the other, YouTube says no. So here the way is chosen, and both go the same one.
package com.yrs.diver

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.IOException
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.Socket
import java.net.UnknownHostException
import java.util.zip.GZIPInputStream
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory

enum class Road { FOUR, SIX }
class NoRoad(s: String) : IOException(s)
class Gone : IOException("stopped")

/** Lets go of everything at once: every line that belongs to it is hung up. */
class Stop {
    private val on = HashSet<Closeable>(); @Volatile var asked = false; private set
    fun add(c: Closeable) { synchronized(this) { if (!asked) { on.add(c); return } }; c.close(); throw Gone() }
    fun drop(c: Closeable) { synchronized(this) { on.remove(c) } }
    fun now() { val l = synchronized(this) { asked = true; on.toList().also { on.clear() } }; for (c in l) try { c.close() } catch (_: Exception) {} }
    fun check() { if (asked) throw Gone() }
    fun rest(ms: Long) { var left = ms; while (left > 0) { check(); val k = minOf(left, 100); Thread.sleep(k); left -= k }; check() }
}

class Line(val host: String, val road: Road?, private var stop: Stop? = null) : Closeable {
    private var raw = Socket(); private val sock: Socket; private val buf = ByteArray(64 shl 10); private var at = 0; private var end = 0
    private val out by lazy { sock.getOutputStream() }; private val ins by lazy { sock.getInputStream() }
    /** Whether another question may go over it. */
    var good = true; private set
    private var last = System.nanoTime(); /** How long it has been silent. */ val idle: Double get() = (System.nanoTime() - last) / 1e9
    /** It comes from the shelf, so it may have died there; that says nothing about the server. */
    var old = false; private set

    init {
        stop?.add(this)
        try {
            val all = try { where(host).filter { road == null || (if (road == Road.FOUR) it is Inet4Address else it is Inet6Address) } } catch (e: UnknownHostException) { emptyList() }
            if (all.isEmpty()) throw NoRoad("no way to $host")
            var last: IOException? = null; var made = false
            for (a in all.take(3)) { try { raw.tcpNoDelay = true; raw.connect(InetSocketAddress(a, port), 3000); made = true; break } catch (e: IOException) { stop?.check(); last = e; try { raw.close() } catch (_: IOException) {}; raw = Socket() } }
            if (!made) throw NoRoad(last?.message ?: "no way there")
            raw.soTimeout = 5000
            sock = if (plain) raw else (tls.createSocket(raw, host, port, true) as SSLSocket).apply { sslParameters = sslParameters.apply { endpointIdentificationAlgorithm = "HTTPS" }; startHandshake() }
        } catch (e: Exception) { close(); stop?.check(); throw if (e is IOException) e else IOException(e) }
    }
    override fun close() { good = false; stop?.drop(this); try { raw.close() } catch (_: IOException) {} }

    fun ask(method: String, path: String, head: Map<String, String>, body: ByteArray? = null): Reply {
        val t = StringBuilder(1024); t.append(method).append(' ').append(path).append(" HTTP/1.1\r\nHost: ").append(host).append("\r\nConnection: keep-alive\r\nAccept: */*\r\n")
        for ((k, v) in head) t.append(k).append(": ").append(v).append("\r\n"); if (body != null) t.append("Content-Length: ").append(body.size).append("\r\n"); t.append("\r\n")
        try {
            // an answer has four seconds to begin, and once it has, six to go on; a new line is quicker than waiting for a dead one
            raw.soTimeout = 4000; good = false; val h = t.toString().toByteArray(Charsets.ISO_8859_1); out.write(if (body == null) h else h + body); out.flush()
            var code: Int; val m = HashMap<String, String>()
            do { m.clear(); val l = words(); code = l.split(' ').getOrNull(1)?.toIntOrNull() ?: throw IOException("a strange answer"); while (true) { val x = words(); if (x.isEmpty()) break; val c = x.indexOf(':'); if (c > 0) m[x.substring(0, c).lowercase()] = x.substring(c + 1).trim() } } while (code in 100..199)
            raw.soTimeout = 6000; return Reply(code, m)
        } catch (e: IOException) { close(); stop?.check(); throw e }
    }
    private fun more(): Boolean { at = 0; end = 0; val n = ins.read(buf, 0, buf.size); if (n <= 0) return false; end = n; return true }
    private fun words(): String { val b = StringBuilder(); while (true) { if (at == end && !more()) throw IOException("the line broke"); val c = buf[at++].toInt(); if (c == 10) return b.toString(); if (c != 13) b.append(c.toChar()); if (b.length > 32768) throw IOException("a strange answer") } }

    inner class Reply(val code: Int, val head: Map<String, String>) {
        private val chunked = head["transfer-encoding"]?.contains("chunked", true) == true; private var left = if (chunked) 0L else head["content-length"]?.toLongOrNull() ?: if (code == 204 || code == 304) 0L else -1L; private var over = false
        init { if (!chunked && left == 0L) finish() }
        private fun finish() { over = true; last = System.nanoTime(); good = head["connection"]?.equals("close", true) != true && (chunked || left == 0L) }
        /** The next bytes of the answer, or -1 when it is whole. */
        fun read(b: ByteArray, off: Int, len: Int): Int {
            if (over) return -1
            try {
                if (chunked && left == 0L) { left = words().substringBefore(';').trim().toLongOrNull(16) ?: throw IOException("a strange answer"); if (left == 0L) { while (words().isNotEmpty()) { /* the end of it */ }; finish(); return -1 } }
                val want = if (left < 0) len else minOf(len.toLong(), left).toInt(); val n: Int
                if (at < end) { n = minOf(want, end - at); System.arraycopy(buf, at, b, off, n); at += n } else { n = ins.read(b, off, want); if (n < 0) { if (left < 0) { over = true; close(); return -1 }; throw IOException("the line broke") } }
                if (left > 0) { left -= n; if (left == 0L) { if (chunked) words() else finish() } }
                return n
            } catch (e: IOException) { close(); stop?.check(); throw e }
        }
        fun all(): ByteArray {
            val o = ByteArrayOutputStream(32768); val b = ByteArray(16384); while (true) { val n = read(b, 0, b.size); if (n < 0) break; o.write(b, 0, n); if (o.size() > 24 shl 20) throw IOException("a strange answer") }
            return if (head["content-encoding"] == "gzip") GZIPInputStream(ByteArrayInputStream(o.toByteArray()), 16384).readBytes() else o.toByteArray()
        }
    }
    companion object {
        // lines that have done their work and may do more: opening one takes three trips to the server, asking again takes one
        private val shelf = ArrayList<Line>()
        fun get(host: String, road: Road?, stop: Stop?): Line {
            synchronized(shelf) { val i = shelf.iterator(); while (i.hasNext()) { val l = i.next(); if (l.idle > 25) { i.remove(); l.close() } }; val l = shelf.lastOrNull { it.host == host && it.road == road }; if (l != null) { shelf.remove(l); l } else null }?.let { l -> l.stop = stop; l.old = true; stop?.add(l); return l }
            return Line(host, road, stop)
        }
        fun back(l: Line) { if (!l.good) { l.close(); return }; l.stop?.drop(l); l.stop = null; if (l.good) synchronized(shelf) { shelf.add(l); while (shelf.size > 24) shelf.removeAt(0).close() } }
        /** Whether this phone has a way of that kind to it at all. */
        fun can(host: String, road: Road) = try { where(host).any { if (road == Road.FOUR) it is Inet4Address else it is Inet6Address } } catch (_: Exception) { false }
        internal fun clear() = synchronized(shelf) { shelf.forEach { it.close() }; shelf.clear() }
        fun has(host: String, road: Road?) = synchronized(shelf) { shelf.any { it.host == host && it.road == road && it.idle < 25 } }
        private val tls by lazy { SSLSocketFactory.getDefault() as SSLSocketFactory }; var plain = false; var port = 443
        /** Where a name lives; the tests have their own servers. */
        var where: (String) -> Array<InetAddress> = { InetAddress.getAllByName(it) }
    }
}
