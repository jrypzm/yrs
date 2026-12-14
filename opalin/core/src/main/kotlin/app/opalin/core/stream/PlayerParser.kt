package app.opalin.core.stream

import app.opalin.core.parse.Pj
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/** Turns an Innertube `player` response into a StreamSet. */
object PlayerParser {
    fun parse(root: JsonObject): StreamSet {
        val status = Pj.str(root, "playabilityStatus", "status")
        if (status != null && status != "OK" && status != "LIVE_STREAM_OFFLINE") {
            return StreamSet.unplayable(
                Pj.text(Pj.at(root, "playabilityStatus", "reason")) ?: Pj.str(root, "playabilityStatus", "reason")
                    ?: "This video is unavailable ($status)"
            )
        }
        val sd = Pj.at(root, "streamingData")
        val adaptive = Pj.list(sd, "adaptiveFormats").mapNotNull { format(it) }
        val muxed = Pj.list(sd, "formats").mapNotNull { format(it) }
        val duration = Pj.str(root, "videoDetails", "lengthSeconds")?.toLongOrNull()?.times(1000)
            ?: adaptive.firstNotNullOfOrNull { null }
            ?: 0L
        val captions = Pj.list(Pj.at(root, "captions", "playerCaptionsTracklistRenderer"), "captionTracks").mapNotNull { c ->
            val url = Pj.str(c, "baseUrl") ?: return@mapNotNull null
            Caption(
                lang = Pj.str(c, "languageCode").orEmpty(),
                name = Pj.text(Pj.at(c, "name")) ?: Pj.str(c, "languageCode").orEmpty(),
                url = url,
                auto = Pj.str(c, "kind") == "asr",
            )
        }
        return StreamSet(
            video = adaptive.filter { it.isVideo },
            audio = adaptive.filter { it.mime.startsWith("audio/") },
            muxed = muxed,
            hlsUrl = Pj.str(sd, "hlsManifestUrl"),
            dashUrl = Pj.str(sd, "dashManifestUrl"),
            durationMs = duration,
            isLive = Pj.str(root, "videoDetails", "isLive") == "true" || Pj.str(root, "videoDetails", "isLiveContent") == "true" && Pj.str(sd, "hlsManifestUrl") != null,
            captions = captions,
            storyboard = Pj.str(root, "storyboards", "playerStoryboardSpecRenderer", "spec")?.let { storyboard(it, duration) },
            playbackUrl = Pj.str(root, "playbackTracking", "videostatsPlaybackUrl", "baseUrl"),
            watchtimeUrl = Pj.str(root, "playbackTracking", "videostatsWatchtimeUrl", "baseUrl"),
        )
    }

    private fun format(f: JsonElement): Format? {
        val url = Pj.str(f, "url") ?: return null // ciphered formats need the JS solver (4K stage)
        val mimeFull = Pj.str(f, "mimeType") ?: return null
        val codecs = Regex("codecs=\"([^\"]+)\"").find(mimeFull)?.groupValues?.get(1) ?: ""
        val transfer = Pj.str(f, "colorInfo", "transferCharacteristics").orEmpty()
        return Format(
            itag = Pj.str(f, "itag")?.toIntOrNull() ?: return null,
            url = url,
            mime = mimeFull.substringBefore(';').trim(),
            codecs = codecs,
            width = Pj.str(f, "width")?.toIntOrNull() ?: 0,
            height = Pj.str(f, "height")?.toIntOrNull() ?: 0,
            fps = Pj.str(f, "fps")?.toIntOrNull() ?: 0,
            bitrate = Pj.str(f, "bitrate")?.toIntOrNull() ?: 0,
            hdr = transfer.contains("SMPTEST2084") || transfer.contains("ARIB_STD_B67") || codecs.startsWith("vp09.02"),
            initRange = range(f, "initRange"),
            indexRange = range(f, "indexRange"),
            audioTrackId = Pj.str(f, "audioTrack", "id"),
            audioTrackName = Pj.str(f, "audioTrack", "displayName"),
            isDefaultAudio = Pj.str(f, "audioTrack", "audioIsDefault") == "true",
            contentLength = Pj.str(f, "contentLength")?.toLongOrNull(),
            sampleRate = Pj.str(f, "audioSampleRate")?.toIntOrNull(),
            channels = Pj.str(f, "audioChannels")?.toIntOrNull(),
        )
    }

    private fun range(f: JsonElement, key: String): LongRange? {
        val s = Pj.str(f, key, "start")?.toLongOrNull() ?: return null
        val e = Pj.str(f, key, "end")?.toLongOrNull() ?: return null
        return s..e
    }

    /** spec: base|w#h#count#cols#rows#interval#name#sigh|... — the last level is the sharpest. */
    internal fun storyboard(spec: String, durationMs: Long): Storyboard? {
        val parts = spec.split('|')
        if (parts.size < 2) return null
        val level = parts.size - 2
        val f = parts.last().split('#')
        if (f.size < 8) return null
        val count = f[2].toIntOrNull() ?: return null
        val interval = f[5].toLongOrNull()?.takeIf { it > 0 } ?: (durationMs / count.coerceAtLeast(1))
        val template = parts[0].replace("\$L", level.toString()).replace("\$N", f[6])
        return Storyboard(
            urlTemplate = template,
            sigh = f[7].removePrefix("rs\$"),
            width = f[0].toIntOrNull() ?: 0,
            height = f[1].toIntOrNull() ?: 0,
            count = count,
            cols = f[3].toIntOrNull() ?: 1,
            rows = f[4].toIntOrNull() ?: 1,
            intervalMs = interval,
        )
    }
}
