package app.opalin.core.innertube

import app.opalin.core.FakeHttp
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InnertubeTest {
    private val visitor = MemoryVisitorStore("VISITOR123")

    private class Tokens(var token: String?, var refreshed: String?) : TokenProvider {
        var forced = 0
        override suspend fun bearer(forceRefresh: Boolean): String? {
            if (forceRefresh) { forced++; token = refreshed }
            return token
        }
    }

    @Test fun tvAuthedCallSendsBearerAndClientHeaders() = runTest {
        val http = FakeHttp()
        val it = Innertube(http, Tokens("t", "t2"), visitor)
        it.call(ClientKind.TV, "browse", buildJsonObject { put("browseId", "FEwhat_to_watch") }, authed = true)
        val r = http.requests.single()
        assertEquals("https://www.youtube.com/youtubei/v1/browse?prettyPrint=false", r.url)
        assertEquals("Bearer t", r.headers["Authorization"])
        assertEquals("7", r.headers["X-Youtube-Client-Name"])
        val body = Json.parseToJsonElement(r.body!!).jsonObject
        assertEquals("TVHTML5", body["context"]!!.jsonObject["client"]!!.jsonObject["clientName"]!!.jsonPrimitive.content)
        assertEquals("FEwhat_to_watch", body["browseId"]!!.jsonPrimitive.content)
    }

    @Test fun anonymousCallSendsVisitorId() = runTest {
        val http = FakeHttp()
        Innertube(http, null, visitor).call(ClientKind.WEB, "search", buildJsonObject { put("query", "x") }, authed = false)
        val r = http.requests.single()
        assertEquals("VISITOR123", r.headers["X-Goog-Visitor-Id"])
        assertFalse(r.headers.containsKey("Authorization"))
        assertEquals("1", r.headers["X-Youtube-Client-Name"])
    }

    @Test fun refreshesOn401ThenRetriesOnce() = runTest {
        val http = FakeHttp()
        http.queue += HttpResponse(401, "{}")
        http.queue += HttpResponse(200, """{"ok":true}""")
        val tokens = Tokens("old", "new")
        val res = Innertube(http, tokens, visitor).call(ClientKind.TV, "browse", buildJsonObject {}, authed = true)
        assertEquals(1, tokens.forced)
        assertEquals("Bearer new", http.requests[1].headers["Authorization"])
        assertTrue(res["ok"]!!.jsonPrimitive.content.toBoolean())
    }

    @Test(expected = SignedOut::class)
    fun refreshFailureSignsOut() = runTest {
        val http = FakeHttp()
        http.queue += HttpResponse(401, "{}")
        Innertube(http, Tokens("old", null), visitor).call(ClientKind.TV, "browse", buildJsonObject {}, authed = true)
    }

    @Test fun vrClientCarriesDeviceFields() = runTest {
        val http = FakeHttp()
        Innertube(http, null, visitor).call(ClientKind.ANDROID_VR, "player", buildJsonObject { put("videoId", "abc") }, authed = false)
        val r = http.requests.single()
        val client = Json.parseToJsonElement(r.body!!).jsonObject["context"]!!.jsonObject["client"]!!.jsonObject
        assertEquals("ANDROID_VR", client["clientName"]!!.jsonPrimitive.content)
        assertEquals("Quest 3", client["deviceModel"]!!.jsonPrimitive.content)
        assertEquals("28", r.headers["X-Youtube-Client-Name"])
        assertTrue(r.headers["User-Agent"]!!.contains("com.google.android.apps.youtube.vr.oculus"))
    }

    @Test(expected = InnertubeError::class)
    fun serverErrorThrows() = runTest {
        val http = FakeHttp()
        http.queue += HttpResponse(500, "oops")
        Innertube(http, null, visitor).call(ClientKind.WEB, "next", buildJsonObject {}, authed = false)
    }
}
