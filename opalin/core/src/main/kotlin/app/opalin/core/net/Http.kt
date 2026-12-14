package app.opalin.core.net

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

data class HttpResponse(val code: Int, val body: String)

/** The only way core talks to the network, so tests can swap it out. */
interface Http {
    suspend fun post(url: String, headers: Map<String, String>, body: String): HttpResponse
    suspend fun get(url: String, headers: Map<String, String> = emptyMap()): HttpResponse
}

class OkHttpHttp(private val client: OkHttpClient) : Http {
    override suspend fun post(url: String, headers: Map<String, String>, body: String): HttpResponse {
        val type = (headers["Content-Type"] ?: "application/json").toMediaType()
        return run(Request.Builder().url(url).post(body.toRequestBody(type)), headers)
    }

    override suspend fun get(url: String, headers: Map<String, String>): HttpResponse =
        run(Request.Builder().url(url).get(), headers)

    private suspend fun run(b: Request.Builder, headers: Map<String, String>): HttpResponse =
        withContext(Dispatchers.IO) {
            headers.forEach { (k, v) -> if (k != "Content-Type") b.header(k, v) }
            client.newCall(b.build()).execute().use { HttpResponse(it.code, it.body?.string().orEmpty()) }
        }
}
