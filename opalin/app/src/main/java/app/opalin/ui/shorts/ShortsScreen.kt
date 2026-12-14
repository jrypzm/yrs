package app.opalin.ui.shorts

import androidx.media3.common.C
import androidx.media3.common.AudioAttributes
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.Lifecycle
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.platform.LocalView
import app.opalin.data.AppSettings
import androidx.media3.datasource.DataSource
import androidx.media3.common.MediaItem
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.OpenInFull
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.ThumbDown
import androidx.compose.material.icons.outlined.ThumbUp
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.compose.ContentFrame
import app.opalin.container
import app.opalin.core.api.SearchFilter
import app.opalin.core.extra.Votes
import app.opalin.core.model.FeedPage
import app.opalin.core.model.VideoItem
import app.opalin.ui.LocalPlayer
import app.opalin.ui.LocalSettings
import app.opalin.ui.components.Message
import app.opalin.ui.feed.PagedFeed
import app.opalin.ui.player.compact
import coil3.compose.AsyncImage
import kotlinx.coroutines.async
import kotlinx.coroutines.launch

/**
 * Full-screen vertical Shorts. Uses its own small player so the main player (and whatever
 * is in the mini bar) is left alone; the main player pauses while Shorts are on screen.
 */
/** What the Shorts tab needs from the outside world; tests swap in fakes. */
@UnstableApi
class ShortsDeps(
    val loadPage: suspend (token: String?) -> FeedPage,
    /** The playable item for a Short, or null if it can't be played. */
    val streams: suspend (VideoItem) -> MediaItem?,
    val newPlayer: () -> ExoPlayer,
)

@UnstableApi
private fun defaultShortsDeps(ctx: Context, signedIn: Boolean, settings: AppSettings): ShortsDeps {
    val c = ctx.container
    return ShortsDeps(
        loadPage = { token ->
            // Signed in: the Shorts from the home feed first, then a Shorts search keeps it endless.
            if (token == null && signedIn) {
                val home = runCatching { c.youTube.home() }.getOrNull()?.items.orEmpty().filter { it.isShort }
                val more = c.youTube.search("shorts", SearchFilter.SHORTS)
                FeedPage(listOf(app.opalin.core.model.Shelf(null, (home + more.items).distinctBy { it.id }.filter(settings.filters::allows))), next = more.next)
            } else {
                val p = c.youTube.search("shorts", SearchFilter.SHORTS, token)
                FeedPage(listOf(app.opalin.core.model.Shelf(null, p.items.filter(settings.filters::allows))), next = p.next)
            }
        },
        streams = { v ->
            val set = runCatching { c.source(settings.source).load(v.id) }.getOrNull()
            set?.takeIf { it.isPlayable }?.let { c.player.buildItem(v, it, preferHdr = false, av1 = settings.av1, audioLang = settings.dubLanguage) }?.item
        },
        newPlayer = { shortsPlayer(ctx, c.player.dataSource) },
    )
}

/** The Shorts tab's own looping player. */
@UnstableApi
fun shortsPlayer(ctx: Context, dataSource: DataSource.Factory): ExoPlayer =
    ExoPlayer.Builder(ctx)
        .setMediaSourceFactory(DefaultMediaSourceFactory(dataSource))
        .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
        .setHandleAudioBecomingNoisy(true)
        .build().apply { repeatMode = Player.REPEAT_MODE_ONE }

/**
 * Full-screen vertical Shorts. Uses its own small player so the main player (and whatever
 * is in the mini bar) is left alone; the main player pauses while Shorts are on screen.
 */
@UnstableApi
@Composable
fun ShortsScreen(signedIn: Boolean, testDeps: ShortsDeps? = null) {
    val ctx = LocalContext.current
    val c = ctx.container
    val settings = LocalSettings.current
    val main = LocalPlayer.current
    val scope = rememberCoroutineScope()
    val deps = remember { testDeps ?: defaultShortsDeps(ctx, signedIn, settings) }
    val feed = remember { PagedFeed(scope, load = deps.loadPage) }
    LaunchedEffect(Unit) { if (!feed.loadedOnce) feed.refresh() }

    val player = remember { deps.newPlayer() }
    DisposableEffect(Unit) {
        if (main.video != null) c.player.exo.pause()
        onDispose { player.release() }
    }
    // Not in the media session, so no notification: never keep looping once the app is out of sight.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle) {
        val obs = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_STOP) player.pause() }
        lifecycle.addObserver(obs)
        onDispose { lifecycle.removeObserver(obs) }
    }
    // The screen stays on while a Short plays.
    val view = LocalView.current
    DisposableEffect(view) {
        view.keepScreenOn = true
        onDispose { view.keepScreenOn = false }
    }

    val items = feed.items
    val liveItems by rememberUpdatedState(items)
    if (items.isEmpty()) {
        Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
            when {
                feed.error != null -> Message(feed.error!!, "Try again") { feed.retry() }
                else -> CircularProgressIndicator(color = Color.White)
            }
        }
        return
    }

    val pager = rememberPagerState { items.size }
    var paused by remember { mutableStateOf(false) }
    val votes = remember { mutableStateMapOf<String, Votes>() }
    LaunchedEffect(pager) {
        snapshotFlow { pager.settledPage }.collect { page ->
            val all = liveItems // pages loaded after this effect started are included
            val v = all.getOrNull(page) ?: return@collect
            paused = false
            if (page >= all.size - 3 && feed.canLoadMore) feed.loadMore()
            player.stop()
            launch {
                val vj = async { runCatching { c.dislikes.get(v.id) }.getOrNull() }
                val item = deps.streams(v)
                if (item != null && pager.settledPage == page) {
                    player.setMediaItem(item)
                    player.prepare()
                    player.play()
                }
                vj.await()?.let { votes[v.id] = it }
            }
        }
    }

    VerticalPager(pager, Modifier.fillMaxSize().background(Color.Black), beyondViewportPageCount = 1, key = { items[it].id }) { page ->
        val v = items[page]
        val current = pager.settledPage == page
        Box(
            Modifier.fillMaxSize().pointerInput(v.id) {
                detectTapGestures(onTap = { if (current) { paused = !paused; if (paused) player.pause() else player.play() } })
            },
        ) {
            AsyncImage(v.thumb, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            if (current) ContentFrame(player = player, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            if (current && paused) Icon(Icons.Filled.PlayArrow, "Play", tint = Color.White.copy(alpha = 0.85f), modifier = Modifier.align(Alignment.Center).size(72.dp))
            Box(Modifier.fillMaxWidth().height(220.dp).align(Alignment.BottomCenter).background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.7f)))))
            Column(Modifier.align(Alignment.BottomStart).padding(start = 16.dp, end = 88.dp, bottom = 24.dp)) {
                Text(v.channel, color = Color.White, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.height(6.dp))
                Text(v.title, color = Color.White, maxLines = 3, overflow = TextOverflow.Ellipsis, fontSize = 14.sp)
            }
            Column(Modifier.align(Alignment.BottomEnd).padding(end = 10.dp, bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(18.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                val vt = votes[v.id]
                Side(Icons.Outlined.ThumbUp, vt?.likes?.let(::compact) ?: "Like") { if (c.auth.isSignedIn) c.appScope.launch { c.youTube.like(v.id) } }
                Side(Icons.Outlined.ThumbDown, vt?.dislikes?.let(::compact) ?: "Dislike") { if (c.auth.isSignedIn) c.appScope.launch { c.youTube.dislike(v.id) } }
                Side(Icons.Outlined.Share, "Share") {
                    ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://youtube.com/shorts/${v.id}"), null))
                }
                Side(Icons.Outlined.OpenInFull, "Open") { player.pause(); main.open(v) }
            }
        }
    }
}

@Composable
private fun Side(icon: ImageVector, label: String, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable(onClick = onClick).width(64.dp)) {
        Box(Modifier.size(44.dp).background(Color.Black.copy(alpha = 0.35f), androidx.compose.foundation.shape.CircleShape), contentAlignment = Alignment.Center) {
            Icon(icon, label, tint = Color.White)
        }
        Text(label, color = Color.White, fontSize = 12.sp, maxLines = 1)
    }
}

