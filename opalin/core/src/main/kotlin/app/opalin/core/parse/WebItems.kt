package app.opalin.core.parse

import app.opalin.core.model.VideoItem
import kotlinx.serialization.json.JsonObject

/** WEB client video renderers (search, channel, related). Filled in by the web parser task. */
internal object WebItems {
    fun item(o: JsonObject): VideoItem? = null
}
