package app.opalin.ui

import app.opalin.core.model.VideoItem
import app.opalin.ui.components.Thumbs
import org.junit.Assert.assertEquals
import org.junit.Test

class ThumbsTest {
    private val v = VideoItem("dQw4w9WgXcQ", "t", thumb = "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg?sqp=abc")

    @Test fun wideCardsAskFor720pFirstAndStepDown() {
        assertEquals(
            listOf(
                "https://i.ytimg.com/vi_webp/dQw4w9WgXcQ/maxresdefault.webp",
                "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg",
                "https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg",
                "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
                "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg?sqp=abc",
            ),
            Thumbs.candidates(v, Thumbs.Size.WIDE),
        )
    }

    @Test fun smallTilesDontDownload720p() {
        assertEquals(
            listOf("https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg", "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg?sqp=abc"),
            Thumbs.candidates(v, Thumbs.Size.SMALL),
        )
    }

    @Test fun shortsPreferTheVerticalFrame() {
        val s = v.copy(isShort = true, thumb = "https://i.ytimg.com/vi/dQw4w9WgXcQ/oar2.jpg")
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/oar2.jpg", Thumbs.candidates(s, Thumbs.Size.WIDE).first())
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", Thumbs.candidates(s, Thumbs.Size.WIDE).last())
    }

    @Test fun nonVideoThumbsAreLeftAlone() {
        val p = VideoItem("PLabc", "playlist", thumb = "https://example.com/p.jpg")
        assertEquals(listOf("https://example.com/p.jpg"), Thumbs.candidates(p, Thumbs.Size.WIDE))
    }
}
