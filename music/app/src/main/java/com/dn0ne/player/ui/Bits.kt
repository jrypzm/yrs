// Pearl: modified from Lotus by dn0ne (GPL-3.0). Small shared pieces.
package com.dn0ne.player.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import org.jaudiotagger.audio.AudioFileIO
import org.jaudiotagger.tag.FieldKey
import org.jaudiotagger.tag.TagTextField
import org.jaudiotagger.tag.flac.FlacTag
import org.jaudiotagger.tag.vorbiscomment.VorbisCommentTag
import java.io.File
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs

// ---------- names, never blank ----------

val Track.name: String get() {
    val raw = title?.takeIf { it.isNotBlank() } ?: file.substringBeforeLast('.')
    return if (Names.clean) Names.title(raw, artist) else raw
}
val Track.who: String get() {
    val raw = artist?.takeIf { it.isNotBlank() && it != "<unknown>" } ?: return "Unknown artist"
    return if (Names.clean) Names.artist(raw) else raw
}
val Track.file: String get() = data.substringAfterLast('/')
val Track.record: String get() = album?.takeIf { it.isNotBlank() } ?: "Unknown album"
fun albumTitle(name: String?) = name?.takeIf { it.isNotBlank() } ?: "Unknown album"

fun count(n: Int): String = NumberFormat.getIntegerInstance(Locale.getDefault()).format(n)
fun songs(n: Int) = if (n == 1) "1 song" else "${count(n)} songs"

fun clock(ms: Long): String {
    val s = (ms.coerceAtLeast(0) / 1000)
    val h = s / 3600
    return if (h > 0) "%d:%02d:%02d".format(h, (s % 3600) / 60, s % 60) else "%d:%02d".format(s / 60, s % 60)
}

fun span(ms: Long): String {
    val m = (ms / 60000).toInt()
    return if (m >= 60) "${m / 60} h ${m % 60} min" else "$m min"
}

fun spanWords(ms: Long): String {
    val m = ((ms + 30000) / 60000).toInt()
    return when {
        m >= 60 -> "${m / 60} h ${m % 60} min"
        m == 1 -> "1 minute"
        else -> "$m minutes"
    }
}

val Track.lossless: Boolean get() = data.substringAfterLast('.').lowercase() in setOf("flac", "wav", "alac", "aiff", "aif", "ape", "wv")

// ---------- covers: the art, or a calm tile with one letter when there is none ----------

@Composable
fun Cover(track: Track?, size: Dp, radius: Dp, modifier: Modifier = Modifier, letterOf: String? = null) {
    CoverBox(track?.art, letterOf ?: track?.record, radius, modifier.size(size))
}

@Composable
fun CoverBox(model: SongArt?, letterOf: String?, radius: Dp, modifier: Modifier) {
    Box(modifier.clip(RoundedCornerShape(radius)).background(Ink.Tile), contentAlignment = Alignment.Center) {
        BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            val px = with(LocalDensity.current) { maxWidth.toPx() }
            val letter = letterOf?.trim()?.firstOrNull { it.isLetterOrDigit() }?.uppercase() ?: "♪"
            Txt(
                letter,
                style = TextStyle(fontFamily = Display, fontWeight = FontWeight.Bold, color = Color(0xFF3A3A3C),
                    fontSize = with(LocalDensity.current) { (px * 0.42f).toSp() }),
                maxLines = 1, overflow = TextOverflow.Clip,
            )
            if (model != null) {
                val ctx = LocalContext.current
                val request = remember(model, px) {
                    artRequest(ctx, model, px.toInt()).build()
                }
                AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            }
        }
    }
}

/** Four covers in a square, for playlists. */
@Composable
fun Mosaic(playlist: Playlist, size: Dp, radius: Dp, modifier: Modifier = Modifier) {
    val distinct = remember(playlist) { playlist.trackList.distinctBy { it.album }.take(4) }
    if (distinct.size < 4) {
        Cover(distinct.firstOrNull(), size, radius, modifier, letterOf = playlist.name)
        return
    }
    Box(modifier.size(size).clip(RoundedCornerShape(radius))) {
        val h = size / 2
        distinct.forEachIndexed { i, t ->
            Cover(t, h, 0.dp, Modifier.offset(h * (i % 2), h * (i / 2)))
        }
    }
}


// ---------- what the file is: format, depth, rate, bitrate ----------

private val qualityCache = HashMap<String, String>()

suspend fun quality(track: Track): String = qualityCache[track.data] ?: withContext(Dispatchers.IO) {
    val ext = track.data.substringAfterLast('.').uppercase()
    val parts = mutableListOf<String>()
    try {
        val head = AudioFileIO.read(File(track.data)).audioHeader
        val enc = head.encodingType?.uppercase().orEmpty()
        parts += when {
            ext == "M4A" && "ALAC" in enc -> "ALAC"
            ext == "M4A" -> "AAC"
            else -> ext
        }
        val bits = head.bitsPerSample
        if (bits > 0 && (track.lossless || "ALAC" in enc)) parts += "$bits BIT"
        val rate = head.sampleRateAsNumber
        if (rate > 0) parts += khz(rate)
        val kbps = head.bitRateAsNumber
        if (kbps > 0) parts += "${count(kbps.toInt())} KBPS"
    } catch (_: Throwable) {
        parts.clear(); parts += ext
        track.bitrate?.toLongOrNull()?.let { if (it > 0) parts += "${count((it / 1000).toInt())} KBPS" }
    }
    parts.joinToString(" · ")
}.also { qualityCache[track.data] = it }

// ---------- the tags inside the file ----------

private val named = listOf(
    FieldKey.TITLE to "Title", FieldKey.ARTIST to "Artist", FieldKey.ALBUM to "Album", FieldKey.ALBUM_ARTIST to "Album artist",
    FieldKey.TRACK to "Track", FieldKey.DISC_NO to "Disc", FieldKey.YEAR to "Year", FieldKey.GENRE to "Genre", FieldKey.COMPOSER to "Composer",
)
// too long, not words, or codes for computers
private val unsaid = listOf("COVER_ART", "LYRICS", "MUSICBRAINZ", "ACOUSTID", "MUSICIP", "AMAZON", "_SORT", "SORT_", "URL_")

/** Everything written in the file about the song, exactly as written. Pictures, lyrics and database codes stay out. */
suspend fun tags(track: Track): List<Pair<String, String>> = withContext(Dispatchers.IO) {
    val tag = runCatching { AudioFileIO.read(File(track.data)).tag }.getOrNull()
    fun said(key: FieldKey) = runCatching { tag?.getAll(key) }.getOrNull().orEmpty().map { it.trim() }.filter { it.isNotEmpty() }.distinct().joinToString(", ")
    val found = if (tag == null) emptyList() else {
        val first = named.map { (key, name) -> name to said(key) }
        val rest = FieldKey.entries.filter { k -> named.none { it.first == k } && unsaid.none { it in k.name } }
            .map { (if (it == FieldKey.BPM) "BPM" else it.name.lowercase().replace('_', ' ').replaceFirstChar(Char::uppercase)) to said(it) }
        // FLAC and OGG allow any name at all: those are shown under the name they were given
        val own = ((tag as? FlacTag)?.vorbisCommentTag ?: tag as? VorbisCommentTag)?.fields?.asSequence().orEmpty()
            .filterIsInstance<TagTextField>().filter { f -> unsaid.none { it in f.id.uppercase() } && f.id != "METADATA_BLOCK_PICTURE" }
            .map { it.id.lowercase().replace('_', ' ').replaceFirstChar(Char::uppercase) to it.content.orEmpty().trim() }.toList()
        // the same thing under two names is said once; "0" of something says nothing
        val more = (rest + own).filter { r -> first.none { r.second in it.second.split(", ") || r.second == it.second } }.distinctBy { it.second }
        // the name and the artist already stand at the top, unless the file spells them differently
        (first.filter { it.second != track.name && it.second != track.who } + more).filter { it.second.isNotEmpty() && it.second != "0" }
    }
    // a file that can't be read still has what the phone knows
    found.ifEmpty {
        listOf("Title" to track.title, "Artist" to track.artist, "Album" to track.album, "Album artist" to track.albumArtist, "Track" to track.trackNumber, "Year" to track.year, "Genre" to track.genre)
            .mapNotNull { (k, v) -> v?.takeIf { it.isNotBlank() && it != "0" && it != "<unknown>" }?.let { k to it } }
    }
}

private fun khz(rate: Int): String {
    val k = rate / 1000.0
    return if (abs(k - k.toInt()) < 0.05) "${k.toInt()} KHZ" else "%.1f KHZ".format(Locale.ROOT, k)
}

// ---------- pinned albums and playlists ----------

class Pins(context: Context) {
    private val prefs = context.getSharedPreferences("yrs", Context.MODE_PRIVATE)
    private val _items = MutableStateFlow(prefs.getString("pins", "")!!.split('\n').filter { it.isNotEmpty() })
    val items = _items.asStateFlow()

    fun has(key: String) = key in _items.value
    fun toggle(key: String) {
        val now = _items.value.toMutableList()
        if (!now.remove(key)) { now.add(0, key); while (now.size > 6) now.removeAt(now.lastIndex) }
        _items.value = now
        prefs.edit().putString("pins", now.joinToString("\n")).apply()
    }
    fun rename(old: String, new: String) {
        val now = _items.value.map { if (it == old) new else it }
        _items.value = now
        prefs.edit().putString("pins", now.joinToString("\n")).apply()
    }

    companion object {
        fun album(name: String?) = "a:${name.orEmpty()}"
        fun list(name: String?) = "p:${name.orEmpty()}"
    }
}

// ---------- the empty sliver before a letter ----------

/**
 * Letters carry a little air on each side, so a big word looks further in than a small one
 * hung from the same margin. This is that air, left and right, in pixels.
 */
@Composable
fun bearing(text: String, style: TextStyle, font: Int): Pair<Float, Float> {
    val ctx = LocalContext.current
    val d = LocalDensity.current
    return remember(text, style.fontSize, font, d.density, d.fontScale) {
        if (text.isEmpty()) return@remember 0f to 0f
        val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
            textSize = with(d) { style.fontSize.toPx() }
            typeface = runCatching { androidx.core.content.res.ResourcesCompat.getFont(ctx, font) }.getOrNull()
            fontFeatureSettings = style.fontFeatureSettings
        }
        val box = android.graphics.Rect()
        // measured large, then scaled, so the answer is finer than a whole pixel
        paint.textSize *= 16f
        val first = text.substring(0, text.offsetByCodePoints(0, 1)); val last = text.substring(text.offsetByCodePoints(text.length, -1))
        paint.getTextBounds(first, 0, first.length, box); val left = box.left / 16f
        paint.getTextBounds(last, 0, last.length, box); val right = (paint.measureText(last) - box.right) / 16f
        val spacing = if (style.letterSpacing.isEm) style.letterSpacing.value * with(d) { style.fontSize.toPx() } else 0f
        left to right + spacing
    }
}
