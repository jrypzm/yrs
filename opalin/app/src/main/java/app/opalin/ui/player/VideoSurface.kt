package app.opalin.ui.player

import android.app.Activity
import android.media.AudioManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material.icons.outlined.BrightnessMedium
import androidx.compose.material.icons.outlined.ClosedCaption
import androidx.compose.material.icons.outlined.ClosedCaptionDisabled
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material.icons.outlined.FastForward
import androidx.compose.material.icons.outlined.FastRewind
import androidx.compose.material.icons.outlined.Fullscreen
import androidx.compose.material.icons.outlined.FullscreenExit
import androidx.compose.material.icons.outlined.PictureInPictureAlt
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.VolumeUp
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.compose.ContentFrame
import app.opalin.core.stream.Storyboard
import app.opalin.player.Gestures
import app.opalin.player.PlayerController
import app.opalin.player.SeekMath
import app.opalin.ui.theme.Opal
import coil3.compose.AsyncImage
import kotlinx.coroutines.delay

/** The video with its gestures and controls: shared by the watch screen and fullscreen. */
@UnstableApi
@Composable
fun VideoSurface(
    p: PlayerController,
    state: PlayerState,
    modifier: Modifier = Modifier,
    onOptions: () -> Unit,
    onCaptions: () -> Unit,
    onPip: () -> Unit,
) {
    val ctx = LocalContext.current
    val activity = ctx as? Activity
    var controls by remember { mutableStateOf(true) }
    var interacted by remember { mutableIntStateOf(0) }
    var fill by remember { mutableStateOf(false) }
    var seekFlash by remember { mutableStateOf<Long?>(null) }
    var levelHint by remember { mutableStateOf<Pair<ImageVector, Float>?>(null) }
    val audio = remember { ctx.getSystemService(AudioManager::class.java) }

    // The screen stays on while a video plays (ExoPlayer doesn't do this for a Compose surface).
    val view = LocalView.current
    DisposableEffect(view, p.keepAwake) {
        view.keepScreenOn = p.keepAwake
        onDispose { view.keepScreenOn = false }
    }

    // Controls fade out while playing; any touch brings them back.
    LaunchedEffect(controls, interacted, p.isPlaying) {
        if (controls && p.isPlaying) { delay(3_000); controls = false }
    }
    LaunchedEffect(seekFlash) { if (seekFlash != null) { delay(600); seekFlash = null } }
    LaunchedEffect(levelHint) { if (levelHint != null) { delay(900); levelHint = null } }

    BoxWithConstraints(modifier.background(Color.Black).clipToBounds()) {
        val widthPx = constraints.maxWidth.toFloat()
        val heightPx = constraints.maxHeight.toFloat()
        if (!p.audioOnly) {
            ContentFrame(
                player = p.exo,
                modifier = Modifier.fillMaxSize(),
                contentScale = if (fill) ContentScale.Crop else ContentScale.Fit,
                keepContentOnReset = true,
            )
        } else {
            state.video?.let { app.opalin.ui.components.Thumbnail(it, Modifier.fillMaxSize(), contentScale = ContentScale.Fit) }
        }

        // Gestures: tap toggles controls, double-tap sides seeks, swipe left/right edge for
        // brightness/volume, pinch to fill the screen.
        Box(
            Modifier.fillMaxSize()
                .pointerInput(Unit) {
                    detectTapGestures(
                        onTap = { controls = !controls; interacted++ },
                        onDoubleTap = { o ->
                            val d = Gestures.doubleTapSeek(o.x, size.width.toFloat())
                            if (d == 0L) p.togglePlay() else { p.seekBy(d); seekFlash = d }
                        },
                    )
                }
                .pointerInput(Unit) {
                    var left = true
                    var level = 0f
                    detectVerticalDragGestures(
                        onDragStart = { o ->
                            left = o.x < size.width / 2f
                            level = if (left) brightness(activity) else audio.let {
                                it.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() / it.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                            }
                        },
                        onVerticalDrag = { ch, dy ->
                            ch.consume()
                            level = Gestures.adjust(level, dy, size.height.toFloat())
                            if (left) {
                                activity?.window?.let { w -> w.attributes = w.attributes.apply { screenBrightness = level.coerceAtLeast(0.01f) } }
                                levelHint = Icons.Outlined.BrightnessMedium to level
                            } else {
                                val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                                audio.setStreamVolume(AudioManager.STREAM_MUSIC, (level * max).toInt(), 0)
                                levelHint = Icons.Outlined.VolumeUp to level
                            }
                        },
                    )
                }
                .pointerInput(Unit) {
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false)
                        var zoom = 1f
                        do {
                            val ev = awaitPointerEvent()
                            if (ev.changes.count { it.pressed } >= 2) {
                                zoom *= ev.calculateZoom()
                                ev.changes.forEach { it.consume() }
                            }
                        } while (ev.changes.any { it.pressed })
                        if (zoom > 1.15f) fill = true else if (zoom < 0.87f) fill = false
                    }
                },
        )

        if (p.cues.isNotEmpty()) {
            Text(
                p.cues,
                color = Color.White,
                fontSize = if (state.fullscreen) 20.sp else 15.sp,
                textAlign = TextAlign.Center,
                modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = if (controls) 56.dp else 16.dp, start = 24.dp, end = 24.dp)
                    .background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(4.dp)).padding(horizontal = 8.dp, vertical = 2.dp),
            )
        }

        seekFlash?.let { d ->
            Icon(
                if (d < 0) Icons.Outlined.FastRewind else Icons.Outlined.FastForward, null, tint = Color.White,
                modifier = Modifier.align(if (d < 0) Alignment.CenterStart else Alignment.CenterEnd).padding(horizontal = 48.dp).size(40.dp),
            )
        }
        levelHint?.let { (icon, lvl) ->
            Row(
                Modifier.align(Alignment.TopCenter).padding(top = 24.dp).background(Color.Black.copy(alpha = 0.6f), RoundedCornerShape(20.dp)).padding(horizontal = 14.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(icon, null, tint = Color.White, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Box(Modifier.width(100.dp).height(4.dp).background(Color.White.copy(alpha = 0.3f), CircleShape)) {
                    Box(Modifier.fillMaxWidth(lvl).height(4.dp).background(Opal.brush, CircleShape))
                }
            }
        }

        if (p.buffering || p.loading) CircularProgressIndicator(Modifier.align(Alignment.Center).size(44.dp), color = Color.White, strokeWidth = 3.dp)

        p.error?.let { err ->
            Column(Modifier.align(Alignment.Center).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Text(err, color = Color.White, textAlign = TextAlign.Center)
                TextButton(onClick = { p.retry() }) { Text("Try again", color = Opal.pearl) }
            }
        }

        p.skipPrompt?.let { seg ->
            TextButton(
                onClick = { p.skipNow() },
                modifier = Modifier.align(Alignment.BottomEnd).padding(end = 12.dp, bottom = if (controls) 60.dp else 16.dp)
                    .background(Color.Black.copy(alpha = 0.7f), RoundedCornerShape(8.dp)),
            ) { Text("Skip ${label(seg.category)}", color = Color.White) }
        }

        if (p.showStats) {
            Text(
                p.stats(), color = Color.White, fontSize = 11.sp, lineHeight = 14.sp,
                modifier = Modifier.align(Alignment.TopStart).padding(8.dp).background(Color.Black.copy(alpha = 0.65f), RoundedCornerShape(6.dp)).padding(8.dp),
            )
        }

        AnimatedVisibility(controls && !p.inPip, enter = fadeIn(), exit = fadeOut(), modifier = Modifier.fillMaxSize()) {
            Controls(p, state, widthPx, heightPx, onOptions, onCaptions, onPip, onInteract = { interacted++ })
        }
    }
}

@UnstableApi
@Composable
private fun Controls(
    p: PlayerController,
    state: PlayerState,
    widthPx: Float,
    heightPx: Float,
    onOptions: () -> Unit,
    onCaptions: () -> Unit,
    onPip: () -> Unit,
    onInteract: () -> Unit,
) {
    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.38f))) {
        Row(Modifier.fillMaxWidth().align(Alignment.TopCenter).padding(4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { if (state.fullscreen) state.fullscreen = false else state.collapse() }) {
                Icon(Icons.Outlined.ExpandMore, "Minimize", tint = Color.White)
            }
            Text(
                if (state.fullscreen) state.video?.title.orEmpty() else "",
                color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
            )
            IconButton(onClick = onPip) { Icon(Icons.Outlined.PictureInPictureAlt, "Picture in picture", tint = Color.White) }
            IconButton(onClick = { onInteract(); onCaptions() }) {
                Icon(if (p.captionLang != null) Icons.Outlined.ClosedCaption else Icons.Outlined.ClosedCaptionDisabled, "Captions", tint = Color.White)
            }
            IconButton(onClick = { onInteract(); onOptions() }) { Icon(Icons.Outlined.Settings, "Options", tint = Color.White) }
        }

        Row(Modifier.align(Alignment.Center), horizontalArrangement = Arrangement.spacedBy(36.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { onInteract(); p.previous() }) { Icon(Icons.Filled.SkipPrevious, "Previous", tint = Color.White, modifier = Modifier.size(32.dp)) }
            Box(
                Modifier.size(64.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.35f)).clickable { onInteract(); p.togglePlay() },
                contentAlignment = Alignment.Center,
            ) {
                Icon(if (p.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow, if (p.isPlaying) "Pause" else "Play", tint = Color.White, modifier = Modifier.size(40.dp))
            }
            IconButton(onClick = { onInteract(); p.next() }) { Icon(Icons.Filled.SkipNext, "Next", tint = Color.White, modifier = Modifier.size(32.dp)) }
        }

        Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 12.dp)) {
            SeekBar(p, widthPx, onInteract)
            Row(verticalAlignment = Alignment.CenterVertically) {
                val chapter = SeekMath.chapterAt(p.info?.chapters.orEmpty(), p.positionMs)
                Text(
                    "${SeekMath.format(p.positionMs)} / ${if (p.streams?.isLive == true) "LIVE" else SeekMath.format(p.durationMs)}" + (chapter?.let { "  ·  ${it.title}" } ?: ""),
                    color = Color.White, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
                )
                IconButton(onClick = { state.fullscreen = !state.fullscreen }) {
                    Icon(if (state.fullscreen) Icons.Outlined.FullscreenExit else Icons.Outlined.Fullscreen, "Fullscreen", tint = Color.White)
                }
            }
        }
    }
}

/** Seek bar with chapter ticks, SponsorBlock segments and a thumbnail preview while dragging. */
@UnstableApi
@Composable
private fun SeekBar(p: PlayerController, widthPx: Float, onInteract: () -> Unit) {
    var dragFrac by remember { mutableStateOf<Float?>(null) }
    var barWidth by remember { mutableFloatStateOf(1f) }
    val dur = p.durationMs.coerceAtLeast(1)
    val frac = dragFrac ?: (p.positionMs.toFloat() / dur)
    val density = LocalDensity.current

    Box(Modifier.fillMaxWidth().height(28.dp)) {
        dragFrac?.let { f ->
            val ms = (f * dur).toLong()
            val sb = p.streams?.storyboard
            Column(
                Modifier.align(Alignment.BottomStart)
                    .offset { IntOffset(((f * barWidth) - with(density) { 80.dp.toPx() }).toInt().coerceIn(0, (barWidth - with(density) { 160.dp.toPx() }).toInt().coerceAtLeast(0)), -with(density) { 30.dp.toPx() }.toInt()) },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                if (sb != null) StoryboardFrame(sb, ms)
                val ch = SeekMath.chapterAt(p.info?.chapters.orEmpty(), ms)
                Text((ch?.title?.let { "$it\n" } ?: "") + SeekMath.format(ms), color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center)
            }
        }
        Box(
            Modifier.fillMaxWidth().height(28.dp)
                .pointerInput(dur) {
                    barWidth = size.width.toFloat()
                    detectTapGestures { o -> onInteract(); p.seekTo(((o.x / size.width) * dur).toLong()) }
                }
                .pointerInput(dur) {
                    barWidth = size.width.toFloat()
                    detectHorizontalDragGestures(
                        onDragStart = { o -> dragFrac = (o.x / size.width).coerceIn(0f, 1f) },
                        onHorizontalDrag = { ch, dx ->
                            ch.consume(); onInteract()
                            val f = ((dragFrac ?: 0f) + dx / size.width).coerceIn(0f, 1f)
                            dragFrac = f
                            p.scrubTo((f * dur).toLong())
                        },
                        onDragEnd = { dragFrac?.let { p.endScrub((it * dur).toLong()) }; dragFrac = null },
                        onDragCancel = { dragFrac?.let { p.endScrub((it * dur).toLong()) }; dragFrac = null },
                    )
                },
            contentAlignment = Alignment.CenterStart,
        ) {
            val h = if (dragFrac != null) 6.dp else 3.dp
            Box(Modifier.fillMaxWidth().height(h).background(Color.White.copy(alpha = 0.25f), CircleShape))
            Box(Modifier.fillMaxWidth((p.bufferedMs.toFloat() / dur).coerceIn(0f, 1f)).height(h).background(Color.White.copy(alpha = 0.4f), CircleShape))
            p.segments.forEach { s ->
                Box(
                    Modifier.offset { IntOffset((s.startMs.toFloat() / dur * barWidth).toInt(), 0) }
                        .width(with(density) { ((s.endMs - s.startMs).toFloat() / dur * barWidth).coerceAtLeast(2f).toDp() })
                        .height(h).background(segmentColor(s.category)),
                )
            }
            Box(Modifier.fillMaxWidth(frac.coerceIn(0f, 1f)).height(h).background(Opal.brush, CircleShape))
            p.info?.chapters.orEmpty().drop(1).forEach { ch ->
                Box(Modifier.offset { IntOffset((ch.startMs.toFloat() / dur * barWidth).toInt(), 0) }.width(2.dp).height(h).background(Color.Black))
            }
            Box(
                Modifier.offset { IntOffset((frac.coerceIn(0f, 1f) * barWidth - with(density) { 6.dp.toPx() }).toInt(), 0) }
                    .size(12.dp).background(Color.White, CircleShape),
            )
        }
    }
}

@Composable
private fun StoryboardFrame(sb: Storyboard, ms: Long) {
    val (url, col, row) = sb.frameAt(ms)
    val density = LocalDensity.current
    val w = 160.dp
    val h = w * sb.height / sb.width.coerceAtLeast(1)
    val scale = with(density) { w.toPx() } / sb.width.coerceAtLeast(1)
    Box(Modifier.size(w, h).clip(RoundedCornerShape(6.dp)).background(Color.Black)) {
        AsyncImage(
            model = url, contentDescription = null, contentScale = ContentScale.FillBounds,
            modifier = Modifier.wrapContentSize(Alignment.TopStart, unbounded = true)
                .requiredSize(with(density) { (sb.width * sb.cols * scale).toDp() }, with(density) { (sb.height * sb.rows * scale).toDp() })
                .offset { IntOffset((-col * sb.width * scale).toInt(), (-row * sb.height * scale).toInt()) },
        )
    }
}

private fun brightness(a: Activity?): Float {
    val b = a?.window?.attributes?.screenBrightness ?: -1f
    return if (b < 0) 0.5f else b
}

fun label(category: String) = when (category) {
    "sponsor" -> "sponsor"
    "selfpromo" -> "self-promo"
    "interaction" -> "reminder"
    "intro" -> "intro"
    "outro" -> "outro"
    "preview" -> "preview"
    "music_offtopic" -> "non-music"
    "filler" -> "filler"
    else -> "segment"
}

private fun segmentColor(category: String) = when (category) {
    "sponsor" -> Color(0xFF00D400)
    "selfpromo" -> Color(0xFFFFFF00)
    "interaction" -> Color(0xFFCC00FF)
    "intro" -> Color(0xFF00FFFF)
    "outro" -> Color(0xFF0202ED)
    "preview" -> Color(0xFF008FD6)
    "music_offtopic" -> Color(0xFFFF9900)
    "filler" -> Color(0xFF7300FF)
    else -> Color.Gray
}
