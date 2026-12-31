// Diver. What this phone can show, and so which of YouTube's kinds of a video are worth offering.
package com.yrs.diver

import android.media.MediaCodecList
import android.media.MediaFormat

/** A quality to choose: "4K", and whatever is special about it. */
class Pick(val name: String, val more: String, val kind: Kind) { val label get() = if (more.isEmpty()) name else "$name $more" }

object Play {
    private val list by lazy { MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.filter { !it.isEncoder } }
    /** The tests' phones are slower than any video; there everything is offered. */
    var all = false
    private fun mime(c: String) = when { c.startsWith("av01") -> MediaFormat.MIMETYPE_VIDEO_AV1; c.startsWith("vp9") || c.startsWith("vp09") -> MediaFormat.MIMETYPE_VIDEO_VP9; c.startsWith("avc1") -> MediaFormat.MIMETYPE_VIDEO_AVC; else -> null }
    /** 2 with its own chip for it, 1 with the main one, 0 not at all. */
    private fun can(k: Kind): Int {
        val m = mime(k.codec) ?: return 0; if (all) return 1; var best = 0; val w = maxOf(k.w, k.h); val h = minOf(k.w, k.h)
        for (c in list) for (t in c.supportedTypes) if (t.equals(m, true)) try {
            val v = c.getCapabilitiesForType(t).videoCapabilities ?: continue; val ok = v.areSizeAndRateSupported(w, h, k.fps.coerceIn(1, 60).toDouble()) || v.areSizeAndRateSupported(h, w, k.fps.coerceIn(1, 60).toDouble())
            if (ok) best = maxOf(best, if (c.isHardwareAccelerated) 2 else 1)
        } catch (_: IllegalArgumentException) {}
        return best
    }
    /** Best first. Each height once, and once more where it also comes in HDR; of its kinds the one this phone plays most easily, and then the newest. */
    fun picks(f: Found): List<Pick> {
        val a = f.films.filter { (f.aac != null || f.site != Site.YOUTUBE) && mime(it.codec) != null }.map { it to can(it) }.filter { it.second > 0 }
        fun side(k: Kind) = Regex("^(\\d+)p").find(k.label)?.groupValues?.get(1)?.toInt() ?: minOf(k.w, k.h)
        fun hdr(k: Kind) = k.colour?.hdr == true || k.label.contains("HDR")
        val l = a.groupBy { (k, _) -> Triple(side(k), hdr(k), 0) }.map { (g, ks) ->
            val fast = ks.maxOf { it.first.fps }; val k = ks.filter { it.first.fps == fast }.maxWith(compareBy({ it.second }, { if (it.first.codec.startsWith("av01")) 2 else if (it.first.codec.startsWith("vp")) 1 else 0 }, { it.first.rate })).first
            val more = listOfNotNull(if (fast > 32) "$fast fps" else null, if (g.second) "HDR" else null).joinToString(" ")
            Triple(g.first, g.second, Pick(when (g.first) { 0 -> "Video"; 4320 -> "8K"; 2160 -> "4K"; else -> "${g.first}p" }, more, k))
        }.sortedWith(compareByDescending<Triple<Int, Boolean, Pick>> { it.first }.thenByDescending { it.second })
        // the very small ones only if there is nothing else
        return l.filter { it.first >= 360 }.ifEmpty { l }.map { it.third }.ifEmpty { if (f.site == Site.YOUTUBE) emptyList() else f.films.take(1).map { Pick(if (it.w > 0) it.label else "Video", "", it) } }
    }
}
fun size(n: Long): String { val m = n / 1048576.0; return if (m >= 1000) String.format(java.util.Locale.US, "%.1f GB", m / 1024) else if (m >= 1) "${Math.round(m)} MB" else "${maxOf(1, n shr 10)} KB" }
