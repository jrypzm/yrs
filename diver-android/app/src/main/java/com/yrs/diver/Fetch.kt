// Diver. Brings the bytes: in pieces, over several lines at once, each piece straight to its place in the file.
//
// Asked for more than some eleven megabytes at once YouTube slows to a trickle, so no piece is larger than four. When a line breaks, a new one
// goes on at the very byte. When YouTube says no, one of the lines gets a new link and the others go on with it. When a server can't be
// reached, there is a second one that has the same, and a third that knows where it is.
package com.yrs.diver

import android.net.Uri
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.util.BitSet
import java.util.concurrent.ExecutionException
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicLong

/** One of the files a download is made of, and where its first byte belongs. */
class Want(val itag: Int, val size: Long, val at: Long)

class Fetch(private val id: String, private var found: Found, private val wants: List<Want>, private val ch: FileChannel, private val stop: Stop, val done: BitSet = BitSet(), private val each: ((BitSet) -> Unit)? = null) {
    private class Piece(val want: Want, val from: Long, val size: Int)
    private val pieces = ArrayList<Piece>(); private val whole = wants.sumOf { it.size }; private val come = AtomicLong(); private var next = 0; private var fault: Exception? = null
    val part: Double get() = come.get().toDouble() / whole; val bytes get() = come.get()
    // which link and which of its servers are used now; a line that failed with an older one just takes the newer
    private var turn = 0; private var way = 0; private var server = first; private var lost = 0
    val notes = ArrayList<String>()

    private class Drop(val turn: Int, val server: Int, val found: Found)
    @Synchronized private fun now() = Drop(turn, server, found)
    private fun note(s: String) { synchronized(notes) { if (notes.size < 40) notes.add(s) } }
    @Synchronized private fun refused(d: Drop, code: Int) {
        if (d.turn != turn) return
        note("${d.found.road}${d.found.face}/${d.server} $code"); Tube.forget(id); if (way + 1 >= Tube.chances) throw Trouble("YouTube refused it ($code)")
        if (way > 1) stop.rest(300L * way)
        // the first time, simply once more: most of these are chance
        val first = way == 0 && turn == 0
        val (f, n) = Tube.look(id, stop, if (first) 0 else way + 1) { f -> wants.all { w -> f.kind(w.itag)?.size == w.size } }
        found = f; way = n; server = 0; turn++
    }
    @Synchronized private fun lost(d: Drop, e: IOException) {
        if (d.turn != turn || d.server != server) return
        note("${d.found.road}${d.found.face}/${d.server} ${e.message?.take(60)}"); lost++; if (lost > 7) throw e
        if (server < 2) server++ else { stop.rest(1000); refused(d, 0) }
    }
    private fun url(d: Drop, w: Want): Uri {
        val u = Uri.parse((d.found.kind(w.itag) ?: throw Trouble("YouTube no longer has it")).url); if (d.server == 0) return u
        val mn = u.getQueryParameter("mn")?.split(',') ?: emptyList()
        val h = if (d.server == 1 && mn.size > 1) "rr${u.getQueryParameter("fvip") ?: "1"}---${mn[1]}.googlevideo.com" else "redirector.googlevideo.com"
        return u.buildUpon().encodedAuthority(h).build()
    }

    fun run(lanes: Int) {
        // small ones are cut so that every line has something to do; large ones by four megabytes
        for (w in wants) { val p = if (whole > 12 shl 20) 4L shl 20 else maxOf((w.size + lanes - 1) / lanes, 384L shl 10).coerceAtMost(4L shl 20); var a = 0L; while (a < w.size) { val n = minOf(p, w.size - a); pieces.add(Piece(w, a, n.toInt())); a += n } }
        for (i in pieces.indices) if (done[i]) come.addAndGet(pieces[i].size.toLong())
        val wait = found.from - System.currentTimeMillis(); if (wait > 0) stop.rest(minOf(wait, 40_000))
        val l = List<Future<*>>(minOf(lanes, pieces.size - done.cardinality()).coerceAtLeast(0)) { Tube.crew.submit { try { lane() } catch (e: Exception) { synchronized(this) { if (fault == null) fault = e } } } }
        for (f in l) try { f.get() } catch (e: ExecutionException) { throw e.cause ?: e }
        stop.check(); synchronized(this) { fault }?.let { throw it }
        if (done.cardinality() < pieces.size) throw IOException("it isn't whole")
        Tube.worked(found.road)
    }
    @Synchronized private fun take(): Int { if (fault != null) return -1; while (next < pieces.size && done[next]) next++; return if (next < pieces.size) next++ else -1 }

    private fun lane() {
        var line: Line? = null; val b = ByteArray(256 shl 10); var hops = 0; var moved: Pair<Want, Uri>? = null; var used = -1 to -1
        try {
            while (true) {
                val k = take(); if (k < 0) return; val p = pieces[k]; val to = p.from + p.size - 1; var have = 0; var breaks = 0
                while (have < p.size) {
                    stop.check(); if (synchronized(this) { fault } != null) return
                    val d = now(); if (used != d.turn to d.server) { used = d.turn to d.server; moved = null; hops = 0 }
                    // sent on to another server, it stays there
                    val u = moved?.takeIf { it.first === p.want }?.second ?: url(d, p.want)
                    try {
                        val h = u.host!!; var l = line; if (l == null || !l.good || l.host != h || l.road != d.found.road) { if (l != null) Line.back(l); l = Line.get(h, d.found.road, stop); line = l }
                        val a = l.ask("GET", u.encodedPath + "?" + u.encodedQuery, mapOf("User-Agent" to d.found.agent, "Accept-Encoding" to "identity", "Range" to "bytes=${p.from + have}-$to"))
                        if (a.code in 301..308) { l.close(); val v = Uri.parse(a.head["location"] ?: throw IOException("a strange answer")); if (++hops > 8 || v.scheme != "https") refused(d, a.code) else moved = p.want to v; continue }
                        if (a.code != 206 && !(a.code == 200 && p.from + have == 0L && p.size.toLong() == p.want.size)) { l.close(); refused(d, a.code); continue }
                        have = pour(a, p, have, b)
                    } catch (e: Broke) { have = e.have; if (++breaks > 6) throw IOException("the line broke"); note("piece $k at $have: ${e.message}"); line?.close(); line = null; stop.rest(150L * breaks)
                    } catch (e: Gone) { throw e } catch (e: IOException) { stop.check(); val was = line; was?.close(); line = null; if (was?.old == true) continue; lost(d, e); stop.rest(100) }
                }
                finished(k)
            }
        } finally { line?.let { Line.back(it) } }
    }
    private class Broke(val have: Int, s: String?) : IOException(s)
    /** The answer into the file, a quarter of a megabyte at a time. */
    private fun pour(a: Line.Reply, p: Piece, from: Int, b: ByteArray): Int {
        var have = from; var n = 0
        fun put() { val w = ByteBuffer.wrap(b, 0, n); while (w.hasRemaining()) ch.write(w, p.want.at + p.from + have + w.position()); have += n; n = 0 }
        try { while (true) { val r = a.read(b, n, minOf(b.size - n, p.size - have - n)); if (r < 0) break; n += r; come.addAndGet(r.toLong()); if (n == b.size) put(); if (have + n == p.size) break } } catch (e: Gone) { throw e } catch (e: IOException) { put(); throw Broke(have, e.message) }
        put(); if (have < p.size) throw Broke(have, "the end is missing"); a.read(b, 0, 1); return have
    }
    companion object { /** The tests begin with another server. */ internal var first = 0
        internal fun fake(p: Double, n: Long): Fetch { val s = Song("", ""); return Fetch("", Found(s, null, null, emptyList(), 0, 0, "", Road.FOUR, 0), listOf(Want(0, n, 0)), FAKE, Stop()).apply { come.set((n * p).toLong()) } }
        private val FAKE: FileChannel by lazy { java.io.RandomAccessFile("/dev/null", "r").channel } }
    private fun finished(k: Int) { val c = synchronized(this) { done.set(k); if (each != null) done.clone() as BitSet else null }; if (c != null) each?.invoke(c) }
}
