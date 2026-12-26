// Pearl. The picture inside the song itself, and the one colour taken from it.
package com.dn0ne.player.ui

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.util.Size
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import coil3.ImageLoader
import coil3.asImage
import coil3.decode.DataSource
import coil3.decode.ImageSource
import coil3.fetch.FetchResult
import coil3.fetch.Fetcher
import coil3.fetch.ImageFetchResult
import coil3.fetch.SourceFetchResult
import coil3.imageLoader
import coil3.request.ImageRequest
import coil3.request.Options
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.size.pxOrElse
import coil3.toBitmap
import coil3.toCoilUri
import com.dn0ne.player.app.domain.track.Track
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okio.Buffer
import kotlin.math.atan2
import kotlin.math.cbrt
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.sin

/**
 * The phone keeps one picture per album, so songs without an album name can all end up wearing the same one.
 * This asks the song for its own picture first and only then falls back to the album's.
 */
data class SongArt(val song: Uri, val album: Uri, val changed: Long)

val Track.art: SongArt get() = SongArt(uri, coverArtUri, dateModified)

fun artRequest(ctx: Context, art: SongArt, px: Int): ImageRequest.Builder =
    ImageRequest.Builder(ctx).data(art).size(px.coerceAtLeast(1))
        .fetcherFactory(ArtFetcher.Factory, SongArt::class)
        .memoryCacheKey("${art.song}#${art.changed}#$px")

private class ArtFetcher(private val art: SongArt, private val options: Options, private val loader: ImageLoader) : Fetcher {
    override suspend fun fetch(): FetchResult? {
        val px = options.size.width.pxOrElse { 512 }
        // small ones come ready-made from the phone; the big one is worth opening the file for
        if (px > 400) inside()?.let { return it }
        thumbnail(px)?.let { return ImageFetchResult(it.asImage(), isSampled = true, dataSource = DataSource.DISK) }
        if (px <= 400) inside()?.let { return it }
        val album = loader.components.map(art.album.toCoilUri(), options)
        return loader.components.newFetcher(album, options, loader)?.first?.fetch()
    }

    private fun inside(): FetchResult? = runCatching {
        val file = MediaMetadataRetriever()
        try {
            file.setDataSource(options.context, art.song)
            file.embeddedPicture?.takeIf { it.isNotEmpty() }?.let {
                SourceFetchResult(ImageSource(Buffer().write(it), options.fileSystem), mimeType = null, dataSource = DataSource.DISK)
            }
        } finally {
            file.release()
        }
    }.getOrNull()

    private fun thumbnail(px: Int): Bitmap? =
        if (Build.VERSION.SDK_INT < 29) null
        else runCatching { options.context.contentResolver.loadThumbnail(art.song, Size(px, px), null) }.getOrNull()

    object Factory : Fetcher.Factory<SongArt> {
        override fun create(data: SongArt, options: Options, imageLoader: ImageLoader): Fetcher = ArtFetcher(data, options, imageLoader)
    }
}

// ---------- one colour from the cover ----------

private val accentCache = java.util.concurrent.ConcurrentHashMap<SongArt, Color>()

@Composable
fun rememberAccent(track: Track?, enabled: Boolean): State<Color> {
    val ctx = LocalContext.current
    val art = track?.art
    var target by remember { mutableStateOf(Ink.Accent) }
    LaunchedEffect(art, enabled) {
        target = if (!enabled || art == null) Ink.Accent else accentCache[art] ?: withContext(Dispatchers.IO) {
            val result = runCatching { ctx.imageLoader.execute(artRequest(ctx, art, 64).allowHardware(false).build()) }.getOrNull()
            (result as? SuccessResult)?.image?.toBitmap()?.let { pick(it) }?.also { accentCache[art] = it }
        } ?: Ink.Accent
    }
    return animateColorAsState(target, tween(700), label = "accent")
}

/** For covers with no colour at all: a black and white cover makes a black and white player. */
val Silver = Color(0xFFDCDCE0)

/**
 * Finds the hue the cover is really about, then gives it one fixed brightness, as an eye judges it. So every
 * song has its own colour, and all of them are equally easy to read on black.
 */
fun pick(bitmap: Bitmap): Color {
    val w = bitmap.width; val h = bitmap.height
    val px = IntArray(w * h); bitmap.getPixels(px, 0, w, 0, 0, w, h)
    val bins = 36
    val weight = DoubleArray(bins); val sumA = DoubleArray(bins); val sumB = DoubleArray(bins); val sumC = DoubleArray(bins)
    for (c in px) {
        val lab = lab(c)
        val chroma = hypot(lab[1], lab[2])
        // near black there is no colour to see, near grey there is none to take
        if (lab[0] < 0.2 || chroma < 0.013) continue
        val bin = (((Math.toDegrees(atan2(lab[2], lab[1])) + 360) % 360) / (360.0 / bins)).toInt().coerceIn(0, bins - 1)
        // squared, so a few vivid letters count for more than a whole dull shadow
        val k = (chroma - 0.008) * (chroma - 0.008)
        weight[bin] += k; sumA[bin] += lab[1] / chroma * k; sumB[bin] += lab[2] / chroma * k; sumC[bin] += chroma * k
    }
    fun near(of: DoubleArray, i: Int) = of[(i + bins - 1) % bins] + of[i] + of[(i + 1) % bins]
    val best = (0 until bins).maxByOrNull { near(weight, it) } ?: return Silver
    val total = near(weight, best)
    if (total < px.size * 0.00001) return Silver
    val hue = atan2(near(sumB, best), near(sumA, best))
    val chroma = (near(sumC, best) / total * 1.5).coerceIn(0.075, 0.17)
    return onBlack(hue, chroma)
}

private const val LIGHT = 0.77

/** The most colour up to [chroma] that a screen can show at this brightness. */
private fun onBlack(hue: Double, chroma: Double): Color {
    var c = chroma
    while (true) {
        val a = c * cos(hue); val b = c * sin(hue)
        val l = (LIGHT + 0.3963377774 * a + 0.2158037573 * b).pow(3)
        val m = (LIGHT - 0.1055613458 * a - 0.0638541728 * b).pow(3)
        val s = (LIGHT - 0.0894841775 * a - 1.2914855480 * b).pow(3)
        val r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        val g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        val u = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        if (c < 0.01 || (r in 0.0..1.0 && g in 0.0..1.0 && u in 0.0..1.0)) return Color(gamma(r), gamma(g), gamma(u))
        c -= 0.004
    }
}

private fun gamma(v: Double): Float = v.coerceIn(0.0, 1.0).let { if (it <= 0.0031308) 12.92 * it else 1.055 * it.pow(1 / 2.4) - 0.055 }.toFloat()

private val linear = DoubleArray(256) { i -> (i / 255.0).let { if (it <= 0.04045) it / 12.92 else ((it + 0.055) / 1.055).pow(2.4) } }

/** Colour as an eye sees it (OKLab): how light, then how far from grey. */
private fun lab(c: Int): DoubleArray {
    val r = linear[c shr 16 and 255]; val g = linear[c shr 8 and 255]; val b = linear[c and 255]
    val l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    val m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    val s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return doubleArrayOf(
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    )
}
