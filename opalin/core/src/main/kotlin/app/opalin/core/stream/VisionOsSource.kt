package app.opalin.core.stream

import app.opalin.core.innertube.ClientKind
import app.opalin.core.innertube.Innertube
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.random.Random

/** Streams from the Apple Vision Pro client: direct URLs, no PO token, up to 2160p HDR. */
class VisionOsSource(private val innertube: Innertube) : StreamSource {
    override val name = "visionOS"

    override suspend fun load(videoId: String): StreamSet =
        PlayerParser.parse(innertube.call(ClientKind.VISIONOS, "player", buildJsonObject {
            put("videoId", videoId)
            put("cpn", cpn())
            put("contentCheckOk", true)
            put("racyCheckOk", true)
        }, authed = false)).copy(source = name)

    private fun cpn(): String {
        val abc = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"
        return (1..16).map { abc[Random.nextInt(abc.length)] }.joinToString("")
    }
}
