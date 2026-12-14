package app.opalin.player

import android.content.Context
import android.media.MediaCodecInfo.CodecProfileLevel
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecUtil
import app.opalin.core.stream.Network

/** What this phone's screen and decoders can do. */
data class DeviceCaps(val hdrDisplay: Boolean, val hwAv1: Boolean, val av1Hdr: Boolean, val vp9Hdr: Boolean) {
    companion object {
        /** Asks the screen and the platform decoder list once; cheap enough to call on first playback. */
        @UnstableApi
        fun detect(ctx: Context): DeviceCaps {
            val hdrDisplay = ctx.resources.configuration.isScreenHdr
            val av1 = hardware(MimeTypes.VIDEO_AV1)
            val vp9 = hardware(MimeTypes.VIDEO_VP9)
            return DeviceCaps(
                hdrDisplay = hdrDisplay,
                hwAv1 = av1.isNotEmpty(),
                av1Hdr = av1.any { it.supports(CodecProfileLevel.AV1ProfileMain10HDR10) },
                vp9Hdr = vp9.any { it.supports(CodecProfileLevel.VP9Profile2HDR) },
            )
        }

        @UnstableApi
        private fun hardware(mime: String) =
            runCatching { MediaCodecUtil.getDecoderInfos(mime, false, false).filter { it.hardwareAccelerated } }.getOrDefault(emptyList())

        @UnstableApi
        private fun androidx.media3.exoplayer.mediacodec.MediaCodecInfo.supports(profile: Int) =
            capabilities?.profileLevels?.any { it.profile == profile } == true
    }
}

/** Which streams to ask for. */
data class Codecs(val preferHdr: Boolean, val av1: Boolean) {
    companion object {
        /**
         * HDR only when the screen shows it and a decoder takes it; AV1 only with a hardware decoder
         * (software AV1 at 4K drops frames and drains the battery). When HDR is wanted but the AV1
         * decoder has no HDR profile, AV1 is skipped so the VP9.2 HDR streams are chosen.
         */
        fun decide(hdrSetting: Boolean, av1Setting: Boolean, caps: DeviceCaps): Codecs {
            val av1 = av1Setting && caps.hwAv1
            val hdr = hdrSetting && caps.hdrDisplay && ((av1 && caps.av1Hdr) || caps.vp9Hdr)
            return Codecs(preferHdr = hdr, av1 = av1 && (!hdr || caps.av1Hdr))
        }
    }
}

/** The last measured connection speed per network, so a new video starts at a sensible quality. */
class BandwidthMemory(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("bandwidth", Context.MODE_PRIVATE)
    fun get(net: Network): Long? = prefs.getLong(net.name, 0L).takeIf { it > 0 }
    fun save(net: Network, bps: Long) { if (bps > 0) prefs.edit().putLong(net.name, bps).apply() }
}
