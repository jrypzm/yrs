package app.opalin.core.extra

import app.opalin.core.FakeHttp
import app.opalin.core.model.FeedPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.URLDecoder

class ExtrasTest {
    @Test fun hashPrefixRequestAndExactMatch() = runTest {
        // sha256("dQw4w9WgXcQ") starts with "f0" … prefix is the first 4 hex chars
        val prefix = SponsorBlock.prefix("dQw4w9WgXcQ")
        assertEquals(4, prefix.length)
        val http = FakeHttp {
            HttpResponse(200, """[
              {"videoID":"other123456","segments":[{"category":"sponsor","actionType":"skip","segment":[1.0,2.0]}]},
              {"videoID":"dQw4w9WgXcQ","segments":[
                {"category":"sponsor","actionType":"skip","segment":[10.5,20.25]},
                {"category":"poi_highlight","actionType":"poi","segment":[30.0,30.0]}]}]""")
        }
        val segs = SponsorBlock(http).segments("dQw4w9WgXcQ", setOf("sponsor", "poi_highlight"))
        val url = URLDecoder.decode(http.requests.single().url, "UTF-8")
        assertTrue(url.startsWith("https://sponsor.ajay.app/api/skipSegments/$prefix?"))
        assertTrue(url.contains("\"sponsor\""))
        assertTrue(!url.contains("dQw4w9WgXcQ"))
        assertEquals(2, segs.size)
        assertEquals(Segment(10_500, 20_250, "sponsor", "skip"), segs[0])
        assertEquals("poi", segs[1].action)
    }

    @Test fun sponsorBlockNotFoundIsEmpty() = runTest {
        assertTrue(SponsorBlock(FakeHttp { HttpResponse(404, "Not Found") }).segments("abc", setOf("sponsor")).isEmpty())
    }

    @Test fun dislikesParsed() = runTest {
        val http = FakeHttp { HttpResponse(200, """{"id":"abc","likes":1200,"dislikes":34,"rating":4.8}""") }
        val v = Dislikes(http).get("abc")
        assertEquals(Votes(1200, 34), v)
        assertEquals("https://returnyoutubedislikeapi.com/votes?videoId=abc", http.requests.single().url)
        assertNull(Dislikes(FakeHttp { HttpResponse(500, "") }).get("abc"))
    }

    private fun v(id: String, title: String = "t$id", channel: String = "Chan", channelId: String? = "UC$id", short: Boolean = false) =
        VideoItem(id = id, title = title, channel = channel, channelId = channelId, isShort = short)

    @Test fun hidesShortsAndBlocked() {
        val page = FeedPage(listOf(Shelf("s", listOf(v("a"), v("b", short = true), v("c", channelId = "UCbad"), v("d", channel = "Bad Name", channelId = null)))))
        val f = FilterSettings(hideShorts = true, blockedChannels = setOf("UCbad", "bad name"), keywords = emptySet())
        assertEquals(listOf("a"), page.filtered(f).items.map { it.id })
    }

    @Test fun keywordCaseInsensitive() {
        val page = FeedPage(listOf(Shelf(null, listOf(v("a", title = "Crypto SCAM news"), v("b", title = "Cooking")))))
        assertEquals(listOf("b"), page.filtered(FilterSettings(keywords = setOf("scam"))).items.map { it.id })
    }

    @Test fun emptyShelvesDropped() {
        val page = FeedPage(listOf(Shelf("only shorts", listOf(v("a", short = true))), Shelf("ok", listOf(v("b")))))
        assertEquals(listOf("ok"), page.filtered(FilterSettings(hideShorts = true)).shelves.map { it.title })
    }

    @Test fun emptyAfterFilterRequestsMore() = runTest {
        val pages = mapOf<String?, FeedPage>(
            null to FeedPage(listOf(Shelf(null, listOf(v("a", short = true)))), next = "p2"),
            "p2" to FeedPage(listOf(Shelf(null, listOf(v("b", short = true)))), next = "p3"),
            "p3" to FeedPage(listOf(Shelf(null, listOf(v("c")))), next = "p4"),
        )
        val asked = mutableListOf<String?>()
        val page = filteredPage({ t -> asked += t; pages.getValue(t) }, FilterSettings(hideShorts = true), null)
        assertEquals(listOf("c"), page.items.map { it.id })
        assertEquals("p4", page.next)
        assertEquals(listOf(null, "p2", "p3"), asked)
    }

    @Test fun filteredPageStopsAfterThreeHops() = runTest {
        var n = 0
        val page = filteredPage({ n++; FeedPage(listOf(Shelf(null, listOf(v("s$n", short = true)))), next = "more") },
            FilterSettings(hideShorts = true), null)
        assertTrue(page.items.isEmpty())
        assertEquals(4, n) // first page + 3 extra hops
        assertEquals("more", page.next)
    }
}
