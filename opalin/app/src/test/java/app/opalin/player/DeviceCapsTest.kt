package app.opalin.player

import app.opalin.core.stream.Network
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class DeviceCapsTest {
    private val all = DeviceCaps(hdrDisplay = true, hwAv1 = true, av1Hdr = true, vp9Hdr = true)

    @Test fun settingsOffWins() {
        assertEquals(Codecs(preferHdr = false, av1 = false), Codecs.decide(hdrSetting = false, av1Setting = false, caps = all))
    }

    @Test fun noHdrScreenMeansNoHdrStreams() {
        assertEquals(Codecs(preferHdr = false, av1 = true), Codecs.decide(true, true, all.copy(hdrDisplay = false)))
    }

    @Test fun av1OnlyWithAHardwareDecoder() {
        // Software AV1 at 4K drains the battery and drops frames.
        assertEquals(Codecs(preferHdr = true, av1 = false), Codecs.decide(true, true, all.copy(hwAv1 = false, av1Hdr = false)))
    }

    @Test fun hdrWithoutAv1HdrFallsBackToVp9Hdr() {
        assertEquals(Codecs(preferHdr = true, av1 = false), Codecs.decide(true, true, all.copy(av1Hdr = false)))
    }

    @Test fun noHdrDecoderMeansNoHdrStreams() {
        assertEquals(Codecs(preferHdr = false, av1 = true), Codecs.decide(true, true, all.copy(av1Hdr = false, vp9Hdr = false)))
    }

    @Test fun rememberedSpeedIsPerNetwork() {
        val m = BandwidthMemory(RuntimeEnvironment.getApplication())
        assertNull(m.get(Network.WIFI))
        m.save(Network.WIFI, 48_000_000)
        assertEquals(48_000_000L, m.get(Network.WIFI))
        assertNull(m.get(Network.CELLULAR))
    }
}
