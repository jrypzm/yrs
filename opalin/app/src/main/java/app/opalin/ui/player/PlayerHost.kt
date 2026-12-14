package app.opalin.ui.player

import android.app.Activity
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.rememberLazyListState
import app.opalin.ui.components.FeedCacheWindow
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.ThumbDown
import androidx.compose.material.icons.filled.ThumbUp
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.ThumbDown
import androidx.compose.material.icons.outlined.ThumbUp
import androidx.compose.material.icons.outlined.WatchLater
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.compose.ContentFrame
import app.opalin.container
import app.opalin.core.model.LikeStatus
import app.opalin.core.model.VideoItem
import app.opalin.download.Downloads
import app.opalin.player.PlayerController
import app.opalin.player.SeekMath
import app.opalin.ui.LocalNav
import app.opalin.ui.Screen
import app.opalin.ui.components.Avatar
import app.opalin.ui.components.VideoActionsSheet
import app.opalin.ui.components.VideoRow
import app.opalin.ui.components.toast
import app.opalin.ui.theme.Opal
import kotlinx.coroutines.launch

/** The full watch screen, shown over everything while a video is expanded. */
@UnstableApi
@Composable
fun PlayerHost(state: PlayerState) {
    val v = state.video ?: return
    if (!state.expanded) return
    val ctx = LocalContext.current
    val p = ctx.container.player
    val activity = ctx as? Activity
    val landscape = LocalConfiguration.current.orientation == Configuration.ORIENTATION_LANDSCAPE
    var sheet by remember { mutableStateOf<Sheet?>(null) }
    val pip = { activity?.let { a -> runCatching { a.enterPictureInPictureMode(PictureInPictureParams.Builder().build()) } }; Unit }

    // Fullscreen follows the video's shape: wide videos rotate to landscape, tall ones stay upright.
    val wide = p.exo.videoFormat?.let { it.width >= it.height } ?: true
    DisposableEffect(state.fullscreen, wide) {
        activity?.requestedOrientation = when {
            state.fullscreen && wide -> ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            else -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
        // Leaving the watch screen (minimize/close) must hand rotation back to the system.
        onDispose { activity?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED }
    }
    // Turning the phone sideways goes fullscreen, like the official app.
    SideEffect { if (landscape && !state.fullscreen && !p.inPip) state.fullscreen = true }

    val onOptions = { sheet = Sheet.OPTIONS }
    val onCaptions = { sheet = Sheet.CAPTIONS }

    if (p.inPip) {
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            ContentFrame(player = p.exo, modifier = Modifier.fillMaxSize(), keepContentOnReset = true)
        }
        return
    }

    if (state.fullscreen) {
        VideoSurface(p, state, Modifier.fillMaxSize(), onOptions, onCaptions, pip)
    } else {
        Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).statusBarsPadding()) {
            VideoSurface(p, state, Modifier.fillMaxWidth().aspectRatio(16f / 9f), onOptions, onCaptions, pip)
            WatchDetails(v, p, state, onComments = { sheet = Sheet.COMMENTS })
        }
    }

    when (sheet) {
        Sheet.OPTIONS -> OptionsSheet(p) { sheet = null }
        Sheet.CAPTIONS -> CaptionsSheet(p) { sheet = null }
        Sheet.COMMENTS -> CommentsSheet(p) { sheet = null }
        null -> {}
    }
}

private enum class Sheet { OPTIONS, CAPTIONS, COMMENTS }

@UnstableApi
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
private fun WatchDetails(v: VideoItem, p: PlayerController, state: PlayerState, onComments: () -> Unit) {
    val ctx = LocalContext.current
    val c = ctx.container
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    val info = p.info
    var expanded by rememberSaveable(v.id) { mutableStateOf(false) }
    var menuFor by remember { mutableStateOf<VideoItem?>(null) }
    val signedIn = c.auth.isSignedIn
    val needSignIn = { toast(ctx, "Sign in from Library to do this") }

    LazyColumn(Modifier.fillMaxSize(), state = rememberLazyListState(cacheWindow = FeedCacheWindow)) {
        item("title") {
            Column(Modifier.clickable { expanded = !expanded }.padding(horizontal = 16.dp, vertical = 12.dp)) {
                Text(info?.title ?: v.title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = if (expanded) 6 else 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(4.dp))
                Text(
                    listOfNotNull(info?.viewsText ?: v.viewsText, info?.dateText ?: v.publishedText).joinToString("  ·  "),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        item("channel") {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                val chId = info?.channelId ?: v.channelId
                Row(
                    Modifier.weight(1f).clip(RoundedCornerShape(8.dp)).clickable(enabled = chId != null) {
                        state.collapse(); chId?.let { nav.push(Screen.Channel(it)) }
                    },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Avatar(info?.avatar, 36)
                    Spacer(Modifier.width(10.dp))
                    Column {
                        Text(info?.channel ?: v.channel, style = MaterialTheme.typography.titleSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        info?.subscribersText?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                    }
                }
                if (p.account.subscribed) {
                    FilledTonalButton(onClick = { if (signedIn) p.toggleSubscribe() else needSignIn() }) { Text("Subscribed") }
                } else {
                    Button(onClick = { if (signedIn) p.toggleSubscribe() else needSignIn() }) { Text("Subscribe") }
                }
            }
        }
        item("actions") {
            LazyRow(contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    val liked = p.account.like == LikeStatus.LIKE
                    Pill(if (liked) Icons.Filled.ThumbUp else Icons.Outlined.ThumbUp, info?.likesText ?: p.votes?.likes?.let(::compact) ?: "Like") {
                        if (signedIn) p.toggleLike(false) else needSignIn()
                    }
                }
                item {
                    val disliked = p.account.like == LikeStatus.DISLIKE
                    Pill(if (disliked) Icons.Filled.ThumbDown else Icons.Outlined.ThumbDown, p.votes?.dislikes?.let(::compact) ?: "Dislike") {
                        if (signedIn) p.toggleLike(true) else needSignIn()
                    }
                }
                item {
                    Pill(Icons.Outlined.WatchLater, "Save") {
                        if (!signedIn) needSignIn() else scope.launch { toast(ctx, if (c.youTube.addToWatchLater(v.id)) "Saved to Watch later" else "Couldn't save") }
                    }
                }
                item { Pill(Icons.Outlined.Download, "Download") { Downloads.start(ctx, info?.let { v.copy(title = it.title, channel = it.channel) } ?: v); toast(ctx, "Download started") } }
                item {
                    Pill(Icons.Outlined.Share, "Share") {
                        val t = (p.positionMs / 1000).takeIf { it > 5 }?.let { "?t=$it" }.orEmpty()
                        ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://youtu.be/${v.id}$t"), null))
                    }
                }
            }
        }
        item("description") {
            Surface(
                color = MaterialTheme.colorScheme.surfaceVariant, shape = RoundedCornerShape(12.dp),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp).clickable { expanded = !expanded },
            ) {
                Column(Modifier.padding(12.dp)) {
                    Text(info?.description.orEmpty().ifBlank { if (info == null) "Loading…" else "No description" }, style = MaterialTheme.typography.bodySmall, maxLines = if (expanded) Int.MAX_VALUE else 3, overflow = TextOverflow.Ellipsis)
                    if (expanded && !info?.chapters.isNullOrEmpty()) {
                        Spacer(Modifier.height(10.dp))
                        Text("Chapters", style = MaterialTheme.typography.titleSmall)
                        info!!.chapters.forEach { ch ->
                            Row(Modifier.fillMaxWidth().clickable { p.seekTo(ch.startMs) }.padding(vertical = 6.dp)) {
                                Text(SeekMath.format(ch.startMs), style = MaterialTheme.typography.bodySmall, color = Opal.pearl, modifier = Modifier.width(64.dp))
                                Text(ch.title, style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                }
            }
        }
        if (info?.commentsToken != null) item("comments") {
            Surface(
                color = MaterialTheme.colorScheme.surfaceVariant, shape = RoundedCornerShape(12.dp),
                modifier = Modifier.fillMaxWidth().padding(12.dp).clickable(onClick = onComments),
            ) { Text("Comments", style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(12.dp)) }
        }
        if (state.queue.isNotEmpty()) {
            item("queueHeader") { Header("Playing next") }
            items(state.queue.toList(), key = { "q" + it.id }, contentType = { "video" }) { q ->
                VideoRow(q, onClick = { state.advance(q) }, onLongClick = { menuFor = q })
            }
        }
        val related = info?.related.orEmpty()
        if (related.isNotEmpty()) item("relHeader") { Header(if (p.settings.autoplay) "Up next" else "Related") }
        items(related, key = { "r" + it.id }, contentType = { "video" }) { r ->
            VideoRow(r, onClick = { state.advance(r) }, onLongClick = { menuFor = r })
        }
        item("end") { Spacer(Modifier.height(24.dp)) }
    }
    menuFor?.let { VideoActionsSheet(it) { menuFor = null } }
}

@Composable
private fun Header(text: String) {
    Text(text, style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(start = 16.dp, top = 16.dp, bottom = 4.dp))
}

@Composable
private fun Pill(icon: ImageVector, label: String, onClick: () -> Unit) {
    Surface(color = MaterialTheme.colorScheme.surfaceVariant, shape = RoundedCornerShape(50), modifier = Modifier.clip(RoundedCornerShape(50)).clickable(onClick = onClick)) {
        Row(Modifier.padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(6.dp))
            Text(label, style = MaterialTheme.typography.labelLarge)
        }
    }
}

fun compact(n: Long): String = when {
    n >= 1_000_000_000 -> "%.1fB".format(n / 1e9).replace(".0B", "B")
    n >= 1_000_000 -> "%.1fM".format(n / 1e6).replace(".0M", "M")
    n >= 1_000 -> "%.1fK".format(n / 1e3).replace(".0K", "K")
    else -> n.toString()
}

/** The bar above the tabs while something plays in the background of browsing. */
@UnstableApi
@Composable
fun MiniPlayer(state: PlayerState) {
    val v = state.video ?: return
    if (state.expanded) return
    val p = LocalContext.current.container.player
    Surface(color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.fillMaxWidth().clickable { state.expand() }) {
        Column {
            Box(Modifier.fillMaxWidth().height(2.dp)) {
                Box(Modifier.fillMaxWidth((p.positionMs.toFloat() / p.durationMs.coerceAtLeast(1)).coerceIn(0f, 1f)).height(2.dp).background(Opal.brush))
            }
            Row(Modifier.height(60.dp).padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(107.dp).height(60.dp).background(Color.Black)) {
                    if (!p.audioOnly) ContentFrame(player = p.exo, modifier = Modifier.fillMaxSize(), keepContentOnReset = true)
                }
                Column(Modifier.weight(1f).padding(horizontal = 10.dp)) {
                    Text(p.info?.title ?: v.title, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(p.info?.channel ?: v.channel, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                }
                IconButton(onClick = { p.togglePlay() }) { Icon(if (p.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow, if (p.isPlaying) "Pause" else "Play") }
                IconButton(onClick = { state.close() }) { Icon(Icons.Outlined.Close, "Close") }
            }
        }
    }
}
