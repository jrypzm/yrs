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
            "state" -> say("list " + Jobs.list.joinToString(" | ") { "${it.key} ${it.state} ${it.size} ${String.format("%.2f", it.part)} done ${it.done.cardinality()} ${it.why} took ${t(it.took)}" })
            "big" -> Tube.crew.execute { val f = Tube.look(ID).first; val k = Play.picks(f)[0]; Jobs.lanes = 1; on { Jobs.get(f.song, k.kind.itag, k.label) } }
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
        val j = on { Tube.forget(ID); Jobs.get(f.song, 0) }; ok(j.end(), "song in ${t(j.took)} ${j.why} ${j.fetch?.notes}"); if (j.state != State.DONE) return; about(j)
        val s = ArrayList<Double>(); repeat(12) { val k = on { Jobs.delete(j); Jobs.list.firstOrNull()?.let(Jobs::delete); Tube.forget(ID); Jobs.get(f.song, 0) }; if (k.end()) s.add(k.took) else ok(false, "again: ${k.why} ${k.fetch?.notes}") }; s.sort(); ok(s.size == 12, "twelve songs one after another: ${t(s[s.size / 2])} each, slowest ${t(s.last())}")
        on { Jobs.list.firstOrNull()?.let(Jobs::delete) }

        // the other servers, and a link YouTube refuses
        for (k in 1..2) { Fetch.first = k; val x = on { Jobs.get(f.song, 0) }; ok(x.end(), "song from ${if (k == 1) "the second server" else "the one that knows the way"} in ${t(x.took)} ${x.why} ${x.fetch?.notes}"); on { Jobs.delete(x) }; Thread.sleep(300) }; Fetch.first = 0
        fun bad(k: Kind?) = k?.let { Kind(it.url.replace("&sig=", "&sig=A").replace("&lsig=", "&lsig=B"), it.itag, it.mime, it.codec, it.size, it.rate, it.w, it.h, it.fps, it.label, it.colour) }
        fun other(k: Kind?) = k?.let { Kind(it.url.replace(Regex("//[^/]+/"), "//rr1---sn-nowhere00.googlevideo.com/"), it.itag, it.mime, it.codec, it.size, it.rate, it.w, it.h, it.fps, it.label, it.colour) }
        Tube.kept[ID] = Found(f.song, bad(f.opus), bad(f.aac), f.films.map { bad(it)!! }, 0, f.till, f.agent, f.road, 0); val r = on { Jobs.get(f.song, 0) }; ok(r.end() && r.fetch!!.notes.isNotEmpty(), "song though the first link was refused, in ${t(r.took)} ${r.why} ${r.fetch?.notes}"); on { Jobs.delete(r) }; Thread.sleep(300)
        Tube.kept[ID] = Found(f.song, other(f.opus), other(f.aac), f.films, 0, f.till, f.agent, f.road, 0); val o = on { Jobs.get(f.song, 0) }; ok(o.end() && o.fetch!!.notes.isNotEmpty(), "song though its server isn't there, in ${t(o.took)} ${o.why} ${o.fetch?.notes}"); on { Jobs.delete(o) }; Tube.forget(ID); Thread.sleep(300)

        // ten at once
        val g = Tube.look(ID).first; val t0 = System.nanoTime(); val ten = on { (0..9).map { val id = "TEN0000000$it"; val z = Song(id, "Song $it", "Test", "", 213, f.song.art); Tube.kept[id] = Found(z, g.opus, g.aac, g.films, 0, g.till, g.agent, g.road, 0); Jobs.get(z, 0) } }
        val all = ten.all { it.end() }; ok(all, "ten songs at once in ${t((System.nanoTime() - t0) / 1e9)}"); on { ten.forEach(Jobs::delete) }

        // every quality
        for (p in Play.picks(g)) { val x = on { Jobs.get(g.song, p.kind.itag, p.label) }; ok(x.end(180.0), "video ${p.label} ${p.kind.codec}, ${size(x.size)} in ${t(x.took)} ${x.why} ${x.fetch?.notes}"); if (x.state == State.DONE) about(x) }
        for (c in listOf("vp9", "avc1")) g.films.filter { it.codec.startsWith(c) && minOf(it.w, it.h) == 1080 }.forEach { q -> val x = on { Jobs.get(g.song, q.itag, "1080p $c") }; ok(x.end(120.0), "video 1080p $c, ${size(x.size)} in ${t(x.took)} ${x.why}"); if (x.state == State.DONE) about(x) }
        for (n2 in listOf(1, 3, 6, 10, 14)) { Jobs.lanes = n2; val k = g.films.filter { it.size > 60 shl 20 }.minBy { it.size }; val x = on { Jobs.job(ID, k.itag)?.let(Jobs::delete); Jobs.get(g.song, k.itag, "lanes") }; x.end(120.0); say("${size(x.size)} over $n2 lines: ${t(x.took)} ${x.why}") }; Jobs.lanes = 0
        // stopped in the middle, and gone
        val k = g.films.maxBy { it.size }; on { Jobs.job(ID, k.itag)?.let(Jobs::delete) }; Thread.sleep(500); val x = on { Jobs.get(g.song, k.itag, "4K") }; wait(20.0) { x.part > 0.15 }; val p = x.part; on { Jobs.delete(x) }; Thread.sleep(1200); ok(!Jobs.here(x) && p < 1, "cancelled at ${(p * 100).toInt()}%, nothing left of it")
    }
    /** What Android itself finds in a finished file, and whether it plays. */
    private fun about(j: Job) {
        val u = j.uri!!; val m = MediaMetadataRetriever(); m.setDataSource(a, u); fun x(k: Int) = m.extractMetadata(k)
        val c = a.contentResolver.query(u, arrayOf("_display_name", "relative_path", "mime_type", "title", "artist", "album", "duration", "_size", "_data", "width", "height"), null, null, null)!!; c.moveToFirst(); val row = (0 until c.columnCount).joinToString { c.getColumnName(it) + "=" + c.getString(it) }; c.close(); say("       shelf: $row")
        val pic = m.embeddedPicture; ok(x(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong() in 212_000L..214_000L && x(MediaMetadataRetriever.METADATA_KEY_TITLE)?.contains("Never") == true && (j.film || pic != null), "       file: title ${x(MediaMetadataRetriever.METADATA_KEY_TITLE)}, artist ${x(MediaMetadataRetriever.METADATA_KEY_ARTIST)}, album ${x(MediaMetadataRetriever.METADATA_KEY_ALBUM)}, ${x(MediaMetadataRetriever.METADATA_KEY_DURATION)} ms, ${x(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)}x${x(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)} cover ${pic?.size}")
        val e = MediaExtractor(); e.setDataSource(a, u, null); say("       tracks: " + (0 until e.trackCount).joinToString { e.getTrackFormat(it).toString().take(260) }); e.release()
        // from the middle, two seconds
        val l = CountDownLatch(1); var bad = ""; var at = 0; val p = MediaPlayer()
        try { p.setDataSource(a, u); p.setOnErrorListener { _, w, y -> bad = "$w $y"; l.countDown(); true }; p.prepare(); p.setOnSeekCompleteListener { p.start(); main.postDelayed({ at = try { p.currentPosition } catch (_: Exception) { 0 }; l.countDown() }, 2500) }; p.seekTo(100_000L, MediaPlayer.SEEK_CLOSEST); l.await(15, TimeUnit.SECONDS) } catch (z: Exception) { bad = z.toString() }
        val fine = bad.isEmpty() && at > 100_500; if (j.film && !fine) say("       plays (this test phone has no chip for it): $bad at $at") else ok(fine, "       plays from the middle: at $at ms $bad"); p.release(); m.release()
    }
}
