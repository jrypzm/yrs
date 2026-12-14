package app.opalin.player

import app.opalin.core.extra.Segment
import app.opalin.core.model.Chapter
import app.opalin.core.model.VideoItem
import java.util.Base64

object MediaItems {
    /** ExoPlayer reads a DASH manifest from a data: URI when the MIME type says dash+xml. */
    fun dashDataUri(mpd: String): String =
        "data:application/dash+xml;base64," + Base64.getEncoder().encodeToString(mpd.toByteArray())
}

object Gestures {
    const val SEEK_MS = 10_000L

    /** Double-tap: left third rewinds, right third forwards, middle toggles play (0). */
    fun doubleTapSeek(x: Float, width: Float): Long = when {
        x < width / 3f -> -SEEK_MS
        x > width * 2f / 3f -> SEEK_MS
        else -> 0L
    }

    /** Vertical swipe: dragging up by the full height raises the level from 0 to 1. */
    fun adjust(level: Float, dragY: Float, height: Float): Float =
        (level - dragY / height.coerceAtLeast(1f)).coerceIn(0f, 1f)
}

object SeekMath {
    fun chapterAt(chapters: List<Chapter>, ms: Long): Chapter? = chapters.lastOrNull { it.startMs <= ms }

    /** The skip segment the position is inside, unless it was already skipped once. */
    fun segmentAt(segments: List<Segment>, posMs: Long, skipped: Set<Segment>): Segment? =
        segments.firstOrNull { it.action == "skip" && posMs >= it.startMs && posMs < it.endMs && it !in skipped }

    fun format(ms: Long): String {
        val s = (ms / 1000).coerceAtLeast(0)
        val h = s / 3600
        val m = (s % 3600) / 60
        val sec = s % 60
        return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
    }
}

object Autoplay {
    fun next(queue: List<VideoItem>, related: List<VideoItem>, autoplay: Boolean, current: String): VideoItem? =
        queue.firstOrNull() ?: if (autoplay) related.firstOrNull { it.id != current && !it.isShort && !it.isLive } else null
}

/** runCatching for coroutines: failures become a Result, but cancellation still cancels. */
inline fun <T> attempt(block: () -> T): Result<T> = try {
    Result.success(block())
} catch (e: kotlinx.coroutines.CancellationException) {
    throw e
} catch (e: Throwable) {
    Result.failure(e)
}
