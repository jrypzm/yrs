// Diver. Makes proper files out of what YouTube sends, without touching a single bit of sound or picture.
//
// YouTube cuts everything into small pieces, and sends picture and sound apart. A video becomes an .mp4 whose one big box simply holds both
// files as they came; behind them goes a table that says where every frame lies. So nothing is copied, and a film of gigabytes is ready the
// moment its last byte is there. A song's sound (Opus, in a WebM) moves into an .opus file, which has a place for its names and its cover.
package com.yrs.diver

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.channels.FileChannel
import java.util.Base64

class Broken(what: String) : Exception(what)
class Tags(val name: String, val artist: String = "", val album: String = "", val cover: ByteArray? = null, val coverSide: Int = 0)

/** One part of a file, read wherever it is asked for. */
class Src(private val ch: FileChannel, val base: Long, val size: Long, window: Int = 4096) {
    private val win: ByteBuffer = ByteBuffer.allocate(window); private var at = 0L; private var n = 0
    private fun need(p: Long, k: Int): Int {
        if (p < 0 || p + k > size) throw Broken("the end is missing")
        if (p < at || p + k > at + n) {
            win.clear(); win.limit(minOf(win.capacity().toLong(), size - p).toInt()); at = p; n = 0
            while (win.hasRemaining()) { val r = ch.read(win, base + p + n); if (r <= 0) break; n += r }
            if (k > n) throw Broken("the end is missing")
        }
        return (p - at).toInt()
    }
    fun u8(p: Long) = win.array()[need(p, 1)].toInt() and 255
    fun u32(p: Long): Long { val i = need(p, 4); return win.getInt(i).toLong() and 0xffffffffL }
    fun u64(p: Long): Long { val i = need(p, 8); return win.getLong(i) }
    fun bytes(p: Long, k: Int): ByteArray {
        if (k < 0 || p < 0 || p + k > size) throw Broken("the end is missing")
        val a = ByteArray(k)
        if (k <= win.capacity()) { val i = need(p, k); System.arraycopy(win.array(), i, a, 0, k); return a }
        val b = ByteBuffer.wrap(a); while (b.hasRemaining()) if (ch.read(b, base + p + b.position()) <= 0) throw Broken("the end is missing")
        return a
    }
}

class Ints(n: Int = 1024) { var a = IntArray(n); var n = 0; fun add(v: Int) { if (n == a.size) a = a.copyOf(n * 2); a[n++] = v }; operator fun get(i: Int) = a[i] }
class Longs(n: Int = 1024) { var a = LongArray(n); var n = 0; fun add(v: Long) { if (n == a.size) a = a.copyOf(n * 2); a[n++] = v }; operator fun get(i: Int) = a[i] }

/** A row of frames: where each lies in the finished file, how large it is, how long it lasts, and whether a player may begin with it. */
class Track(val film: Boolean) {
    var scale = 1000L; var w = 0; var h = 0
    var entry = ByteArray(0)                        // what kind of picture or sound it is, the way an .mp4 says it
    val at = Longs(); val size = Ints(); val long = Ints(); val late = Ints(); val first = Ints(); var bent = false; var skip = 0L
    var head = ByteArray(0); var drop = 0L           // Opus: its own header, and how much silence hangs at the end
    val whole: Long get() { var t = 0L; for (i in 0 until long.n) t += long[i]; return t }
}
/** The colours of a video, as YouTube names them; the numbers are the ones every file format uses. */
class Colour(val primaries: Int, val transfer: Int, val matrix: Int) { val hdr get() = transfer == 16 || transfer == 18 }

object Box {
    // ---- reading an .mp4 that came in pieces ----

    private class Part(val kind: String, val start: Long, val body: Long, val end: Long)
    private fun parts(d: Src, from: Long, to: Long): List<Part> {
        val a = ArrayList<Part>(); var p = from
        while (p + 8 <= to) {
            var n = d.u32(p); var head = 8L; val k = String(d.bytes(p + 4, 4), Charsets.ISO_8859_1)
            if (n == 1L) { n = d.u64(p + 8); head = 16 } else if (n == 0L) n = to - p
            if (n < head || p + n > to) throw Broken("a cut file")
            a.add(Part(k, p, p + head, p + n)); p += n
        }
        return a
    }
    private fun List<Part>.one(k: String) = firstOrNull { it.kind == k } ?: throw Broken("no $k")

    /** The frames of a fragmented .mp4. */
    fun mp4(d: Src, film: Boolean): Track {
        val top = parts(d, 0, d.size); val moov = top.one("moov"); val inside = parts(d, moov.body, moov.end); val trak = parts(d, inside.one("trak").body, inside.one("trak").end)
        val mdia = trak.one("mdia").let { parts(d, it.body, it.end) }; val stsd = mdia.one("minf").let { parts(d, it.body, it.end) }.one("stbl").let { parts(d, it.body, it.end) }.one("stsd")
        val t = Track(film); val mdhd = mdia.one("mdhd").body; t.scale = d.u32(mdhd + if (d.u8(mdhd) == 1) 20 else 12)
        t.entry = d.bytes(stsd.body + 8, d.u32(stsd.body + 8).toInt())
        if (film) { t.w = (t.entry[32].toInt() and 255 shl 8) or (t.entry[33].toInt() and 255); t.h = (t.entry[34].toInt() and 255 shl 8) or (t.entry[35].toInt() and 255) }
        // the first moment can be something the encoder needs and nobody should hear or see
        trak.firstOrNull { it.kind == "edts" }?.let { e -> parts(d, e.body, e.end).firstOrNull { it.kind == "elst" }?.let { l ->
            val one = d.u8(l.body) == 1; for (i in 0 until d.u32(l.body + 4)) { val s = if (one) d.u64(l.body + 8 + i * 20 + 8) else d.u32(l.body + 8 + i * 12 + 4).toInt().toLong(); if (s > 0) { t.skip = s; break } }
        } }
        var l0 = 1024; var s0 = 0; var f0 = 0L
        inside.firstOrNull { it.kind == "mvex" }?.let { m -> parts(d, m.body, m.end).firstOrNull { it.kind == "trex" }?.let { l0 = d.u32(it.body + 12).toInt(); s0 = d.u32(it.body + 16).toInt(); f0 = d.u32(it.body + 20) } }
        for (m in top) if (m.kind == "moof") for (tf in parts(d, m.body, m.end)) if (tf.kind == "traf") {
            val q = parts(d, tf.body, tf.end); val h = q.one("tfhd"); val fl = d.u32(h.body).toInt() and 0xffffff
            var p = h.body + 8; var base = m.start; var l1 = l0; var s1 = s0; var f1 = f0
            if (fl and 1 != 0) { base = d.u64(p); p += 8 }; if (fl and 2 != 0) p += 4
            if (fl and 8 != 0) { l1 = d.u32(p).toInt(); p += 4 }; if (fl and 0x10 != 0) { s1 = d.u32(p).toInt(); p += 4 }; if (fl and 0x20 != 0) f1 = d.u32(p)
            var at = m.end + 8
            for (r in q) if (r.kind == "trun") {
                val g = d.u32(r.body).toInt() and 0xffffff; val n = d.u32(r.body + 4).toInt(); p = r.body + 8; var first = -1L
                if (g and 1 != 0) { at = base + d.u32(p).toInt(); p += 4 }; if (g and 4 != 0) { first = d.u32(p); p += 4 }
                for (i in 0 until n) {
                    var l = l1; var s = s1; var f = if (i == 0 && first >= 0) first else f1; var c = 0
                    if (g and 0x100 != 0) { l = d.u32(p).toInt(); p += 4 }; if (g and 0x200 != 0) { s = d.u32(p).toInt(); p += 4 }
                    if (g and 0x400 != 0) { f = d.u32(p); p += 4 }; if (g and 0x800 != 0) { c = d.u32(p).toInt(); p += 4 }
                    if (film && f and 0x10000L == 0L) t.first.add(t.at.n)
                    if (c != 0) t.bent = true
                    t.at.add(d.base + at); t.size.add(s); t.long.add(l); t.late.add(c); at += s
                    if (at > d.size) throw Broken("the end is missing")
                }
            }
        }
        if (t.at.n == 0) throw Broken("nothing in it")
        return t
    }

    /** The frames of any .mp4, cut in pieces or not. */
    fun any(d: Src, film: Boolean): Track = if (parts(d, 0, d.size).any { it.kind == "moof" }) mp4(d, film) else plain(d, film)

    /** The frames of an ordinary .mp4: the table at its beginning or its end says where they lie. */
    private fun plain(d: Src, film: Boolean): Track {
        fun List<Part>.into(k: String) = one(k).let { parts(d, it.body, it.end) }
        val moov = parts(d, 0, d.size).into("moov"); val want = if (film) "vide" else "soun"
        val trak = moov.filter { it.kind == "trak" }.map { parts(d, it.body, it.end) }.firstOrNull { t -> String(d.bytes(t.into("mdia").one("hdlr").body + 8, 4), Charsets.ISO_8859_1) == want } ?: throw Broken(if (film) "no picture in it" else "no sound in it")
        val mdia = trak.into("mdia"); val b = parts(d, mdia.one("minf").body, mdia.one("minf").end).into("stbl"); val t = Track(film); val m = mdia.one("mdhd").body; t.scale = d.u32(m + if (d.u8(m) == 1) 20 else 12)
        val sd = b.one("stsd").body; t.entry = d.bytes(sd + 8, d.u32(sd + 8).toInt())
        trak.firstOrNull { it.kind == "edts" }?.let { e -> parts(d, e.body, e.end).firstOrNull { it.kind == "elst" }?.let { l -> val one = d.u8(l.body) == 1; for (i in 0 until d.u32(l.body + 4)) { val s = if (one) d.u64(l.body + 8 + i * 20 + 8) else d.u32(l.body + 8 + i * 12 + 4).toInt().toLong(); if (s > 0) { t.skip = s; break } } } }
        val sz = b.one("stsz").body; val same = d.u32(sz + 4).toInt(); val n = d.u32(sz + 8).toInt(); for (i in 0 until n) t.size.add(if (same > 0) same else d.u32(sz + 12 + i * 4L).toInt())
        fun runs(p: Long, into: Ints) { for (i in 0 until d.u32(p + 4)) { val k = d.u32(p + 8 + i * 8).toInt(); val v = d.u32(p + 12 + i * 8).toInt(); for (x in 0 until k) if (into.n < n) into.add(v) } }
        runs(b.one("stts").body, t.long); b.firstOrNull { it.kind == "ctts" }?.let { t.bent = true; runs(it.body, t.late) }; while (t.long.n < n) t.long.add(1); while (t.late.n < n) t.late.add(0)
        if (film) { val s = b.firstOrNull { it.kind == "stss" }; if (s == null) for (i in 0 until n) t.first.add(i) else for (i in 0 until d.u32(s.body + 4)) t.first.add(d.u32(s.body + 8 + i * 4).toInt() - 1); t.w = (t.entry[32].toInt() and 255 shl 8) or (t.entry[33].toInt() and 255); t.h = (t.entry[34].toInt() and 255 shl 8) or (t.entry[35].toInt() and 255) }
        val wide = b.firstOrNull { it.kind == "co64" }; val co = (wide ?: b.one("stco")).body; val chunks = d.u32(co + 4); val sc = b.one("stsc").body; val rows = d.u32(sc + 4); var row = 0L; var i = 0
        for (c in 0 until chunks) {
            while (row + 1 < rows && d.u32(sc + 8 + (row + 1) * 12) <= c + 1) row++
            var at = if (wide != null) d.u64(co + 8 + c * 8) else d.u32(co + 8 + c * 4); for (x in 0 until d.u32(sc + 12 + row * 12)) { if (i == n) break; t.at.add(d.base + at); at += t.size[i++]; if (at > d.size) throw Broken("the end is missing") }
        }
        if (n == 0 || i < n) throw Broken("nothing in it"); return t
    }
    /** Only this track's frames, one behind the other, into a file of its own from HEAD on. Returns where they end. */
    fun pack(from: FileChannel, t: Track, to: FileChannel): Long {
        val b = ByteBuffer.allocate(256 shl 10); var out = HEAD; var i = 0; val n = t.at.n; fun flush() { b.flip(); while (b.hasRemaining()) out += to.write(b, out); b.clear() }
        var end = HEAD
        while (i < n) {
            // frames that lie together are read together
            var j = i + 1; var len = t.size[i].toLong(); while (j < n && t.at[j] == t.at[j - 1] + t.size[j - 1] && len + t.size[j] <= b.capacity()) len += t.size[j++]
            if (len > b.remaining()) flush(); val at = t.at[i]; for (k in i until j) { t.at.a[k] = end; end += t.size[k] }
            if (len > b.capacity()) { val big = ByteBuffer.allocate(len.toInt()); while (big.hasRemaining()) if (from.read(big, at + big.position()) <= 0) throw Broken("the end is missing"); big.flip(); while (big.hasRemaining()) out += to.write(big, out) }
            else { val stop = b.position() + len.toInt(); b.limit(stop); val s = b.position(); while (b.position() < stop) if (from.read(b, at + b.position() - s) <= 0) throw Broken("the end is missing"); b.limit(b.capacity()) }
            i = j
        }
        flush(); return end
    }
    /** How large the picture is, from the beginning of a file. */
    fun side(a: ByteArray): Pair<Int, Int>? {
        fun u16(p: Int) = (a[p].toInt() and 255 shl 8) or (a[p + 1].toInt() and 255)
        for (p in 4 until a.size - 32) if ((a[p] == 'a'.code.toByte() || a[p] == 'h'.code.toByte()) && String(a, p, 4, Charsets.ISO_8859_1) in setOf("avc1", "hvc1", "hev1", "av01")) { val w = u16(p + 28); val h = u16(p + 30); if (w in 64..8192 && h in 64..8192) return w to h }
        return null
    }

    // ---- reading a WebM ----

    private fun id(d: Src, p: Long): Pair<Long, Int> { val b = d.u8(p); val n = Integer.numberOfLeadingZeros(b) - 23; if (n > 4) throw Broken("a strange file"); var v = 0L; for (i in 0 until n) v = v shl 8 or d.u8(p + i).toLong(); return v to n }
    private fun len(d: Src, p: Long): Pair<Long, Int> { val b = d.u8(p); val n = Integer.numberOfLeadingZeros(b) - 23; if (n > 8) throw Broken("a strange file"); var v = (b and (0xff shr n)).toLong(); var full = v == (0xffL shr n); for (i in 1 until n) { val x = d.u8(p + i); if (x != 255) full = false; v = v shl 8 or x.toLong() }; return (if (full) -1L else v) to n }
    private inline fun each(d: Src, from: Long, to: Long, f: (Long, Long, Long) -> Unit) {
        var p = from; while (p < to) { val (k, a) = id(d, p); val (n, b) = len(d, p + a); val s = p + a + b; val e = if (n < 0) to else s + n; if (e > d.size) throw Broken("the end is missing"); f(k, s, e); p = e }
    }
    private fun num(d: Src, a: Long, b: Long): Long { var v = 0L; for (p in a until b) v = v shl 8 or d.u8(p).toLong(); return v }
    private fun real(d: Src, a: Long, b: Long) = when (b - a) { 4L -> java.lang.Float.intBitsToFloat(d.u32(a).toInt()).toDouble(); 8L -> java.lang.Double.longBitsToDouble(d.u64(a)); else -> 0.0 }

    /** The frames of a WebM: VP9 pictures or Opus sound. */
    fun webm(d: Src, film: Boolean, c: Colour? = null): Track {
        val t = Track(film); var tick = 1_000_000L; val time = Longs(); var end = 0.0; val light = DoubleArray(10); var cll = 0; var fall = 0
        fun block(p: Long, e: Long, now: Long, key: Boolean?): Unit {
            val n = len(d, p).second; val s = p + n; val rel = (d.u8(s) shl 8 or d.u8(s + 1)).toShort().toLong(); val fl = d.u8(s + 2)
            if (fl and 6 != 0) throw Broken("frames tied together")
            if (film && (key ?: (fl and 0x80 != 0))) t.first.add(t.at.n)
            t.at.add(d.base + s + 3); t.size.add((e - s - 3).toInt()); time.add(now + rel)
        }
        var top = 0L
        while (top < d.size) {
            val (k, a) = id(d, top); val (n, b) = len(d, top + a); val s = top + a + b; val e = if (n < 0) d.size else s + n
            if (k == 0x18538067L) each(d, s, minOf(e, d.size)) { k1, s1, e1 -> when (k1) {
                0x1549A966L -> each(d, s1, e1) { k2, s2, e2 -> if (k2 == 0x2AD7B1L) tick = num(d, s2, e2) else if (k2 == 0x4489L) end = real(d, s2, e2) }
                0x1654AE6BL -> each(d, s1, e1) { k2, s2, e2 -> if (k2 == 0xAEL) each(d, s2, e2) { k3, s3, e3 -> when (k3) {
                    0x63A2L -> t.head = d.bytes(s3, (e3 - s3).toInt())
                    0xE0L -> each(d, s3, e3) { k4, s4, e4 -> when (k4) { 0xB0L -> t.w = num(d, s4, e4).toInt(); 0xBAL -> t.h = num(d, s4, e4).toInt()
                        0x55B0L -> each(d, s4, e4) { k5, s5, e5 -> when (k5) { 0x55BCL -> cll = num(d, s5, e5).toInt(); 0x55BDL -> fall = num(d, s5, e5).toInt(); 0x55D0L -> each(d, s5, e5) { k6, s6, e6 -> if (k6 in 0x55D1L..0x55DAL) light[(k6 - 0x55D1L).toInt()] = real(d, s6, e6) } } } } }
                } } }
                0x1F43B675L -> { var now = 0L; each(d, s1, e1) { k2, s2, e2 -> when (k2) {
                    0xE7L -> now = num(d, s2, e2); 0xA3L -> block(s2, e2, now, null)
                    0xA0L -> { var q = 0L; var z = 0L; var key = true; each(d, s2, e2) { k3, s3, e3 -> when (k3) { 0xA1L -> { q = s3; z = e3 }; 0xFBL -> key = false; 0x75A2L -> t.drop = num(d, s3, e3) } }; if (z > 0) block(q, z, now, key) }
                } } }
            } }
            top = e
        }
        val n = t.at.n; if (n == 0) throw Broken("nothing in it")
        // when each begins says how long the one before it lasts
        t.scale = 1_000_000_000L / tick
        for (i in 0 until n) { t.late.add(0); t.long.add((if (i + 1 < n) time[i + 1] - time[i] else if (end > time[i]) (end - time[i]).toLong() else if (n > 1) (time[i] - time[0]) / (n - 1) else 1L).coerceAtLeast(0).toInt()) }
        if (film) t.entry = vp9(d, t, c, light, cll, fall)
        return t
    }
    /** VP9 says what it is in its first frame. */
    private fun vp9(d: Src, t: Track, c: Colour?, light: DoubleArray, cll: Int, fall: Int): ByteArray {
        val f = d.bytes(t.at[0] - d.base, minOf(t.size[0], 16)); var b = 0; fun bits(n: Int): Int { var v = 0; repeat(n) { v = v shl 1 or (f[b shr 3].toInt() shr (7 - (b and 7)) and 1); b++ }; return v }
        bits(2); val lo = bits(1); val hi = bits(1); val profile = hi * 2 + lo; if (profile == 3) bits(1); bits(1); bits(3); bits(24)
        val deep = if (profile >= 2) (if (bits(1) == 1) 12 else 10) else 8; val space = bits(3); val full = if (space != 7) bits(1) else 1
        val rate = t.w.toLong() * t.h * t.at.n * t.scale / maxOf(t.whole, 1)
        val level = listOf(829440L to 10, 2764800L to 11, 4608000L to 20, 9216000L to 21, 20736000L to 30, 36864000L to 31, 83558400L to 40, 160432128L to 41, 311951360L to 50, 588251136L to 51, 1176502272L to 52, 1176502273L to 60, 2353004544L to 61).firstOrNull { rate <= it.first }?.second ?: 62
        val x = c ?: Colour(if (space == 5) 9 else 1, 1, if (space == 5) 9 else 1)
        val o = Out(); o.box("vp09") {
            zero(6); u16(1); zero(16); u16(t.w); u16(t.h); u32(0x480000); u32(0x480000); u32(0); u16(1); zero(32); u16(24); u16(0xffff)
            box("vpcC") { u32(1L shl 24); u8(profile); u8(level); u8(deep shl 4 or (1 shl 1) or full); u8(x.primaries); u8(x.transfer); u8(x.matrix); u16(0) }
            colr(x, full)
            if (light[8] > 0) box("mdcv") { for (i in intArrayOf(2, 3, 4, 5, 0, 1, 6, 7)) u16(Math.round(light[i] * 50000).toInt()); u32(Math.round(light[8] * 10000)); u32(Math.round(light[9] * 10000)) }
            if (cll > 0) box("clli") { u16(cll); u16(fall) }
        }
        return o.done()
    }
    private fun Out.colr(x: Colour, full: Int) = box("colr") { text("nclx"); u16(x.primaries); u16(x.transfer); u16(x.matrix); u8(full shl 7) }

    // ---- writing an .mp4 ----

    private const val FTYP = 36
    /** Where the first file goes; the second right behind it. */
    const val HEAD = FTYP + 16L

    /** Everything is where it belongs, from HEAD to `end`: the frame around it, and the table behind it. Returns the size of the finished file. */
    fun close(ch: FileChannel, end: Long, tracks: List<Track>, tags: Tags, sound: Boolean = false): Long {
        val h = Out(); h.box("ftyp") { if (sound) { text("M4A "); u32(512); text("M4A mp42isomiso2mp41") } else { text("isom"); u32(512); text("isomiso2av01mp41mp42") } }
        h.u32(1); h.text("mdat"); h.u64(end - FTYP); put(ch, 0, h.done())
        val m = table(tracks, tags); put(ch, end, m); ch.truncate(end + m.size); return end + m.size
    }
    private fun put(ch: FileChannel, at: Long, a: ByteArray) { val b = ByteBuffer.wrap(a); while (b.hasRemaining()) ch.write(b, at + b.position()) }

    private fun table(tracks: List<Track>, tags: Tags): ByteArray {
        val now = System.currentTimeMillis() / 1000 + 2082844800L; fun ms(t: Track) = (t.whole - t.skip).coerceAtLeast(0) * 1000 / t.scale
        val o = Out(1 shl 20); o.box("moov") {
            box("mvhd") { u32(0); u32(now); u32(now); u32(1000); u32(tracks.maxOf { ms(it) }); u32(0x10000); u16(0x100); zero(10); one(); zero(24); u32(tracks.size + 1L) }
            tracks.forEachIndexed { i, t -> box("trak") {
                box("tkhd") { u32(3); u32(now); u32(now); u32(i + 1L); u32(0); u32(ms(t)); zero(8); u16(0); u16(if (t.film) 0 else 1); u16(if (t.film) 0 else 0x100); u16(0); one(); u32(t.w.toLong() shl 16); u32(t.h.toLong() shl 16) }
                if (t.skip > 0) box("edts") { box("elst") { u32(0); u32(1); u32(ms(t)); u32(t.skip); u32(0x10000) } }
                box("mdia") {
                    box("mdhd") { u32(1L shl 24); u64(now); u64(now); u32(t.scale); u64(t.whole); u16(0x55c4); u16(0) }
                    box("hdlr") { u32(0); u32(0); text(if (t.film) "vide" else "soun"); zero(12); text("Diver\u0000") }
                    box("minf") {
                        if (t.film) box("vmhd") { u32(1); zero(8) } else box("smhd") { u32(0); u32(0) }
                        box("dinf") { box("dref") { u32(0); u32(1); box("url ") { u32(1) } } }
                        box("stbl") { frames(t) }
                    }
                }
            } }
            names(tags)
        }
        return o.done()
    }
    private fun Out.frames(t: Track) {
        val n = t.at.n
        box("stsd") { u32(0); u32(1); raw(t.entry) }
        fun runs(k: String, a: Ints, version: Long) = box(k) { u32(version shl 24); val c = mark(); var m = 0L; var i = 0; while (i < n) { var j = i + 1; while (j < n && a[j] == a[i]) j++; u32(j - i.toLong()); u32(a[i].toLong()); m++; i = j }; set(c, m) }
        runs("stts", t.long, 0); if (t.bent) runs("ctts", t.late, 1)
        if (t.film && t.first.n < n) box("stss") { u32(0); u32(t.first.n.toLong()); for (i in 0 until t.first.n) u32(t.first[i] + 1L) }
        // frames that lie right behind each other are one chunk, about a second at most
        val start = Longs(); val many = Ints(); var i = 0
        while (i < n) { var j = i + 1; var l = t.long[i].toLong(); while (j < n && t.at[j] == t.at[j - 1] + t.size[j - 1] && l < t.scale) l += t.long[j++]; start.add(t.at[i]); many.add(j - i); i = j }
        box("stsc") { u32(0); val c = mark(); var m = 0L; for (k in 0 until many.n) if (k == 0 || many[k] != many[k - 1]) { u32(k + 1L); u32(many[k].toLong()); u32(1); m++ }; set(c, m) }
        box("stsz") { u32(0); u32(0); u32(n.toLong()); for (k in 0 until n) u32(t.size[k].toLong()) }
        if (start[start.n - 1] > 0xffffffffL || t.at[n - 1] > 0xffffffffL) box("co64") { u32(0); u32(start.n.toLong()); for (k in 0 until start.n) u64(start[k]) } else box("stco") { u32(0); u32(start.n.toLong()); for (k in 0 until start.n) u32(start[k]) }
    }
    private fun Out.names(t: Tags) = box("udta") { box("meta") {
        u32(0); box("hdlr") { u32(0); u32(0); text("mdirappl"); zero(9) }
        box("ilst") {
            fun item(k: String, kind: Long, v: ByteArray) { if (v.isNotEmpty()) box(k) { box("data") { u32(kind); u32(0); raw(v) } } }
            item("\u00a9nam", 1, t.name.toByteArray()); item("\u00a9ART", 1, t.artist.toByteArray()); item("aART", 1, t.artist.toByteArray()); item("\u00a9alb", 1, t.album.toByteArray())
            t.cover?.let { item("covr", if (it[0] == 0x89.toByte()) 14 else 13, it) }
        }
    } }

    // ---- writing an .opus ----

    /** The sound of `t`, which lies in `d`, as an .opus file with its names and cover. */
    fun opus(d: Src, t: Track, tags: Tags, out: (ByteArray, Int) -> Unit) {
        val head = if (t.head.size >= 19) t.head else throw Broken("no sound in it"); val skip = (head[10].toInt() and 255) or (head[11].toInt() and 255 shl 8)
        val o = Ogg(out); o.add(head, 0); o.flush(first = true)
        val c = Little(); c.text("OpusTags"); c.words("Diver"); val l = ArrayList<ByteArray>()
        fun say(k: String, v: String) { if (v.isNotEmpty()) l.add("$k=$v".toByteArray()) }
        say("TITLE", tags.name); say("ARTIST", tags.artist); say("ALBUM", tags.album)
        tags.cover?.let { p -> val q = Out(); val kind = (if (p[0] == 0x89.toByte()) "image/png" else "image/jpeg").toByteArray(); q.u32(3); q.u32(kind.size.toLong()); q.raw(kind); q.u32(0); q.u32(tags.coverSide.toLong()); q.u32(tags.coverSide.toLong()); q.u32(24); q.u32(0); q.u32(p.size.toLong()); q.raw(p); l.add("METADATA_BLOCK_PICTURE=".toByteArray() + Base64.getEncoder().encode(q.done())) }
        c.u32(l.size); for (x in l) { c.u32(x.size); c.raw(x) }
        o.add(c.done(), 0); o.flush()
        var time = 0L; val n = t.at.n
        for (i in 0 until n) {
            val p = d.bytes(t.at[i] - d.base, t.size[i]); time += ticks(p)
            val last = i == n - 1; o.add(p, if (last) (time - t.drop * 48 / 1_000_000).coerceAtLeast(skip.toLong()) else time)
            if (last) o.flush(last = true) else if (time - o.since >= 48000) o.flush()
        }
    }
    /** How long one packet of Opus sounds, in 48000ths of a second. */
    private fun ticks(p: ByteArray): Int {
        if (p.isEmpty()) return 0; val b = p[0].toInt() and 255; val k = b shr 3
        val one = when { k < 12 -> intArrayOf(480, 960, 1920, 2880)[k and 3]; k < 16 -> intArrayOf(480, 960)[k and 1]; else -> intArrayOf(120, 240, 480, 960)[k and 3] }
        return one * when (b and 3) { 0 -> 1; 1, 2 -> 2; else -> if (p.size > 1) p[1].toInt() and 63 else 0 }
    }
    private class Ogg(val out: (ByteArray, Int) -> Unit) {
        private val lace = ByteArray(255); private var n = 0; private val page = ByteArray(27 + 255 + 255 * 255); private val body = ByteArray(255 * 255); private var b = 0; private var no = 0; private var time = -1L; private var goes = false; var since = 0L; private val serial = 0x44495645
        fun add(p: ByteArray, now: Long) {
            var at = 0
            while (true) {
                if (n == 255) write(false, false)
                val k = minOf(255, p.size - at); System.arraycopy(p, at, body, b, k); b += k; at += k; lace[n++] = k.toByte()
                if (k < 255) { time = now; return }
            }
        }
        fun flush(first: Boolean = false, last: Boolean = false) = write(first, last)
        private fun write(first: Boolean, last: Boolean) {
            if (n == 0) return; val w = ByteBuffer.wrap(page).order(java.nio.ByteOrder.LITTLE_ENDIAN); w.put("OggS".toByteArray()); w.put(0); w.put(((if (goes) 1 else 0) or (if (first) 2 else 0) or (if (last) 4 else 0)).toByte())
            w.putLong(time); w.putInt(serial); w.putInt(no++); w.putInt(0); w.put(n.toByte()); w.put(lace, 0, n); w.put(body, 0, b); val size = w.position()
            var c = 0; for (i in 0 until size) c = c shl 8 xor crc[(c ushr 24) xor (page[i].toInt() and 255)]; w.putInt(22, c); out(page, size)
            goes = lace[n - 1].toInt() and 255 == 255; if (time > 0) since = time; time = -1; n = 0; b = 0
        }
        companion object { private val crc = IntArray(256) { i -> var r = i shl 24; repeat(8) { r = if (r < 0) r shl 1 xor 0x04c11db7 else r shl 1 }; r } }
    }
    private class Little { private val o = ByteArrayOutputStream(); fun u32(v: Int) { for (i in 0..3) o.write(v shr (8 * i) and 255) }; fun raw(a: ByteArray) = o.write(a, 0, a.size); fun text(s: String) = raw(s.toByteArray()); fun words(s: String) { val a = s.toByteArray(); u32(a.size); raw(a) }; fun done(): ByteArray = o.toByteArray() }
}

/** Boxes in boxes; the size of each is filled in when it is closed. */
class Out(n: Int = 4096) {
    var a = ByteArray(n); var n = 0
    private fun room(k: Int) { if (n + k > a.size) a = a.copyOf(maxOf(a.size * 2, n + k)) }
    fun u8(v: Int) { room(1); a[n++] = v.toByte() }
    fun u16(v: Int) { u8(v shr 8); u8(v) }
    fun u32(v: Long) { room(4); a[n++] = (v shr 24).toByte(); a[n++] = (v shr 16).toByte(); a[n++] = (v shr 8).toByte(); a[n++] = v.toByte() }
    fun u64(v: Long) { u32(v ushr 32); u32(v and 0xffffffffL) }
    fun zero(k: Int) { room(k); for (i in 0 until k) a[n++] = 0 }
    fun raw(b: ByteArray) { room(b.size); System.arraycopy(b, 0, a, n, b.size); n += b.size }
    fun text(s: String) = raw(s.toByteArray(Charsets.ISO_8859_1))
    fun one() { for (v in longArrayOf(0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x40000000)) u32(v) }
    fun mark(): Int { u32(0); return n - 4 }
    fun set(at: Int, v: Long) { val m = n; n = at; u32(v); n = m }
    inline fun box(k: String, f: Out.() -> Unit) { val s = mark(); text(k); f(); set(s, (n - s).toLong()) }
    fun done(): ByteArray = a.copyOf(n)
}
