package app.opalin.stream

import app.opalin.core.stream.Format
import app.opalin.core.stream.StreamSet
import app.opalin.core.stream.StreamSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod
import org.schabi.newpipe.extractor.stream.StreamInfo
import org.schabi.newpipe.extractor.stream.StreamType

/** Pure mapping, kept separate so it is unit-testable without the network. */
object NewPipeMapper {
    fun format(
        itag: Int, url: String, mime: String, codec: String?, width: Int, height: Int, fps: Int, bitrate: Int,
        initStart: Int, initEnd: Int, indexStart: Int, indexEnd: Int,
        audioTrackId: String?, audioTrackName: String?, audioDefault: Boolean,
    ): Format? {
        if (url.isBlank()) return null
        val c = codec.orEmpty()
        val hasRanges = initEnd > 0 && indexEnd > 0
        return Format(
            itag = itag, url = url, mime = mime, codecs = c, width = width, height = height, fps = fps, bitrate = bitrate,
            hdr = c.startsWith("vp09.02") || (c.startsWith("av01") && c.split('.').getOrNull(3) == "10"),
            initRange = if (hasRanges) initStart.toLong()..initEnd.toLong() else null,
            indexRange = if (hasRanges) indexStart.toLong()..indexEnd.toLong() else null,
            audioTrackId = audioTrackId, audioTrackName = audioTrackName, isDefaultAudio = audioDefault,
        )
    }
}

/**
 * Fallback stream source: NewPipe Extractor (GPL-3.0) solves YouTube's player JavaScript on the
 * phone, so it keeps working when the Android VR client is refused.
 */
class NewPipeSource(private val client: OkHttpClient) : StreamSource {
    override val name = "NewPipe"

    override suspend fun load(videoId: String): StreamSet = withContext(Dispatchers.IO) {
        init(client)
        val info = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=$videoId")
        val video = info.videoOnlyStreams.filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }.mapNotNull { s ->
            NewPipeMapper.format(
                s.itag, s.content, s.format?.mimeType ?: "video/mp4", s.codec, s.width, s.height, s.fps, s.bitrate,
                s.initStart, s.initEnd, s.indexStart, s.indexEnd, null, null, false,
            )
        }
        val audio = info.audioStreams.filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }.mapNotNull { s ->
            NewPipeMapper.format(
                s.itag, s.content, s.format?.mimeType ?: "audio/mp4", s.codec, 0, 0, 0, s.bitrate,
                s.initStart, s.initEnd, s.indexStart, s.indexEnd,
                s.audioTrackId, s.audioTrackName, s.audioTrackType == null || s.audioTrackType == AudioTrackType.ORIGINAL,
            )
        }
        val muxed = info.videoStreams.filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP && !it.isVideoOnly }.mapNotNull { s ->
            NewPipeMapper.format(s.itag, s.content, s.format?.mimeType ?: "video/mp4", s.codec, s.width, s.height, s.fps, s.bitrate, 0, 0, 0, 0, null, null, false)
        }
        val live = info.streamType == StreamType.LIVE_STREAM || info.streamType == StreamType.AUDIO_LIVE_STREAM
        StreamSet(
            video = video, audio = audio, muxed = muxed,
            hlsUrl = info.hlsUrl.takeIf { it.isNotBlank() },
            durationMs = info.duration * 1000,
            isLive = live,
        )
    }

    private class OkDownloader(private val client: OkHttpClient) : Downloader() {
        override fun execute(request: Request): Response {
            val body = request.dataToSend()?.toRequestBody()
            val b = okhttp3.Request.Builder().url(request.url()).method(request.httpMethod(), body)
            request.headers().forEach { (k, values) -> values.forEach { b.addHeader(k, it) } }
            client.newCall(b.build()).execute().use { r ->
                return Response(r.code, r.message, r.headers.toMultimap(), r.body?.string(), r.request.url.toString())
            }
        }
    }

    companion object {
        @Volatile private var ready = false

        @Synchronized fun init(client: OkHttpClient) {
            if (!ready) {
                NewPipe.init(OkDownloader(client))
                ready = true
            }
        }
    }
}
