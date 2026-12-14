package app.opalin.core.api

import app.opalin.core.innertube.ClientKind
import app.opalin.core.innertube.Innertube
import app.opalin.core.innertube.InnertubeError
import app.opalin.core.model.AccountState
import app.opalin.core.model.ChannelPage
import app.opalin.core.model.CommentPage
import app.opalin.core.model.FeedPage
import app.opalin.core.model.PlaylistPage
import app.opalin.core.model.WatchInfo
import app.opalin.core.net.Http
import app.opalin.core.parse.TvParser
import app.opalin.core.parse.WebParser
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.addJsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import java.net.URLEncoder

enum class SearchFilter(val params: String?) {
    ALL(null), VIDEOS("EgIQAQ=="), SHORTS("EgIQCQ=="), LIVE("EgJAAQ=="), CHANNELS("EgIQAg=="), PLAYLISTS("EgIQAw==")
}

enum class ChannelTab(val params: String) {
    VIDEOS("EgZ2aWRlb3PyBgQKAjoA"),
    SHORTS("EgZzaG9ydHPyBgUKA5oBAA=="),
    LIVE("EgdzdHJlYW1z8gYECgJ6AA=="),
    PLAYLISTS("EglwbGF5bGlzdHPyBgQKAkIA"),
}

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

    // --- Anonymous WEB calls (the WEB client rejects the TV token) ---

    suspend fun search(query: String, filter: SearchFilter = SearchFilter.ALL, token: String? = null): FeedPage =
        WebParser.search(web("search", buildJsonObject {
            if (token != null) put("continuation", token) else {
                put("query", query)
                filter.params?.let { put("params", it) }
            }
        }))

    suspend fun suggestions(q: String): List<String> {
        val url = "https://suggestqueries-clients6.youtube.com/complete/search?client=youtube&ds=yt&hl=${innertube.hl}&q=" +
            URLEncoder.encode(q, "UTF-8")
        val res = http.get(url, emptyMap())
        return if (res.code == 200) WebParser.suggestions(res.body) else emptyList()
    }

    suspend fun channel(id: String, tab: ChannelTab = ChannelTab.VIDEOS, token: String? = null): ChannelPage =
        WebParser.channel(web("browse", browseBody(id, token, tab.params)))

    suspend fun playlist(id: String, token: String? = null): PlaylistPage =
        WebParser.playlist(web("browse", browseBody(if (id.startsWith("VL")) id else "VL$id", token)))

    suspend fun next(videoId: String): WatchInfo =
        WebParser.next(web("next", buildJsonObject { put("videoId", videoId) }))

    suspend fun comments(token: String): CommentPage =
        WebParser.comments(web("next", buildJsonObject { put("continuation", token) }))

    /** Whether the signed-in user is subscribed / liked, read from the TV client's watch-next. */
    suspend fun accountState(videoId: String): AccountState {
        if (!signedIn()) return AccountState()
        return runCatching {
            WebParser.accountState(innertube.call(ClientKind.TV, "next", buildJsonObject { put("videoId", videoId) }, authed = true))
        }.getOrDefault(AccountState())
    }

    // --- Account actions (TV client + token) ---

    suspend fun like(videoId: String) = action("like/like", target(videoId))
    suspend fun dislike(videoId: String) = action("like/dislike", target(videoId))
    suspend fun removeLike(videoId: String) = action("like/removelike", target(videoId))
    suspend fun subscribe(channelId: String) = action("subscription/subscribe", channels(channelId))
    suspend fun unsubscribe(channelId: String) = action("subscription/unsubscribe", channels(channelId))
    suspend fun addToWatchLater(videoId: String) = editPlaylist("WL", "ACTION_ADD_VIDEO", "addedVideoId", videoId)
    suspend fun removeFromWatchLater(videoId: String) = editPlaylist("WL", "ACTION_REMOVE_VIDEO_BY_VIDEO_ID", "removedVideoId", videoId)

    private fun target(videoId: String) = buildJsonObject { putJsonObject("target") { put("videoId", videoId) } }
    private fun channels(id: String) = buildJsonObject { putJsonArray("channelIds") { add(id) } }

    private suspend fun editPlaylist(playlistId: String, action: String, key: String, videoId: String) =
        action("browse/edit_playlist", buildJsonObject {
            put("playlistId", playlistId)
            putJsonArray("actions") { addJsonObject { put("action", action); put(key, videoId) } }
        })

    private suspend fun action(endpoint: String, body: JsonObject): Boolean = try {
        innertube.call(ClientKind.TV, endpoint, body, authed = true)
        true
    } catch (e: kotlinx.coroutines.CancellationException) {
        throw e
    } catch (e: Exception) {
        // Offline, timed out, signed out or refused: the button reverts; nothing may crash the app.
        false
    }

    private suspend fun web(endpoint: String, body: JsonObject) = innertube.call(ClientKind.WEB, endpoint, body, authed = false)

    private val http: Http get() = innertube.http

    val isSignedIn: Boolean get() = signedIn()
}
