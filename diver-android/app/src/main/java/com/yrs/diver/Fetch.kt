// Diver. Brings the bytes as fast as the internet here can carry them.
//
// It never trusts one way. It begins over a few lines, watches how fast they come, and opens more for as long as more lines bring more. YouTube
// has the same file on a second server, and mostly also behind the phone's other kind of address; for anything that takes longer than a moment
// those are tried too, and the lines move to whichever is fastest. A line that falls silent loses its work to another within a second, and at
// the end the lines that are done take over half of what the slowest still has to do, so that nobody waits for the last one.
package com.yrs.diver

import android.net.Uri
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.util.BitSet
import java.util.concurrent.atomic.AtomicLong

/** One of the files a download is made of, and where its first byte belongs. */
class Want(val itag: Int, val size: Long, val at: Long)

class Fetch(private val id: String, found: Found, private val wants: List<Want>, private val ch: FileChannel, private val stop: Stop, val done: BitSet = BitSet(), private val each: ((BitSet) -> Unit)? = null) {
    /** The other sites have one server only, and it sometimes has to fetch an old video first: asking again makes it no faster. */
    private val only = found.site != Site.YOUTUBE
    private val whole = wants.sumOf { it.size }; private val come = AtomicLong(); private val big = whole > 12 shl 20
    val part: Double get() = (come.get().toDouble() / whole).coerceAtMost(1.0); val bytes get() = come.get().coerceAtMost(whole)
    val notes = ArrayList<String>(); private val t0 = System.nanoTime(); private fun now() = (System.nanoTime() - t0) / 1e9
    private fun note(s: String) { synchronized(notes) { if (notes.size < 60) notes.add(String.format(java.util.Locale.US, "%.1f %s", now(), s)) } }

    // ---- the work: blocks, and the runs of them that a line is busy with ----

    /** What is done is kept in blocks of this size; small enough that a slow one is soon over. */
    private val block = if (big) 256 shl 10 else 128 shl 10
    private class Span(val want: Want, val first: Int, val blocks: Int)
    private val spans = ArrayList<Span>().also { l -> var n = 0; for (w in wants) { val k = ((w.size + block - 1) / block).toInt(); l.add(Span(w, n, k)); n += k } }
    private val count = spans.sumOf { it.blocks }
    private fun size(b: Int): Int { val s = spans.last { it.first <= b }; return minOf(block.toLong(), s.want.size - (b - s.first).toLong() * block).toInt() }
    /** Blocks nobody has taken yet. */
    private val free = BitSet()

    /** What one line is at: from the block `next` up to `end`, which another line may pull closer. */
    private inner class Run(val span: Span, first: Int, @Volatile var end: Int, val way: Way) {
        @Volatile var next = first; @Volatile var have = 0; @Volatile var last = System.nanoTime(); @Volatile var line: Line? = null; @Volatile var lost = false; val since = System.nanoTime(); @Volatile var got = 0L
        val from get() = (next - span.first).toLong() * block + have; val left: Long get() = minOf((end - span.first).toLong() * block, span.want.size) - from
        val quiet get() = (System.nanoTime() - last) / 1e9; val speed: Double get() = got / ((System.nanoTime() - since) / 1e9).coerceAtLeast(0.05)
    }
    private val runs = LinkedHashSet<Run>()

    // ---- the ways: a link, and one of the servers it is good for ----

    private inner class Way(@Volatile var found: Found, val server: Int) {
        var lines = 0; var tried = 0; var fails = 0; var refusals = 0; @Volatile var dead = false; var got = 0L; var busy = 0.0; @Volatile var turn = 0
        val name get() = (if (found.road == Road.FOUR) "4" else "6") + "ABC"[server.coerceIn(0, 2)] + found.face
        /** What one line brings here, in bytes a second. */
        val speed: Double get() = if (busy < 0.15) 0.0 else got / busy
        fun url(w: Want): Uri {
            val u = Uri.parse((found.kind(w.itag) ?: throw Trouble("YouTube no longer has it")).url); if (server == 0) return u
            val mn = u.getQueryParameter("mn")?.split(',') ?: emptyList(); val h = if (server == 1 && mn.size > 1) "rr${u.getQueryParameter("fvip") ?: "1"}---${mn[1]}.googlevideo.com" else "redirector.googlevideo.com"
            return u.buildUpon().encodedAuthority(h).build()
        }
    }
    private val ways = arrayListOf(Way(found, first)); private var ladder = 0; private var climbing = false; private var fault: Exception? = null; private var lanes = 0; private var most = 0
    private fun fits(f: Found) = wants.all { w -> f.kind(w.itag)?.size == w.size }
    private val lock = Object()

    /** What comes in altogether, in bytes a second, and so how long the rest will take. */
    private var rate = 0.0
    private val eta: Double get() = if (rate <= 0) (if (big) 99.0 else 1.0) else (whole - come.get()) / rate

    /** The best way for the next piece of work. While there is time, new ways are tried; near the end a line stays where it is, for a new one costs more than it brings. */
    private fun way(mine: Way?): Way? {
        val l = ways.filter { !it.dead && it.turn >= 0 }; if (l.isEmpty()) return null; val best = l.maxBy { it.speed }
        if (eta > 1.5 && rate > 0) {
            l.firstOrNull { it.tried == 0 }?.let { return it }
            // two lines on each new way are enough to know it
            l.firstOrNull { it.speed == 0.0 && it.lines < 2 && it.tried < 4 }?.let { return it }
        }
        // from one way to another only for a real difference
        if (mine != null && mine in l && (mine.speed == 0.0 && best.speed == 0.0 || mine.speed > best.speed * (if (eta > 1.5) 0.7 else 0.3))) return mine
        return best
    }
    private val twice = BitSet()

    /** The next piece of work for a line, or nothing if there is none left. */
    private fun take(mine: Way?): Run? {
        val w = way(mine) ?: return null; var b = free.nextSetBit(0)
        if (b >= 0) {
            val s = spans.last { it.first <= b }; val stopAt = minOf(free.nextClearBit(b), s.first + s.blocks)
            // four megabytes, never so much that YouTube slows it down; less towards the end, so that all are done together
            val want = if (!big) maxOf(1, (count + most - 1) / maxOf(1, most)) else maxOf(4, free.cardinality() / maxOf(lanes, 1)).coerceAtMost(16)
            val e = minOf(stopAt, b + want); free.clear(b, e); return Run(s, b, e, w).also { begin(it) }
        }
        // everything is given out: take the far half of what would take longest
        fun rest(r: Run) = r.left / maxOf(r.speed, 1000.0)
        val slow = runs.filter { !it.lost && it.left > 0 && it.end - it.next >= 2 }.maxByOrNull(::rest)
        if (slow != null && rest(slow) > 0.9) { val mid = slow.next + (slow.end - slow.next + 1) / 2; if (mid < slow.end) { val e = slow.end; slow.end = mid; return Run(slow.span, mid, e, w).also { begin(it) } } }
        // the last block of a line that hardly moves: do it too, once, and whoever is first wins
        val stuck = runs.filter { !it.lost && it.left > 0 && it.end - it.next == 1 && !twice[it.next] && (it.quiet > (if (only) 1.5 else 0.6) || rest(it) > (if (only) 3.0 else 1.8)) }.maxByOrNull(::rest) ?: return null
        twice.set(stuck.next); note("again ${stuck.next}, ${stuck.way.name} is slow"); return Run(stuck.span, stuck.next, stuck.next + 1, w).also { begin(it) }
    }
    private fun begin(r: Run) { runs.add(r); r.way.lines++; r.way.tried++ }
    private fun end(r: Run) {
        if (!runs.remove(r)) return
        r.way.lines--; r.way.got += r.got; r.way.busy += (System.nanoTime() - r.since) / 1e9
        // the newer counts more than the older
        if (r.way.busy > 6) { r.way.got /= 2; r.way.busy /= 2 }
        for (b in r.next until r.end) twice.clear(b); for (b in r.next until r.end) if (!done[b] && runs.none { b in it.next until it.end }) { free.set(b); if (b == r.next && r.have > 0) come.addAndGet(-r.have.toLong()) }
        lock.notifyAll()
    }

    // ---- doing it ----

    fun run(start: Int, top: Int = 16) {
        for (b in 0 until count) if (done[b]) come.addAndGet(size(b).toLong()) else free.set(b)
        val wait = ways[0].found.from - System.currentTimeMillis(); if (wait > 0) { note("advert ${wait} ms"); stop.rest(minOf(wait, 40_000)) }
        most = start; synchronized(lock) { repeat(start) { lane() } }
        var last = 0L; var best = 0.0; var asked = false; var sampled = System.nanoTime(); var at = come.get(); var grown = start; var let = 0L
        try {
            while (true) {
                synchronized(lock) { fault?.let { throw it }; if (done.cardinality() >= count) return; lock.wait(100) }
                stop.check(); val t = System.nanoTime()
                // silent ones are let go, and their work is free again
                // (one at a time, the most silent first; and if all are silent it is the phone's own internet, which mostly comes back by itself)
                val dead = synchronized(lock) { val l = runs.filter { !it.lost && it.left > 0 }; val still = l.isNotEmpty() && l.none { it.quiet < 0.5 }
                    if (t - let < 2e8) emptyList() else l.filter { it.quiet > (if (still || only) 3.5 else if (it.got == 0L) minOf(8.0, 2.0 + it.way.fails) else 1.2 + it.way.fails * 0.4) }.sortedByDescending { it.quiet }.take(1).onEach { it.lost = true; let = t } }
                for (r in dead) { note("silent ${r.way.name} at ${r.next}"); r.line?.close(); synchronized(lock) { if (r.got == 0L) r.way.fails++; if (r.way.fails > (if (ways.count { !it.dead } > 1) 3 else 6)) r.way.dead = true; end(r) } }
                // what takes longer than a moment is worth looking for a better way
                if (!asked && ways[0].found.site == Site.YOUTUBE && now() > (if (big) 0.25 else 0.6) && eta > (if (big) 1.5 else 0.8)) { asked = true; if (first == 0) more() }
                if ((t - sampled) / 1e9 >= 0.5) {
                    val s = (come.get() - at) / ((t - sampled) / 1e9); at = come.get(); sampled = t; synchronized(lock) { rate = if (rate <= 0) s else (rate + s) / 2 }; synchronized(notes) { pace.add((s / 104857.6).toInt() / 10.0) }
                    // more lines, for as long as they bring more
                    if (big && s > best * 1.1 && lanes < top) { best = maxOf(best, s); grown = minOf(top, lanes + 3); last = t } else if (big && lanes < top && t - last > 3e9 && s < best * 0.6) { grown = minOf(top, lanes + 2); best = s; last = t }
                }
                synchronized(lock) { most = maxOf(most, grown); while (lanes < (if (big) grown else start) && fault == null && !(free.isEmpty && runs.size >= lanes && runs.none { it.end - it.next > 1 })) lane() }
            }
        } finally { synchronized(lock) { over = true; while (writing > 0) lock.wait(50); if (fault == null) fault = Gone(); for (r in runs) r.lost = true; runs.toList() }.forEach { it.line?.close() }; synchronized(lock) { ways.filter { !it.dead && it.speed > 0 && it.found.site == Site.YOUTUBE }.maxByOrNull { it.speed }?.let { Tube.worked(it.found.road) } } }
    }
    /** Megabytes a second, every half second. */
    val pace = ArrayList<Double>()
    fun story() = synchronized(lock) { "$lanes lines; " + ways.joinToString { String.format(java.util.Locale.US, "%s %.1f%s", it.name, it.speed / 1048576, if (it.dead) " dead" else "") } } + "; " + synchronized(notes) { "$pace $notes" }

    /** The second server, and the same video asked for over the phone's other kind of address. */
    private fun more() {
        val f = synchronized(lock) { ways[0].found }; synchronized(lock) { ways.add(Way(f, 1)) }
        Tube.crew.execute { try { val o = Tube.other(f, stop); if (o != null && fits(o)) synchronized(lock) { ways.add(Way(o, 0)); note("other address ready") } } catch (e: Exception) { note("other address: ${e.message?.take(40)}") } }
    }

    private fun lane() {
        lanes++
        Tube.crew.execute {
            var line: Line? = null; var mine: Way? = null; val b = ByteArray(256 shl 10)
            try {
                while (true) {
                    val r = synchronized(lock) { var x: Run?; while (true) { if (fault != null || done.cardinality() >= count) return@execute; if (big && lanes > most) return@execute; x = take(mine); if (x != null) break; if (ways.all { it.dead }) climb() else lock.wait(60) }; x!! }
                    mine = r.way; line = work(r, line, b)
                }
            } catch (e: Exception) { synchronized(lock) { if (fault == null) fault = e; lock.notifyAll() } } finally { synchronized(lock) { lanes-- }; line?.let { Line.back(it) } }
        }
    }
    /** One piece of work over one line; gives the line back if it can do more. */
    private fun work(r: Run, had: Line?, b: ByteArray): Line? {
        val w = r.way; val f = w.found; val turn = w.turn; var line = had
        try {
            var u = moved(w, r.span.want); var hops = 0
            while (true) {
                val h = u.host!!; if (line == null || !line.good || line.host != h || line.road != f.road) { if (line != null) Line.back(line); line = null; line = Line.get(h, f.road, stop) }
                r.line = line; if (r.lost) { line.close(); return null }
                val to = minOf((r.end - r.span.first).toLong() * block, r.span.want.size) - 1; val a = line.ask("GET", u.encodedPath + "?" + u.encodedQuery, mapOf("User-Agent" to f.agent, "Accept-Encoding" to "identity", "Range" to "bytes=${r.from}-$to"))
                if (a.code in 301..308) { a.all(); u = Uri.parse(a.head["location"] ?: throw IOException("a strange answer")); if (++hops > 8 || u.scheme != "https") throw IOException("sent round in circles"); synchronized(lock) { sent["${w.name}${r.span.want.itag}"] = turn to u }; continue }
                if (a.code != 206 && !(a.code == 200 && r.from == 0L && to + 1 == r.span.want.size)) { line.close(); synchronized(lock) { end(r) }; refused(w, turn, a.code); return null }
                pour(a, r, b); synchronized(lock) { w.fails = 0; end(r) }; return if (line.good) line else null
            }
        } catch (e: Gone) { throw e } catch (e: IOException) {
            stop.check(); line?.close(); val old = line?.old == true && r.got == 0L
            synchronized(lock) { if (!r.lost) { end(r); if (!old) { if (r.got == 0L) w.fails++; note("${w.name} at ${r.next}: ${e.message?.take(50)}"); if (w.fails > (if (ways.count { !it.dead } > 1) 2 else 5)) w.dead = true } } }
            if (!old) stop.rest(60); return null
        }
    }
    private val sent = HashMap<Any, Any>()
    private fun Way.where(w: Want): Uri? { @Suppress("UNCHECKED_CAST") val p = sent["${name}${w.itag}"] as? Pair<Int, Uri>; return p?.takeIf { it.first == turn }?.second }
    private fun moved(w: Way, x: Want): Uri = synchronized(lock) { w.where(x) } ?: w.url(x)

    /** Nobody may write any more once the download is over: the file goes on to somebody else. */
    private var over = false; private var writing = 0; private var kept = System.nanoTime()
    private fun pour(a: Line.Reply, r: Run, b: ByteArray) {
        val w = r.span.want; var n = 0
        // each block is written when it is whole; it counts as done at that moment
        while (true) {
            val here = r.next; if (here >= r.end || r.lost) break
            val start = (here - r.span.first).toLong() * block; val size = size(here)
            while (r.have + n < size) {
                val k = try { a.read(b, n, minOf(b.size - n, size - r.have - n)) } catch (e: IOException) { come.addAndGet(-n.toLong()); throw e }; if (k < 0) { come.addAndGet(-n.toLong()); throw IOException("the end is missing") }
                n += k; r.last = System.nanoTime(); r.got += k; come.addAndGet(k.toLong()); if (r.lost) { come.addAndGet(-n.toLong()); return }
                if (n == b.size || r.have + n == size) {
                    synchronized(lock) { if (r.lost || over) { come.addAndGet(-n.toLong()); return }; writing++ }
                    try { val p = ByteBuffer.wrap(b, 0, n); while (p.hasRemaining()) ch.write(p, w.at + start + r.have + p.position()) } finally { synchronized(lock) { writing--; lock.notifyAll() } }
                    synchronized(lock) { if (r.lost) { come.addAndGet(-n.toLong()); return }; r.have += n }; n = 0
                }
            }
            val c = synchronized(lock) { r.have = 0; r.next = here + 1; if (done[here]) { come.addAndGet(-size.toLong()); null } else { done.set(here); if (done.cardinality() >= count) lock.notifyAll(); if (each != null && System.nanoTime() - kept > 1_000_000_000) { kept = System.nanoTime(); done.clone() as BitSet } else null } }; if (c != null) each?.invoke(c)
        }
        // whoever shared the last bit of the work has done it already, or the end came closer
        if (a.read(b, 0, 1) >= 0) r.line?.close()
    }

    // ---- when YouTube says no ----

    private fun refused(w: Way, turn: Int, code: Int) {
        synchronized(lock) { if (w.turn != turn || w.dead) return; w.turn = -1; w.refusals++; note("${w.name} refused, $code") }
        // mostly it is chance, or the link has been used enough: a fresh one of the same kind
        var f: Found? = null; val n = synchronized(lock) { w.refusals }
        if (n <= 3) try { if (n > 1) stop.rest(250L * (n - 1)); f = Tube.again(w.found, stop)?.takeIf { fits(it) } } catch (e: Gone) { throw e } catch (e: Exception) { note("no new link: ${e.message?.take(40)}") }
        synchronized(lock) { if (f != null) { w.found = f; w.turn = turn + 1 } else { w.turn = turn; w.dead = true }; lock.notifyAll() }
    }
    /** Every way is closed: the other ways of asking, one after another. */
    private fun climb() {
        ways[0].found.site.let { if (it != Site.YOUTUBE) throw Trouble("${it.says} didn’t give the file. Try again") }
        if (climbing) { lock.wait(100); return }
        climbing = true
        try {
            if (ladder + 1 >= Tube.chances) throw Trouble("YouTube refused it"); val from = ladder + 1; Tube.forget(id)
            // the others must go on meanwhile
            val l = lock; var got: Pair<Found, Int>? = null; var bad: Exception? = null; val t = Tube.crew.submit { try { got = Tube.look(id, stop, from) { fits(it) } } catch (e: Exception) { bad = e } }
            while (!t.isDone) l.wait(50); bad?.let { throw it }; ladder = got!!.second; ways.add(Way(got!!.first, 0)); note("asked in another way, $ladder")
        } finally { climbing = false }
    }

    companion object { /** The tests begin with another server. */ internal var first = 0
        internal fun fake(p: Double, n: Long): Fetch { val s = Song("", ""); return Fetch("", Found(s, null, null, emptyList(), 0, 0, "", Road.FOUR, 0), listOf(Want(0, n, 0)), FAKE, Stop()).apply { come.set((n * p).toLong()) } }
        private val FAKE: FileChannel by lazy { java.io.RandomAccessFile("/dev/null", "r").channel } }
}
