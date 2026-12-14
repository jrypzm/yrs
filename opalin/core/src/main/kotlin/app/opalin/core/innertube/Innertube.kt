package app.opalin.core.innertube

import app.opalin.core.net.Http
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put

/** Supplies the OAuth access token; forceRefresh after a 401. Null means signed out. */
fun interface TokenProvider {
    suspend fun bearer(forceRefresh: Boolean): String?
}

interface VisitorStore {
    var visitorData: String?
}

class MemoryVisitorStore(override var visitorData: String? = null) : VisitorStore

class SignedOut : Exception("Signed out: the YouTube session expired")
class InnertubeError(val code: Int, message: String) : Exception(message)

class Innertube(
    internal val http: Http,
    private val auth: TokenProvider?,
    private val visitor: VisitorStore,
    var hl: String = "en",
    var gl: String = "US",
) {
    private val json = Json { ignoreUnknownKeys = true }

    suspend fun call(kind: ClientKind, endpoint: String, body: JsonObject, authed: Boolean): JsonObject {
        val spec = Clients.of(kind)
        val payload = JsonObject(body + ("context" to context(spec)))
        var token = if (authed) auth?.bearer(false) else null
        var res = http.post(url(endpoint), headers(spec, token), payload.toString())
        if (res.code == 401 && authed && auth != null) {
            token = auth.bearer(true) ?: throw SignedOut()
            res = http.post(url(endpoint), headers(spec, token), payload.toString())
            if (res.code == 401) throw SignedOut()
        }
        if (res.code !in 200..299) throw InnertubeError(res.code, "Innertube $endpoint failed: HTTP ${res.code}")
        val obj = json.parseToJsonElement(res.body).jsonObject
        (obj["responseContext"] as? JsonObject)?.get("visitorData")?.let { v ->
            if (v is JsonPrimitive && visitor.visitorData == null) visitor.visitorData = v.content
        }
        return obj
    }

    private fun url(endpoint: String) = "$BASE$endpoint?prettyPrint=false"

    private fun headers(spec: ClientSpec, token: String?): Map<String, String> = buildMap {
        put("Content-Type", "application/json")
        put("User-Agent", spec.userAgent(gl))
        putAll(spec.headers)
        put("X-Youtube-Client-Name", spec.id.toString())
        put("X-Youtube-Client-Version", spec.version)
        put("Origin", "https://www.youtube.com")
        if (token != null) put("Authorization", "Bearer $token")
        else visitor.visitorData?.let { put("X-Goog-Visitor-Id", it) }
    }

    private fun context(spec: ClientSpec) = buildJsonObject {
        put("client", buildJsonObject {
            put("clientName", spec.name)
            put("clientVersion", spec.version)
            put("hl", hl)
            put("gl", gl)
            visitor.visitorData?.let { put("visitorData", it) }
            spec.extra.forEach { (k, v) ->
                when (v) {
                    is Number -> put(k, v)
                    else -> put(k, v.toString())
                }
            }
        })
    }

    companion object {
        const val BASE = "https://www.youtube.com/youtubei/v1/"
    }
}
