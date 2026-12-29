// Pearl. Landscape mode: the phone on its side, on a stand. The cover and the song, nothing else.
package com.dn0ne.player.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun Stand(ui: Ui, position: State<Long>) {
    val state by ui.calm.collectAsState()
    var last by remember { mutableStateOf(state.currentTrack) }
    state.currentTrack?.let { last = it }
    val track = last ?: run { LaunchedEffect(Unit) { ui.stand = false }; return }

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
    fun leave() { ui.stand = false }
    BackHandler { leave() }

    // on a stand it is there to be looked at: awake while the music plays, free to sleep when it is paused
    DisposableEffect(state.isPlaying) { view.keepScreenOn = state.isPlaying; onDispose { view.keepScreenOn = false } }

    // the phone turns first, then the picture appears, so it is never seen squeezed upright
    val seen = remember { Animatable(0f) }
    var turned by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(900); turned = true }

    // down leaves, sideways skips
    val pull = remember { Animatable(0f) }
    val swipe = remember { Animatable(0f) }
    val drag = rememberDraggableState { dy -> scope.launch { pull.snapTo((pull.value + dy).coerceAtLeast(0f)) } }

    // the same picture for hours wears a screen: every minute it moves by a hair
    var minute by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); minute++ } }
    val drift = listOf(0 to 0, 1 to 1, 2 to 0, 1 to -1, 0 to -2, -1 to -1, -2 to 0, -1 to 1)[minute % 8]

    BoxWithConstraints(
        Modifier.fillMaxSize().testTag("stand").background(Ink.Black)
            .draggable(drag, Orientation.Vertical, onDragStopped = { v ->
                if (pull.value > 80f * px || v > 900f) leave() else pull.animateTo(0f, spring(0.85f, 420f))
            })
            .pointerInput(Unit) {
                var total = 0f; var caught = false
                detectHorizontalDragGestures(
                    onDragStart = { total = 0f; caught = false },
                    onDragEnd = {
                        val far = abs(total) > 72f * px
                        if (far) { h.skip(); if (total < 0) next() else previous() }
                        scope.launch { swipe.animateTo(0f, spring(0.75f, 420f)) }
                    },
                    onDragCancel = { scope.launch { swipe.animateTo(0f, spring(0.75f, 420f)) } },
                ) { change, dx -> change.consume(); total += dx; if ((abs(total) > 72f * px) != caught) { caught = !caught; h.caught(caught) }; scope.launch { swipe.snapTo(total * 0.3f) } }
            }
    ) {
        val w = constraints.maxWidth.toFloat(); val hh = constraints.maxHeight.toFloat()
        val ready = w > hh || turned
        LaunchedEffect(ready) { if (ready) seen.animateTo(1f, tween(420, 60)) }

        // the same room on both sides, whichever side the camera is on, so the picture stays in the middle
        val dir = LocalLayoutDirection.current
        val cut = WindowInsets.displayCutout
        val side = max(cut.getLeft(d, dir), cut.getRight(d, dir)) + 24f * px
        val room = w - 2 * side
        val tall = min(hh, room / 1.72f)
        val u = tall / 412f
        val cover = (tall * 0.72f).roundToInt()
        val gap = tall * 0.1f
        val words = min(tall * 1.12f, room - cover - gap)
        val x = ((w - cover - gap - words) / 2f).roundToInt(); val y = ((hh - cover) / 2f).roundToInt()
        val left = x + cover + gap; val right = left + words
        fun size(v: Float) = with(d) { (v * u).toSp() }

        Box(
            Modifier.fillMaxSize().graphicsLayer {
                alpha = seen.value * (1f - pull.value / (320f * px)).coerceIn(0f, 1f)
                translationX = drift.first * px; translationY = drift.second * px + pull.value * 0.5f
            }
        ) {
            Box(
                Modifier.offset { IntOffset(x, y) }.size(with(d) { cover.toDp() })
                    .graphicsLayer { translationX = swipe.value }
                    .clip(RoundedCornerShape(12.dp))
                    .pointerInput(Unit) {
                        detectTapGestures(onDoubleTap = { o ->
                            val player = ui.vm.player ?: return@detectTapGestures
                            val end = (ui.vm.playbackState.value.currentTrack?.duration ?: return@detectTapGestures).toLong()
                            val way = if (o.x < size.width / 2f) -1 else 1
                            h.jump(way)
                            ui.vm.onEvent(PlayerScreenEvent.OnSeekTo((player.currentPosition + way * 2_000L).coerceIn(0L, (end - 500L).coerceAtLeast(0L))))
                        })
                    }
            ) {
                AnimatedContent(
                    track, contentKey = { it.uri }, label = "cover",
                    transitionSpec = { fadeIn(tween(280)) togetherWith fadeOut(tween(280, 120)) },
                ) { t -> Art(t, cover, Modifier.fillMaxSize()) }
            }

            val bottom = (y + cover).toFloat()
            val line = bottom - 27f * u
            val mark = line - 50f * u
            AnimatedContent(
                track, Modifier.fillMaxSize(), contentKey = { it.uri }, label = "words",
                transitionSpec = { fadeIn(tween(260, 80)) togetherWith fadeOut(tween(120)) },
            ) { t -> Box(Modifier.fillMaxSize()) { Words(t, left, y.toFloat(), words, mark - 26f * u - y, u) } }
            PlayPause(
                state.isPlaying, 76.dp, 24.dp, Modifier.offset { IntOffset((left - 24f * px).roundToInt(), (mark - 38f * px).roundToInt()) },
                scale = 1.45f * tall / px / 412f, fromLeft = true, onNext = ::next, onPrevious = ::previous,
            ) { toggle() }
            Heart(loved, Modifier.middle(right - MARK / 2f * px, mark)) { h.love(!loved); ui.vm.toggleLoved(track, playlists) }
            Timeline(position, track.duration.toLong(), left, right, line, bottom, Type.time.copy(fontSize = size(15f))) { ui.vm.onEvent(PlayerScreenEvent.OnSeekTo(it)) }
            var quality by remember { mutableStateOf("") }
            LaunchedEffect(track.data) { quality = ""; quality = quality(track) }
            Txt(quality, Type.caps, maxLines = 1, modifier = Modifier.spot(w / 2f, hh - 20f * u, 0.5f))
        }
        Box(Modifier.fillMaxSize().offset(y = 12.dp)) { Toast(ui, 4.dp) }
    }
}

/** Record, name, artist. The name is as large as it can be and still be said whole. */
@Composable
private fun Words(t: Track, left: Float, top: Float, wide: Float, high: Float, u: Float) {
    val d = LocalDensity.current
    val measurer = rememberTextMeasurer()
    fun sp(v: Float) = with(d) { (v * u).toSp() }
    val big = remember(t.name, wide, high, u) {
        val styles = listOf(44f, 38f, 32f, 27f).map { Type.word.copy(fontSize = sp(it), lineHeight = sp(it * 1.04f), color = Ink.White) }
        styles.firstOrNull { s ->
            val r = measurer.measure(t.name, s, constraints = Constraints(maxWidth = wide.roundToInt().coerceAtLeast(1)))
            // a word is never broken in two for the sake of size
            r.lineCount <= 2 && (0 until r.lineCount - 1).all { t.name[r.getLineEnd(it, true).coerceAtMost(t.name.lastIndex)].isWhitespace() }
        } ?: styles.last()
    }
    val caps = Type.caps.copy(fontSize = sp(11.5f)); val who = Type.artist.copy(fontSize = sp(20f))
    val capsAir = bearing(t.record.uppercase(), caps, R.font.dmsans_semibold).first; val whoAir = bearing(t.who, who, R.font.dmsans_medium).first
    Box(Modifier.offset { IntOffset(left.roundToInt(), top.roundToInt()) }.width(with(d) { wide.toDp() }).height(with(d) { high.toDp() })) {
        if (t.album?.isNotBlank() == true) Txt(t.record.uppercase(), caps, Modifier.offset { IntOffset(-capsAir.roundToInt(), 0) }, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Column(Modifier.align(Alignment.CenterStart).offset(y = with(d) { (8f * u).toDp() }), verticalArrangement = Arrangement.spacedBy(with(d) { (8f * u).toDp() })) {
            val air = bearing(t.name, big, R.font.dmsans_title_bold).first
            Txt(t.name, big, Modifier.offset { IntOffset(-air.roundToInt(), 0) }, maxLines = 3, overflow = TextOverflow.Ellipsis)
            Txt(t.who, who, Modifier.offset { IntOffset(-whoAir.roundToInt(), 0) }, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}
