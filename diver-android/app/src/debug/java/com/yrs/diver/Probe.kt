// The tests: the app itself, against the real YouTube. Only in the look build, never in the one people get.
package com.yrs.diver

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.media.MediaExtractor
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONArray
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

object Probe {
    private const val ID = "dQw4w9WgXcQ"; private val main = Handler(Looper.getMainLooper()); private lateinit var a: Main; private var wrong = 0; private var right = 0
    private fun say(s: String) { Log.i("probe", s) }
    private fun ok(b: Boolean, s: String) { if (b) right++ else wrong++; say((if (b) "ok     " else "WRONG  ") + s) }
    private fun <T> on(f: () -> T): T { var r: T? = null; val l = CountDownLatch(1); main.post { r = f(); l.countDown() }; l.await(); @Suppress("UNCHECKED_CAST") return r as T }
    private fun wait(s: Double, f: () -> Boolean): Boolean { val t = System.nanoTime() + (s * 1e9).toLong(); while (System.nanoTime() < t) { if (on(f)) return true; Thread.sleep(15) }; return on(f) }
    private fun Job.end(s: Double = 60.0): Boolean = wait(s) { state == State.DONE || state == State.WRONG } && state == State.DONE
    private fun t(d: Double) = String.format("%.2f s", d)

    fun start(x: Main, i: Intent?) {
        a = x; val d = i?.getStringExtra("do") ?: return; i.removeExtra("do"); Play.all = i.getBooleanExtra("all", true)
        when (d) {
            "clip" -> main.postDelayed({ x.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("", i.getStringExtra("text") ?: "")); say("clip set") }, 400)
            "songs" -> songs(i.getBooleanExtra("go", false)); "none" -> { for (j in Jobs.list.toList()) Jobs.delete(j) }
            "chooser" -> x.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://youtu.be/$ID"), null))
            "born" -> x.window.decorView.post { say("born: from the process to the screen ${android.os.SystemClock.uptimeMillis() - android.os.Process.getStartUptimeMillis()} ms, of it the app's own ${Main.made} ms") }
            "state" -> say("list " + Jobs.list.joinToString(" | ") { "${it.key} ${it.state} ${it.size} ${String.format("%.2f", it.part)} done ${it.done.cardinality()} ${it.why} took ${t(it.took)}" })
            "big" -> Tube.crew.execute { val f = Tube.look(ID).first; val k = Play.picks(f)[0]; Jobs.lanes = 1; on { Jobs.get(f.song, k.kind.itag, k.label) } }
            "speed" -> Tube.crew.execute { val t = Speed.run(x) {}; for (l in t.lines()) say("speed: $l"); say("SPEED END") }
            "sites" -> Tube.crew.execute { try { sites() } catch (e: Throwable) { ok(false, "stopped: ${Log.getStackTraceString(e)}") }; say("SITES END $right right, $wrong wrong") }
            "why" -> Tube.crew.execute { try { why() } catch (e: Throwable) { say("stopped: ${Log.getStackTraceString(e)}") }; say("WHY END") }
            "engine" -> Tube.crew.execute { try { engine() } catch (e: Throwable) { ok(false, "stopped: ${Log.getStackTraceString(e)}") }; say("END $right right, $wrong wrong") }
        }
    }
    private fun songs(go: Boolean) {
        for (j in Jobs.list.toList()) Jobs.list.remove(j); val l = JSONArray(a.assets.open("songs.json").readBytes().decodeToString())
        fun add(n: Int, itag: Int, label: String, s: State, p: Double, size: Long) { val o = l.getJSONObject(n); val id = "fake000000$n".takeLast(11); val g = Song(id, o.getString("n"), o.getString("a"), o.getString("b"), o.getInt("s")); val j = Job(g, itag, label); j.state = s; j.size = size
            Jobs.small(j.key).writeBytes(a.assets.open("$n.img").readBytes()); if (s == State.GO) j.fetch = Fetch.fake(p, size); if (s == State.WRONG) j.why = "YouTube didn’t answer"; Jobs.list.add(j) }
        if (go) { add(4, 401, "4K", State.GO, 0.55, 232L shl 20); add(3, 399, "1080p", State.GO, 0.82, 32L shl 20); add(5, 0, "", State.WAIT, 0.0, 3L shl 20); add(2, 0, "", State.WRONG, 0.0, 3L shl 20) }
        add(1, if (go) 401 else 0, "4K", State.DONE, 1.0, 3L shl 20); add(7, 0, "", State.DONE, 1.0, 3L shl 20); add(9, 0, "", State.DONE, 1.0, 3L shl 20); main.postDelayed({ for (f in Jobs.heard.toList()) f() }, 200)
    }

    private fun engine() {
        val n = System.nanoTime(); Tube.forget(ID); val f = Tube.look(ID).first; ok(true, "what YouTube says of it, ${t((System.nanoTime() - n) / 1e9)}: ${f.song.artist} / ${f.song.name} / opus ${f.opus?.rate} aac ${f.aac?.rate}")
        val ts = ArrayList<Double>(); repeat(8) { Tube.forget(ID); val q = System.nanoTime(); Tube.look(ID); ts.add((System.nanoTime() - q) / 1e9) }; ts.sort(); say("asked again: ${t(ts[4])}, slowest ${t(ts[7])}")
        say("offered: " + Play.picks(f).joinToString { "${it.label} ${it.kind.codec} ${size(it.kind.size + f.aac!!.size)}" }); Play.all = false; say("this phone says it plays: " + Play.picks(f).joinToString { it.label }); Play.all = true

        // one song, from nothing to a file
        val j = on { Tube.forget(ID); Jobs.get(f.song, 0) }; ok(j.end(), "song in ${t(j.took)} ${j.why} ${j.fetch?.notes} ${j.log}"); if (j.state != State.DONE) return; about(j)
        val s = ArrayList<Double>(); repeat(12) { val k = on { Jobs.delete(j); Jobs.list.firstOrNull()?.let(Jobs::delete); Tube.forget(ID); Jobs.get(f.song, 0) }; if (k.end()) { s.add(k.took); say("       ${t(k.took)} ${k.log} ${k.fetch?.notes}") } else ok(false, "again: ${k.why} ${k.fetch?.notes}") }; s.sort(); ok(s.size == 12, "twelve songs one after another: ${t(s[s.size / 2])} each, slowest ${t(s.last())}")
        on { Jobs.list.firstOrNull()?.let(Jobs::delete) }

        // the other servers, and a link YouTube refuses
        for (k in 1..2) { Fetch.first = k; val x = on { Jobs.get(f.song, 0) }; ok(x.end(), "song from ${if (k == 1) "the second server" else "the one that knows the way"} in ${t(x.took)} ${x.why} ${x.fetch?.notes}"); on { Jobs.delete(x) }; Thread.sleep(300) }; Fetch.first = 0
        fun bad(k: Kind?) = k?.let { Kind(it.url.replace("&sig=", "&sig=A").replace("&lsig=", "&lsig=B"), it.itag, it.mime, it.codec, it.size, it.rate, it.w, it.h, it.fps, it.label, it.colour) }
        fun other(k: Kind?) = k?.let { Kind(it.url.replace(Regex("//[^/]+/"), "//rr1---sn-nowhere00.googlevideo.com/"), it.itag, it.mime, it.codec, it.size, it.rate, it.w, it.h, it.fps, it.label, it.colour) }
        Tube.kept[ID] = Found(f.song, bad(f.opus), bad(f.aac), f.films.map { bad(it)!! }, 0, f.till, f.agent, f.road, 0); val r = on { Jobs.get(f.song, 0) }; ok(r.end() && r.fetch!!.notes.isNotEmpty(), "song though the first link was refused, in ${t(r.took)} ${r.why} ${r.fetch?.notes}"); on { Jobs.delete(r) }; Thread.sleep(300)
        Tube.kept[ID] = Found(f.song, other(f.opus), other(f.aac), f.films, 0, f.till, f.agent, f.road, 0); val o = on { Jobs.get(f.song, 0) }; ok(o.end() && o.fetch!!.notes.isNotEmpty(), "song though its server isn't there, in ${t(o.took)} ${o.why} ${o.fetch?.notes}"); on { Jobs.delete(o) }; Tube.forget(ID); Thread.sleep(300)

        // ten at once
        val g = Tube.look(ID).first; val t0 = System.nanoTime(); val ten = on { (0..9).map { val id = "TEN0000000$it"; val z = Song(id, "Song $it", "Test", "", 213, f.song.art); Tube.kept[id] = Found(z, g.opus, g.aac, g.films, 0, g.till, g.agent, g.road, 0); Jobs.get(z, 0) } }
        val all = ten.all { it.end() }; ok(all, "ten songs at once in ${t((System.nanoTime() - t0) / 1e9)}"); ten.forEach { say("       ${t(it.took)} ${it.log} ${it.fetch?.notes}") }; on { ten.forEach(Jobs::delete) }

        raw(g)
        // every quality
        for (p in Play.picks(g)) { val x = on { Jobs.get(g.song, p.kind.itag, p.label) }; ok(x.end(180.0), "video ${p.label} ${p.kind.codec}, ${size(x.size)} in ${t(x.took)} ${x.why} ${x.fetch?.notes}"); if (x.state == State.DONE) about(x) }
        for (c in listOf("vp9", "avc1")) g.films.filter { it.codec.startsWith(c) && minOf(it.w, it.h) == 1080 }.forEach { q -> val x = on { Jobs.get(g.song, q.itag, "1080p $c") }; ok(x.end(120.0), "video 1080p $c, ${size(x.size)} in ${t(x.took)} ${x.why}"); if (x.state == State.DONE) about(x) }
        for (n2 in listOf(1, 3, 6, 10, 14)) { Jobs.lanes = n2; val k = g.films.filter { it.size > 60 shl 20 }.minBy { it.size }; val x = on { Jobs.job(ID, k.itag)?.let(Jobs::delete); Jobs.get(g.song, k.itag, "lanes") }; x.end(120.0); say("${size(x.size)} over $n2 lines: ${t(x.took)} ${x.why}") }; Jobs.lanes = 0
        // stopped in the middle, and gone
        val k = g.films.maxBy { it.size }; on { Jobs.job(ID, k.itag)?.let(Jobs::delete) }; Thread.sleep(500); val x = on { Jobs.get(g.song, k.itag, "4K") }; wait(20.0) { x.part > 0.15 }; val p = x.part; on { Jobs.delete(x) }; Thread.sleep(1200); ok(!Jobs.here(x) && p < 1, "cancelled at ${(p * 100).toInt()}%, nothing left of it")
    }
    private fun r3(x: android.net.Uri): Boolean { val e = android.media.MediaExtractor(); return try { e.setDataSource(a, x, null); (0 until e.trackCount).none { e.getTrackFormat(it).getString("mime")!!.startsWith("audio") } } finally { e.release() } }
    private fun r2(x: android.net.Uri): String { val e = android.media.MediaExtractor(); return try { e.setDataSource(a, x, null); (0 until e.trackCount).joinToString { e.getTrackFormat(it).toString().take(260) } } catch (z: Exception) { "$z" } finally { e.release() } }
    /** Posts from the other sites, from the link to the phone's shelf. */
    private fun sites() {
        val short = "/r/analog/s/hKrTTvFVwZ"
        for (h in listOf("www.reddit.com")) { val u = "https://$h$short"
            say("       plain   $h ${try { Sites.peek(u) } catch (e: Exception) { "$e" }}")
            if (android.os.Build.VERSION.SDK_INT >= 34 && !h.contains("oembed")) say("       android $h ${try { Browser.quick(a, u)?.take(90) } catch (e: Throwable) { "$e" }}") }
        say("       browser ${try { Browser.open(a, "https://www.reddit.com$short", null) { it.contains("/comments/") }?.take(90) } catch (e: Throwable) { "$e" }}")
        val l = listOf("https://www.reddit.com/r/analog/s/hKrTTvFVwZ" to PICS, "https://www.instagram.com/p/DhkBMRDFPog/" to PICS, "https://www.instagram.com/p/DhnSMFeEcyX/" to PICS, "https://www.instagram.com/p/DhnW19kDRMc/" to PICS, "https://www.instagram.com/reel/CDg_6Y1pxWu/" to 1, "https://www.instagram.com/reel/CDg_6Y1pxWu/" to 0, "https://www.instagram.com/reels/audio/564058920086577/" to 0, "https://www.instagram.com/reels/audio/29204099802589017/" to 0,
            "https://x.com/i/status/1950259395432239395" to PICS, "https://x.com/perrypumas/status/1065692031626829824" to 1, "https://x.com/perrypumas/status/1065692031626829824" to 0, "https://www.reddit.com/r/Unexpected/comments/1cl9h0u/x/" to 1, "https://www.reddit.com/r/Unexpected/comments/1cl9h0u/x/" to 0, "https://www.reddit.com/gallery/ib32hm" to PICS, "https://www.reddit.com/r/KamenRider/comments/wzqkxp/" to PICS)
        for ((u, what) in l) try {
            val t0 = System.nanoTime(); val f = Sites.look(Sites.find(u)!!, null); val t1 = System.nanoTime(); Sites.measure(f, null); val p = if (what == 1) Play.picks(f)[0] else null; val all = f.things.indices.toList().ifEmpty { listOf(0) }
            val j = on { Jobs.get(f.song, p?.kind?.itag ?: what, p?.label ?: if (what == PICS) f.said(all) else "", if (what == PICS) all else emptyList()) }; val fine = j.end(90.0)
            var bad = ""; var n = 0; for (x in j.uris) { n++; val c = a.contentResolver.query(x, arrayOf("_display_name", "relative_path", "mime_type", "_size", "is_pending"), null, null, null)!!; if (!c.moveToFirst()) bad += " gone" else { if (n <= 2) say("       ${c.getString(1)}${c.getString(0)} ${c.getString(2)} ${size(c.getLong(3))}"); if (c.getInt(4) != 0) bad += " pending"
                val m = c.getString(2); if (m.startsWith("image")) { val o = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }; a.contentResolver.openInputStream(x)!!.use { android.graphics.BitmapFactory.decodeStream(it, null, o) }; if (o.outWidth < 100) bad += " no picture" } else { val r = MediaMetadataRetriever(); r.setDataSource(a, x); val d = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong() ?: 0; if (d < 1500) bad += " $d ms"; if (m.startsWith("audio") && r.embeddedPicture == null) say("       (no cover)"); r.release(); val mute = r3(x); var at = if (mute) MediaMetadataRetriever().run { setDataSource(a, x); val g = getFrameAtTime(1_500_000); release(); if ((g?.width ?: 0) > 100) 999 else 0 } else 0; if (!mute) {  val y = MediaPlayer(); try { y.setDataSource(a, x); y.prepare(); y.start(); Thread.sleep(1200); at = y.currentPosition } catch (e: Exception) { bad += " $e" }; y.release() }; if (at < 200) { bad += " doesn't play"; say("       ${c.getString(0)} $m ${size(c.getLong(3))} $d ms at $at, ${r2(x)}") } } }; c.close() }
            ok(fine && bad.isEmpty() && n == (if (what == PICS) all.size else 1), "$u ${if (what == 0) "sound" else j.label}: found in ${t((t1 - t0) / 1e9)}, ${size(j.size)} here in ${t(j.took)}, $n files$bad ${j.why} ${j.fetch?.notes ?: ""}")
        } catch (e: Exception) { ok(false, "$u: $e") }
        on { Jobs.list.toList().forEach(Jobs::delete) }; Thread.sleep(2500); val left = listOf(android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI, android.provider.MediaStore.Video.Media.EXTERNAL_CONTENT_URI, android.provider.MediaStore.Audio.Media.EXTERNAL_CONTENT_URI).sumOf { a.contentResolver.query(it, arrayOf("_id"), "relative_path like '%Diver%'", null, null)!!.use { c -> c.count } }; ok(left == 0, "deleted, all of them gone: $left left")
    }
    /** The same 80 MB again and again, each time with one more part of the app, to see which part makes it slow. */
    private fun why() {
        val f = Tube.look(ID).first; val k = f.films.filter { it.size > 60 shl 20 }.minBy { it.size }; val u = android.net.Uri.parse(k.url)
        fun time(w: String, g: () -> String) { val c0 = android.os.Process.getElapsedCpuTime(); val t0 = System.nanoTime(); val x = try { g() } catch (e: Exception) { "$e" }; val d = (System.nanoTime() - t0) / 1e9; say("why $w: ${t(d)}, ${String.format("%.1f", k.size / 1048576.0 / d)} MB/s, processor ${android.os.Process.getElapsedCpuTime() - c0} ms  ${x.take(260)}"); Thread.sleep(1500) }
        fun plain(lanes: Int, piece: Long): String { val n = java.util.concurrent.atomic.AtomicLong(); val l = CountDownLatch(lanes); repeat(lanes) { Tube.crew.execute { try { val b = ByteArray(256 shl 10); val x = Line(u.host!!, f.road); while (true) { val a = n.getAndAdd(piece); if (a >= k.size) break; val r = x.ask("GET", u.encodedPath + "?" + u.encodedQuery, mapOf("User-Agent" to f.agent, "Range" to "bytes=$a-${minOf(k.size, a + piece) - 1}")); while (r.read(b, 0, b.size) >= 0) { /* gone */ } }; x.close() } finally { l.countDown() } } }; l.await(); return "" }
        val c = File(a.cacheDir, "why"); fun engine(lanes: Int, top: Int): String { java.io.RandomAccessFile(c, "rw").use { r -> r.setLength(0); val g = Fetch(ID, Tube.look(ID).first, listOf(Want(k.itag, k.size, 0)), r.channel, Stop()); g.run(lanes, top); return g.story() } }
        fun row(b: Boolean) = on { Jobs.list.clear(); if (b) { val j = Job(f.song, 401, "4K"); j.state = State.GO; j.size = 200L shl 20; j.fetch = Fetch.fake(0.5, j.size); Jobs.list.add(j); Jobs.beatForTest() }; for (h in Jobs.heard.toList()) h() }
        fun shelf(lanes: Int, top: Int, each: Boolean): String { val v = a.contentResolver.insert(android.provider.MediaStore.Video.Media.getContentUri("external_primary"), android.content.ContentValues().apply { put("_display_name", "why.mp4"); put("mime_type", "video/mp4"); put("relative_path", "Movies/Diver"); put("is_pending", 1) })!!
            try { a.contentResolver.openFileDescriptor(v, "rw")!!.use { val g = Fetch(ID, Tube.look(ID).first, listOf(Want(k.itag, k.size, 0)), java.io.FileOutputStream(it.fileDescriptor).channel, Stop(), each = if (each) { _ -> } else null); g.run(lanes, top); return g.story() } } finally { a.contentResolver.delete(v, null, null) } }
        fun app(n: Int): String { Jobs.lanes = n; val j = on { Jobs.get(f.song, k.itag, "4K") }; j.end(200.0); Jobs.lanes = 0; val x = j.fetch!!.story(); on { Jobs.delete(j) }; return x }
        var frames = 0; val fr = android.view.Window.OnFrameMetricsAvailableListener { _, _, _ -> frames++ }; on { a.window.addOnFrameMetricsAvailableListener(fr, main) }
        repeat(2) {
            time("to nowhere, 4 MB pieces, 4 lines") { plain(4, 4L shl 20) }
            time("the engine, 4 lines, the app's own room") { engine(4, 4) }
            time("the engine, 4 lines, the phone's shelf") { shelf(4, 4, false) }
            frames = 0; time("the app, 4 lines") { app(4) }; say("why   frames drawn: $frames")
            frames = 0; time("the app, as it is") { app(0) }; say("why   frames drawn: $frames")
            on { a.moveTaskToBack(true) }; Thread.sleep(2500)
            frames = 0; time("the app, 4 lines, not on the screen") { app(4) }; time("the app, as it is, not on the screen") { app(0) }; say("why   frames drawn: $frames")
            on { a.startActivity(android.content.Intent(a, Main::class.java).addFlags(android.content.Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)) }; Thread.sleep(2500)
        }
    }
    /** How fast this test phone is at all: only the internet, only the disk. */
    private fun raw(f: Found) {
        val k = f.films.filter { it.size > 60 shl 20 }.minBy { it.size }; val u = android.net.Uri.parse(k.url); say("URL ${k.url}"); say("AGENT ${f.agent}")
        for (lanes in listOf(1, 4, 8)) { val t0 = System.nanoTime(); val c0 = android.os.Process.getElapsedCpuTime(); val n = java.util.concurrent.atomic.AtomicInteger(); (1..lanes).map { Thread { val b = ByteArray(256 shl 10); val l = Line(u.host!!, f.road); while (true) { val p = n.getAndIncrement(); if (p >= 10) break; val from = p * (4L shl 20); val r = l.ask("GET", u.encodedPath + "?" + u.encodedQuery, mapOf("User-Agent" to f.agent, "Range" to "bytes=$from-${from + (4 shl 20) - 1}")); while (r.read(b, 0, b.size) >= 0) { /* gone */ } }; l.close() }.also { it.start() } }.forEach { it.join() }; val d = (System.nanoTime() - t0) / 1e9; say("40 MB from the internet to nowhere, $lanes lines: ${t(d)}, ${(40 / d).toInt()} MB/s, processor ${(android.os.Process.getElapsedCpuTime() - c0)} ms") }
        val b = java.nio.ByteBuffer.allocate(256 shl 10); fun disk(w: String, ch: java.nio.channels.FileChannel) { val t0 = System.nanoTime(); val c0 = android.os.Process.getElapsedCpuTime(); for (i in 0 until 160) { b.clear(); ch.write(b, i * (256L shl 10)) }; val d = (System.nanoTime() - t0) / 1e9; say("40 MB to $w: ${t(d)}, processor ${(android.os.Process.getElapsedCpuTime() - c0)} ms") }
        val c = File(a.cacheDir, "disk"); java.io.RandomAccessFile(c, "rw").use { disk("the app's own room", it.channel) }; c.delete()
        val v = a.contentResolver.insert(android.provider.MediaStore.Video.Media.EXTERNAL_CONTENT_URI, android.content.ContentValues().apply { put("_display_name", "disk.mp4"); put("mime_type", "video/mp4"); put("is_pending", 1) })!!; a.contentResolver.openFileDescriptor(v, "rw")!!.use { disk("the phone's shelf", java.io.FileOutputStream(it.fileDescriptor).channel) }; a.contentResolver.delete(v, null, null)
    }
    /** What Android itself finds in a finished file, and whether it plays. */
    private fun about(j: Job) {
        val u = j.uri!!; if (!Jobs.here(j)) { ok(false, "       it isn't on its shelf"); a.contentResolver.query(android.provider.MediaStore.Video.Media.EXTERNAL_CONTENT_URI, arrayOf("_id", "_display_name", "is_pending"), null, null, null)?.use { while (it.moveToNext()) say("       ${it.getString(0)} ${it.getString(1)} ${it.getString(2)}") }; return }
        val m = MediaMetadataRetriever(); m.setDataSource(a, u); fun x(k: Int) = m.extractMetadata(k)
        val c = a.contentResolver.query(u, arrayOf("_display_name", "relative_path", "mime_type", "title", "artist", "album", "duration", "_size", "_data", "width", "height"), null, null, null)!!; c.moveToFirst(); val row = (0 until c.columnCount).joinToString { c.getColumnName(it) + "=" + c.getString(it) }; c.close(); say("       shelf: $row")
        val pic = m.embeddedPicture; ok(x(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong() in 212_000L..214_000L && x(MediaMetadataRetriever.METADATA_KEY_TITLE)?.contains("Never") == true && (j.film || pic != null), "       file: title ${x(MediaMetadataRetriever.METADATA_KEY_TITLE)}, artist ${x(MediaMetadataRetriever.METADATA_KEY_ARTIST)}, album ${x(MediaMetadataRetriever.METADATA_KEY_ALBUM)}, ${x(MediaMetadataRetriever.METADATA_KEY_DURATION)} ms, ${x(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)}x${x(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)} cover ${pic?.size}")
        val e = MediaExtractor(); e.setDataSource(a, u, null); say("       tracks: " + (0 until e.trackCount).joinToString { e.getTrackFormat(it).toString().take(260) }); e.release()
        // from the middle, two seconds
        val l = CountDownLatch(1); var bad = ""; var at = 0; val p = MediaPlayer()
        try { p.setDataSource(a, u); p.setOnErrorListener { _, w, y -> bad = "$w $y"; l.countDown(); true }; p.prepare(); p.setOnSeekCompleteListener { p.start(); main.postDelayed({ at = try { p.currentPosition } catch (_: Exception) { 0 }; l.countDown() }, 2500) }; p.seekTo(100_000L, MediaPlayer.SEEK_CLOSEST); l.await(15, TimeUnit.SECONDS) } catch (z: Exception) { bad = z.toString() }
        val fine = bad.isEmpty() && at > 100_500; if (j.film && !fine) say("       plays (this test phone has no chip for it): $bad at $at") else ok(fine, "       plays from the middle: at $at ms $bad"); p.release(); m.release()
    }
}
