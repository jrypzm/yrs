package com.yrs.diver

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.channels.FileChannel

/** Makes the files from samples cut the way YouTube cuts them; check.py then plays them and compares every frame. */
class BoxTest {
    private val dir = File(System.getProperty("samples") ?: "/tmp/fl/samples")
    private fun join(v: String, a: String, out: String, gap: Long = 0) {
        if (!File(dir, v).exists()) return; val o = File(dir, out); o.delete(); val f = RandomAccessFile(o, "rw"); val ch = f.channel; val vb = File(dir, v).readBytes(); val ab = File(dir, a).readBytes()
        val h = Box.HEAD + gap; ch.write(ByteBuffer.wrap(vb), h); ch.write(ByteBuffer.wrap(ab), h + vb.size)
        val s1 = Src(ch, h, vb.size.toLong()); val s2 = Src(ch, h + vb.size, ab.size.toLong()); val t0 = System.nanoTime()
        val tv = if (v.endsWith(".webm")) Box.webm(s1, true) else Box.mp4(s1, true); val ta = Box.mp4(s2, false)
        val n = Box.close(ch, h + vb.size + ab.size, listOf(tv, ta), Tags("Näme", "Ärtist")); println("$out ${tv.at.n} frames ${tv.w}x${tv.h}, table in ${(System.nanoTime() - t0) / 1000000} ms"); assertEquals(n, o.length()); f.close()
    }
    @Test fun films() { for (v in listOf("av1.mp4", "avc.mp4", "vp9.webm", "vp9hdr.webm")) join(v, "aac.m4a", "out-" + v.substringBefore('.') + ".mp4") }
    /** Longer than four gigabytes, as ten hours in 4K are. */
    @Test fun long() { for (v in listOf("av1.mp4", "vp9.webm")) join(v, "aac.m4a", "long-" + v.substringBefore('.') + ".mp4", 5L shl 30) }
    @Test fun song() {
        for (x in listOf("opus.webm", "real.webm")) { val i = File(dir, x); if (!i.exists()) continue
            val ch = FileChannel.open(i.toPath()); val s = Src(ch, 0, ch.size(), 65536); val t = Box.webm(s, false); val c = File(dir, "cover.jpg").readBytes()
            File(dir, "out-" + x.substringBefore('.') + ".opus").outputStream().buffered().use { o -> Box.opus(s, t, Tags("Näme", "Ärtist", "Älbum", c, 800)) { b, n -> o.write(b, 0, n) } } }
    }
}
