package app.opalin.download

import android.content.Context
import app.opalin.core.model.VideoItem

/** Entry point for saving videos offline. */
object Downloads {
    fun start(ctx: Context, v: VideoItem) {
        DownloadWorker.enqueue(ctx, v)
    }
}
