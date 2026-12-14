package app.opalin.core

import app.opalin.core.net.Http
import app.opalin.core.net.HttpResponse

/** Records requests and answers from a queue of canned responses (or a router). */
class FakeHttp(private val router: (Req) -> HttpResponse = { HttpResponse(200, "{}") }) : Http {
    data class Req(val method: String, val url: String, val headers: Map<String, String>, val body: String?)

    val requests = mutableListOf<Req>()
    val queue = ArrayDeque<HttpResponse>()

    private fun answer(r: Req): HttpResponse {
        requests += r
        return queue.removeFirstOrNull() ?: router(r)
    }

    override suspend fun post(url: String, headers: Map<String, String>, body: String) =
        answer(Req("POST", url, headers, body))

    override suspend fun get(url: String, headers: Map<String, String>) =
        answer(Req("GET", url, headers, null))
}
