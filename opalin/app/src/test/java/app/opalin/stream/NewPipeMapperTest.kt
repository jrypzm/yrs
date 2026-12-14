package app.opalin.stream

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NewPipeMapperTest {
    @Test fun videoPartsBecomeFormatWithRangesAndHdr() {
        val f = NewPipeMapper.format(
            itag = 337, url = "https://u", mime = "video/webm", codec = "vp09.02.51.10.01.09.16.09.00",
            width = 3840, height = 2160, fps = 60, bitrate = 30_000_000,
            initStart = 0, initEnd = 219, indexStart = 220, indexEnd = 1400,
            audioTrackId = null, audioTrackName = null, audioDefault = false,
        )!!
        assertTrue(f.hdr)
        assertEquals(0L..219L, f.initRange)
        assertEquals(220L..1400L, f.indexRange)
        assertEquals("2160p60 HDR", f.label)
    }

    @Test fun missingRangesStayNull() {
        val f = NewPipeMapper.format(140, "https://a", "audio/mp4", "mp4a.40.2", 0, 0, 0, 128_000, 0, 0, 0, 0, "en.4", "English", true)!!
        assertNull(f.initRange)
        assertFalse(f.hdr)
        assertEquals("en.4", f.audioTrackId)
    }

    @Test fun blankUrlRejected() {
        assertNull(NewPipeMapper.format(18, "", "video/mp4", "avc1", 640, 360, 30, 1, 0, 0, 0, 0, null, null, false))
    }
}
