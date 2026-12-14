package app.opalin.core.parse

import app.opalin.core.model.VideoItem
import kotlinx.serialization.json.JsonObject

/** WEB client video renderers (search results, playlists, older channel layouts). */
internal object WebItems {
    private val VIDEO = listOf("videoRenderer", "compactVideoRenderer", "gridVideoRenderer", "playlistVideoRenderer", "playlistPanelVideoRenderer")

    fun item(o: JsonObject): VideoItem? {
        VIDEO.firstNotNullOfOrNull { o[it].obj() }?.let { return video(it) }
        o["shortsLockupViewModel"].obj()?.let { return shortsLockup(it) }
        o["reelItemRenderer"].obj()?.let { return reel(it) }
        return null
    }

    private fun video(v: JsonObject): VideoItem? {
        val id = v["videoId"].str() ?: return null
        val byline = v["longBylineText"] ?: v["shortBylineText"] ?: v["ownerText"]
        var duration = v["lengthText"].text()
        var live = false
        v["thumbnailOverlays"].arr().orEmpty().forEach { ov ->
            ov.at("thumbnailOverlayTimeStatusRenderer")?.let {
                if (it.at("style").str() == "LIVE") live = true else if (duration == null) duration = it.at("text").text()
            }
        }
        v["badges"].arr().orEmpty().forEach { b -> if (b.at("metadataBadgeRenderer", "style").str() == "BADGE_STYLE_TYPE_LIVE_NOW") live = true }
        val progress = v["thumbnailOverlays"].arr().orEmpty()
            .firstNotNullOfOrNull { it.at("thumbnailOverlayResumePlaybackRenderer", "percentDurationWatched").str()?.toFloatOrNull() }
        return VideoItem(
            id = id,
            title = v["title"].text() ?: return null,
            channel = byline.text().orEmpty(),
            channelId = byline.at("runs", 0, "navigationEndpoint", "browseEndpoint", "browseId").str(),
            thumb = v["thumbnail"].bestThumb() ?: "https://i.ytimg.com/vi/$id/hqdefault.jpg",
            durationText = duration,
            viewsText = (v["shortViewCountText"] ?: v["viewCountText"]).text(),
            publishedText = v["publishedTimeText"].text(),
            isShort = false,
            isLive = live,
            progress = progress?.let { it / 100f },
        )
    }

    private fun shortsLockup(s: JsonObject): VideoItem? {
        val id = s.at("onTap", "innertubeCommand", "reelWatchEndpoint", "videoId").str()
            ?: s["entityId"].str()?.substringAfterLast("-")?.takeIf { it.length == 11 }
            ?: return null
        val second = s.at("overlayMetadata", "secondRow", "metadataParts", 0, "text").text()
        return VideoItem(
            id = id,
            title = s.at("overlayMetadata", "primaryText").text() ?: return null,
            thumb = s.at("thumbnailViewModel", "thumbnailViewModel", "image").bestThumb() ?: "https://i.ytimg.com/vi/$id/oar2.jpg",
            viewsText = second?.substringBefore(" · "),
            isShort = true,
        )
    }

    private fun reel(r: JsonObject): VideoItem? {
        val id = r["videoId"].str() ?: return null
        return VideoItem(id = id, title = r["headline"].text() ?: return null, thumb = r["thumbnail"].bestThumb() ?: "", viewsText = r["viewCountText"].text(), isShort = true)
    }
}
