package app.opalin.core.extra

import app.opalin.core.net.Http
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.URLEncoder
import java.security.MessageDigest

data class Segment(val startMs: Long, val endMs: Long, val category: String, val action: String)

/**
 * SponsorBlock lookups by hash prefix: only the first 4 hex chars of sha256(videoId) leave the
 * phone, so the server can't tell which video is being watched.
 */
class SponsorBlock(private val http: Http, private val base: String = "https://sponsor.ajay.app") {
    suspend fun segments(videoId: String, categories: Set<String>): List<Segment> {
        if (categories.isEmpty()) return emptyList()
        val cats = categories.joinToString(",", "[", "]") { "\"$it\"" }
        val url = "$base/api/skipSegments/${prefix(videoId)}?categories=${URLEncoder.encode(cats, "UTF-8")}"
        val res = runCatching { http.get(url, emptyMap()) }.getOrNull() ?: return emptyList()
        if (res.code != 200) return emptyList()
        val list = runCatching { Json.parseToJsonElement(res.body).jsonArray }.getOrNull() ?: return emptyList()
        val entry = list.firstOrNull { it.jsonObject["videoID"]?.jsonPrimitive?.contentOrNull == videoId } ?: return emptyList()
        return entry.jsonObject["segments"]?.jsonArray.orEmpty().mapNotNull { s ->
            val o = s.jsonObject
            val seg = o["segment"]?.jsonArray ?: return@mapNotNull null
            Segment(
                startMs = ((seg[0].jsonPrimitive.doubleOrNull ?: return@mapNotNull null) * 1000).toLong(),
                endMs = ((seg[1].jsonPrimitive.doubleOrNull ?: return@mapNotNull null) * 1000).toLong(),
                category = o["category"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                action = o["actionType"]?.jsonPrimitive?.contentOrNull ?: "skip",
            )
        }.sortedBy { it.startMs }
    }

    companion object {
        val CATEGORIES = listOf("sponsor", "selfpromo", "interaction", "intro", "outro", "preview", "music_offtopic", "filler", "poi_highlight")

        fun prefix(videoId: String): String =
            MessageDigest.getInstance("SHA-256").digest(videoId.toByteArray()).joinToString("") { "%02x".format(it) }.take(4)
    }
}
