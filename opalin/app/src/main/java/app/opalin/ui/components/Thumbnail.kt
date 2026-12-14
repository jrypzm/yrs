package app.opalin.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import app.opalin.core.model.VideoItem
import coil3.compose.AsyncImage

/**
 * Thumbnail URLs, sharpest first. YouTube's feed responses only list 320-336 px images, which look
 * soft on a 1440p screen, so we ask i.ytimg.com for the bigger files by video id and step down
 * when one doesn't exist (maxres is missing for about 1 in 9 videos; hqdefault always exists).
 * Order follows yt-dlp and Opaline (ThumbnailURLPolicy): 1280x720 WebP, 1280x720 JPEG, 640x480, 480x360.
 */
object Thumbs {
    enum class Size { WIDE, SMALL }

    private val videoId = Regex("^[A-Za-z0-9_-]{11}$")

    fun candidates(v: VideoItem, size: Size): List<String> {
        if (!videoId.matches(v.id)) return listOf(v.thumb)
        val base = "https://i.ytimg.com/vi/${v.id}"
        val list = buildList {
            if (v.isShort) add("$base/oar2.jpg") // the vertical frame, when the Short has one
            if (size == Size.WIDE) {
                add("https://i.ytimg.com/vi_webp/${v.id}/maxresdefault.webp")
                add("$base/maxresdefault.jpg")
            }
            add("$base/sddefault.jpg")
            add("$base/hqdefault.jpg")
            if (v.thumb.isNotBlank()) add(v.thumb)
        }
        return list.distinct()
    }
}

/** A video thumbnail that tries the sharp files first and quietly falls back. */
@Composable
fun Thumbnail(v: VideoItem, modifier: Modifier = Modifier, size: Thumbs.Size = Thumbs.Size.WIDE, contentScale: ContentScale = ContentScale.Crop) {
    val urls = remember(v.id, v.thumb, size) { Thumbs.candidates(v, size) }
    var i by remember(urls) { mutableIntStateOf(0) }
    AsyncImage(
        model = urls[i],
        contentDescription = null,
        contentScale = contentScale,
        modifier = modifier,
        onError = { if (i < urls.lastIndex) i++ },
    )
}
