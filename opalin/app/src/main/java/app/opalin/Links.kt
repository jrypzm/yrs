package app.opalin

/** YouTube links shared into the app or opened from the browser. */
object Links {
    private val id = Regex("""(?:youtu\.be/|[?&]v=|/shorts/|/live/|/embed/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])""")
    private val t = Regex("""[?&#](?:t|start)=([0-9hms]+)""")

    fun videoId(text: String): String? = id.find(text)?.groupValues?.get(1)

    /** "42", "42s" or "1m23s" style start offsets. */
    fun startMs(text: String): Long? {
        val raw = t.find(text)?.groupValues?.get(1) ?: return null
        raw.toLongOrNull()?.let { return it * 1000 }
        val parts = Regex("""(\d+)([hms])""").findAll(raw).toList()
        if (parts.isEmpty()) return null
        return parts.sumOf { m ->
            val n = m.groupValues[1].toLong()
            when (m.groupValues[2]) { "h" -> n * 3600; "m" -> n * 60; else -> n }
        } * 1000
    }
}
