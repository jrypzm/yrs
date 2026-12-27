// Pearl. Focus mode: the phone upright, one song. The cover fills the screen from edge to edge, and its last line
// of light falls on down the glass until it is dark.
package com.dn0ne.player.ui

import android.graphics.Bitmap
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.SingletonImageLoader
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun Focus(ui: Ui, position: State<Long>) {
    val state by ui.calm.collectAsState()
    var last by remember { mutableStateOf(state.currentTrack) }
    state.currentTrack?.let { last = it }
    val track = last ?: run { LaunchedEffect(Unit) { ui.focus = false }; return }

    val scope = rememberCoroutineScope()
    val h = rememberHaptics()
    val d = LocalDensity.current
    val px = d.density
    val view = LocalView.current
    val playlists by ui.vm.playlists.collectAsState()
    val loved = playlists.firstOrNull { it.name == LOVED }?.trackList?.any { it.uri == track.uri } == true

    fun toggle() = ui.vm.onEvent(if (state.isPlaying) PlayerScreenEvent.OnPauseClick else PlayerScreenEvent.OnPlayClick)
    fun next() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToNextClick)
    fun previous() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToPreviousClick)
    fun leave() { ui.focus = false }
    fun jump(way: Int) {
        val player = ui.vm.player ?: return
        val end = (ui.vm.playbackState.value.currentTrack?.duration ?: return).toLong()
        h.click()
        ui.vm.onEvent(PlayerScreenEvent.OnSeekTo((player.currentPosition + way * 2_000L).coerceIn(0L, (end - 500L).coerceAtLeast(0L))))
    }
    val love by rememberUpdatedState {
        h.confirm()
        ui.vm.toggleLoved(track, playlists)
        ui.say(if (loved) "Removed from Loved" else "Added to Loved")
    }
    BackHandler { leave() }
    DisposableEffect(state.isPlaying) { view.keepScreenOn = state.isPlaying; onDispose { view.keepScreenOn = false } }

    // down leaves, sideways skips
    val pull = remember { Animatable(0f) }
    val swipe = remember { Animatable(0f) }
    val drag = rememberDraggableState { dy -> scope.launch { pull.snapTo((pull.value + dy).coerceAtLeast(0f)) } }

    // the same words for hours wear a screen: every minute they move by a hair
    var minute by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); minute++ } }
    val drift = listOf(0 to 0, 1 to 1, 2 to 0, 1 to -1, 0 to -2, -1 to -1, -2 to 0, -1 to 1)[minute % 8]

    BoxWithConstraints(
        Modifier.fillMaxSize().testTag("focus").background(Ink.Black)
            .draggable(drag, Orientation.Vertical, onDragStopped = { v ->
                if (pull.value > 80f * px || v > 900f) leave() else pull.animateTo(0f, spring(0.85f, 420f))
            })
            .pointerInput(Unit) {
                var total = 0f
                detectHorizontalDragGestures(
                    onDragStart = { total = 0f },
                    onDragEnd = {
                        val far = abs(total) > 72f * px
                        if (far) { h.click(); if (total < 0) next() else previous() }
                        scope.launch { swipe.animateTo(0f, spring(0.75f, 420f)) }
                    },
                    onDragCancel = { scope.launch { swipe.animateTo(0f, spring(0.75f, 420f)) } },
                ) { change, dx -> change.consume(); total += dx; scope.launch { swipe.snapTo(total * 0.3f) } }
            }
            // twice for two seconds, long to love: anywhere that is not a button
            .pointerInput(Unit) {
                detectTapGestures(onDoubleTap = { o -> jump(if (o.x < size.width / 2f) -1 else 1) }, onLongPress = { love() })
            }
    ) {
        val w = constraints.maxWidth; val hh = constraints.maxHeight
        val font = d.fontScale
        Box(
            Modifier.fillMaxSize().graphicsLayer {
                alpha = (1f - pull.value / (320f * px)).coerceIn(0f, 1f)
                translationY = pull.value * 0.5f
            }
        ) {
            AnimatedContent(
                track, contentKey = { it.uri }, label = "picture",
                transitionSpec = { fadeIn(tween(520)) togetherWith fadeOut(tween(520, 120)) },
            ) { t ->
                // a song on its way out keeps the light it had
                val kept = remember { floatArrayOf(0f) }
                val here by rememberUpdatedState(t.uri == track.uri)
                val gone = remember(t.uri) {
                    derivedStateOf {
                        if (here) kept[0] = ((position.value.toFloat() / t.duration.coerceAtLeast(1)).coerceIn(0f, 1f) * 1000f).roundToInt() / 1000f
                        kept[0]
                    }
                }
                Light(t, w, hh, state.isPlaying || !here, gone)
            }

            Box(
                Modifier.fillMaxSize()
                    .offset { IntOffset((drift.first * px).roundToInt(), (drift.second * px).roundToInt()) }
                    .graphicsLayer { translationX = swipe.value }
            ) {
                val left = 24f * px; val right = w - 24f * px; val half = MARK / 2f * px
                val times = hh - 80f * px; val line = times - (18.6f + 9.8f * font) * px
                val artist = line - 50f * px; val name = artist - (11f + 19f * font) * px
                val room = right - left - 48f * px
                val measurer = rememberTextMeasurer()
                AnimatedContent(
                    track, Modifier.fillMaxSize(), contentKey = { it.uri }, label = "words",
                    transitionSpec = { fadeIn(tween(260, 80)) togetherWith fadeOut(tween(120)) },
                ) { t ->
                    val large = Type.big.copy(fontSize = 34.sp, lineHeight = 38.sp)
                    val style = remember(t.name, room) { if (measurer.measure(t.name, large, maxLines = 1).size.width <= room) large else Type.big }
                    val who = Type.artist.copy(color = Soft)
                    Box(Modifier.fillMaxSize()) {
                        Txt(
                            t.name, style, maxLines = 2, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.spot(left - bearing(t.name, style, R.font.interdisplay_bold).first, name, last = true, room = room),
                        )
                        Txt(
                            t.who, who, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.spot(left - bearing(t.who, who, R.font.inter_medium).first, artist, room = room)
                                .semantics {
                                    contentDescription = t.who
                                    customActions = listOf(
                                        CustomAccessibilityAction(if (loved) "Remove from Loved" else "Love") { love(); true },
                                        CustomAccessibilityAction("Leave focus mode") { leave(); true },
                                    )
                                },
                        )
                    }
                }
                PlayPause(
                    state.isPlaying, 76.dp, (38f - MARK / 2f).dp, Modifier.middle(right - half, (name + artist) / 2f - 11f * px),
                    onNext = ::next, onPrevious = ::previous,
                ) { toggle() }
                Timeline(position, track.duration.toLong(), left, right, line, times, Type.time.copy(color = Soft)) { ui.vm.onEvent(PlayerScreenEvent.OnSeekTo(it)) }
            }
        }
        Toast(ui, 14.dp)
    }
}

/** Grey would sink into a coloured light; white you can see a little through does not. */
private val Soft = Color(0xA6FFFFFF)

private class Picture(val cover: ImageBitmap, val edge: ImageBitmap)

/** The middle square of a cover, as everywhere else in the app, and its last line, softened by a hair. */
private fun picture(b: Bitmap): Picture {
    val s = min(b.width, b.height)
    val square = if (b.width == b.height) b else Bitmap.createBitmap(b, (b.width - s) / 2, (b.height - s) / 2, s, s)
    val rows = min(2, s)
    val p = IntArray(s * rows)
    square.getPixels(p, 0, s, 0, s - rows, s, rows)
    val out = IntArray(s) { x ->
        var r = 0; var g = 0; var bl = 0; var n = 0
        for (j in 0 until rows) for (dx in -1..1) {
            val c = p[j * s + (x + dx).coerceIn(0, s - 1)]
            r += c shr 16 and 255; g += c shr 8 and 255; bl += c and 255; n++
        }
        (255 shl 24) or (r / n shl 16) or (g / n shl 8) or (bl / n)
    }
    return Picture(square.asImageBitmap(), Bitmap.createBitmap(out, s, 1, Bitmap.Config.ARGB_8888).asImageBitmap())
}

private val dusk = Array(21) { val k = it / 20f; k to Color.Black.copy(alpha = 1f - (1f - k) * (1f - k) * (1f + 0.35f * k)) }

/** [gone] is how much of the song is over: the light gets shorter with it. Paused, it draws back and waits. */
@Composable
internal fun Light(t: Track, w: Int, h: Int, playing: Boolean, gone: State<Float>) {
    val ctx = LocalContext.current
    val d = LocalDensity.current
    val high = min(w, (h * 0.52f).roundToInt())
    val side = min(w, 1440)
    val picture by produceState<Picture?>(null, t.uri) {
        value = withContext(Dispatchers.IO) {
            val result = runCatching { SingletonImageLoader.get(ctx).execute(artRequest(ctx, t.art, side).allowHardware(false).build()) }.getOrNull()
            runCatching { (result as? SuccessResult)?.image?.toBitmap()?.let { picture(it) } }.getOrNull()
        }
    }
    val fall = remember { Animatable(0f) }
    val there = picture != null
    LaunchedEffect(there, playing) {
        if (there) fall.animateTo(if (playing) 1f else 0.42f, tween(if (playing) 1100 else 700, easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f)))
    }
    Box(Modifier.fillMaxSize()) {
        val p = picture
        if (p == null) {
            Art(t, high, Modifier.size(with(d) { w.toDp() }, with(d) { high.toDp() }))
        } else {
            val brush = remember { Brush.verticalGradient(*dusk) }
            Box(
                Modifier.offset { IntOffset(0, high - 1) }.size(with(d) { w.toDp() }, with(d) { (h - high + 1).toDp() })
                    .graphicsLayer {
                        transformOrigin = TransformOrigin(0.5f, 0f)
                        scaleY = (fall.value * (1f - 0.6f * gone.value)).coerceAtLeast(0.001f)
                    }
                    .drawBehind {
                        // it stops just short, inside the black, so its own edge can never show as a line
                        drawImage(p.edge, dstSize = IntSize(size.width.roundToInt(), (size.height * 0.98f).roundToInt()), filterQuality = FilterQuality.Low)
                        drawRect(brush)
                    }
            )
            Box(
                Modifier.size(with(d) { w.toDp() }, with(d) { high.toDp() }).drawBehind {
                    // a screen that is not tall takes the lower part, where the light begins
                    val cut = (p.cover.height * (1f - high.toFloat() / w)).roundToInt()
                    drawImage(
                        p.cover, IntOffset(0, cut), IntSize(p.cover.width, p.cover.height - cut),
                        dstSize = IntSize(w, high), filterQuality = FilterQuality.High,
                    )
                }
            )
        }
    }
}
