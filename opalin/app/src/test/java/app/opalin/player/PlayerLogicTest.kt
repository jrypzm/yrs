package app.opalin.player

import app.opalin.core.extra.Segment
import app.opalin.core.model.Chapter
import app.opalin.core.model.VideoItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64

class PlayerLogicTest {
    @Test fun dataUriIsDashMime() {
        val uri = MediaItems.dashDataUri("<MPD/>")
        assertTrue(uri.startsWith("data:application/dash+xml;base64,"))
        assertEquals("<MPD/>", String(Base64.getDecoder().decode(uri.substringAfter(","))))
    }

    @Test fun doubleTapSideToSeekDelta() {
        assertEquals(-10_000L, Gestures.doubleTapSeek(x = 50f, width = 1000f))
        assertEquals(0L, Gestures.doubleTapSeek(x = 500f, width = 1000f))
        assertEquals(10_000L, Gestures.doubleTapSeek(x = 900f, width = 1000f))
    }

    @Test fun verticalSwipeChangesLevel() {
        assertEquals(0.75f, Gestures.adjust(level = 0.5f, dragY = -250f, height = 1000f), 0.001f)
        assertEquals(0f, Gestures.adjust(level = 0.1f, dragY = 900f, height = 1000f), 0.001f)
        assertEquals(1f, Gestures.adjust(level = 0.9f, dragY = -900f, height = 1000f), 0.001f)
    }

    @Test fun chapterAt() {
        val ch = listOf(Chapter(0, "Intro"), Chapter(60_000, "Main"), Chapter(120_000, "End"))
        assertEquals("Intro", SeekMath.chapterAt(ch, 59_999)?.title)
        assertEquals("Main", SeekMath.chapterAt(ch, 60_000)?.title)
        assertEquals("End", SeekMath.chapterAt(ch, 999_999)?.title)
        assertNull(SeekMath.chapterAt(emptyList(), 5))
    }

    @Test fun sponsorSegmentToSkip() {
        val segs = listOf(Segment(10_000, 20_000, "sponsor", "skip"), Segment(30_000, 30_000, "poi_highlight", "poi"))
        assertEquals(segs[0], SeekMath.segmentAt(segs, 12_000, skipped = emptySet()))
        assertNull(SeekMath.segmentAt(segs, 12_000, skipped = setOf(segs[0])))
        assertNull(SeekMath.segmentAt(segs, 25_000, skipped = emptySet()))
        assertNull(SeekMath.segmentAt(segs, 30_000, skipped = emptySet())) // highlights are never auto-skipped
    }

    @Test fun nextVideoPrefersQueueThenRelated() {
        val q = listOf(VideoItem("q1", "Q"))
        val rel = listOf(VideoItem("r1", "R"), VideoItem("r2", "R2"))
        assertEquals("q1", Autoplay.next(q, rel, autoplay = false, current = "x")?.id)
        assertEquals("r1", Autoplay.next(emptyList(), rel, autoplay = true, current = "x")?.id)
        assertEquals("r2", Autoplay.next(emptyList(), rel, autoplay = true, current = "r1")?.id)
        assertNull(Autoplay.next(emptyList(), rel, autoplay = false, current = "x"))
        assertNull(Autoplay.next(emptyList(), listOf(VideoItem("s", "S", isShort = true)), autoplay = true, current = "x"))
    }

    @Test fun timeFormat() {
        assertEquals("0:05", SeekMath.format(5_400))
        assertEquals("12:03", SeekMath.format(723_000))
        assertEquals("1:02:03", SeekMath.format(3_723_000))
    }
}
