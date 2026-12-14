package app.opalin.core.stream

enum class VideoCodec { AVC, VP9, AV1, OTHER }

data class Format(
    val itag: Int,
    val url: String,
    val mime: String,
    val codecs: String,
    val width: Int = 0,
    val height: Int = 0,
    val fps: Int = 0,
    val bitrate: Int = 0,
    val hdr: Boolean = false,
    val initRange: LongRange? = null,
    val indexRange: LongRange? = null,
    val audioTrackId: String? = null,
    val audioTrackName: String? = null,
    val isDefaultAudio: Boolean = false,
    val contentLength: Long? = null,
    val sampleRate: Int? = null,
    val channels: Int? = null,
) {
    val isVideo: Boolean get() = mime.startsWith("video/")
    val codecFamily: VideoCodec
        get() = when {
            codecs.startsWith("avc1") -> VideoCodec.AVC
            codecs.startsWith("vp9") || codecs.startsWith("vp09") -> VideoCodec.VP9
            codecs.startsWith("av01") -> VideoCodec.AV1
            else -> VideoCodec.OTHER
        }
    /** "2160p60 HDR"-style label for menus. */
    val label: String get() = "${height}p" + (if (fps > 30) "$fps" else "") + (if (hdr) " HDR" else "")
}

data class Caption(val lang: String, val name: String, val url: String, val auto: Boolean)

data class AudioTrack(val id: String, val name: String, val isDefault: Boolean)

/** Thumbnail sprite sheets for seek-bar previews. */
data class Storyboard(
    val urlTemplate: String,
    val sigh: String,
    val width: Int,
    val height: Int,
    val count: Int,
    val cols: Int,
    val rows: Int,
    val intervalMs: Long,
) {
    /** Sheet URL plus the tile's column and row for a playback position. */
    fun frameAt(ms: Long): Triple<String, Int, Int> {
        val frame = (ms / intervalMs.coerceAtLeast(1)).toInt().coerceIn(0, (count - 1).coerceAtLeast(0))
        val perSheet = cols * rows
        val sheet = frame / perSheet
        val idx = frame % perSheet
        val url = urlTemplate.replace("\$M", sheet.toString()) + "&sigh=$sigh"
        return Triple(url, idx % cols, idx / cols)
    }
}

data class StreamSet(
    val video: List<Format> = emptyList(),
    val audio: List<Format> = emptyList(),
    val muxed: List<Format> = emptyList(),
    val hlsUrl: String? = null,
    val dashUrl: String? = null,
    val durationMs: Long = 0,
    val isLive: Boolean = false,
    val captions: List<Caption> = emptyList(),
    val storyboard: Storyboard? = null,
    val unplayableReason: String? = null,
    val playbackUrl: String? = null,
    val watchtimeUrl: String? = null,
    val source: String = "",
) {
    val isPlayable: Boolean
        get() = unplayableReason == null && (video.isNotEmpty() || muxed.isNotEmpty() || hlsUrl != null || dashUrl != null)

    fun audioTracks(): List<AudioTrack> = audio.mapNotNull { f ->
        f.audioTrackId?.let { AudioTrack(it, f.audioTrackName ?: it, f.isDefaultAudio) }
    }.distinctBy { it.id }

    companion object {
        fun unplayable(reason: String) = StreamSet(unplayableReason = reason)
    }
}

interface StreamSource {
    val name: String
    suspend fun load(videoId: String): StreamSet
}

/** Tries each source in order; the first playable answer wins. */
class SourceChain(private val sources: List<StreamSource>, private val log: (String) -> Unit) : StreamSource {
    override val name = "Auto"

    override suspend fun load(videoId: String): StreamSet {
        var last: StreamSet? = null
        for (s in sources) {
            val res = try {
                s.load(videoId)
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                log("${s.name} failed for $videoId: ${e.message}")
                continue
            }
            if (res.isPlayable) return res.copy(source = s.name)
            log("${s.name} could not play $videoId: ${res.unplayableReason ?: "no streams"}")
            last = res
        }
        return last ?: StreamSet.unplayable("This video can't be played right now")
    }
}
