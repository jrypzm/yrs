package app.opalin.ui.player

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.opalin.core.model.VideoItem

/** What the player overlay shows: nothing, a mini bar, or the full watch screen. */
class PlayerState {
    var video by mutableStateOf<VideoItem?>(null)
        private set
    var expanded by mutableStateOf(false)
        private set

    fun open(v: VideoItem) {
        video = v
        expanded = true
    }

    fun collapse() { expanded = false }
    fun expand() { if (video != null) expanded = true }
    fun close() {
        video = null
        expanded = false
    }
}
