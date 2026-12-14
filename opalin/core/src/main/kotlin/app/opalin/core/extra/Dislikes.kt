package app.opalin.core.extra

import app.opalin.core.net.Http
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull

data class Votes(val likes: Long, val dislikes: Long)

/** Return YouTube Dislike: community-estimated dislike counts. */
class Dislikes(private val http: Http, private val base: String = "https://returnyoutubedislikeapi.com") {
    suspend fun get(videoId: String): Votes? {
        val res = runCatching { http.get("$base/votes?videoId=$videoId", emptyMap()) }.getOrNull() ?: return null
        if (res.code != 200) return null
        val o = runCatching { Json.parseToJsonElement(res.body).jsonObject }.getOrNull() ?: return null
        return Votes(o["likes"]?.jsonPrimitive?.longOrNull ?: 0, o["dislikes"]?.jsonPrimitive?.longOrNull ?: return null)
    }
}
