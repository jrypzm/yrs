package app.opalin.download

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ForegroundInfo
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import app.opalin.container
import app.opalin.core.innertube.Clients
import app.opalin.core.model.VideoItem
import app.opalin.core.stream.Format
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import okhttp3.Request
import java.io.File
import java.io.RandomAccessFile

/** Downloads one video (video + audio + captions + thumbnail) in 8 MB ranges, resumable. */
class DownloadWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    private val c = ctx.container
    private val id = inputData.getString(K_ID).orEmpty()
    private val title = inputData.getString(K_TITLE).orEmpty()
    private val notifId = id.hashCode()

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        runCatching { setForeground(foreground(0)) }
        try {
            val settings = c.settings.flow.first()
            val set = c.source(settings.source).load(id)
            if (!set.isPlayable) { c.log.log("download $id: ${set.unplayableReason}"); return@withContext Result.failure() }
            val plan = DownloadPlan.plan(set, settings.quality.wifiMax, settings.dubLanguage)
                ?: return@withContext Result.failure()
            val dir = DownloadStore.dir(applicationContext, id).apply { mkdirs() }
            val total = (plan.video.contentLength ?: 0) + (plan.audio?.contentLength ?: 0)
            var done = 0L
            val videoName = "video." + ext(plan.video)
            fetch(plan.video, File(dir, videoName)) { n -> done = n; progress(done, total) }
            val base = done
            val audioName = plan.audio?.let { "audio." + ext(it) }
            plan.audio?.let { a -> fetch(a, File(dir, audioName!!)) { n -> progress(base + n, total) } }
            val caps = set.captions.filter { !it.auto }.take(4).ifEmpty { set.captions.take(1) }.mapNotNull { cap ->
                runCatching {
                    val f = File(dir, "cc_${cap.lang}.vtt")
                    get(cap.url.replace(Regex("&fmt=[^&]*"), "") + "&fmt=vtt").use { r -> f.writeBytes(r.body!!.bytes()) }
                    cap.lang to f.name
                }.getOrNull()
            }
            runCatching { get("https://i.ytimg.com/vi/$id/hqdefault.jpg").use { r -> File(dir, "thumb.jpg").writeBytes(r.body!!.bytes()) } }
            DownloadStore.writeMeta(dir, id, title, inputData.getString(K_CHANNEL).orEmpty(), plan.video.label, videoName, audioName, caps)
            c.log.log("download $id done: ${plan.video.label} ${plan.video.codecs} + ${plan.audio?.codecs}")
            Result.success()
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            c.log.log("download $id failed: ${e.message}")
            if (runAttemptCount < 3) Result.retry() else Result.failure()
        }
    }

    private suspend fun fetch(f: Format, out: File, onBytes: suspend (Long) -> Unit) {
        val url = f.url
        val length = f.contentLength
        val part = DownloadParts.part(out.parentFile!!, out.name, f.itag, length)
        DownloadParts.dropStale(out.parentFile!!, out.name, keep = part)
        if (out.exists() && (length == null || out.length() == length)) { onBytes(out.length()); return }
        var pos = if (part.exists()) part.length() else 0L
        RandomAccessFile(part, "rw").use { raf ->
            raf.seek(pos)
            while (length == null || pos < length) {
                if (isStopped) throw kotlinx.coroutines.CancellationException("stopped")
                val end = if (length == null) pos + CHUNK - 1 else minOf(pos + CHUNK, length) - 1
                val (code, bytes) = c.okHttp.newCall(
                    Request.Builder().url(url).header("Range", "bytes=$pos-$end").header("User-Agent", Clients.ANDROID_VR.userAgent).build(),
                ).execute().use { r -> r.code to (if (r.isSuccessful) r.body!!.bytes() else ByteArray(0)) }
                if (code == 416) break
                if (code !in 200..299) error("HTTP $code")
                if (code == 200 && pos > 0) error("server ignored the byte range")
                if (bytes.isEmpty()) error("empty range")
                raf.write(bytes)
                pos += bytes.size
                if (length == null && bytes.size < CHUNK) { onBytes(pos); break }
                onBytes(pos)
            }
        }
        out.delete()
        part.renameTo(out)
    }

    private fun get(url: String) = c.okHttp.newCall(Request.Builder().url(url).build()).execute()

    private var lastPct = -1
    private suspend fun progress(done: Long, total: Long) {
        val pct = if (total > 0) ((done * 100) / total).toInt().coerceIn(0, 100) else -1
        if (pct == lastPct) return
        lastPct = pct
        setProgress(workDataOf(K_PROGRESS to pct))
        runCatching { setForeground(foreground(pct)) }
    }

    private fun foreground(pct: Int): ForegroundInfo {
        val nm = applicationContext.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) nm.createNotificationChannel(NotificationChannel(CHANNEL, "Downloads", NotificationManager.IMPORTANCE_LOW))
        val n = NotificationCompat.Builder(applicationContext, CHANNEL)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title.ifBlank { "Downloading" })
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(100, pct.coerceAtLeast(0), pct < 0)
            .build()
        return if (Build.VERSION.SDK_INT >= 29) ForegroundInfo(notifId, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC) else ForegroundInfo(notifId, n)
    }

    private fun ext(f: Format) = when {
        f.mime.contains("webm") -> "webm"
        f.mime.startsWith("audio/mp4") -> "m4a"
        else -> "mp4"
    }

    companion object {
        const val TAG = "download"
        const val K_ID = "id"
        const val K_TITLE = "title"
        const val K_CHANNEL = "channel"
        const val K_PROGRESS = "progress"
        private const val CHANNEL = "downloads"
        private const val CHUNK = 8L * 1024 * 1024

        fun enqueue(ctx: Context, v: VideoItem) {
            val req = OneTimeWorkRequestBuilder<DownloadWorker>()
                .setInputData(workDataOf(K_ID to v.id, K_TITLE to v.title, K_CHANNEL to v.channel))
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .addTag(TAG)
                .addTag("v:${v.id}")
                .build()
            WorkManager.getInstance(ctx).enqueueUniqueWork("download-${v.id}", ExistingWorkPolicy.KEEP, req)
        }

        fun cancel(ctx: Context, id: String) { WorkManager.getInstance(ctx).cancelUniqueWork("download-$id") }
    }
}
