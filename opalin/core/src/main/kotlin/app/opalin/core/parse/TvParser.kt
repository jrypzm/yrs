package app.opalin.core.parse

import app.opalin.core.model.FeedPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * Parses TVHTML5 browse/search responses (home, subscriptions, history, channel tabs).
 * Walks the tree instead of following one fixed path, so layout shuffles and unknown
 * renderers are skipped rather than breaking the feed.
 */
object TvParser {
    private val SHELVES = setOf("shelfRenderer", "gridRenderer", "richShelfRenderer", "clusterShelfRenderer")

    fun feed(root: JsonObject): FeedPage {
        val shelves = mutableListOf<Shelf>()
        val loose = mutableListOf<VideoItem>()
        root.walk { o ->
            val shelfKey = SHELVES.firstOrNull { it in o }
            when {
                shelfKey != null -> {
                    val s = o[shelfKey].obj()!!
                    val items = items(s)
                    if (items.isNotEmpty()) shelves += Shelf(shelfTitle(s), items, shelfMore(s))
                    false
                }
                else -> {
                    item(o)?.let { loose += it; false } ?: true
                }
            }
        }
        if (loose.isNotEmpty()) shelves += Shelf(null, loose)
        return FeedPage(shelves, next = continuation(root))
    }

    /** All playable items inside a shelf, in order. */
    internal fun items(container: JsonElement): List<VideoItem> {
        val out = mutableListOf<VideoItem>()
        container.walk { o -> item(o)?.let { out += it; false } ?: true }
        return out.distinctBy { it.id }
    }

    /** One item, if this object is a tile/lockup/web video renderer wrapper. */
    internal fun item(o: JsonObject): VideoItem? {
        o["tileRenderer"].obj()?.let { return tile(it) }
        o["lockupViewModel"].obj()?.let { return lockup(it) }
        return WebItems.item(o)
    }

    private fun tile(t: JsonObject): VideoItem? {
        val type = t["contentType"].str()
        if (type != null && type != "TILE_CONTENT_TYPE_VIDEO" && type != "TILE_CONTENT_TYPE_SHORT") return null
        val id = t["contentId"].str() ?: t.at("onSelectCommand", "watchEndpoint", "videoId").str() ?: return null
        val header = t.at("header", "tileHeaderRenderer")
        val meta = t.at("metadata", "tileMetadataRenderer")
        val lines = meta.at("lines").arr().orEmpty().map { line ->
            line.at("lineRenderer", "items").arr().orEmpty().mapNotNull { it.at("lineItemRenderer", "text").text() }
        }
        var duration: String? = null
        var live = false
        var progress: Float? = null
        header.at("thumbnailOverlays").arr().orEmpty().forEach { ov ->
            ov.at("thumbnailOverlayTimeStatusRenderer")?.let {
                val txt = it.at("text").text()
                if (it.at("style").str() == "LIVE" || txt.equals("LIVE", true)) live = true else duration = txt
            }
            ov.at("thumbnailOverlayResumePlaybackRenderer", "percentDurationWatched").str()?.toFloatOrNull()?.let { progress = it / 100f }
        }
        val second = lines.getOrNull(1).orEmpty()
        return VideoItem(
            id = id,
            title = meta.at("title").text() ?: return null,
            channel = lines.firstOrNull()?.firstOrNull().orEmpty(),
            channelId = null,
            thumb = header.at("thumbnail").bestThumb() ?: "https://i.ytimg.com/vi/$id/hqdefault.jpg",
            durationText = duration,
            viewsText = second.firstOrNull { it.contains("view", true) || it.contains("watching", true) },
            publishedText = second.firstOrNull { it.contains("ago", true) || it.startsWith("Streamed", true) },
            isShort = type == "TILE_CONTENT_TYPE_SHORT" || t["style"].str()?.contains("SHORT") == true,
            isLive = live,
            progress = progress,
        )
    }

    private fun lockup(l: JsonObject): VideoItem? {
        val type = l["contentType"].str()
        val short = type == "LOCKUP_CONTENT_TYPE_SHORT"
        if (type != "LOCKUP_CONTENT_TYPE_VIDEO" && !short) return null
        val id = l["contentId"].str() ?: return null
        val meta = l.at("metadata", "lockupMetadataViewModel")
        val rows = meta.at("metadata", "contentMetadataViewModel", "metadataRows").arr().orEmpty().map { row ->
            row.at("metadataParts").arr().orEmpty().mapNotNull { it.at("text").text() }
        }
        val flat = rows.flatten()
        val image = l.at("contentImage", "thumbnailViewModel")
        var duration: String? = null
        var live = false
        var progress: Float? = null
        image.at("overlays")?.walk { o ->
            o["thumbnailBadgeViewModel"]?.let { b ->
                val txt = b.at("text").str()
                if (b.at("badgeStyle").str()?.contains("LIVE") == true || txt.equals("LIVE", true)) live = true
                else if (duration == null) duration = txt
            }
            o["thumbnailOverlayProgressBarViewModel"]?.at("startPercent")?.str()?.toFloatOrNull()?.let { progress = it / 100f }
            true
        }
        return VideoItem(
            id = id,
            title = meta.at("title").text() ?: return null,
            channel = if (short) "" else flat.firstOrNull { !isStat(it) }.orEmpty(),
            thumb = image.at("image").bestThumb() ?: "https://i.ytimg.com/vi/$id/hqdefault.jpg",
            durationText = duration,
            viewsText = flat.firstOrNull { it.contains("view", true) || it.contains("watching", true) },
            publishedText = flat.firstOrNull { it.contains("ago", true) || it.startsWith("Streamed", true) },
            isShort = short,
            isLive = live,
            progress = progress,
        )
    }

    private val COUNT = Regex("^[0-9.,]+[kmb]?$")

    /** View counts, dates and badges, as opposed to a channel name. */
    internal fun isStat(s: String): Boolean {
        val t = s.lowercase()
        return t.contains("view") || t.contains("watching") || t.contains(" ago") || t.startsWith("streamed") ||
            t.contains("subscriber") || t.startsWith("premier") || COUNT.matches(t)
    }

    private fun shelfTitle(s: JsonObject): String? =
        s.at("headerRenderer", "shelfHeaderRenderer", "avatarLockup", "avatarLockupRenderer", "title").text()
            ?: s.at("headerRenderer", "shelfHeaderRenderer", "title").text()
            ?: s.at("title").text()
            ?: s.at("header", "gridHeaderRenderer", "title").text()

    private fun shelfMore(s: JsonObject): String? = s.at("endpoint", "browseEndpoint", "browseId").str()

    /** Continuation token for the next page, wherever this response put it. */
    fun continuation(root: JsonElement): String? {
        var token: String? = null
        root.walk { o ->
            if (token != null) return@walk false
            o.at("nextContinuationData", "continuation").str()?.let { token = it; return@walk false }
            o.at("continuationItemRenderer", "continuationEndpoint", "continuationCommand", "token").str()?.let { token = it; return@walk false }
            o.at("reloadContinuationData", "continuation").str()?.let { token = it; return@walk false }
            true
        }
        return token
    }
}
