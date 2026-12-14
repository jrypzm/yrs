package app.opalin.data

import android.content.Context

/** Where each video was left off, so playback resumes there. */
class ResumeStore(context: Context) {
    private val prefs = context.getSharedPreferences("resume", Context.MODE_PRIVATE)

    fun get(id: String): Long = prefs.getLong(id, 0L)

    fun put(id: String, posMs: Long, durationMs: Long) {
        val e = prefs.edit()
        // Finished (or barely started) videos start from the top next time.
        if (posMs < 10_000 || (durationMs > 0 && posMs > durationMs - 15_000)) e.remove(id) else e.putLong(id, posMs)
        e.apply()
    }

    /** Fraction watched for thumbnails' progress bars. */
    fun progress(id: String, durationMs: Long): Float? =
        get(id).takeIf { it > 0 && durationMs > 0 }?.let { (it.toFloat() / durationMs).coerceIn(0f, 1f) }
}
