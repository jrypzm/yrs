package app.opalin.ui.player

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.opalin.core.model.VideoItem

/**
 * What the player overlay shows (nothing, a mini bar, or the full watch screen) and what plays
 * next. The playback engine watches [video] + [generation] and loads whatever is set here.
 */
class PlayerState {
    var video by mutableStateOf<VideoItem?>(null)
        private set
    var expanded by mutableStateOf(false)
        private set
    var fullscreen by mutableStateOf(false)

    /** Bumped on every open, so opening the same video again restarts it. */
    var generation by mutableIntStateOf(0)
        private set

    /** Videos to play after the current one ("Play next"). */
    val queue = mutableStateListOf<VideoItem>()

    fun queueNext(v: VideoItem) {
        if (video == null) { open(v); return }
        queue.remove(v)
        queue.add(0, v)
    }

    /** A start offset from a shared link (?t=), used once by the next load. */
    var startAtMs: Long? = null

    fun open(v: VideoItem, startMs: Long? = null) {
        startAtMs = startMs
        queue.remove(v)
        video = v
        expanded = true
        generation++
    }

    /** Autoplay / next button: switch video without changing how the player is shown. */
    fun advance(v: VideoItem) {
        queue.remove(v)
        video = v
        generation++
    }

    fun collapse() {
        expanded = false
        fullscreen = false
    }
    fun expand() { if (video != null) expanded = true }
    fun close() {
        video = null
        expanded = false
        fullscreen = false
        generation++
    }
}
