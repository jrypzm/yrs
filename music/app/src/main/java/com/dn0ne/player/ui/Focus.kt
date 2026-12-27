// Pearl. Focus mode: the phone upright, one song. The cover runs from edge to edge, whole, and melts
// into a glow of its own colours that sinks into black.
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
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
                val here by rememberUpdatedState(t.uri == track.uri)
                Light(t, w, hh, state.isPlaying || !here)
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

private class Picture(val cover: ImageBitmap, val glow: ImageBitmap)

/** The middle square of a cover, as everywhere else in the app, and the glow made from its lower part. */
private fun picture(b: Bitmap, w: Int, high: Int, h: Int): Picture {
    val s = min(b.width, b.height)
    val square = if (b.width == b.height) b else Bitmap.createBitmap(b, (b.width - s) / 2, (b.height - s) / 2, s, s)
    // halved again and again, so every dot of the cover has its say
    var small = square
    while (small.width >= GLOW_FROM * 4) small = Bitmap.createScaledBitmap(small, small.width / 2, small.height / 2, true)
    small = Bitmap.createScaledBitmap(small, GLOW_FROM, GLOW_FROM, true)
    val p = IntArray(GLOW_FROM * GLOW_FROM)
    small.getPixels(p, 0, GLOW_FROM, 0, 0, GLOW_FROM, GLOW_FROM)
    // half the screen's dots are plenty for something this soft
    val gw = min(w / 2, 640); val gh = ((h - high * GLOW_TOP) * gw / w).roundToInt().coerceAtLeast(2)
    val out = glow(p, w.toFloat(), high.toFloat(), h.toFloat(), gw, gh)
    return Picture(square.asImageBitmap(), Bitmap.createBitmap(out, gw, gh, Bitmap.Config.ARGB_8888).asImageBitmap())
}

private val dusk = Array(21) { val k = it / 20f; k to Color.Black.copy(alpha = k * k * (3f - 2f * k)) }

/** Paused, the glow dims and waits. */
@Composable
internal fun Light(t: Track, w: Int, h: Int, playing: Boolean) {
    val ctx = LocalContext.current
    val d = LocalDensity.current
    // only a very wide screen cuts into the cover
    val high = min(w, (h * 0.62f).roundToInt())
    val top = high * GLOW_TOP
    val side = min(w, 1440)
    val picture by produceState<Picture?>(null, t.uri, w, h) {
        value = withContext(Dispatchers.IO) {
            val result = runCatching { SingletonImageLoader.get(ctx).execute(artRequest(ctx, t.art, side).allowHardware(false).build()) }.getOrNull()
            runCatching { (result as? SuccessResult)?.image?.toBitmap()?.let { picture(it, w, high, h) } }.getOrNull()
        }
    }
    val dim = remember { Animatable(if (playing) 0f else 1f) }
    LaunchedEffect(playing) { dim.animateTo(if (playing) 0f else 1f, tween(if (playing) 1100 else 700, easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f))) }
    val brush = remember(top, high) { Brush.verticalGradient(*dusk, startY = top, endY = high.toFloat()) }
    Box(Modifier.fillMaxSize()) {
        val p = picture
        if (p == null) {
            Art(t, high, Modifier.size(with(d) { w.toDp() }, with(d) { high.toDp() }))
            Box(Modifier.fillMaxSize().drawBehind { drawRect(brush) })
        } else {
            Box(
                Modifier.fillMaxSize().drawBehind {
                    val cut = (p.cover.height * (1f - high.toFloat() / w) / 2f).roundToInt()
                    drawImage(p.cover, IntOffset(0, cut), IntSize(p.cover.width, p.cover.height - 2 * cut), dstSize = IntSize(w, high), filterQuality = FilterQuality.High)
                    // drawn over the cover: see-through where it begins, solid where the cover ends
                    val y = top.roundToInt()
                    drawImage(p.glow, dstOffset = IntOffset(0, y), dstSize = IntSize(w, h - y), filterQuality = FilterQuality.Low)
                }
            )
            Box(Modifier.fillMaxSize().graphicsLayer { alpha = dim.value * 0.35f }.drawBehind { drawRect(brush) })
        }
    }
}
