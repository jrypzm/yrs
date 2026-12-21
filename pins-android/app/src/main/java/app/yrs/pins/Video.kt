// Video plays right on the pin, not in a separate player. One player serves the whole app: it starts loading
// the moment a video pin opens (so tapping ▶ starts almost at once), reads through the app's own HTTP client
// with an on-phone cache (a replay never downloads twice), prefers the single MP4 file (one request) over HLS
// (three round trips before the first frame), and falls back to the other if one fails.

package app.yrs.pins

import android.os.SystemClock
import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.util.EventLogger
import androidx.media3.ui.compose.ContentFrame
import androidx.media3.ui.compose.SURFACE_TYPE_TEXTURE_VIEW
import kotlinx.coroutines.delay

@OptIn(UnstableApi::class)
object Video {
    private var exo: ExoPlayer? = null

    /** The pin whose video is loaded into the player, if any. */
    var owner by mutableStateOf<String?>(null); private set
    var playing by mutableStateOf(false); private set
    var buffering by mutableStateOf(false); private set
    /** The first picture of the video is on screen (until then the pin's own picture shows). */
    var started by mutableStateOf(false); private set
    var wantsPlay by mutableStateOf(false); private set
    var error by mutableStateOf<String?>(null); private set
    var muted by mutableStateOf(false); private set

    private var fallbacks: List<String> = emptyList()
    private var tapAt = 0L
    private var preparedAt = 0L

    fun player(): ExoPlayer = exo ?: build().also { exo = it }

    private fun build(): ExoPlayer {
        val ctx = app
        val cache = SimpleCache(ctx.cacheDir.resolve("video"), LeastRecentlyUsedCacheEvictor(300L shl 20), StandaloneDatabaseProvider(ctx))
        val http = OkHttpDataSource.Factory(Http.media).setUserAgent(Http.ua)
        val source = CacheDataSource.Factory().setCache(cache).setUpstreamDataSourceFactory(http)
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
        // start playing after half a second of video instead of the default 2.5 s
        val load = DefaultLoadControl.Builder().setBufferDurationsMs(2_000, 30_000, 500, 1_000)
            .setPrioritizeTimeOverSizeThresholds(true).build()
        // a modest first guess at the speed, so HLS starts on a small rendition and steps up
        val meter = DefaultBandwidthMeter.Builder(ctx).setInitialBitrateEstimate(1_500_000L).build()
        return ExoPlayer.Builder(ctx)
            .setMediaSourceFactory(DefaultMediaSourceFactory(source))
            .setLoadControl(load)
            .setBandwidthMeter(meter)
            .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
            .setHandleAudioBecomingNoisy(true)
            .build().apply {
                repeatMode = Player.REPEAT_MODE_ONE
                addAnalyticsListener(EventLogger("pins-video"))
                addListener(object : Player.Listener {
                    override fun onPlaybackStateChanged(state: Int) {
                        buffering = state == Player.STATE_BUFFERING
                        if (state == Player.STATE_READY && preparedAt > 0) {
                            Diag.log("Video ready to play ${Diag.ms(preparedAt)} ms after the pin opened"); preparedAt = 0
                        }
                    }
                    override fun onIsPlayingChanged(isPlaying: Boolean) { playing = isPlaying }
                    override fun onRenderedFirstFrame() {
                        started = true
                        if (tapAt > 0) { Diag.log("Video: ▶ tap → first frame ${Diag.ms(tapAt)} ms"); tapAt = 0 }
                    }
                    override fun onPlayerError(e: PlaybackException) {
                        Diag.log("Video error ${e.errorCodeName}: ${e.cause?.javaClass?.simpleName ?: ""} ${e.cause?.message?.take(80) ?: ""}")
                        val next = fallbacks.firstOrNull()
                        if (next != null) {
                            fallbacks = fallbacks.drop(1)
                            Diag.log("Video: trying ${if (next.contains(".m3u8")) "HLS" else "MP4"} instead")
                            setMediaItem(item(next)); prepare()
                        } else {
                            error = "This video didn't load. Tap to try again."
                            wantsPlay = false
                        }
                    }
                })
            }
    }

    private fun item(url: String): MediaItem = MediaItem.Builder().setUri(url)
        .setMimeType(if (url.contains(".m3u8")) MimeTypes.APPLICATION_M3U8 else MimeTypes.VIDEO_MP4).build()

    /** Where to play a pin from, best first: the one-file MP4, then HLS. */
    private fun sources(p: Pin): List<String> = listOfNotNull(p.videoFile, p.hlsURL, p.video).distinct()

    fun hasVideo(p: Pin) = p.isVideo && sources(p).isNotEmpty()

    /** Load a pin's video without playing it, so a tap on ▶ starts at once. */
    fun prepare(p: Pin) {
        if (owner == p.key) return
        val urls = sources(p); if (urls.isEmpty()) return
        fallbacks = urls.drop(1)
        owner = p.key; started = false; wantsPlay = false; error = null
        preparedAt = SystemClock.elapsedRealtime()
        player().apply { setMediaItem(item(urls[0])); playWhenReady = false; volume = if (muted) 0f else 1f; prepare() }
        Diag.log("Video loading (${if (urls[0].contains(".m3u8")) "HLS" else "MP4"}) from ${hostPath(urls[0])}")
    }

    fun toggle(p: Pin) {
        if (owner != p.key || error != null) { owner = null; prepare(p) }
        val pl = player()
        if (pl.isPlaying || wantsPlay) { pl.pause(); wantsPlay = false }
        else { if (!started) tapAt = SystemClock.elapsedRealtime(); wantsPlay = true; pl.play() }
    }

    fun pause() { exo?.pause(); wantsPlay = false }

    fun toggleMute() { muted = !muted; exo?.volume = if (muted) 0f else 1f }

    /** The pin left the screen: stop and free the decoder, unless another pin has taken the player since. */
    fun leave(key: String) {
        if (owner != key) return
        exo?.apply { stop(); clearMediaItems() }
        owner = null; started = false; playing = false; wantsPlay = false; buffering = false
    }

    fun progress(): Float {
        val pl = exo ?: return 0f
        val d = pl.duration; if (d <= 0 || d == C.TIME_UNSET) return 0f
        return (pl.currentPosition.toFloat() / d).coerceIn(0f, 1f)
    }
}

/**
 * The video, inside the pin's own rounded picture. The pin's picture stays until the first frame of video is
 * ready, so nothing flashes black. Tap to play or pause; the speaker mutes.
 */
@Composable
fun BoxScope.InlineVideo(p: Pin) {
    DisposableEffect(p.key) {
        // don't take the player from a video that is playing (e.g. the screen underneath during a back swipe)
        if (!Video.playing) Video.prepare(p)
        onDispose { Video.leave(p.key) }
    }
    // once the other video lets go of the player (its screen closed), load this one
    LaunchedEffect(Video.owner) { if (Video.owner == null) Video.prepare(p) }
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { Video.pause() }
    val mine = Video.owner == p.key
    if (mine) {
        ContentFrame(player = Video.player(), modifier = Modifier.fillMaxSize(), surfaceType = SURFACE_TYPE_TEXTURE_VIEW,
            contentScale = ContentScale.Fit, keepContentOnReset = true, shutter = { Box(Modifier.fillMaxSize()) })
    }
    Box(Modifier.fillMaxSize().clickable { Video.toggle(p) })
    val err = if (mine) Video.error else null
    when {
        err != null -> Text(err, color = Color.White, style = T.footnote,
            modifier = Modifier.align(Alignment.Center).background(Color(0xB3000000), CircleShape).padding(horizontal = 14.dp, vertical = 8.dp))
        mine && Video.wantsPlay && (Video.buffering || !Video.started) ->
            CircularProgressIndicator(color = Color.White, strokeWidth = 3.dp, modifier = Modifier.align(Alignment.Center).size(44.dp))
        !(mine && (Video.playing || Video.wantsPlay)) ->
            Box(Modifier.align(Alignment.Center).size(60.dp).background(Color(0x8C000000), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.PlayArrow, "Play", tint = Color.White, modifier = Modifier.size(36.dp))
            }
    }
    if (mine && Video.started) {
        Box(Modifier.align(Alignment.BottomEnd).padding(10.dp).size(34.dp).background(Color(0x8C000000), CircleShape)
            .clickable { Video.toggleMute() }, contentAlignment = Alignment.Center) {
            Icon(if (Video.muted) Icons.AutoMirrored.Filled.VolumeOff else Icons.AutoMirrored.Filled.VolumeUp,
                if (Video.muted) "Unmute" else "Mute", tint = Color.White, modifier = Modifier.size(19.dp))
        }
        var f by remember { mutableFloatStateOf(0f) }
        LaunchedEffect(Unit) { while (true) { f = Video.progress(); delay(100) } }
        Box(Modifier.align(Alignment.BottomStart).fillMaxWidth().height(3.dp).background(Color(0x40FFFFFF)))
        Box(Modifier.align(Alignment.BottomStart).fillMaxWidth(f).height(3.dp).background(Color.White))
    }
}
