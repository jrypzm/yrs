package app.opalin.download

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class DownloadPartsTest {
    @get:Rule val tmp = TemporaryFolder()

    @Test fun differentFormatsNeverShareAPartFile() {
        val dir = tmp.root
        assertNotEquals(DownloadParts.part(dir, "video.mp4", 137, 1000), DownloadParts.part(dir, "video.mp4", 299, 1000))
        assertNotEquals(DownloadParts.part(dir, "video.mp4", 137, 1000), DownloadParts.part(dir, "video.mp4", 137, 2000))
        assertEquals(DownloadParts.part(dir, "video.mp4", 137, 1000), DownloadParts.part(dir, "video.mp4", 137, 1000))
    }

    @Test fun aRetryWithAnotherFormatDropsTheOldPart() {
        val dir = tmp.root
        val old = DownloadParts.part(dir, "video.mp4", 137, 1000).apply { writeBytes(ByteArray(10)) }
        val audio = DownloadParts.part(dir, "audio.m4a", 140, 500).apply { writeBytes(ByteArray(5)) }
        val now = DownloadParts.part(dir, "video.mp4", 299, 3000)
        DownloadParts.dropStale(dir, "video.mp4", keep = now)
        assertFalse(old.exists())
        assertTrue("other files' parts are left alone", audio.exists())
    }
}
