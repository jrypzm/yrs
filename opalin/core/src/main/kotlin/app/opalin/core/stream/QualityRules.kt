package app.opalin.core.stream

enum class Network { WIFI, CELLULAR }

data class QualityRule(val wifiMax: Int = 2160, val cellMax: Int = 1080, val preferHdr: Boolean = true) {
    fun capForNetwork(n: Network): Int = if (n == Network.WIFI) wifiMax else cellMax
}

/**
 * Video representations to offer the player: everything at or below the cap from ONE codec
 * family (so the player can switch quality seamlessly), HDR-only at the heights that have HDR
 * when HDR is preferred, SDR-only otherwise.
 */
fun pickVideo(set: StreamSet, maxHeight: Int, preferHdr: Boolean, av1: Boolean): List<Format> {
    val eligible = set.video.filter { it.height in 1..maxHeight && it.codecFamily != VideoCodec.OTHER && (av1 || it.codecFamily != VideoCodec.AV1) }
    if (eligible.isEmpty()) return emptyList()
    val family = eligible.groupBy { it.codecFamily }.maxWithOrNull(
        compareBy<Map.Entry<VideoCodec, List<Format>>> { e -> e.value.maxOf { it.height } }
            .thenBy { e -> if (preferHdr) e.value.count { it.hdr } else 0 }
            .thenBy { e -> e.value.map { it.height }.distinct().size }
            .thenBy { e -> if (e.key == VideoCodec.VP9) 1 else 0 }
    )!!.value
    val byHeight = family.groupBy { it.height }
    return byHeight.toSortedMap(compareByDescending { it }).values.map { group ->
        val choice = if (preferHdr) group.firstOrNull { it.hdr } else group.firstOrNull { !it.hdr }
        choice ?: group.first()
    }.filter { preferHdr || !it.hdr }
}

/** Audio for the chosen language (dubs), else the original/default track. Best bitrate first. */
fun pickAudio(set: StreamSet, preferredLang: String?): List<Format> {
    val lang = preferredLang?.lowercase()
    val byLang = lang?.let { l -> set.audio.filter { it.audioTrackId?.lowercase()?.startsWith("$l.") == true } }.orEmpty()
    val pool = byLang.ifEmpty { set.audio.filter { it.isDefaultAudio }.ifEmpty { set.audio.filter { it.audioTrackId == null }.ifEmpty { set.audio } } }
    return pool.sortedWith(compareByDescending<Format> { it.mime.contains("opus") }.thenByDescending { it.bitrate })
}
