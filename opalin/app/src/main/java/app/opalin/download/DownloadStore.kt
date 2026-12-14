package app.opalin.download

import android.content.Context
import app.opalin.core.stream.Format
import app.opalin.core.stream.StreamSet
import app.opalin.core.stream.pickAudio
import app.opalin.core.stream.pickVideo
import org.json.JSONObject
import java.io.File

data class DownloadPlan(val video: Format, val audio: Format?) {
    companion object {
        /** Best SDR video at or under the cap plus the best audio; muxed if that's all there is. */
        fun plan(set: StreamSet, maxHeight: Int, lang: String?): DownloadPlan? {
            val video = pickVideo(set, maxHeight, preferHdr = false, av1 = false).firstOrNull()
            val audio = pickAudio(set, lang).firstOrNull()
            if (video != null && audio != null) return DownloadPlan(video, audio)
            val muxed = set.muxed.filter { it.height <= maxHeight }.maxByOrNull { it.height } ?: set.muxed.minByOrNull { it.height }
            return muxed?.let { DownloadPlan(it, null) }
        }
    }
}

data class Downloaded(
    val id: String,
    val title: String,
    val channel: String,
    val quality: String,
    val video: File,
    val audio: File?,
    val captions: List<Pair<String, File>>,
    val thumb: File?,
    val bytes: Long,
)

/** Finished downloads live in app storage, one folder per video, described by meta.json. */
object DownloadStore {
    fun root(ctx: Context): File = File(ctx.getExternalFilesDir(null) ?: ctx.filesDir, "downloads").apply { mkdirs() }
    fun dir(ctx: Context, id: String) = File(root(ctx), id)

    fun list(ctx: Context): List<Downloaded> =
        root(ctx).listFiles().orEmpty().filter { it.isDirectory }.sortedByDescending { it.lastModified() }.mapNotNull { read(it) }

    fun find(ctx: Context, id: String): Downloaded? = read(dir(ctx, id))

    fun delete(ctx: Context, id: String) { dir(ctx, id).deleteRecursively() }

    fun writeMeta(dir: File, id: String, title: String, channel: String, quality: String, video: String, audio: String?, captions: List<Pair<String, String>>) {
        val j = JSONObject()
            .put("id", id).put("title", title).put("channel", channel).put("quality", quality)
            .put("video", video).put("audio", audio ?: JSONObject.NULL)
        val caps = org.json.JSONArray()
        captions.forEach { (lang, file) -> caps.put(JSONObject().put("lang", lang).put("file", file)) }
        j.put("captions", caps)
        File(dir, "meta.json").writeText(j.toString())
    }

    private fun read(dir: File): Downloaded? {
        val meta = File(dir, "meta.json").takeIf { it.exists() } ?: return null
        return runCatching {
            val j = JSONObject(meta.readText())
            val caps = j.optJSONArray("captions")
            Downloaded(
                id = j.getString("id"),
                title = j.optString("title"),
                channel = j.optString("channel"),
                quality = j.optString("quality"),
                video = File(dir, j.getString("video")),
                audio = j.optString("audio").takeIf { it.isNotBlank() && it != "null" }?.let { File(dir, it) },
                captions = (0 until (caps?.length() ?: 0)).map { i -> caps!!.getJSONObject(i).let { it.getString("lang") to File(dir, it.getString("file")) } },
                thumb = File(dir, "thumb.jpg").takeIf { it.exists() },
                bytes = dir.walk().filter { it.isFile }.sumOf { it.length() },
            )
        }.getOrNull()?.takeIf { it.video.exists() }
    }
}
