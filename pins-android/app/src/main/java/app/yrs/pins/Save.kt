// Saving to the phone's Gallery (ported from pins-ios Archive.swift / Manage.swift / the HLS part of Net.swift).
// Android 10+ lets an app add its own pictures and videos with no storage permission: they go to
// Pictures/yrs. pins (one folder per board for whole-board downloads) and Movies/yrs. pins. Raw bytes go
// straight in — no decode, no re-encode — so it's full quality and light on memory.

package app.yrs.pins

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.content.pm.ServiceInfo
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.provider.MediaStore
import androidx.core.app.NotificationCompat
import androidx.work.CoroutineWorker
import androidx.work.Data
import androidx.work.ForegroundInfo
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.isActive
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.util.UUID
import java.util.concurrent.atomic.AtomicInteger

object Gallery {
    private fun safe(name: String) = name.replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), " ").trim().take(60).ifEmpty { "Board" }

    private fun mimeOf(b: ByteArray): Pair<String, String> = when {
        b.size > 3 && b[0] == 0x89.toByte() && b[1] == 'P'.code.toByte() -> "image/png" to "png"
        b.size > 11 && b[8] == 'W'.code.toByte() && b[9] == 'E'.code.toByte() -> "image/webp" to "webp"
        b.size > 3 && b[0] == 'G'.code.toByte() && b[1] == 'I'.code.toByte() -> "image/gif" to "gif"
        else -> "image/jpeg" to "jpg"
    }

    /** Add one picture to the Gallery. `folder` is a board name for whole-board downloads. */
    fun saveImage(ctx: Context, bytes: ByteArray, name: String, folder: String? = null): Boolean {
        val (mime, ext) = mimeOf(bytes)
        val v = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "${safe(name)}.$ext")
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/yrs. pins" + (folder?.let { "/" + safe(it) } ?: ""))
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val r = ctx.contentResolver
        val uri = r.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), v) ?: return false
        return try {
            r.openOutputStream(uri)?.use { it.write(bytes) } ?: throw IOException("no stream")
            r.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            true
        } catch (e: Exception) {
            r.delete(uri, null, null); false
        }
    }

    /** Add one video file to the Gallery (Movies/yrs. pins). */
    fun saveVideo(ctx: Context, file: File, name: String): Boolean {
        val v = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "${safe(name)}.mp4")
            put(MediaStore.MediaColumns.MIME_TYPE, "video/mp4")
            put(MediaStore.MediaColumns.RELATIVE_PATH, "Movies/yrs. pins")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val r = ctx.contentResolver
        val uri = r.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), v) ?: return false
        return try {
            r.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out, 256 * 1024) } } ?: throw IOException("no stream")
            r.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            true
        } catch (e: Exception) {
            r.delete(uri, null, null); false
        } finally {
            file.delete()
        }
    }

    /** Fetch the first candidate URL that returns real bytes (orig, the /originals/ upgrade, then the sized one). */
    suspend fun fetch(candidates: List<String>): ByteArray? = withContext(Dispatchers.IO) {
        for (u in candidates) {
            try {
                Http.media.newCall(Request.Builder().url(u).build()).await().use { r ->
                    if (r.isSuccessful) { val b = r.body?.bytes(); if (b != null && b.isNotEmpty()) return@withContext b }
                }
            } catch (e: IOException) { /* try the next size */ }
        }
        null
    }

    /** Download a URL to a temp file, reporting 0…1. */
    suspend fun download(ctx: Context, url: String, progress: (Float) -> Unit): File? = withContext(Dispatchers.IO) {
        try {
            Http.media.newCall(Request.Builder().url(url).build()).await().use { r ->
                if (!r.isSuccessful) return@withContext null
                val body = r.body ?: return@withContext null
                val total = body.contentLength()
                val f = File(ctx.cacheDir, "yrs-${UUID.randomUUID()}.mp4")
                var got = 0L; var last = 0L
                f.outputStream().use { out ->
                    body.byteStream().use { inp ->
                        val buf = ByteArray(128 * 1024)
                        while (true) {
                            val n = inp.read(buf); if (n < 0) break
                            out.write(buf, 0, n); got += n
                            if (total > 0 && got - last > 256 * 1024) { last = got; progress(got.toFloat() / total) }
                        }
                    }
                }
                f
            }
        } catch (e: IOException) { null }
    }

    /** A quick check that a file is really an MP4/MOV (an 'ftyp' box near the start). */
    fun looksLikeVideo(f: File): Boolean = runCatching {
        f.inputStream().use { val b = ByteArray(12); it.read(b) >= 8 && String(b, 4, 4, Charsets.US_ASCII) == "ftyp" }
    }.getOrDefault(false)
}

/**
 * Turns a Pinterest HLS video into one playable MP4 — no ffmpeg. Modern HLS (CMAF/fMP4) is an init segment
 * plus fragments that concatenate byte-for-byte into a valid MP4. Pinterest keeps audio in a separate track,
 * so the video and the audio are each assembled into a file, then muxed into one with MediaMuxer.
 */
object Hls {
    class TsError : Exception("ts")

    private suspend fun text(url: String): String? = withContext(Dispatchers.IO) {
        runCatching { Http.media.newCall(Request.Builder().url(url).build()).await().use { if (it.isSuccessful) it.body?.string() else null } }.getOrNull()
    }

    private fun attr(line: String, key: String): String {
        val i = line.indexOf("$key="); if (i < 0) return ""
        val rest = line.substring(i + key.length + 1)
        return if (rest.startsWith("\"")) rest.drop(1).takeWhile { it != '"' } else rest.takeWhile { it != ',' && !it.isWhitespace() }
    }

    private fun resolve(base: String, uri: String) = runCatching { java.net.URI(base).resolve(uri).toString() }.getOrDefault(uri)

    /** Returns an MP4 with video and audio, or throws (TsError for old MPEG-TS streams). */
    suspend fun assemble(ctx: Context, master: String, progress: (Float) -> Unit): File {
        val t = text(master) ?: throw IOException("net")
        if (!t.contains("#EXT-X-STREAM-INF")) return media(ctx, t, master, progress)
        val lines = t.lines().map { it.trim() }
        val audio = HashMap<String, String>()
        for (l in lines) if (l.startsWith("#EXT-X-MEDIA:") && l.contains("TYPE=AUDIO")) {
            val g = attr(l, "GROUP-ID"); val u = attr(l, "URI"); if (g.isNotEmpty() && u.isNotEmpty()) audio[g] = resolve(master, u)
        }
        var best: Triple<Long, String, String>? = null
        var i = 0
        while (i < lines.size) {
            val l = lines[i]
            if (l.startsWith("#EXT-X-STREAM-INF")) {
                val res = attr(l, "RESOLUTION").split("x")
                var score = if (res.size == 2) (res[0].toLongOrNull() ?: 0) * (res[1].toLongOrNull() ?: 0) else 0L
                if (score == 0L) score = attr(l, "BANDWIDTH").toLongOrNull() ?: 0L
                val uri = lines.drop(i + 1).firstOrNull { it.isNotEmpty() && !it.startsWith("#") }
                if (uri != null && (best == null || score > best.first)) best = Triple(score, resolve(master, uri), attr(l, "AUDIO"))
            }
            i++
        }
        val b = best ?: throw IOException("net")
        val aUrl = audio[b.third]
        val vWeight = if (aUrl == null) 1f else 0.5f
        val vFile = media(ctx, text(b.second) ?: throw IOException("net"), b.second) { progress(it * vWeight) }
        if (aUrl == null) return vFile
        val aFile = runCatching { media(ctx, text(aUrl) ?: throw IOException("net"), aUrl) { progress(0.5f + it * 0.4f) } }.getOrNull()
            ?: return vFile
        val out = runCatching { mux(ctx, vFile, aFile) }.getOrNull()
        progress(1f)
        aFile.delete()
        return if (out != null) { vFile.delete(); out } else vFile
    }

    /** Download a media playlist's init + fragments in parallel and join them into one file. */
    private suspend fun media(ctx: Context, playlist: String, base: String, progress: (Float) -> Unit): File = coroutineScope {
        var init: String? = null
        val segs = ArrayList<String>()
        for (raw in playlist.lines()) {
            val l = raw.trim()
            if (l.startsWith("#EXT-X-MAP:")) attr(l, "URI").takeIf { it.isNotEmpty() }?.let { init = resolve(base, it) }
            else if (l.isNotEmpty() && !l.startsWith("#")) segs.add(resolve(base, l))
        }
        val first = init ?: throw TsError()
        if (segs.isEmpty()) throw IOException("net")
        val all = listOf(first) + segs
        val done = AtomicInteger(0)
        val gate = Semaphore(8)
        val parts = all.map { u ->
            async(Dispatchers.IO) {
                gate.withPermit {
                    val bytes = Http.media.newCall(Request.Builder().url(u).build()).await().use { r ->
                        if (!r.isSuccessful) throw IOException("net"); r.body?.bytes() ?: throw IOException("net")
                    }
                    progress(done.incrementAndGet().toFloat() / all.size)
                    bytes
                }
            }
        }.awaitAll()
        withContext(Dispatchers.IO) {
            val f = File(ctx.cacheDir, "yrs-${UUID.randomUUID()}.mp4")
            f.outputStream().buffered().use { out -> parts.forEach { out.write(it) } }
            f
        }
    }

    /** Mux a video-only file and an audio-only file into one MP4 — a lossless copy of both tracks. */
    private fun mux(ctx: Context, video: File, audio: File): File {
        val out = File(ctx.cacheDir, "yrs-${UUID.randomUUID()}.mp4")
        val muxer = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val ve = MediaExtractor().apply { setDataSource(video.path) }
        val ae = MediaExtractor().apply { setDataSource(audio.path) }
        try {
            fun track(e: MediaExtractor, prefix: String): Int {
                for (t in 0 until e.trackCount) if (e.getTrackFormat(t).getString(MediaFormat.KEY_MIME)?.startsWith(prefix) == true) return t
                return -1
            }
            val vt = track(ve, "video/"); val at = track(ae, "audio/")
            if (vt < 0) throw IOException("no video")
            ve.selectTrack(vt)
            val outV = muxer.addTrack(ve.getTrackFormat(vt))
            val outA = if (at >= 0) { ae.selectTrack(at); muxer.addTrack(ae.getTrackFormat(at)) } else -1
            muxer.start()
            val buf = ByteBuffer.allocate(4 * 1024 * 1024)
            val info = MediaCodec.BufferInfo()
            fun copy(e: MediaExtractor, to: Int) {
                while (true) {
                    info.offset = 0
                    info.size = e.readSampleData(buf, 0)
                    if (info.size < 0) break
                    info.presentationTimeUs = e.sampleTime
                    info.flags = if (e.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) MediaCodec.BUFFER_FLAG_KEY_FRAME else 0
                    muxer.writeSampleData(to, buf, info)
                    e.advance()
                }
            }
            copy(ve, outV)
            if (outA >= 0) copy(ae, outA)
            muxer.stop()
            return out
        } catch (e: Exception) {
            out.delete(); throw e
        } finally {
            runCatching { muxer.release() }; ve.release(); ae.release()
        }
    }
}

/**
 * Whole-board and multi-select downloads, as a background job with a progress notification and a Stop
 * button — so you can leave the app while a big board saves. Many images download at once and each streams
 * straight into the Gallery. Videos are skipped in a bulk run (save those from the pin), as on iPhone.
 */
class DownloadWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    companion object {
        const val TAG = "download"
        private const val CHANNEL = "downloads"
        private const val CAP = 5000

        fun channel(ctx: Context) {
            val nm = ctx.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Downloads", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Saving boards and pins to your Gallery"
            })
        }

        /** Save every picture on a board, into Pictures/yrs. pins/<board>. */
        fun board(ctx: Context, b: Board) = enqueue(ctx, workDataOf("board" to b.id, "label" to b.name))

        /** Save a chosen set of pins (a multi-selection). The list goes in a small file, not the job's data. */
        fun pins(ctx: Context, pins: List<Pin>, label: String) {
            val arr = JSONArray()
            for (p in pins) arr.put(JSONObject().put("id", p.id).put("video", p.isVideo).put("urls", JSONArray(p.saveCandidates)))
            val f = File(ctx.filesDir, "dl-${UUID.randomUUID()}.json").apply { writeText(arr.toString()) }
            enqueue(ctx, workDataOf("file" to f.path, "label" to label))
        }

        private fun enqueue(ctx: Context, data: Data) {
            WorkManager.getInstance(ctx).enqueue(OneTimeWorkRequestBuilder<DownloadWorker>().setInputData(data).addTag(TAG).build())
        }
    }

    private val label = inputData.getString("label") ?: "pins"
    private val notifId = id.hashCode()
    private var lastNotify = 0L

    private fun notification(text: String, done: Int, total: Int): ForegroundInfo {
        val cancel = WorkManager.getInstance(applicationContext).createCancelPendingIntent(id)
        val n = NotificationCompat.Builder(applicationContext, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Saving “$label”")
            .setContentText(text)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(total, done, total == 0)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", cancel)
            .build()
        return if (Build.VERSION.SDK_INT >= 29) ForegroundInfo(notifId, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC) else ForegroundInfo(notifId, n)
    }

    override suspend fun getForegroundInfo(): ForegroundInfo = notification("Preparing…", 0, 0)

    private suspend fun report(text: String, done: Int, total: Int, force: Boolean = false) {
        setProgress(workDataOf("label" to label, "done" to done, "total" to total, "text" to text))
        val now = System.currentTimeMillis()
        if (force || now - lastNotify > 400) {
            lastNotify = now
            runCatching { setForeground(notification(text, done, total)) }
        }
    }

    private class Job(val id: String, val urls: List<String>)

    override suspend fun doWork(): Result {
        runCatching { setForeground(notification("Preparing…", 0, 0)) }
        val boardId = inputData.getString("board")
        val jobs = ArrayList<Job>()
        var skipped = 0
        try {
            if (boardId != null) {
                val pins = Pinterest.allBoardPins(boardId, CAP) { n -> /* listing */ lastNotify = 0; }
                for (p in pins) { if (p.isVideo) { skipped++; continue }; val u = p.saveCandidates; if (u.isEmpty()) skipped++ else jobs.add(Job(p.id, u)) }
            } else {
                val f = File(inputData.getString("file") ?: return Result.failure())
                val arr = JSONArray(f.readText()); f.delete()
                for (o in arr.objects()) {
                    val urls = o.optJSONArray("urls")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
                    if (o.optBoolean("video") || urls.isEmpty()) skipped++ else jobs.add(Job(o.s("id"), urls))
                }
            }
        } catch (e: Exception) {
            return Result.failure(workDataOf("summary" to "Couldn't load “$label” — ${offlineMessage(e)}"))
        }
        val total = jobs.size
        val saved = AtomicInteger(0); val failed = AtomicInteger(0)
        report("Saving 0 of $total…", 0, total, force = true)
        val folder = if (boardId != null) label else null
        val gate = Semaphore(10)
        coroutineScope {
            jobs.map { job ->
                async {
                    gate.withPermit {
                        if (!isActive) return@withPermit
                        val bytes = Gallery.fetch(job.urls)
                        val ok = bytes != null && withContext(Dispatchers.IO) { Gallery.saveImage(applicationContext, bytes, "pin_${job.id.ifEmpty { UUID.randomUUID().toString().take(8) }}", folder) }
                        if (ok) saved.incrementAndGet() else failed.incrementAndGet()
                        val d = saved.get() + failed.get()
                        report("Saving $d of $total…", d, total)
                    }
                }
            }.awaitAll()
        }
        val s = saved.get(); val f = failed.get()
        var msg = if (s == 0 && f == 0 && skipped == 0) "Nothing to save." else "Saved ${plural(s, "photo")} to your Gallery."
        if (skipped > 0) msg += " ${plural(skipped, "video")} skipped — save those from the pin."
        if (f > 0) msg += " $f couldn’t be fetched."
        return Result.success(workDataOf("summary" to msg, "label" to label))
    }
}
