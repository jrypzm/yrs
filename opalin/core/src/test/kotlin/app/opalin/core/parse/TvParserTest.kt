package app.opalin.core.parse

import app.opalin.core.Fixtures
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TvParserTest {
    @Test fun channelShelvesParsedFromTiles() {
        val page = TvParser.feed(Fixtures.json("tv_channel.json"))
        assertTrue(page.shelves.isNotEmpty())
        val first = page.shelves.first()
        assertEquals("What’s new from @YouTube", first.title)
        val v = first.items.first()
        assertEquals("YSLgx38227U", v.id)
        assertEquals("Every creator in YouTube's GTAVI Livestream!", v.title)
        assertEquals("1:13", v.durationText)
        assertTrue(v.thumb.startsWith("https://i.ytimg.com/vi/YSLgx38227U/"))
    }

    @Test fun lockupsParsedAndShortsDetected() {
        val items = TvParser.feed(Fixtures.json("tv_search.json")).shelves.flatMap { it.items }
        val v = items.first { it.id == "22okMrbYbFI" }
        assertEquals("Elon Musk OBSESSED With YouTuber Who Called Him Out", v.title)
        assertEquals("The Damage Report", v.channel)
        assertEquals("405K views", v.viewsText)
        assertEquals("1 day ago", v.publishedText)
        assertEquals("6:52", v.durationText)
        assertFalse(v.isShort)
        assertTrue(items.any { it.isShort })
        // channels and shows are not videos
        assertTrue(items.none { it.id.startsWith("UC") })
    }

    @Test fun continuationExtracted() {
        val json = Json.parseToJsonElement(
            """{"contents":{"sectionListRenderer":{"contents":[],"continuations":[{"nextContinuationData":{"continuation":"NEXT123"}}]}}}"""
        ).jsonObject
        assertEquals("NEXT123", TvParser.feed(json).next)
        val cmd = Json.parseToJsonElement(
            """{"items":[{"continuationItemRenderer":{"continuationEndpoint":{"continuationCommand":{"token":"TOK"}}}}]}"""
        ).jsonObject
        assertEquals("TOK", TvParser.feed(cmd).next)
    }

    @Test fun unknownRenderersAreSkipped() {
        val base = Fixtures.text("tv_channel.json")
        val withJunk = base.replaceFirst("{\"tileRenderer\"", "{\"fooRenderer\":{\"x\":1}},{\"tileRenderer\"")
        val a = TvParser.feed(Json.parseToJsonElement(base).jsonObject).shelves.sumOf { it.items.size }
        val b = TvParser.feed(Json.parseToJsonElement(withJunk).jsonObject).shelves.sumOf { it.items.size }
        assertEquals(a, b)
    }

    @Test fun emptyResponseGivesEmptyPage() {
        val page = TvParser.feed(Json.parseToJsonElement("{}").jsonObject)
        assertTrue(page.shelves.isEmpty())
        assertNull(page.next)
    }

    @Test fun watchedProgressRead() {
        val json = Json.parseToJsonElement(
            """{"items":[{"tileRenderer":{"contentId":"abc","contentType":"TILE_CONTENT_TYPE_VIDEO",
            "header":{"tileHeaderRenderer":{"thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/vi/abc/hq.jpg"}]},
            "thumbnailOverlays":[{"thumbnailOverlayResumePlaybackRenderer":{"percentDurationWatched":40}}]}},
            "metadata":{"tileMetadataRenderer":{"title":{"simpleText":"T"}}}}}]}"""
        ).jsonObject
        val v = TvParser.feed(json).shelves.single().items.single()
        assertNotNull(v.progress)
        assertEquals(0.4f, v.progress!!, 0.001f)
    }
}
