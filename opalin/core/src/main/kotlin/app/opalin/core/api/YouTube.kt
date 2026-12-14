package app.opalin.core.api

import app.opalin.core.innertube.ClientKind
import app.opalin.core.innertube.Innertube
import app.opalin.core.model.FeedPage
import app.opalin.core.parse.TvParser
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** Everything the screens ask YouTube for. Feeds use the signed-in TV client, like Opaline. */
class YouTube(
    internal val innertube: Innertube,
    private val signedIn: () -> Boolean,
) {
    suspend fun home(token: String? = null): FeedPage = tvBrowse("FEwhat_to_watch", token)
    suspend fun subscriptions(token: String? = null): FeedPage = tvBrowse("FEsubscriptions", token)
    suspend fun history(token: String? = null): FeedPage = tvBrowse("FEhistory", token)
    suspend fun watchLater(token: String? = null): FeedPage = tvBrowse("VLWL", token)
    suspend fun library(token: String? = null): FeedPage = tvBrowse("FElibrary", token)

    internal suspend fun tvBrowse(browseId: String, token: String?, params: String? = null): FeedPage =
        TvParser.feed(tvRaw(browseId, token, params))

    internal suspend fun tvRaw(browseId: String, token: String?, params: String? = null): JsonObject =
        innertube.call(ClientKind.TV, "browse", browseBody(browseId, token, params), authed = signedIn())

    internal fun browseBody(browseId: String, token: String?, params: String? = null) = buildJsonObject {
        if (token != null) put("continuation", token)
        else {
            put("browseId", browseId)
            params?.let { put("params", it) }
        }
    }

    val isSignedIn: Boolean get() = signedIn()
}
