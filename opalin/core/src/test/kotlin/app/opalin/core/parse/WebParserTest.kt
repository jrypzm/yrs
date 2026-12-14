package app.opalin.core.parse

import app.opalin.core.Fixtures
import app.opalin.core.model.LikeStatus
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WebParserTest {
    @Test fun searchParsesVideosWithChannelAndShorts() {
        val page = WebParser.search(Fixtures.json("web_search.json"))
        val v = page.items.first { it.id == "m4sSThxGQL4" }
        assertEquals("Is Motorola... Back?", v.title)
        assertEquals("Marques Brownlee", v.channel)
        assertEquals("UCBJycsmduvYEL83R_U4JriQ", v.channelId)
        assertEquals("15:17", v.durationText)
        assertEquals("8.6M views", v.viewsText)
        assertEquals("7 days ago", v.publishedText)
        assertFalse(v.isShort)
        val short = page.items.firstOrNull { it.isShort }
        assertNotNull(short)
        assertEquals(11, short!!.id.length)
        assertNotNull(page.next)
    }

    @Test fun channelHeaderAndVideos() {
        val c = WebParser.channel(Fixtures.json("web_channel.json"))
        assertEquals("Marques Brownlee", c.header.title)
        assertEquals("@mkbhd", c.header.handle)
        assertEquals("21.5M subscribers", c.header.subscribersText)
        assertTrue(c.header.avatar!!.startsWith("https://yt3."))
        val first = c.page.items.first()
        assertEquals("m4sSThxGQL4", first.id)
        assertEquals("8.6M views", first.viewsText)
        assertEquals("", first.channel) // channel tab rows carry no channel name
    }

    @Test fun playlistHeaderAndItems() {
        val p = WebParser.playlist(Fixtures.json("web_playlist.json"))
        assertEquals("What’s new from @YouTube", p.title)
        assertEquals("11 videos", p.countText)
        assertTrue(p.page.items.isNotEmpty())
    }

    @Test fun watchNextParsesOwnerChaptersRelatedAndCommentsToken() {
        val w = WebParser.next(Fixtures.json("web_next.json"))
        assertEquals("UCBJycsmduvYEL83R_U4JriQ", w.channelId)
        assertEquals("Marques Brownlee", w.channel)
        assertTrue(w.subscribersText!!.endsWith("subscribers"))
        assertTrue(w.chapters.size >= 3)
        assertEquals("The state of US smartphones", w.chapters[0].title)
        assertEquals(62_800L, w.chapters[1].startMs)
        assertTrue(w.related.isNotEmpty())
        assertNotNull(w.commentsToken)
        assertTrue(w.description.isNotBlank())
    }

    @Test fun commentsParsedFromEntities() {
        val c = WebParser.comments(Fixtures.json("web_comments.json"))
        val first = c.items.first()
        assertEquals("@willwunsche6940", first.author)
        assertTrue(first.text.startsWith("It is depressing"))
        assertEquals("1.8K", first.likes)
        assertEquals("7 days ago", first.published)
        assertEquals("87", first.replies)
    }

    @Test fun chaptersParsedFromDescriptionWhenNoMarkers() {
        val ch = WebParser.chaptersFromDescription("Intro text\n0:00 Intro\n1:23 Part two\n1:02:03 End")
        assertEquals(listOf(0L, 83_000L, 3_723_000L), ch.map { it.startMs })
        assertEquals("Part two", ch[1].title)
        assertTrue(WebParser.chaptersFromDescription("no stamps here").isEmpty())
    }

    @Test fun accountStateFoundAnywhere() {
        val json = Json.parseToJsonElement(
            """{"a":{"subscribeButtonRenderer":{"subscribed":true,"channelId":"UC1"}},"b":[{"likeStatus":"LIKE"}]}"""
        ).jsonObject
        val s = WebParser.accountState(json)
        assertTrue(s.subscribed)
        assertEquals(LikeStatus.LIKE, s.like)
    }

    @Test fun suggestionsParsed() {
        val raw = """window.google.ac.h(["mkb",[["mkbhd",0,[512]],["mkbhd iphone",0,[512,433]]],{"k":1}])"""
        assertEquals(listOf("mkbhd", "mkbhd iphone"), WebParser.suggestions(raw))
    }
}
