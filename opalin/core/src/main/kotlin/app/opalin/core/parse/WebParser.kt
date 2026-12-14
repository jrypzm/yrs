package app.opalin.core.parse

import app.opalin.core.model.AccountState
import app.opalin.core.model.Chapter
import app.opalin.core.model.ChannelHeader
import app.opalin.core.model.ChannelPage
import app.opalin.core.model.Comment
import app.opalin.core.model.CommentPage
import app.opalin.core.model.FeedPage
import app.opalin.core.model.LikeStatus
import app.opalin.core.model.PlaylistPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import app.opalin.core.model.WatchInfo
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull

/** Parses WEB client responses: search, channel, playlist, watch-next and comments. */
object WebParser {
    fun search(root: JsonObject): FeedPage = flatFeed(root)

    fun channel(root: JsonObject): ChannelPage {
        val h = root.findFirst("pageHeaderViewModel")
        val meta = root.findFirst("channelMetadataRenderer")
        val rows = h.at("metadata", "contentMetadataViewModel", "metadataRows").arr().orEmpty()
            .flatMap { r -> r.at("metadataParts").arr().orEmpty().mapNotNull { it.at("text").text() } }
        val header = ChannelHeader(
            id = meta.at("externalId").str(),
            title = h.at("title", "dynamicTextViewModel", "text").text() ?: meta.at("title").str().orEmpty(),
            handle = rows.firstOrNull { it.startsWith("@") },
            avatar = h.at("image", "decoratedAvatarViewModel", "avatar", "avatarViewModel", "image").bestThumb()
                ?: meta.at("avatar").bestThumb(),
            banner = h.at("banner", "imageBannerViewModel", "image").bestThumb(),
            subscribersText = rows.firstOrNull { it.contains("subscriber", true) },
            description = meta.at("description").str(),
        )
        return ChannelPage(header, flatFeed(root))
    }

    fun playlist(root: JsonObject): PlaylistPage {
        val h = root.findFirst("pageHeaderViewModel")
        val parts = h.at("metadata", "contentMetadataViewModel", "metadataRows").arr().orEmpty()
            .flatMap { r -> r.at("metadataParts").arr().orEmpty() }
        val texts = parts.mapNotNull { it.at("text").text() }
        val owner = parts.firstNotNullOfOrNull { it.at("avatarStack", "avatarStackViewModel", "text").text() }?.removePrefix("by ")
        return PlaylistPage(
            title = h.at("title", "dynamicTextViewModel", "text").text()
                ?: root.findFirst("playlistMetadataRenderer").at("title").str().orEmpty(),
            owner = owner,
            countText = texts.firstOrNull { it.contains("video", true) },
            page = flatFeed(root),
        )
    }

    fun next(root: JsonObject): WatchInfo {
        val primary = root.findFirst("videoPrimaryInfoRenderer")
        val secondary = root.findFirst("videoSecondaryInfoRenderer")
        val owner = secondary.at("owner", "videoOwnerRenderer")
        val description = secondary.at("attributedDescription", "content").str()
            ?: root.findFirst("expandableVideoDescriptionBodyRenderer").at("attributedDescriptionBodyText", "content").str()
            ?: ""
        val markers = mutableListOf<Chapter>()
        root.walk { o ->
            o["chapterRenderer"].obj()?.let { c ->
                val start = c["timeRangeStartMillis"].str()?.toLongOrNull()
                val title = c["title"].text()
                if (start != null && title != null) markers += Chapter(start, title)
                false
            } ?: true
        }
        val related = mutableListOf<VideoItem>()
        (root.at("contents", "twoColumnWatchNextResults", "secondaryResults") ?: root.findFirst("secondaryResults"))?.walk { o ->
            TvParser.item(o)?.let { related += it; false } ?: true
        }
        return WatchInfo(
            title = primary.at("title").text().orEmpty(),
            channel = owner.at("title").text().orEmpty(),
            channelId = owner.at("title", "runs", 0, "navigationEndpoint", "browseEndpoint", "browseId").str()
                ?: owner.at("navigationEndpoint", "browseEndpoint", "browseId").str(),
            avatar = owner.at("thumbnail").bestThumb(),
            subscribersText = owner.at("subscriberCountText").text(),
            viewsText = primary.at("viewCount", "videoViewCountRenderer", "shortViewCount").text()
                ?: primary.at("viewCount", "videoViewCountRenderer", "viewCount").text(),
            dateText = primary.at("relativeDateText").text() ?: primary.at("dateText").text(),
            likesText = root.findFirst("likeButtonViewModel")?.findFirst("title").str(),
            description = description,
            chapters = markers.distinctBy { it.startMs }.sortedBy { it.startMs }.ifEmpty { chaptersFromDescription(description) },
            related = related.distinctBy { it.id },
            commentsToken = commentsToken(root),
        )
    }

    private fun commentsToken(root: JsonObject): String? {
        root["engagementPanels"].arr().orEmpty().forEach { p ->
            val e = p.at("engagementPanelSectionListRenderer")
            if (e.at("panelIdentifier").str()?.contains("comment") == true) {
                TvParser.continuation(e!!)?.let { return it }
            }
        }
        var token: String? = null
        root.walk { o ->
            if (token == null && o["sectionIdentifier"].str() == "comment-item-section") token = TvParser.continuation(o)
            token == null
        }
        return token
    }

    fun comments(root: JsonObject): CommentPage {
        val out = mutableListOf<Comment>()
        root.walk { o ->
            o["commentEntityPayload"].obj()?.let { e ->
                if ((e.at("properties", "replyLevel").str()?.toIntOrNull() ?: 0) == 0) {
                    out += Comment(
                        author = e.at("author", "displayName").str().orEmpty(),
                        avatar = e.at("author", "avatarThumbnailUrl").str(),
                        text = e.at("properties", "content", "content").str().orEmpty(),
                        likes = e.at("toolbar", "likeCountNotliked").str()?.ifBlank { null },
                        published = e.at("properties", "publishedTime").str(),
                        replies = e.at("toolbar", "replyCount").str()?.ifBlank { null },
                    )
                }
                false
            } ?: true
        }
        // Next page: the last continuation item in the received endpoints.
        var next: String? = null
        root["onResponseReceivedEndpoints"]?.walk { o ->
            o.at("continuationItemRenderer", "continuationEndpoint", "continuationCommand", "token").str()?.let { next = it }
            true
        }
        return CommentPage(out, next)
    }

    private val STAMP = Regex("""^\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})\s+[-–—:]?\s*(.+)$""")

    fun chaptersFromDescription(description: String): List<Chapter> {
        val list = description.lines().mapNotNull { line ->
            val m = STAMP.find(line) ?: return@mapNotNull null
            val (h, mnt, s, title) = m.destructured
            Chapter(((h.toLongOrNull() ?: 0) * 3600 + mnt.toLong() * 60 + s.toLong()) * 1000, title.trim())
        }
        return if (list.size >= 2 && list.first().startMs == 0L) list else emptyList()
    }

    fun accountState(root: JsonObject): AccountState {
        var subscribed: Boolean? = null
        var like: LikeStatus? = null
        root.walk { o ->
            if (subscribed == null) (o["subscribed"] as? JsonPrimitive)?.booleanOrNull?.let { subscribed = it }
            if (like == null) o["likeStatus"].str()?.let {
                like = when (it) { "LIKE" -> LikeStatus.LIKE; "DISLIKE" -> LikeStatus.DISLIKE; else -> LikeStatus.NONE }
            }
            subscribed == null || like == null
        }
        return AccountState(subscribed ?: false, like ?: LikeStatus.NONE)
    }

    /** Parses the suggestqueries JSONP: window.google.ac.h(["q",[["s",0,[..]],...],{..}]) */
    fun suggestions(raw: String): List<String> {
        val body = raw.substringAfter("(", "").substringBeforeLast(")", "")
        if (body.isBlank()) return emptyList()
        val arr = runCatching { kotlinx.serialization.json.Json.parseToJsonElement(body) }.getOrNull() ?: return emptyList()
        return arr.at(1).arr().orEmpty().mapNotNull { it.at(0).str() }
    }

    /** All items as one list (search results and channel/playlist grids aren't shelves to the user). */
    private fun flatFeed(root: JsonElement): FeedPage {
        val items = mutableListOf<VideoItem>()
        root.walk { o ->
            if ("engagementPanelSectionListRenderer" in o || "secondaryResults" in o) return@walk false
            TvParser.item(o)?.let { items += it; false } ?: true
        }
        return FeedPage(listOf(Shelf(null, items.distinctBy { it.id })), next = TvParser.continuation(root))
    }
}
