// Diver. The downloads: what is on its way, what is here, and where each of them is written down.
package com.yrs.diver

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.MediaStore
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.channels.FileChannel
import java.util.BitSet
import java.util.concurrent.Callable
import java.util.concurrent.TimeUnit

enum class State { WAIT, GO, DONE, WRONG }

/** `itag` is the quality of the picture, or 0 for the sound alone. */
class Job(@Volatile var song: Song, val itag: Int, @Volatile var label: String) {
    val key = "${song.id}-$itag"; val pics get() = itag == PICS; val film get() = itag != 0 && !pics; val site = Site.of(song.id)
    /** Of an album: which ones, and where each of them is on the phone by now. */
    var picks: List<Int> = emptyList(); val got = java.util.concurrent.ConcurrentSkipListMap<Int, Uri>(); val steps = java.util.concurrent.ConcurrentHashMap<Int, Fetch>()
    val uris: List<Uri> get() = (got.values + listOfNotNull(uri)).distinct()
    @Volatile var state = State.WAIT; @Volatile var why = ""; @Volatile var web = false; @Volatile var uri: Uri? = null; @Volatile var size = 0L; @Volatile var fetch: Fetch? = null
    var stop = Stop(); var done = BitSet(); var began = 0L; var took = 0.0; var log: List<String> = emptyList()
    /** Not chosen yet: it may come, but nothing of it is put on the phone. */
    private var hidden = false; private val gate = Object()
    fun hide() { hidden = true }
    fun show() = synchronized(gate) { hidden = false; gate.notifyAll() }
    fun chosen() { synchronized(gate) { while (hidden) { stop.check(); gate.wait(50) } }; stop.check() }
    val part: Double get() = if (state == State.DONE) 1.0 else if (pics) (got.size + steps.values.sumOf { it.part }) / maxOf(picks.size, 1) else fetch?.part ?: 0.0
}

object Jobs {
    internal lateinit var app: Context; private val main = Handler(Looper.getMainLooper()); private var opened = false
    /** Newest first. Only the main thread touches the list. */
    val list = ArrayList<Job>(); private var early: Job? = null
    val heard = LinkedHashSet<() -> Unit>()
    val going get() = list.count { it.state == State.WAIT || it.state == State.GO }
    private val covers get() = File(app.filesDir, "c").apply { mkdirs() }
    fun small(key: String) = File(covers, "${key.substringBeforeLast('-')}.jpg")

    fun open(c: Context) {
        if (opened) return; opened = true; app = c.applicationContext; Tube.open(app); Sites.open(app); read()
        // what was on its way when the app was closed goes on
        for (f in app.cacheDir.listFiles() ?: emptyArray()) if (f.name.endsWith(".part") && list.none { it.key == f.name.removeSuffix(".part").removeSuffix(".out") && it.state != State.DONE }) f.delete()
        pump()
    }

    // ---- telling the screen ----

    private var told = false
    private fun tell() { if (Looper.myLooper() == Looper.getMainLooper()) said() else synchronized(this) { if (!told) { told = true; main.post { synchronized(this) { told = false }; said() } } } }
    private fun said() { for (f in heard.toList()) f() }

    // ---- what one can do with them ----

    fun job(id: String, itag: Int) = list.firstOrNull { it.key == "$id-$itag" }
    /** Sound with itag 0, or a video. Asked for again, it is tried again or shown again at the top. */
    fun get(s: Song, itag: Int, label: String = "", picks: List<Int> = emptyList()): Job {
        var old = job(s.id, itag)
        // more of the same album: what is here already stays
        if (old != null && itag == PICS && !old.picks.containsAll(picks)) { val was = old; list.remove(was); Tube.crew.execute { was.stop.now() }; val j = Job(s, itag, label); j.picks = (was.picks + picks).distinct().sorted(); if (was.state == State.DONE) was.got.forEach { (i, u) -> if (here(u)) j.got[i] = u } else j.picks = picks; list.add(0, j); write(); pump(); tell(); return j }
        if (old != null && (old.state == State.WAIT || old.state == State.GO)) return old
        if (old != null && old.state == State.DONE && here(old)) { list.remove(old); list.add(0, old); write(); tell(); return old }
        if (old != null) { list.remove(old); if (old.state == State.DONE) old.uri = null }
        val e = early?.takeIf { it.key == "${s.id}-$itag" && it.state != State.WRONG }
        val j = e ?: Job(old?.song ?: s, itag, label).also { it.picks = picks; if (old != null) { it.uri = old.uri; it.done = old.done; it.size = old.size } }
        if (e != null) { early = null; e.show() } else notEarly()
        list.add(0, j); write(); pump(); tell(); return j
    }
    /** While somebody still chooses, the sound is already on its way: it is small, and mostly what is chosen. */
    fun early(f: Found) { if (f.site != Site.YOUTUBE || job(f.song.id, 0) != null || early?.song?.id == f.song.id || going > 2 || (f.opus ?: f.aac)!!.size > 12 shl 20) return; notEarly(); val j = Job(f.song, 0, ""); j.hide(); early = j; start(j) }
    fun notEarly() { early?.let { e -> early = null; Tube.crew.execute { e.stop.now() } } }

    fun again(j: Job) { if (j.state != State.WRONG) return; j.stop = Stop(); j.state = State.WAIT; j.why = ""; write(); pump(); tell() }
    /** Those that failed only for want of internet. */
    fun back() { for (j in list.toList()) if (j.state == State.WRONG && j.web) again(j) }
    /** Out of the list and off the phone. */
    fun delete(j: Job) {
        list.remove(j); val was = j.state; write(); tell()
        Tube.crew.execute { j.stop.now(); if (was == State.GO) Thread.sleep(150); for (u in j.uris) try { app.contentResolver.delete(u, null, null) } catch (_: Exception) {}; File(app.cacheDir, "${j.key}.part").delete(); main.post { if (list.none { it.song.id == j.song.id }) small(j.key).delete(); pump() } }
    }
    /** Only the list is emptied; the files stay. */
    fun clear() { val l = list.filter { it.state == State.DONE || it.state == State.WRONG }; list.removeAll(l.toSet()); write(); tell(); Tube.crew.execute { for (j in l) { if (j.state == State.WRONG && !j.pics) j.uri?.let { try { app.contentResolver.delete(it, null, null) } catch (_: Exception) {} }; small(j.key).delete() } } }
    fun here(j: Job): Boolean = j.uri?.let(::here) ?: false
    private fun here(u: Uri): Boolean = try {
        @Suppress("DEPRECATION") (if (Build.VERSION.SDK_INT >= 30) app.contentResolver.query(u, arrayOf("_id"), Bundle().apply { putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE) }, null) else app.contentResolver.query(MediaStore.setIncludePending(u), arrayOf("_id"), null, null, null))?.use { it.moveToFirst() } ?: false
    } catch (_: Exception) { false }

    // ---- doing them ----

    private fun pump() {
        while (true) { val go = list.filter { it.state == State.GO }; if (go.size >= 4) break; val films = go.count { it.film }; start(list.lastOrNull { it.state == State.WAIT && !(it.film && films >= 2) } ?: break) }
        if (going > 0) Stay.on(app) else Stay.off()
    }
    private fun start(j: Job) {
        j.state = State.GO; j.began = System.nanoTime(); val others = list.count { it !== j && it.state == State.GO }
        Tube.crew.execute {
            var bad: Exception? = null
            try { if (j.pics) pictures(j) else if (j.film) film(j, others) else if (j.site != Site.YOUTUBE) tune(j) else sound(j, others) } catch (e: Exception) { bad = e } catch (e: OutOfMemoryError) { bad = IOException("The phone is out of memory") }
            val e = bad; j.took = (System.nanoTime() - j.began) / 1e9; val stopped = j.stop.asked; if (!stopped) remember(j, e)
            main.post {
                if (!stopped) { if (e == null) j.state = State.DONE else { j.state = State.WRONG; j.web = e is IOException && e !is Full; j.why = when { e is Trouble || e is Full -> e.message ?: "It didn’t work"; e is NoRoad -> "No internet"; e is Broken -> if (j.film) "It didn’t work" else "There is no sound in it"; e is IOException -> "${j.site.says} didn’t answer"; else -> "It didn’t work" } } }
                if (e != null && !stopped) android.util.Log.w("diver", "${j.key}: $e ${j.fetch?.notes}", if (e is IOException || e is Trouble) null else e)
                write(); pump(); tell()
            }
        }
        beat()
    }
    /** The rows move while something is on its way. */
    private var beating = false
    private fun beat() { if (!beating) { beating = true; main.post(object : Runnable { override fun run() { if (list.any { it.state == State.GO }) { said(); main.postDelayed(this, 60) } else beating = false } }) } }

    internal fun beatForTest() = beat()
    private class Full : IOException("Not enough room on the phone")
    private fun room(n: Long) { if (StatFs(Environment.getExternalStorageDirectory().path).availableBytes < n + (80 shl 20)) throw Full() }

    private fun sound(j: Job, others: Int) {
        val f = Tube.look(j.song.id, j.stop).first; val k = f.opus ?: f.aac!!; if (j.song.title.isEmpty() || j.song.secs == 0) j.song = f.song; j.size = k.size; room(k.size * 2)
        // its names and its cover come while the sound does
        val t0 = System.nanoTime(); fun at() = String.format(java.util.Locale.US, "%.2f", (System.nanoTime() - t0) / 1e9)
        val log = java.util.Collections.synchronizedList(ArrayList<String>()); j.log = log; log.add("asked ${String.format(java.util.Locale.US, "%.2f", (t0 - j.began) / 1e9)}")
        val pic = Tube.crew.submit(Callable { cover(f.song, j.stop, 1000).also { log.add("cover ${at()}") } })
        val who = Tube.crew.submit(Callable { (try { Tube.better(f.song, j.stop) } catch (_: Exception) { f.song }).also { log.add("names ${at()}") }.let { s -> s to if (s.art != f.song.art) cover(s, j.stop, 1000) else null } })
        val raw = File(app.cacheDir, "${j.key}.part"); val lanes = if (k.size > 12 shl 20) (if (others == 0) 6 else 3) else if (others == 0) 4 else if (others == 1) 2 else 1
        RandomAccessFile(raw, "rw").use { r ->
            val ch = r.channel; val at = if (k.webm) 0L else Box.HEAD; ch.truncate(at + k.size); val g = Fetch(j.song.id, f, listOf(Want(k.itag, k.size, at)), ch, j.stop); j.fetch = g; g.run(lanes, if (others == 0) 12 else 6); log.add("sound ${at()}")
            // the sound is here; for the rest nobody waits long
            val (s, c0) = try { who.get(900, TimeUnit.MILLISECONDS) } catch (_: Exception) { f.song to null }; val c = c0 ?: try { pic.get(2500, TimeUnit.MILLISECONDS) } catch (_: Exception) { null }; j.song = s; c?.let { thumb(j, it) }; log.add("ready ${at()}")
            val big = c?.let { jpeg(it, 92) }; val tags = Tags(s.name, s.artist, s.album, big, c?.width ?: 0); val end = at + k.size
            if (k.webm) { val d = Src(ch, 0, end, 64 shl 10); val t = Box.webm(d, false); save(j, s.file + ".opus", "audio/ogg") { o -> val b = o.buffered(1 shl 20); Box.opus(d, t, tags) { a, n -> b.write(a, 0, n) }; b.flush() } }
            else { val n = Box.close(ch, end, listOf(Box.mp4(Src(ch, at, k.size), false)), tags, sound = true); save(j, s.file + ".m4a", "audio/mp4") { o -> var p = 0L; while (p < n) p += ch.transferTo(p, n - p, o.channel) } }
        }
        raw.delete(); log.add("saved ${at()}")
    }
    internal var lanes = 0
    private fun film(j: Job, others: Int) {
        if (j.site != Site.YOUTUBE) { val f = Sites.look(j.song.id, j.stop); Sites.measure(f, j.stop); val k = f.kind(j.itag) ?: f.films.first(); j.song = f.song; Tube.crew.execute { try { cover(f.song, j.stop, 300)?.let { thumb(j, it) } } catch (_: Exception) {} }; val u = filmed(j, f, k, f.song.film, j.uri, { j.uri = it }, { j.fetch = it }, true); j.uri = u; return }
        val (f, _) = Tube.look(j.song.id, j.stop) { it.kind(j.itag) != null && it.aac != null }; val k = f.kind(j.itag)!!; val a = f.aac!!; j.song = f.song
        Tube.crew.execute { try { cover(f.song, j.stop, 300)?.let { thumb(j, it) } } catch (_: Exception) {} }
        val all = k.size + a.size; val r = app.contentResolver
        // what was begun goes on, if it still is the same video
        var u = j.uri; if (u == null || j.size != all || !here(j)) { if (u != null) try { r.delete(u, null, null) } catch (_: Exception) {}; j.done = BitSet(); room(all); u = entry(true, f.song.film + ".mp4", "video/mp4"); j.uri = u; j.size = all; main.post { write() } }
        val fd = r.openFileDescriptor(u, "rw") ?: throw IOException("can't write")
        fd.use { p ->
            val ch = FileOutputStream(p.fileDescriptor).channel; val back = java.io.FileInputStream(p.fileDescriptor).channel
            val at = Box.HEAD + a.size; var last = System.nanoTime()
            val g = Fetch(j.song.id, f, listOf(Want(a.itag, a.size, Box.HEAD), Want(k.itag, k.size, at)), ch, j.stop, j.done.clone() as BitSet) { b -> j.done = b; val t = System.nanoTime(); if (t - last > 1_000_000_000) { last = t; main.post { write() } } }
            j.fetch = g; if (lanes > 0) g.run(lanes, lanes) else g.run(if (others == 0) 8 else 3, if (others == 0) 16 else 8)
            val v = Src(back, at, k.size); val t = if (k.webm) Box.webm(v, true, k.colour) else Box.mp4(v, true); val s = Box.mp4(Src(back, Box.HEAD, a.size), false)
            Box.close(ch, at + k.size, listOf(t, s), Tags(f.song.title, f.song.artist))
        }
        publish(u); if (!here(j)) again(j, all)
    }
    /** A video from one of the other sites, into the phone's shelf. */
    private fun filmed(j: Job, f: Found, k: Kind, name: String, was: Uri?, put: (Uri) -> Unit, shown: (Fetch) -> Unit, keep: Boolean): Uri {
        val a = if (k.whole) null else f.aac; val all = k.size + (a?.size ?: 0); val r = app.contentResolver
        var u = was; if (!keep || u == null || j.size != all || !here(u)) { if (keep && u != null) try { r.delete(u, null, null) } catch (_: Exception) {}; if (keep) j.done = BitSet(); room(all); u = entry(true, "$name.mp4", "video/mp4"); put(u); if (keep) j.size = all; main.post { write() } }
        try {
            (r.openFileDescriptor(u, "rw") ?: throw IOException("can't write")).use { p ->
                val ch = FileOutputStream(p.fileDescriptor).channel; val back = java.io.FileInputStream(p.fileDescriptor).channel; val at = if (k.whole) 0L else Box.HEAD + (a?.size ?: 0)
                val g = Fetch(f.song.id, f, listOfNotNull(a?.let { Want(it.itag, it.size, Box.HEAD) }, Want(k.itag, k.size, at)), ch, j.stop, if (keep) j.done.clone() as BitSet else BitSet(), if (keep) { b -> j.done = b } else null); shown(g); g.run(if (all > 12 shl 20) 5 else 3, if (all > 12 shl 20) 12 else 4)
                if (!k.whole) Box.close(ch, at + k.size, listOfNotNull(Box.any(Src(back, at, k.size), true), a?.let { Box.any(Src(back, Box.HEAD, it.size), false) }), Tags(f.song.title, f.song.artist)) else ch.truncate(k.size)
            }
            publish(u); return u
        } catch (e: Exception) { if (!keep) try { r.delete(u, null, null) } catch (_: Exception) {}; throw e }
    }
    /** The sound of a post, or a sound of Instagram's own: taken out of its file as it is, with its names and its picture. */
    private fun tune(j: Job) {
        val f = Sites.look(j.song.id, j.stop); if (f.photo != null || f.things.isNotEmpty()) throw Trouble("There is no sound in it"); Sites.measure(f, j.stop); j.song = f.song
        val k = f.aac ?: f.films.filter { !it.mute }.let { l -> l.filter { it.size <= 40 shl 20 }.maxByOrNull { it.size } ?: l.minByOrNull { it.size } } ?: throw Trouble("There is no sound in it")
        val pic = Tube.crew.submit(Callable { cover(f.song, j.stop, 1000) }); val raw = File(app.cacheDir, "${j.key}.part"); val out = File(app.cacheDir, "${j.key}.out.part"); room(k.size * 2)
        try {
            RandomAccessFile(raw, "rw").use { r -> val ch = r.channel; ch.truncate(k.size); val g = Fetch(f.song.id, f, listOf(Want(k.itag, k.size, 0)), ch, j.stop); j.fetch = g; g.run(if (k.size > 12 shl 20) 5 else 3, if (k.size > 12 shl 20) 12 else 4)
                val t = Box.any(Src(ch, 0, k.size, 64 shl 10), false); val c = try { pic.get(2500, TimeUnit.MILLISECONDS) } catch (_: Exception) { null }; c?.let { thumb(j, it) }
                RandomAccessFile(out, "rw").use { o -> val to = o.channel; to.truncate(0); val end = Box.pack(ch, t, to); val n = Box.close(to, end, listOf(t), Tags(f.song.name, f.song.artist, "", c?.let { jpeg(it, 92) }, c?.width ?: 0), sound = true); j.size = n; save(j, f.song.file + ".m4a", "audio/mp4") { s -> var p = 0L; while (p < n) p += to.transferTo(p, n - p, s.channel) } } }
        } finally { raw.delete(); out.delete() }
    }
    /** The picture of a post, or everything that was chosen of an album; four at a time. */
    private fun pictures(j: Job) {
        val f = Sites.look(j.song.id, j.stop); val l = f.things.ifEmpty { listOf(f) }; if (j.picks.isEmpty()) j.picks = l.indices.toList(); j.picks = j.picks.filter { it in l.indices }; j.song = f.song; j.label = f.said(j.picks)
        Tube.crew.execute { try { cover(f.song, j.stop, 300)?.let { thumb(j, it) } } catch (_: Exception) {} }
        val todo = java.util.concurrent.ConcurrentLinkedQueue(j.picks.filter { it !in j.got }); val bytes = java.util.concurrent.atomic.AtomicLong(j.size); var bad: Exception? = null; val n = minOf(4, todo.size); val end = java.util.concurrent.CountDownLatch(n)
        repeat(n) { Tube.crew.execute { try { while (!j.stop.asked) { val i = todo.poll() ?: break; val x = l[i]; val name = f.song.film + if (j.picks.size > 1) " ${i + 1}" else ""
            try { val p = x.photo
                if (p != null) { val b = Sites.picture(p, j.stop); room(b.bytes.size.toLong()); val u = entry(name + "." + b.end, b.mime); try { app.contentResolver.openFileDescriptor(u, "rwt")!!.use { o -> FileOutputStream(o.fileDescriptor).use { it.write(b.bytes) } }; j.stop.check(); publish(u) } catch (e: Exception) { try { app.contentResolver.delete(u, null, null) } catch (_: Exception) {}; throw e }; j.got[i] = u; bytes.addAndGet(b.bytes.size.toLong()) }
                else { Sites.measure(x, j.stop); val k = Play.picks(x).first().kind; val u = filmed(j, x, k, name, null, {}, { j.steps[i] = it }, false); j.got[i] = u; j.steps.remove(i); bytes.addAndGet(k.size) }
                main.post { write() }
            } catch (e: Exception) { j.steps.remove(i); if (bad == null || bad is Gone) bad = e } } } finally { end.countDown() } } }
        end.await(); j.size = bytes.get(); j.stop.check(); bad?.let { throw it }; j.uri = j.got.firstEntry()?.value
    }
    private fun entry(name: String, mime: String): Uri = app.contentResolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
        put(MediaStore.MediaColumns.DISPLAY_NAME, name); put(MediaStore.MediaColumns.MIME_TYPE, mime); put(MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/Diver"); put(MediaStore.MediaColumns.IS_PENDING, 1) }) ?: throw IOException("can't write")
    /** Android 11 now and then loses a film from its shelf as it is put there, though the file is fine; looked for again, it is found. */
    private fun again(j: Job, n: Long) {
        @Suppress("DEPRECATION") val f = File(Environment.getExternalStorageDirectory(), "Movies/Diver").listFiles()?.filter { it.length() >= n }?.maxByOrNull { it.lastModified() } ?: return
        val l = java.util.concurrent.CountDownLatch(1); android.media.MediaScannerConnection.scanFile(app, arrayOf(f.path), arrayOf("video/mp4")) { _, u -> if (u != null) j.uri = u; l.countDown() }; l.await(8, TimeUnit.SECONDS)
    }

    /** How the last ones went, for the speed test. */
    private val past by lazy { File(app.filesDir, "past.txt") }
    @Synchronized private fun remember(j: Job, e: Exception?) { try { val l = (if (past.exists()) past.readLines() else emptyList()) + "${if (j.itag != 0) j.label else "sound"} ${size(j.size)} in ${String.format(java.util.Locale.US, "%.1f", j.took)} s${if (e != null) " FAILED $e" else ""} ${if (j.film) "" else j.log} ${j.fetch?.story()}".replace('\n', ' ').take(900); past.writeText(l.takeLast(8).joinToString("\n")) } catch (_: Exception) {} }
    fun told(): List<String> = try { past.readLines() } catch (_: Exception) { emptyList() }

    // ---- the phone's own shelves ----

    private fun entry(film: Boolean, name: String, mime: String): Uri = app.contentResolver.insert(if (film) MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) else MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
        put(MediaStore.MediaColumns.DISPLAY_NAME, name); put(MediaStore.MediaColumns.MIME_TYPE, mime); put(MediaStore.MediaColumns.RELATIVE_PATH, if (film) "Movies/Diver" else "Music/Diver"); put(MediaStore.MediaColumns.IS_PENDING, 1)
    }) ?: throw IOException("can't write")
    private fun publish(u: Uri) { app.contentResolver.update(u, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null) }
    private fun save(j: Job, name: String, mime: String, f: (FileOutputStream) -> Unit) {
        j.chosen(); val u = entry(false, name, mime)
        try { app.contentResolver.openFileDescriptor(u, "rwt")!!.use { FileOutputStream(it.fileDescriptor).use(f) }; j.stop.check(); publish(u); j.uri = u } catch (e: Exception) { try { app.contentResolver.delete(u, null, null) } catch (_: Exception) {}; throw e }
    }

    // ---- covers ----

    /** Square, as covers are; a video's picture is wide. */
    private fun cover(s: Song, stop: Stop, side: Int): Bitmap? {
        val l = if (s.art.contains("ytimg.com") && side > 600) listOf("https://i.ytimg.com/vi/${s.id}/maxresdefault.jpg", s.art, "https://i.ytimg.com/vi/${s.id}/hqdefault.jpg") else if (Site.of(s.id) != Site.YOUTUBE) listOf(s.art).filter { it.isNotEmpty() } else listOf(s.cover(side), "https://i.ytimg.com/vi/${s.id}/hqdefault.jpg")
        for (u in l) { val b = try { Tube.picture(u, stop) } catch (e: Gone) { return null } catch (_: Exception) { null } ?: continue; return square(BitmapFactory.decodeByteArray(b, 0, b.size) ?: continue, side) }
        return null
    }
    fun square(b: Bitmap, side: Int): Bitmap { val n = minOf(b.width, b.height); val k = minOf(1f, side / n.toFloat()); return Bitmap.createBitmap(b, (b.width - n) / 2, (b.height - n) / 2, n, n, Matrix().apply { setScale(k, k) }, true) }
    private fun jpeg(b: Bitmap, q: Int) = ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, q, it) }.toByteArray()
    private fun thumb(j: Job, b: Bitmap) { val f = small(j.key); val t = File(f.path + ".new"); t.writeBytes(jpeg(square(b, 224), 88)); t.renameTo(f); Row.forget(j.song.id) }

    // ---- writing it down ----

    private val book by lazy { AtomicFile(File(app.filesDir, "jobs.json")) }
    private fun write() {
        val a = JSONArray()
        for (j in list) a.put(JSONObject().put("id", j.song.id).put("name", j.song.name).put("artist", j.song.artist).put("album", j.song.album).put("secs", j.song.secs).put("art", j.song.art).put("title", j.song.title).put("itag", j.itag).put("label", j.label).put("size", j.size).put("uri", j.uri?.toString() ?: "").put("state", if (j.state == State.GO) "WAIT" else j.state.name).put("why", j.why).put("web", j.web).put("picks", j.picks.joinToString(",")).put("got", JSONObject().apply { j.got.forEach { (i, u) -> put(i.toString(), u.toString()) } }).put("quarters", if (j.film && j.state != State.DONE) java.util.Base64.getEncoder().encodeToString(j.done.toByteArray()) else ""))
        val b = a.toString().toByteArray(); pen.execute { try { val o = book.startWrite(); try { o.write(b); book.finishWrite(o) } catch (e: IOException) { book.failWrite(o) } } catch (_: IOException) {} }
    }
    private val pen = java.util.concurrent.Executors.newSingleThreadExecutor()
    private fun read() {
        try {
            val a = JSONArray(String(book.readFully()))
            for (i in 0 until a.length()) { val o = a.getJSONObject(i)
                list.add(Job(Song(o.getString("id"), o.getString("name"), o.optString("artist"), o.optString("album"), o.optInt("secs"), o.optString("art"), o.optString("title")), o.getInt("itag"), o.optString("label")).apply { size = o.optLong("size"); uri = o.optString("uri").ifEmpty { null }?.let(Uri::parse); state = State.valueOf(o.optString("state", "DONE")); why = o.optString("why"); web = o.optBoolean("web"); picks = o.optString("picks").split(',').mapNotNull { it.toIntOrNull() }; o.optJSONObject("got")?.let { g -> for (k in g.keys()) got[k.toInt()] = Uri.parse(g.getString(k)) }; done = BitSet.valueOf(java.util.Base64.getDecoder().decode(o.optString("quarters"))) }) }
        } catch (_: java.io.FileNotFoundException) {} catch (e: Exception) { android.util.Log.w("diver", "the list", e) }
    }
}
