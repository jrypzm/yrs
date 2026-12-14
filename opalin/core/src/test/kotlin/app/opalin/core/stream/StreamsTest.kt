package app.opalin.core.stream

import kotlinx.serialization.json.jsonPrimitive
import app.opalin.core.innertube.Clients
import app.opalin.core.FakeHttp
import app.opalin.core.Fixtures
import app.opalin.core.innertube.Innertube
import app.opalin.core.innertube.MemoryVisitorStore
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StreamsTest {
    private val set = PlayerParser.parse(Fixtures.json("player_vr.json"))

    @Test fun parsesAdaptiveWithHdr() {
        val hdr = set.video.single { it.itag == 337 }
        assertTrue(hdr.hdr)
        assertEquals(2160, hdr.height)
        assertEquals("vp09.02.51.10.01.09.16.09.00", hdr.codecs)
        assertEquals(0L..219L, hdr.initRange)
        assertEquals(220L..1400L, hdr.indexRange)
        assertFalse(set.video.single { it.itag == 315 }.hdr)
        assertEquals(314_000L, set.durationMs)
        assertEquals(1, set.muxed.size)
    }

    @Test fun audioTracksAndCaptions() {
        assertEquals(3, set.audio.size)
        val es = set.audio.single { it.audioTrackId == "es.3" }
        assertEquals("Spanish", es.audioTrackName)
        assertFalse(es.isDefaultAudio)
        assertEquals(2, set.captions.size)
        assertTrue(set.captions.any { it.auto })
        assertEquals(listOf("en.4", "es.3"), set.audioTracks().map { it.id })
    }

    @Test fun pickVideoRespectsCap() {
        val v = pickVideo(set, maxHeight = 1080, preferHdr = true, av1 = true)
        assertTrue(v.isNotEmpty())
        assertTrue(v.all { it.height <= 1080 })
    }

    @Test fun prefersHdrWhenAvailable() {
        val v = pickVideo(set, maxHeight = 2160, preferHdr = true, av1 = false)
        assertTrue(v.filter { it.height == 2160 }.all { it.hdr })
        assertTrue(v.none { it.codecs.startsWith("av01") })
        val sdr = pickVideo(set, maxHeight = 2160, preferHdr = false, av1 = false)
        assertTrue(sdr.none { it.hdr })
    }

    @Test fun pickVideoUsesOneCodecFamilyForSmoothSwitching() {
        val v = pickVideo(set, maxHeight = 2160, preferHdr = false, av1 = false)
        assertEquals(1, v.map { it.codecFamily }.distinct().size)
        assertEquals(VideoCodec.VP9, v.first().codecFamily) // VP9 has the most rungs here
    }

    @Test fun capForNetwork() {
        val rule = QualityRule(wifiMax = 2160, cellMax = 1080)
        assertEquals(2160, rule.capForNetwork(Network.WIFI))
        assertEquals(1080, rule.capForNetwork(Network.CELLULAR))
    }

    @Test fun pickAudioPrefersLanguageThenDefault() {
        assertEquals("es.3", pickAudio(set, preferredLang = "es").first().audioTrackId)
        assertEquals("en.4", pickAudio(set, preferredLang = "fr").first().audioTrackId)
    }

    @Test fun fallsBackWhenNoAdaptive() {
        val json = Json.parseToJsonElement(
            """{"playabilityStatus":{"status":"OK"},"videoDetails":{"lengthSeconds":"10"},"streamingData":{"formats":[{"itag":18,"url":"u","mimeType":"video/mp4; codecs=\"avc1.42001E, mp4a.40.2\"","width":640,"height":360}]}}"""
        ).jsonObject
        val s = PlayerParser.parse(json)
        assertTrue(s.video.isEmpty())
        assertEquals("u", s.muxed.single().url)
        assertNull(s.unplayableReason)
    }

    @Test fun liveUsesHls() {
        val json = Json.parseToJsonElement(
            """{"playabilityStatus":{"status":"OK"},"videoDetails":{"isLive":true},"streamingData":{"hlsManifestUrl":"https://manifest/hls.m3u8"}}"""
        ).jsonObject
        val s = PlayerParser.parse(json)
        assertEquals("https://manifest/hls.m3u8", s.hlsUrl)
        assertTrue(s.isLive)
    }

    @Test fun unplayableCarriesReason() {
        val json = Json.parseToJsonElement(
            """{"playabilityStatus":{"status":"LOGIN_REQUIRED","reason":"Sign in to confirm your age"}}"""
        ).jsonObject
        assertEquals("Sign in to confirm your age", PlayerParser.parse(json).unplayableReason)
    }

    @Test fun manifestHasRangesAndAdaptationSets() {
        val v = pickVideo(set, 2160, preferHdr = true, av1 = false)
        val mpd = buildDashManifest(set, v, pickAudio(set, "en").take(1))
        assertTrue(mpd.startsWith("<?xml"))
        assertTrue(mpd.contains("mediaPresentationDuration=\"PT314.000S\""))
        assertTrue(mpd.contains("<SegmentBase indexRange=\"220-1400\""))
        assertTrue(mpd.contains("<Initialization range=\"0-219\"/>"))
        assertTrue(mpd.contains("codecs=\"vp09.02.51.10.01.09.16.09.00\""))
        assertTrue(mpd.contains("contentType=\"audio\""))
        assertTrue(mpd.contains("itag=251&amp;lang=en"))  // URLs are XML-escaped
        assertEquals(2, Regex("<AdaptationSet").findAll(mpd).count())
    }

    @Test fun storyboardFrameMath() {
        val sb = set.storyboard
        assertNotNull(sb)
        assertEquals(160, sb!!.width)
        assertEquals(1000L, sb.intervalMs)
        val (url, col, row) = sb.frameAt(27_500) // frame 27 → sheet 1 (25 per sheet), index 2
        assertEquals("https://i.ytimg.com/sb/LXb3EKWsInQ/storyboard3_L2/M1.jpg?sqp=abc&sigh=CCC", url)
        assertEquals(2, col)
        assertEquals(0, row)
    }

    @Test fun vrSourceRequestsPlayerWithVrClient() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("player_vr.json")) }
        val src = VrSource(Innertube(http, null, MemoryVisitorStore()))
        val s = src.load("LXb3EKWsInQ")
        assertEquals("28", http.requests.single().headers["X-Youtube-Client-Name"])
        assertTrue(http.requests.single().body!!.contains("\"videoId\":\"LXb3EKWsInQ\""))
        assertTrue(s.video.isNotEmpty())
    }

    @Test fun chainFallsThroughUnplayable() = runTest {
        val bad = object : StreamSource {
            override val name = "bad"
            override suspend fun load(videoId: String) = StreamSet.unplayable("nope")
        }
        val boom = object : StreamSource {
            override val name = "boom"
            override suspend fun load(videoId: String): StreamSet = error("network")
        }
        val good = object : StreamSource {
            override val name = "good"
            override suspend fun load(videoId: String) = set
        }
        val log = mutableListOf<String>()
        val chain = SourceChain(listOf(bad, boom, good)) { log += it }
        val got = chain.load("x")
        assertEquals(set.video, got.video)
        assertEquals("good", got.source)
        assertEquals(2, log.size)
        assertEquals("nope", SourceChain(listOf(bad)) {}.load("x").unplayableReason)
    }

    @Test fun visionOsSourceSpeaksAsVisionPro() = runTest {
        val http = FakeHttp { HttpResponse(200, Fixtures.text("player_vr.json")) }
        val s = VisionOsSource(Innertube(http, null, MemoryVisitorStore())).load("LXb3EKWsInQ")
        val r = http.requests.single()
        assertTrue(r.url.startsWith("https://www.youtube.com/youtubei/v1/player"))
        assertEquals("101", r.headers["X-Youtube-Client-Name"])
        assertEquals("1.04", r.headers["X-Youtube-Client-Version"])
        assertEquals("2", r.headers["X-Goog-Api-Format-Version"])
        assertEquals("com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)", r.headers["User-Agent"])
        val body = kotlinx.serialization.json.Json.parseToJsonElement(r.body!!).jsonObject
        val client = body["context"]!!.jsonObject["client"]!!.jsonObject
        assertEquals("VISIONOS", client["clientName"]!!.jsonPrimitive.content)
        assertEquals("RealityDevice17,1", client["deviceModel"]!!.jsonPrimitive.content)
        assertEquals("visionOS", client["osName"]!!.jsonPrimitive.content)
        assertEquals("MOBILE", client["platform"]!!.jsonPrimitive.content)
        assertEquals(16, body["cpn"]!!.jsonPrimitive.content.length)
        assertEquals("visionOS", s.source)
        assertTrue(s.video.isNotEmpty())
    }

    @Test fun mediaRequestsUseTheUserAgentOfTheClientThatMadeTheUrl() {
        assertEquals(Clients.VISIONOS.userAgent("US"), Clients.mediaUserAgent("https://rr1.googlevideo.com/videoplayback?expire=1&c=VISIONOS&itag=399"))
        assertEquals(Clients.ANDROID_VR.userAgent, Clients.mediaUserAgent("https://rr1.googlevideo.com/videoplayback?c=ANDROID_VR&itag=18"))
        assertEquals(Clients.VISIONOS.userAgent("US"), Clients.mediaUserAgent("https://example.com/file.mp4"))
    }
}
