package app.opalin.download

import app.opalin.core.stream.Format
import app.opalin.core.stream.StreamSet
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DownloadPlanTest {
    private fun v(itag: Int, h: Int, codecs: String = "vp9", hdr: Boolean = false) =
        Format(itag, "https://v/$itag", "video/webm", codecs, width = h * 16 / 9, height = h, bitrate = h * 1000, hdr = hdr)
    private fun a(itag: Int, br: Int, mime: String = "audio/webm; codecs=\"opus\"") = Format(itag, "https://a/$itag", mime, "opus", bitrate = br)

    @Test fun picksPairUnderCap() {
        val set = StreamSet(video = listOf(v(313, 2160), v(248, 1080), v(247, 720)), audio = listOf(a(251, 160_000), a(250, 70_000)))
        val plan = DownloadPlan.plan(set, maxHeight = 1080, lang = null)!!
        assertEquals(248, plan.video.itag)
        assertEquals(251, plan.audio?.itag)
    }

    @Test fun downloadsSdrEvenWhenHdrExists() {
        val set = StreamSet(video = listOf(v(337, 2160, "vp09.02", hdr = true), v(313, 2160)), audio = listOf(a(251, 160_000)))
        assertEquals(313, DownloadPlan.plan(set, 2160, null)!!.video.itag)
    }

    @Test fun fallsBackToMuxed() {
        val set = StreamSet(muxed = listOf(Format(18, "https://m/18", "video/mp4", "avc1", height = 360)))
        val plan = DownloadPlan.plan(set, 1080, null)!!
        assertEquals(18, plan.video.itag)
        assertNull(plan.audio)
    }

    @Test fun nothingToDownload() {
        assertNull(DownloadPlan.plan(StreamSet(), 1080, null))
    }
}
