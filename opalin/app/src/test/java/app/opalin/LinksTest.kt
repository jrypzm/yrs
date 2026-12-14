package app.opalin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LinksTest {
    @Test fun videoIdsFromSharedLinks() {
        assertEquals("dQw4w9WgXcQ", Links.videoId("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42"))
        assertEquals("dQw4w9WgXcQ", Links.videoId("https://youtu.be/dQw4w9WgXcQ?si=abc"))
        assertEquals("dQw4w9WgXcQ", Links.videoId("https://m.youtube.com/shorts/dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", Links.videoId("Check this out https://youtu.be/dQw4w9WgXcQ"))
        assertEquals("dQw4w9WgXcQ", Links.videoId("https://www.youtube.com/live/dQw4w9WgXcQ?feature=share"))
        assertNull(Links.videoId("https://www.youtube.com/@somechannel"))
        assertNull(Links.videoId("hello"))
    }

    @Test fun startTime() {
        assertEquals(42_000L, Links.startMs("https://youtu.be/dQw4w9WgXcQ?t=42"))
        assertEquals(83_000L, Links.startMs("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1m23s"))
        assertNull(Links.startMs("https://youtu.be/dQw4w9WgXcQ"))
    }
}
