package com.yrs.diver

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.io.RandomAccessFile

/** Real posts on the real sites. Where no direct line goes out, curl asks for Diver. Runs only when asked to: SITES=yes */
@RunWith(RobolectricTestRunner::class) @Config(sdk = [34], manifest = Config.NONE)
class SiteTest {
    private val curl = System.getenv("SITES") == "curl"
    @Before fun up() { org.junit.Assume.assumeTrue(System.getenv("SITES") != null); if (curl) Sites.asks = { u, h, f ->
        val b = File.createTempFile("body", ""); val d = File.createTempFile("head", ""); val c = arrayListOf("curl", "-s", "--http1.1", "--compressed", "-m", "20", "-o", b.path, "-D", d.path); if (h.keys.none { it == "User-Agent" }) { c.add("-A"); c.add("Diver/1.2 (Android)") }; for ((k, v) in h) { c.add("-H"); c.add("$k: $v") }; if (f != null) { c.add("--data"); c.add(f) }; c.add(u)
        ProcessBuilder(c).start().waitFor(); val l = d.readText().trim().split(Regex("\r?\n\r?\n")).last().lines(); val m = l.drop(1).filter { it.contains(':') }.associate { it.substringBefore(':').trim().lowercase() to it.substringAfter(':').trim() }; Triple(l[0].split(' ').getOrNull(1)?.toIntOrNull() ?: 0, b.readBytes(), m).also { b.delete(); d.delete() } } }
    private fun say(f: Found) = "${f.song.id} [${f.song.name}] by [${f.song.artist}] ${f.song.secs} s" + (if (f.things.isNotEmpty()) " ALBUM " + f.said(f.things.indices.toList()) + " " + f.things.joinToString { if (it.photo != null) "P${it.photo!!.w}x${it.photo!!.h}" else "V" } else if (f.photo != null) " PHOTO" else " films " + f.films.joinToString { "${it.label} ${it.codec} ${it.size}" } + " sound ${f.aac?.size}") + " | small ${f.song.art.take(40)}"
    private fun look(u: String, stop: Stop? = null): Found? { val t = System.nanoTime(); return try { val f = Sites.look(Sites.find(u) ?: error("not found in the text"), stop); Sites.measure(f, stop); println("SITE ${(System.nanoTime() - t) / 1000000} ms  $u\n       ${say(f)}"); f } catch (e: Exception) { println("SITE NO  $u: $e"); null } }

    @Test fun posts() {
        val good = listOf("https://www.instagram.com/p/DhnW19kDRMc/?igsh=x", "Look https://www.instagram.com/reel/CDg_6Y1pxWu/?utm=1", "https://www.instagram.com/p/DhnSMFeEcyX/", "https://www.instagram.com/p/DhkBMRDFPog/", "https://www.instagram.com/share/reel/BARSSL4rTu", "https://www.instagram.com/reels/audio/564058920086577/?igsh=abc", "https://www.instagram.com/reels/audio/29204099802589017/",
            "https://x.com/gdldev/status/1932109706354733077?s=20", "https://twitter.com/carrotsprout_/status/1577924293023133696", "https://x.com/i/status/1950259395432239395", "https://x.com/GrimboGrim/status/1839019491835129889", "https://x.com/20thCenturyCA/status/2028567281866027316", "https://x.com/i/web/status/1629193457112686592", "https://twitter.com/i/web/status/1486373748911575046", "https://x.com/perrypumas/status/1065692031626829824", "https://x.com/gopherfootball/status/1950259395432239395",
            "https://www.reddit.com/r/Unexpected/comments/1cl9h0u/the_insurance_claim_will_be_interesting/?utm_source=share", "https://www.reddit.com/r/RobloxArt/comments/15ko0qu/", "https://www.reddit.com/gallery/ib32hm", "https://redd.it/179exao", "https://www.reddit.com/r/europe/comments/pm4531/the_name_of/", "https://www.reddit.com/user/TheSpiritTree/comments/srilyf/", "https://i.redd.it/ppt5yciyipgb1.jpg", "https://v.redd.it/a2mdj5d57qyc1", "https://www.reddit.com/r/KamenRider/comments/wzqkxp/", "reddit.com/r/aww/comments/90bu6w/")
        val bad = good.filter { look(it) == null }; for (u in listOf("https://www.instagram.com/stories/nasa/123/", "https://x.com/nasa", "https://www.reddit.com/r/pics/", "https://x.com/jack/status/20", "https://x.com/jsports_motor/status/1801338077618524583", "https://www.instagram.com/p/DhoCRMPhfWY/", "https://www.reddit.com/r/kpopfap/comments/qjj04q/")) { print("(should say no) "); look(u) }
        assertEquals(emptyList<String>(), bad); assertEquals(null, Sites.find("https://example.com/x")); assertEquals("dQw4w9WgXcQ", Sites.find("see https://youtu.be/dQw4w9WgXcQ?si=1"))
    }
    /** Pictures as they are, a finished video as it is, picture and sound that came apart put together, and sounds taken out. */
    @Test fun files() {
        val dir = File(System.getenv("OUT") ?: "/tmp/sites").apply { mkdirs() }; fun load(f: Found, k: Kind, to: File) { val t = System.nanoTime(); if (curl) ProcessBuilder("curl", "-s", "-o", to.path, k.url).start().waitFor() else RandomAccessFile(to, "rw").use { r -> r.channel.truncate(k.size); val g = Fetch(f.song.id, f, listOf(Want(k.itag, k.size, 0)), r.channel, Stop()); try { g.run(4, 8) } finally { println("       ${k.size shr 10} KB in ${(System.nanoTime() - t) / 1000000} ms ${g.story()}") } }; assertEquals(k.size, to.length()) }
        fun sound(f: Found, k: Kind, name: String) { val raw = File(dir, "$name.raw"); load(f, k, raw); val o = File(dir, "$name.m4a"); o.delete(); RandomAccessFile(raw, "r").use { r -> RandomAccessFile(o, "rw").use { w -> val t = Box.any(Src(r.channel, 0, k.size, 65536), false); val e = Box.pack(r.channel, t, w.channel); Box.close(w.channel, e, listOf(t), Tags(f.song.name, f.song.artist), sound = true) } }; raw.delete() }
        look("https://www.instagram.com/reel/CDg_6Y1pxWu/")!!.let { f -> load(f, f.films[0], File(dir, "ig.mp4")); sound(f, f.films[0], "ig") }; look("https://www.instagram.com/reels/audio/564058920086577/")!!.let { sound(it, it.aac!!, "song") }; look("https://www.instagram.com/reels/audio/29204099802589017/")!!.let { sound(it, it.aac!!, "own") }
        look("https://x.com/perrypumas/status/1065692031626829824")!!.let { f -> load(f, f.films[0], File(dir, "x.mp4")); sound(f, f.films[0], "x") }
        look("https://www.reddit.com/r/Unexpected/comments/1cl9h0u/x/")!!.let { f -> sound(f, f.aac!!, "reddit"); val v = File(dir, "v.raw"); val a = File(dir, "a.raw"); load(f, f.films.maxBy { it.size }, v); load(f, f.aac!!, a); val o = File(dir, "reddit.mp4"); o.writeBytes(ByteArray(Box.HEAD.toInt()) + a.readBytes() + v.readBytes()); RandomAccessFile(o, "rw").use { r -> val c = r.channel; Box.close(c, o.length(), listOf(Box.any(Src(c, Box.HEAD + a.length(), v.length()), true), Box.any(Src(c, Box.HEAD, a.length()), false)), Tags(f.song.title)) }; v.delete(); a.delete() }
        for (u in listOf("https://www.instagram.com/p/DhkBMRDFPog/", "https://x.com/i/status/1577924293023133696", "https://www.reddit.com/gallery/ib32hm")) { val f = look(u)!!; f.things.filter { it.photo != null }.take(2).forEachIndexed { i, x -> val p = Sites.picture(x.photo!!, null); File(dir, "${f.song.id}-$i.${p.end}").writeBytes(p.bytes); assertTrue(p.bytes.size > 10_000) } }
    }
}
