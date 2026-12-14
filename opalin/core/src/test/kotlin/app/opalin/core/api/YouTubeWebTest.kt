package app.opalin.core.api

import app.opalin.core.FakeHttp
import app.opalin.core.Fixtures
import app.opalin.core.innertube.Innertube
import app.opalin.core.innertube.MemoryVisitorStore
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class YouTubeWebTest {
    private fun yt(http: FakeHttp) = YouTube(Innertube(http, { "TOKEN" }, MemoryVisitorStore()), signedIn = { true })
    private fun body(http: FakeHttp, i: Int = -1): JsonObject =
        Json.parseToJsonElement(http.requests[if (i < 0) http.requests.size + i else i].body!!).jsonObject

    @Test fun searchUsesWebAnonymouslyWithFilter() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("web_search.json")) }
        val page = yt(http).search("mkbhd", SearchFilter.VIDEOS)
        val r = http.requests.last()
        assertTrue(r.url.contains("/search"))
        assertEquals("1", r.headers["X-Youtube-Client-Name"])
        assertTrue(!r.headers.containsKey("Authorization"))
        assertEquals("mkbhd", body(http)["query"]!!.jsonPrimitive.content)
        assertEquals(SearchFilter.VIDEOS.params, body(http)["params"]!!.jsonPrimitive.content)
        assertTrue(page.items.isNotEmpty())
    }

    @Test fun channelVideosTabParams() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("web_channel.json")) }
        val c = yt(http).channel("UCBJycsmduvYEL83R_U4JriQ", ChannelTab.VIDEOS)
        assertEquals("UCBJycsmduvYEL83R_U4JriQ", body(http)["browseId"]!!.jsonPrimitive.content)
        assertEquals(ChannelTab.VIDEOS.params, body(http)["params"]!!.jsonPrimitive.content)
        assertEquals("Marques Brownlee", c.header.title)
    }

    @Test fun playlistBrowsesWithVlPrefix() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("web_playlist.json")) }
        yt(http).playlist("PLabc")
        assertEquals("VLPLabc", body(http)["browseId"]!!.jsonPrimitive.content)
    }

    @Test fun actionsPostCorrectBodies() = runTest {
        val http = FakeHttp()
        val y = yt(http)
        assertTrue(y.like("vid1"))
        assertTrue(http.requests.last().url.contains("/like/like"))
        assertEquals("vid1", body(http)["target"]!!.jsonObject["videoId"]!!.jsonPrimitive.content)
        assertEquals("Bearer TOKEN", http.requests.last().headers["Authorization"])
        y.dislike("vid1"); assertTrue(http.requests.last().url.contains("/like/dislike"))
        y.removeLike("vid1"); assertTrue(http.requests.last().url.contains("/like/removelike"))
        y.subscribe("UC1")
        assertTrue(http.requests.last().url.contains("/subscription/subscribe"))
        assertEquals("UC1", body(http)["channelIds"]!!.jsonArray[0].jsonPrimitive.content)
        y.unsubscribe("UC1"); assertTrue(http.requests.last().url.contains("/subscription/unsubscribe"))
        y.addToWatchLater("vid2")
        assertTrue(http.requests.last().url.contains("/browse/edit_playlist"))
        assertEquals("WL", body(http)["playlistId"]!!.jsonPrimitive.content)
        val action = body(http)["actions"]!!.jsonArray[0].jsonObject
        assertEquals("ACTION_ADD_VIDEO", action["action"]!!.jsonPrimitive.content)
        assertEquals("vid2", action["addedVideoId"]!!.jsonPrimitive.content)
        y.removeFromWatchLater("vid2")
        assertEquals("ACTION_REMOVE_VIDEO_BY_VIDEO_ID", body(http)["actions"]!!.jsonArray[0].jsonObject["action"]!!.jsonPrimitive.content)
    }

    @Test fun actionFailureReturnsFalse() = runTest {
        val http = FakeHttp { HttpResponse(403, "{}") }
        assertEquals(false, yt(http).like("v"))
    }

    @Test fun watchUsesWebNextAndTvAccountState() = runTest {
        val http = FakeHttp { r ->
            if (r.headers["X-Youtube-Client-Name"] == "7") HttpResponse(200, """{"x":{"subscribed":true,"likeStatus":"DISLIKE"}}""")
            else HttpResponse(200, Fixtures.text("web_next.json"))
        }
        val y = yt(http)
        val w = y.next("m4sSThxGQL4")
        assertEquals("m4sSThxGQL4", body(http)["videoId"]!!.jsonPrimitive.content)
        assertEquals("Marques Brownlee", w.channel)
        val s = y.accountState("m4sSThxGQL4")
        assertTrue(s.subscribed)
        assertEquals(app.opalin.core.model.LikeStatus.DISLIKE, s.like)
    }

    @Test fun suggestionsGetRequest() = runTest {
        val http = FakeHttp { HttpResponse(200, """window.google.ac.h(["a b",[["a b c",0,[512]]],{}])""") }
        assertEquals(listOf("a b c"), yt(http).suggestions("a b"))
        assertTrue(http.requests.last().url.contains("q=a+b"))
    }
}
