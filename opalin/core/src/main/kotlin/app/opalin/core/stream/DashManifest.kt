package app.opalin.core.stream

import java.util.Locale

/** A static, single-period MPD built from YouTube's adaptive formats, for ExoPlayer. */
fun buildDashManifest(set: StreamSet, video: List<Format>, audio: List<Format>): String {
    val dur = String.format(Locale.US, "PT%.3fS", set.durationMs / 1000.0)
    val sb = StringBuilder()
    sb.append("""<?xml version="1.0" encoding="UTF-8"?>""").append('\n')
    sb.append("""<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" type="static" minBufferTime="PT1.5S" mediaPresentationDuration="$dur">""")
    sb.append("<Period>")
    var id = 0
    for ((mime, reps) in video.groupBy { it.mime.substringBefore(';') }) {
        sb.append("""<AdaptationSet id="${id++}" contentType="video" mimeType="$mime" subsegmentAlignment="true">""")
        reps.forEach { f ->
            sb.append("""<Representation id="${f.itag}" codecs="${f.codecs}" bandwidth="${f.bitrate}" width="${f.width}" height="${f.height}"""")
            if (f.fps > 0) sb.append(""" frameRate="${f.fps}"""")
            sb.append(">")
            body(sb, f)
            sb.append("</Representation>")
        }
        sb.append("</AdaptationSet>")
    }
    for ((mime, reps) in audio.groupBy { it.mime.substringBefore(';') }) {
        sb.append("""<AdaptationSet id="${id++}" contentType="audio" mimeType="$mime" subsegmentAlignment="true">""")
        reps.forEach { f ->
            sb.append("""<Representation id="a${f.itag}-${f.audioTrackId ?: "0"}" codecs="${f.codecs}" bandwidth="${f.bitrate}"""")
            f.sampleRate?.let { sb.append(""" audioSamplingRate="$it"""") }
            sb.append(">")
            sb.append("""<AudioChannelConfiguration schemeIdUri="urn:mpeg:dash:23003:3:audio_channel_configuration:2011" value="${f.channels ?: 2}"/>""")
            body(sb, f)
            sb.append("</Representation>")
        }
        sb.append("</AdaptationSet>")
    }
    sb.append("</Period></MPD>")
    return sb.toString()
}

private fun body(sb: StringBuilder, f: Format) {
    sb.append("<BaseURL>").append(xml(f.url)).append("</BaseURL>")
    val init = f.initRange
    val index = f.indexRange
    if (init != null && index != null) {
        sb.append("""<SegmentBase indexRange="${index.first}-${index.last}"><Initialization range="${init.first}-${init.last}"/></SegmentBase>""")
    }
}

private fun xml(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")
