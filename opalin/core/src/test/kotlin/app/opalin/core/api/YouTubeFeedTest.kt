package app.opalin.core.api

import app.opalin.core.FakeHttp
import app.opalin.core.Fixtures
import app.opalin.core.innertube.Innertube
import app.opalin.core.innertube.MemoryVisitorStore
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class YouTubeFeedTest {
    private fun yt(http: FakeHttp, signedIn: Boolean = true) =
        YouTube(Innertube(http, { if (signedIn) "TOKEN" else null }, MemoryVisitorStore()), signedIn = { signedIn })

    private fun body(http: FakeHttp) = Json.parseToJsonElement(http.requests.last().body!!).jsonObject

    @Test fun homeBrowsesWhatToWatchSignedIn() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("tv_channel.json")) }
        val page = yt(http).home()
        assertEquals("FEwhat_to_watch", body(http)["browseId"]!!.jsonPrimitive.content)
        assertEquals("Bearer TOKEN", http.requests.last().headers["Authorization"])
        assertTrue(page.items.isNotEmpty())
    }

    @Test fun continuationSendsToken() = runTest {
        val http = FakeHttp()
        yt(http).subscriptions("NEXT")
        assertEquals("NEXT", body(http)["continuation"]!!.jsonPrimitive.content)
        assertFalse(body(http).containsKey("browseId"))
    }

    @Test fun feedsUseTheirBrowseIds() = runTest {
        val http = FakeHttp()
        val y = yt(http)
        y.subscriptions(); assertEquals("FEsubscriptions", body(http)["browseId"]!!.jsonPrimitive.content)
        y.history(); assertEquals("FEhistory", body(http)["browseId"]!!.jsonPrimitive.content)
        y.watchLater(); assertEquals("VLWL", body(http)["browseId"]!!.jsonPrimitive.content)
        y.library(); assertEquals("FElibrary", body(http)["browseId"]!!.jsonPrimitive.content)
    }

    @Test fun signedOutHomeIsAnonymous() = runTest {
        val http = FakeHttp()
        yt(http, signedIn = false).home()
        assertFalse(http.requests.last().headers.containsKey("Authorization"))
    }
}
