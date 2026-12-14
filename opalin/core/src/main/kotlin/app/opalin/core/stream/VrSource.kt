package app.opalin.core.stream

import app.opalin.core.innertube.ClientKind
import app.opalin.core.innertube.Innertube
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Player request as the Android VR app: adaptive streams up to 4K with plain URLs. */
class VrSource(private val innertube: Innertube) : StreamSource {
    override val name = "Android VR"

    override suspend fun load(videoId: String): StreamSet =
        PlayerParser.parse(innertube.call(ClientKind.ANDROID_VR, "player", buildJsonObject {
            put("videoId", videoId)
            put("contentCheckOk", true)
            put("racyCheckOk", true)
        }, authed = false))
}
