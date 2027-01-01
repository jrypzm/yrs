// Pearl: modified from Lotus by dn0ne (GPL-3.0).
// The playing strip and the player are one surface. Drag it, tap it, fling it: the cover
// travels from the strip to the middle of the screen and back, on a spring.
package com.dn0ne.player.ui

import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.graphics.TransformOrigin
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.SwipeToDismissBoxState
import androidx.compose.material3.SwipeToDismissBoxDefaults
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import coil3.compose.AsyncImage
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

// ---------- time that moves only while someone is looking ----------

/**
 * The player reports the moment a few times a second, always a little early or late. Following those
 * reports directly makes a line that hesitates. This runs its own clock, one step per frame, and leans
 * toward the reports so gently that the line never stops, jumps or goes back; only a real seek moves it at once.
 */
class SmoothClock {
    private var anchor = 0L
    private var anchorAt = 0L
    private var shown = 0.0
    private var last = 0L

    fun report(position: Long, now: Long) { anchor = position; anchorAt = now }

    fun hold(position: Long, now: Long): Long { report(position, now); shown = position.toDouble(); last = now; return position }

    fun frame(now: Long): Long {
        val target = anchor + (now - anchorAt) / 1e6
        val step = ((now - last) / 1e6).coerceAtLeast(0.0); last = now
        val next = shown + step
        val off = target - next
        // while it catches up, never more than a twelfth faster or slower than the song
        shown = if (kotlin.math.abs(off) > 450 || step > 450) target else next + (off * 0.0015 * step).coerceIn(-0.08 * step, 0.08 * step)
        return shown.toLong()
    }
}

private enum class Line { Hidden, Strip, Open, Lit }

@Composable
fun rememberPosition(ui: Ui): State<Long> {
    val out = remember { mutableLongStateOf(0L) }
    LaunchedEffect(ui) {
        val clock = SmoothClock()
        launch {
            ui.vm.playbackState.collect { s ->
                val now = System.nanoTime()
                if (s.isPlaying) clock.report(s.position, now) else out.longValue = clock.hold(s.position, now)
            }
        }
        // The line creeps: a few pixels a second. In the open player it goes along with the light; without the light thirty
        // steps are plenty, and four for the hair-thin line on the strip. Hidden or paused, nothing is drawn.
        combine(
            ui.calm.map { it.isPlaying }.distinctUntilChanged(),
            snapshotFlow { if (ui.full != Full.Off) Line.Open else if (ui.layer != Layer.None) Line.Hidden else if (ui.expand.value > 0f) Line.Open else Line.Strip }.combine(snapshotFlow { ui.lit }) { line, lit -> if (line == Line.Open && lit) Line.Lit else line },
        ) { playing, line -> if (playing) line else Line.Hidden }.distinctUntilChanged().collectLatest { line ->
            if (line == Line.Lit) {
                try { ui.tick = { now -> out.longValue = clock.frame(now) }; awaitCancellation() } finally { ui.tick = null }
            } else if (line != Line.Hidden) while (true) {
                withFrameNanos { now -> out.longValue = clock.frame(now) }
                delay(if (line == Line.Open && !Saver.on) 28L else 235L)
            }
        }
    }
    return out
}

/** The art at a fixed request size, so a growing cover never asks for a new image mid-flight. */
@Composable
fun Art(track: Track, px: Int, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current
    Box(modifier.background(Ink.Tile), contentAlignment = Alignment.Center) {
        BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            val size = with(LocalDensity.current) { (constraints.maxWidth * 0.42f).toSp() }
            Txt(
                track.record.firstOrNull { it.isLetterOrDigit() }?.uppercase() ?: "♪",
                Type.word.copy(fontSize = size, color = Color(0xFF3A3A3C)), maxLines = 1,
            )
        }
        val request = remember(track.art, px) {
            artRequest(ctx, track.art, px).build()
        }
        AsyncImage(request, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

// ---------- where everything sits ----------

/** Every place on the open player, in pixels. The gaps between the five blocks are always equal. */
private class Spots(
    val cover: Float, val coverX: Float, val coverY: Float, val left: Float, val right: Float,
    val mark: Float, val title: Float, val artist: Float, val line: Float, val times: Float, val words: Float, val row: Float, val foot: Float,
    /** Upright, the cover goes from edge to edge and melts into black; the words lie on what is left of it. */
    val melts: Boolean = false,
)

private fun spots(w: Float, h: Float, top: Float, nav: Float, px: Float, font: Float, boxed: Boolean): Spots {
    val area = (h - top - nav) / px
    val wide = w / px
    val titles = 46.7f * font; val clock = 19.5f + 9.8f * font; val row = 16.3f * max(1f, font); val foot = 7.7f * font
    val head = 34f; val end = 19.9f
    fun build(cover: Float, cx: Float, cy: Float, l: Float, r: Float, from: Float, gap: Float): Spots {
        val y = { v: Float -> top + v * px }
        val artist = from + titles
        val line = artist + gap + 1f
        val times = line - 1f + clock
        val middle = times + gap + row / 2f
        return Spots(
            cover * px, cx * px, y(cy), l * px, r * px,
            mark = y(from + titles / 2f), title = y(from + 18.9f * font), artist = y(artist), line = y(line), times = y(times),
            words = y(middle + 4.9f * font), row = y(middle), foot = y(area - end),
        )
    }
    if (wide > area) {
        // on its side, or a tablet: the cover to the left, everything else beside it
        val cover = min(area - 78f, wide / 2f - 44f).coerceAtLeast(96f)
        val l = 24f + cover + 40f; val r = min(l + 480f, wide - 24f)
        val block = titles + clock + row
        val gap = ((area - 60f - end - foot - block) / 4f).coerceIn(10f, 64f)
        return build(cover, 24f, 58f + (area - 78f - cover) / 2f, l, r, 48f + (area - 48f - end - foot - block - 2 * gap) / 2f, gap)
    }
    if (h >= w * 1.5f && !boxed) {
        // everything hangs from the bottom edge; a taller screen gives each step a little more
        val k = ((h / px - wide) / 428f).coerceIn(0.72f, 1.14f)
        val base = area - end
        val middle = base - 72f * k
        val times = middle - row / 2f - 60f * k
        val line = times - clock
        val artist = line - 40f * k
        val y = { v: Float -> top + v * px }
        return Spots(
            w, 0f, 0f, 24f * px, w - 24f * px, mark = y(artist - titles / 2f), title = y(artist - titles + 18.9f * font), artist = y(artist), line = y(line), times = y(times),
            words = y(middle + 4.9f * font), row = y(middle), foot = y(base), melts = true,
        )
    }
    val rest = area - head - titles - clock - row - foot - end
    val cover = min(wide - 48f, rest - 5 * 30f).coerceAtLeast(120f)
    val gap = max(8f, (rest - cover) / 5f)
    return build(cover, (wide - cover) / 2f, head + gap, 24f, wide - 24f, head + 2 * gap + cover, gap)
}

/** Puts words by their baseline: [anchor] 0 hangs them from the left at [x], 1 from the right, 0.5 from the middle. */
internal fun Modifier.spot(x: Float, baseline: Float, anchor: Float = 0f, last: Boolean = false, room: Float = Float.MAX_VALUE) = layout { m, c ->
    val p = m.measure(Constraints(maxWidth = min(c.maxWidth.toFloat(), room).toInt().coerceAtLeast(0)))
    val b = p[if (last) LastBaseline else FirstBaseline].let { if (it == AlignmentLine.Unspecified) p.height else it }
    layout(c.maxWidth, c.maxHeight) { p.place((x - p.width * anchor).roundToInt(), (baseline - b).roundToInt()) }
}

/** Puts a thing with its middle at a point. */
internal fun Modifier.middle(x: Float, y: Float) = layout { m, c ->
    val p = m.measure(Constraints())
    layout(c.maxWidth, c.maxHeight) { p.place((x - p.width / 2f).roundToInt(), (y - p.height / 2f).roundToInt()) }
}

@Composable
fun PlayerLayer(ui: Ui, position: State<Long>, sideways: Boolean = false, whole: IntSize = IntSize.Zero) {
    val state by ui.calm.collectAsState()
    var last by remember { mutableStateOf<Track?>(null) }
    state.currentTrack?.let { last = it }
    val track = last ?: return
    val present = state.currentTrack != null
    val shown by animateFloatAsState(if (present) 1f else 0f, spring(0.9f, 320f), label = "shown")
    if (!present && shown == 0f) return

    val scope = rememberCoroutineScope()
    val h = rememberHaptics()
    val d = LocalDensity.current
    val accent = LocalAccent.current
    val playlists by ui.vm.playlists.collectAsState()
    // when the queue runs out, the next song starts from the strip again
    LaunchedEffect(present) { if (!present) { ui.layer = Layer.None; ui.expand.snapTo(0f) } }
    val loved = playlists.firstOrNull { it.name == LOVED }?.trackList?.any { it.uri == track.uri } == true

    fun toggle() = ui.vm.onEvent(if (state.isPlaying) PlayerScreenEvent.OnPauseClick else PlayerScreenEvent.OnPlayClick)
    fun next() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToNextClick)
    fun previous() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToPreviousClick)

    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = constraints.maxWidth.toFloat()
        val hh = constraints.maxHeight.toFloat()
        val top = WindowInsets.statusBars.getTop(d).toFloat()
        val nav = WindowInsets.navigationBars.getBottom(d).toFloat()
        val px = d.density
        val at = remember(w, hh, top, nav, px, d.fontScale, Saver.on) { spots(w, hh, top, nav, px, d.fontScale, Saver.on) }
        val stripH = 72f * px + nav
        val stripTop = hh - stripH
        val artS = 50f * px; val artX = 24f * px; val artY = stripTop + 11f * px
        val range = (stripTop - top).coerceAtLeast(1f)
        val f = { ui.expand.value }
        val sink = { (1f - shown) * stripH }
        val up by remember { derivedStateOf { ui.expand.value > 0f } }
        // on its side the player is another picture: see [Side]
        val open = up && !sideways

        fun go(target: Float, v: Float = 0f) {
            scope.launch { ui.expand.animateTo(target, spring(dampingRatio = 0.86f, stiffness = 300f), initialVelocity = v) }
        }
        fun settle(v: Float) {
            val target = when {
                v < -650f -> 1f
                v > 650f -> 0f
                else -> if (f() > 0.5f) 1f else 0f
            }
            go(target, -v / range)
        }
        val drag = rememberDraggableState { dy -> scope.launch { ui.expand.snapTo((ui.expand.value - dy / range).coerceIn(0f, 1f)) } }

        // sideways: skip, with the thing you dragged following your finger
        val swipe = remember { Animatable(0f) }
        val skip = Modifier.pointerInput(Unit) {
            var total = 0f; var caught = false
            detectHorizontalDragGestures(
                onDragStart = { total = 0f; caught = false },
                onDragEnd = {
                    val far = abs(total) > 72f * px
                    if (far) { h.skip(); if (total < 0) next() else previous() }
                    scope.launch {
                        if (far) swipe.snapTo(-swipe.value.coerceIn(-60f * px, 60f * px) * 0.6f)
                        swipe.animateTo(0f, spring(0.75f, 420f))
                    }
                },
                onDragCancel = { scope.launch { swipe.animateTo(0f, spring(0.75f, 420f)) } },
            ) { change, dx ->
                change.consume(); total += dx
                if ((abs(total) > 72f * px) != caught) { caught = !caught; h.caught(caught) }
                scope.launch { swipe.snapTo(total * 0.45f) }
            }
        }

        // 1. the surface: a black sheet that rises from the strip to the whole screen
        Box(
            Modifier
                .fillMaxSize()
                .layout { m, c ->
                    val y = (lerp(stripTop, 0f, f()) + sink()).roundToInt().coerceIn(0, c.maxHeight)
                    val p = m.measure(Constraints.fixed(c.maxWidth, c.maxHeight - y))
                    layout(c.maxWidth, c.maxHeight) { p.place(0, y) }
                }
                .background(Ink.Black)
                .drawBehind {
                    val a = (1f - f() * 4f).coerceIn(0f, 1f)
                    if (a > 0f) {
                        drawRect(Ink.Rail, size = Size(size.width, px), alpha = a)
                        val p = (position.value.toFloat() / track.duration.coerceAtLeast(1)).coerceIn(0f, 1f)
                        drawRect(accent, size = Size(size.width * p, px), alpha = a)
                    }
                }
                .draggable(drag, Orientation.Vertical, onDragStopped = { settle(it) })
        ) {
            // the strip, on the same columns as the songs above it
            Row(
                Modifier
                    .fillMaxWidth()
                    .height(72.dp)
                    .graphicsLayer { alpha = (1f - f() * 3.5f).coerceIn(0f, 1f) }
                    .then(skip)
                    .semantics { contentDescription = "Now playing, ${track.name}. Open player" }
                    .press { h.open(); go(1f) }
                    .padding(start = 90.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                AnimatedContent(
                    track, Modifier.weight(1f).graphicsLayer { translationX = swipe.value },
                    transitionSpec = { (fadeIn(tween(220, 60)) togetherWith fadeOut(tween(120))) },
                    contentKey = { it.uri }, label = "strip",
                ) { t ->
                    Column {
                        Txt(t.name, Type.title.copy(fontSize = 15.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Spacer(Modifier.height(3.dp))
                        Txt(t.who, Type.sub.copy(fontSize = 13.sp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
                PlayPause(state.isPlaying, 72.dp, 24.dp, scale = 0.75f, onNext = ::next, onPrevious = ::previous) { toggle() }
            }
        }

        // the cover, the one thing that travels: upright it lies under the words and melts, otherwise it stands beside them
        val coverPx = at.cover.roundToInt()
        val big by remember { derivedStateOf { ui.expand.value > 0.5f } }
        val hint = remember { Animatable(0f) }
        var side by remember { mutableIntStateOf(1) }
        fun jump(way: Int) {
            val player = ui.vm.player ?: return
            val end = (ui.vm.playbackState.value.currentTrack?.duration ?: return).toLong()
            h.jump(way)
            // never past the end: that would skip to the next song
            ui.vm.onEvent(PlayerScreenEvent.OnSeekTo((player.currentPosition + way * 2_000L).coerceIn(0L, (end - 500L).coerceAtLeast(0L))))
            side = way
            scope.launch { hint.snapTo(1f); hint.animateTo(0f, tween(420, 260)) }
        }
        val cover: @Composable () -> Unit = {
            Box(
                Modifier
                    .fillMaxSize()
                    .layout { m, c ->
                        val k = if (sideways) 0f else f()
                        val s = lerp(artS, at.cover, k).roundToInt()
                        val p = m.measure(Constraints.fixed(s, s))
                        layout(c.maxWidth, c.maxHeight) {
                            p.place(lerp(artX, at.coverX, k).roundToInt(), (lerp(artY, at.coverY, k) + sink()).roundToInt())
                        }
                    }
                    .graphicsLayer {
                        val k = if (sideways) 0f else f()
                        shape = RoundedCornerShape((if (at.melts) 7f * (1f - k) else lerp(7f, 12f, k)).coerceAtLeast(0f) * px)
                        clip = true
                        translationX = swipe.value * if (k > 0.5f && !at.melts) 1.4f else 0f
                        if (at.melts) alpha = 1f - ((k - 0.62f) / 0.38f).coerceIn(0f, 1f)
                    }
                    .then(skip)
                    .draggable(drag, Orientation.Vertical, onDragStopped = { settle(it) })
                    .pointerInput(big) {
                        // small, it opens at once; only the big cover waits to see if a second tap comes
                        if (!big) detectTapGestures { h.open(); go(1f) }
                        else detectTapGestures(onDoubleTap = { o -> jump(if (o.x < size.width / 2f) -1 else 1) })
                    }
                    .semantics {
                        if (big) customActions = listOf(
                            CustomAccessibilityAction("Forward 2 seconds") { jump(1); true },
                            CustomAccessibilityAction("Back 2 seconds") { jump(-1); true },
                        )
                    }
            ) {
                AnimatedContent(
                    track, contentKey = { it.uri }, label = "cover",
                    transitionSpec = { fadeIn(tween(280)) togetherWith fadeOut(tween(280, 120)) },
                ) { t -> Art(t, coverPx, Modifier.fillMaxSize()) }
                if (!at.melts) Way(hint.value, side)
            }
        }

        // 2. what the cover becomes: it grows with it, and only inside the rising sheet
        val here = LocalContext.current
        // made a moment after a song begins, so that it is there when the player opens
        if (!Saver.on) LaunchedEffect(track.uri, w, hh, sideways, whole) {
            delay(500)
            if (sideways) Melted.make(here, track, whole.width, whole.height, true, true) else if (at.melts) Melted.make(here, track, w.roundToInt(), hh.roundToInt(), true, false)
        }
        if (at.melts || sideways) {
            val owner = LocalLifecycleOwner.current
            DisposableEffect(owner) {
                val look = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_STOP) Melted.forget() }
                owner.lifecycle.addObserver(look); onDispose { owner.lifecycle.removeObserver(look) }
            }
            if (open && at.melts) Box(
                Modifier.fillMaxSize().drawWithContent { clipRect(top = (lerp(stripTop, 0f, f()) + sink()).coerceAtLeast(0f)) { this@drawWithContent.drawContent() } }
            ) {
                AnimatedContent(
                    pictured(ui, track, w.roundToInt(), hh.roundToInt(), false), contentKey = { it.uri }, label = "melt",
                    transitionSpec = { fadeIn(tween(420)) togetherWith fadeOut(tween(420, 160)) },
                    modifier = Modifier.fillMaxSize().graphicsLayer {
                        val v = f(); val s = lerp(artS, w, v) / w
                        // pulled sideways it gives way a little, and is that much larger, so no edge ever shows
                        val pull = swipe.value * 0.55f * v; val more = 1f + 2f * abs(pull) / w
                        transformOrigin = TransformOrigin(0.5f, 0f)
                        scaleX = s * more; scaleY = s * more
                        translationX = lerp(artX, 0f, v) - (w - w * s) / 2f + pull; translationY = lerp(artY, 0f, v) + sink()
                        alpha = ((v - 0.12f) / 0.5f).coerceIn(0f, 1f)
                    }.drawWithContent {
                        drawContent()
                        // on its way it is narrower than the sheet: its sides are soft until they meet the edges
                        val soft = ((1f - f()) * 0.9f).coerceIn(0f, 0.34f)
                        if (soft > 0f) drawRect(Brush.horizontalGradient(0f to Color.Black, soft to Color.Transparent, 1f - soft to Color.Transparent, 1f to Color.Black))
                    },
                ) { t -> Light(t, w.roundToInt(), hh.roundToInt(), true, even = true) }
            }
            if (at.melts) cover()
        }

        // 3. the player: everything but the cover, fading up as the sheet opens
        if (open) {
            Box(
                Modifier
                    .fillMaxSize()
                    .graphicsLayer {
                        alpha = ((f() - 0.42f) / 0.58f).coerceIn(0f, 1f)
                        translationY = (1f - f()) * 90f * px
                    }
                    .drawWithContent {
                        // only inside the rising sheet, never over the library behind it
                        val edge = lerp(stripTop, 0f, f()) + sink() - (1f - f()) * 90f * px
                        clipRect(top = edge.coerceAtLeast(0f)) { this@drawWithContent.drawContent() }
                    }
                    .draggable(drag, Orientation.Vertical, onDragStopped = { settle(it) })
            ) {
                // the picture itself can be touched like the cover it was
                if (at.melts) Box(
                    Modifier.fillMaxWidth().height(with(d) { (at.title - 34f * px).coerceAtLeast(0f).toDp() })
                        .then(skip)
                        .pointerInput(Unit) { detectTapGestures(onDoubleTap = { o -> jump(if (o.x < size.width / 2f) -1 else 1) }) }
                        .semantics {
                            customActions = listOf(
                                CustomAccessibilityAction("Forward 2 seconds") { jump(1); true },
                                CustomAccessibilityAction("Back 2 seconds") { jump(-1); true },
                            )
                        }
                ) { Way(hint.value, side, free = true) }
                Bar(
                    title = track.record.takeIf { !at.melts && track.album?.isNotBlank() == true }.orEmpty(),
                    ground = if (at.melts) Color.Transparent else Ink.Black,
                    start = { IconTap(Glyph.Down, "Close player") { go(0f) } },
                    end = { BarDots("Song details") { ui.panel = Panel.Info(track) } },
                )
                val half = MARK / 2f * px
                val settled by remember { derivedStateOf { f() > 0.99f } }
                AnimatedContent(
                    track, Modifier.fillMaxSize(), contentKey = { it.uri }, label = "title",
                    transitionSpec = { fadeIn(tween(260, 80)) togetherWith fadeOut(tween(120)) },
                ) { t ->
                    val room = at.right - at.left - 48f * px
                    Box(Modifier.fillMaxSize()) {
                        SongName(t.name, at.left, at.title, room, open = settled, moves = state.isPlaying && ui.layer == Layer.None && !Saver.on)
                        Txt(
                            t.who, if (at.melts) Type.artist.copy(color = Soft) else Type.artist, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.spot(at.left - bearing(t.who, Type.artist, R.font.dmsans_medium).first, at.artist, room = room),
                        )
                    }
                }
                PlayPause(
                    state.isPlaying, 76.dp, (38f - MARK / 2f).dp, Modifier.middle(at.right - half, at.mark),
                    onNext = ::next, onPrevious = ::previous,
                ) { toggle() }
                Timeline(position, track.duration.toLong(), at.left, at.right, at.line, at.times, if (at.melts) Type.time.copy(color = Soft) else Type.time, if (at.melts) Color(0x3DFFFFFF) else Ink.Faint) { ui.vm.onEvent(PlayerScreenEvent.OnSeekTo(it)) }
                Row(Modifier.spot(at.left - bearing("U", Type.act, R.font.dmsans_semibold).first, at.words)) {
                    Toggle("Up next", null) { ui.layer = Layer.UpNext }
                    Spacer(Modifier.width(30.5.dp))
                    val mode = state.playbackMode
                    Toggle(if (mode == PlaybackMode.RepeatOne) "Repeat one" else "Repeat", mode != PlaybackMode.Off) { ui.vm.setPlaybackMode(mode.next) }
                }
                Heart(loved, Modifier.middle(at.right - half, at.row)) { h.love(!loved); ui.vm.toggleLoved(track, playlists) }
                var quality by remember { mutableStateOf("") }
                LaunchedEffect(track.data) { quality = ""; quality = quality(track) }
                Txt(quality, Type.caps, maxLines = 1, modifier = Modifier.spot((at.left + at.right) / 2f, at.foot, 0.5f))
            }
        }

        if (!at.melts) cover()

        if (!sideways) Queue(ui)
    }
}

/** The queue opens over the player, however the phone is held. */
@Composable
internal fun Queue(ui: Ui) {
    val open by remember { derivedStateOf { ui.expand.value > 0f } }
    Box(Modifier.fillMaxSize()) {
        AnimatedVisibility(
            open && ui.layer != Layer.None,
            enter = fadeIn(tween(200)) + slideInVertically(spring(0.9f, 380f)) { it / 10 },
            exit = fadeOut(tween(160)) + slideOutVertically(tween(200)) { it / 12 },
        ) { UpNextLayer(ui) }
        AnimatedVisibility(
            open && ui.layer == Layer.Add,
            enter = fadeIn(tween(200)) + slideInVertically(spring(0.9f, 380f)) { it / 10 },
            exit = fadeOut(tween(160)) + slideOutVertically(tween(200)) { it / 12 },
        ) { AddLayer(ui) }
    }
}

/** Which way it went, for a moment, on the side that was tapped. */
@Composable
internal fun BoxScope.Way(much: Float, side: Int, free: Boolean = false) {
    if (much > 0f) Box(
        Modifier.align(if (side < 0) Alignment.CenterStart else Alignment.CenterEnd).fillMaxHeight().fillMaxWidth(0.5f)
            .graphicsLayer { alpha = much }
            .background(if (free) Brush.radialGradient(0f to Color(0x80000000), 0.5f to Color(0x38000000), 1f to Color.Transparent) else Brush.horizontalGradient(if (side < 0) listOf(Color(0x99000000), Color.Transparent) else listOf(Color.Transparent, Color(0x99000000)))),
        contentAlignment = Alignment.Center,
    ) { Txt(if (side < 0) "−2 s" else "+2 s", Type.big) }
}

/** A word you can press. [on] is null when there is nothing to switch. */
@Composable
internal fun Toggle(label: String, on: Boolean?, size: TextUnit = Type.act.fontSize, onClick: () -> Unit) {
    val accent = LocalAccent.current
    val c by animateColorAsState(when (on) { null -> Ink.Mute; true -> accent; false -> Ink.Off }, tween(180), label = "toggle")
    val h = rememberHaptics()
    Txt(
        label, Type.act.copy(fontSize = size), color = { c },
        modifier = Modifier
            .semantics { contentDescription = if (on == null) label else "$label, ${if (on) "on" else "off"}"; role = Role.Button }
            .press { if (on != null) h.switch(!on); onClick() }
            .padding(vertical = 15.dp),
    )
}

@Composable
internal fun Heart(loved: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val pop = remember { Animatable(1f) }
    var was by remember { mutableStateOf(loved) }
    LaunchedEffect(loved) {
        if (loved && !was) { pop.snapTo(0.78f); pop.animateTo(1f, spring(0.5f, 520f)) }
        was = loved
    }
    Box(
        modifier.size(48.dp)
            .semantics { contentDescription = if (loved) "Loved. Remove from Loved" else "Love"; role = Role.Button }
            .press(shrink = true, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Glyph(if (loved) Glyph.HeartFull else Glyph.Heart, Ink.White, Modifier.graphicsLayer { scaleX = pop.value; scaleY = pop.value })
    }
}

/** A plain line. Touch it and it thickens; drag to choose a moment; let go to jump there. */
@Composable
internal fun BoxScope.Timeline(position: State<Long>, duration: Long, left: Float, right: Float, line: Float, times: Float, type: TextStyle = Type.time, rail: Color = Ink.Faint, onSeek: (Long) -> Unit) {
    val accent = LocalAccent.current
    val h = rememberHaptics()
    var held by remember(duration) { mutableStateOf<Float?>(null) }
    val thick by animateDpAsState(if (held != null) 6.dp else 2.dp, spring(0.9f, 700f), label = "thick")
    val dur = duration.coerceAtLeast(1L)
    val sec by remember(dur) { derivedStateOf { ((held?.let { (it * dur).toLong() }) ?: position.value).coerceIn(0L, dur) / 1000 } }
    val seek by rememberUpdatedState(onSeek)
    Box(
        Modifier
            .layout { m, c ->
                val p = m.measure(Constraints.fixed((right - left).roundToInt().coerceAtLeast(0), 48.dp.roundToPx()))
                layout(c.maxWidth, c.maxHeight) { p.place(left.roundToInt(), (line - p.height / 2f).roundToInt()) }
            }
            .semantics {
                contentDescription = "Timeline"
                stateDescription = "${clock(sec * 1000)} of ${clock(dur)}"
                progressBarRangeInfo = ProgressBarRangeInfo((sec * 1000f / dur).coerceIn(0f, 1f), 0f..1f, (dur / 10_000).toInt())
                setProgress { seek((it.coerceIn(0f, 1f) * dur).toLong()); true }
            }
            .pointerInput(dur) {
                detectHorizontalDragGestures(
                    onDragStart = { o -> held = (o.x / size.width).coerceIn(0f, 1f).also(h::grab) },
                    onDragEnd = { held?.let { seek((it * dur).toLong()) }; held = null; h.release() },
                    onDragCancel = { held = null },
                ) { change, dx ->
                    change.consume()
                    held = ((held ?: 0f) + dx / size.width).coerceIn(0f, 1f).also(h::slide)
                }
            }
            .pointerInput(dur) {
                detectTapGestures { o -> h.release(); seek(((o.x / size.width).coerceIn(0f, 1f) * dur).toLong()) }
            }
            .drawBehind {
                val t = thick.toPx()
                val y = size.height / 2f - t / 2f
                val p = held ?: (position.value.toFloat() / dur).coerceIn(0f, 1f)
                drawRect(rail, Offset(0f, y), Size(size.width, t))
                drawRect(accent, Offset(0f, y), Size(size.width * p, t))
            }
    )
    val now = clock(sec * 1000)
    val rest = "−" + clock(max(0L, dur / 1000 - sec) * 1000)
    Txt(now, type.copy(color = Ink.White), Modifier.spot(left - bearing(now, type, R.font.dmsans_medium).first, times))
    Txt(rest, type, Modifier.spot(right + bearing(rest, type, R.font.dmsans_medium).second, times, 1f))
}

// ---------- up next ----------

/** The song that plays and the ones picked to follow it. Repeat sends each finished song to the bottom, round and round. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun UpNextLayer(ui: Ui) {
    val state by ui.calm.collectAsState()
    val h = rememberHaptics()
    val accent = LocalAccent.current
    val d = LocalDensity.current
    val queue = state.queue
    val current = state.currentTrack
    // local copy so a drag feels instant; the player catches up on each step
    val rows = remember(queue) { mutableStateListOf<Track>().apply { addAll(queue.picks) } }
    val list = rememberLazyListState()
    val reorder = rememberReorderableLazyListState(list) { from, to ->
        val a = rows.indexOfFirst { it.uri.toString() == from.key }; val b = rows.indexOfFirst { it.uri.toString() == to.key }
        val places = ui.vm.playbackState.value.queue.upcoming
        if (a !in places.indices || b !in places.indices) return@rememberReorderableLazyListState
        rows.add(b, rows.removeAt(a))
        h.tick()
        ui.vm.movePick(places[a], places[b])
    }
    val controls = queue.loops || rows.isNotEmpty()
    // with Repeat one nothing below is about to play, so say so
    val title = if (state.playbackMode == PlaybackMode.RepeatOne && current != null) "Repeating ${current.name}" else "Up next"
    Column(Modifier.fillMaxSize().background(Ink.Black)) {
        Box(Modifier.weight(1f)) {
            Tucked({ list.scrolled() }, bar = {
                Bar(
                    title,
                    start = { IconTap(Glyph.Down, "Close up next") { ui.layer = Layer.None } },
                    end = { BarWord("Add", Ink.White) { ui.layer = Layer.Add } },
                )
            }) { top ->
                LazyColumn(state = list, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(top = top + 3.dp, bottom = 24.dp)) {
                    if (current != null) item(key = "now") {
                        SongRow(current, playing = true, starts = false, onClick = { ui.layer = Layer.None }, onLong = { ui.panel = Panel.Song(current) }) {
                            Spacer(Modifier.width(16.dp))
                            Txt("Playing", Type.sub.copy(fontSize = 13.sp, color = accent))
                        }
                    }
                    if (rows.isEmpty()) item(key = "empty") {
                        Column(Modifier.padding(horizontal = 24.dp, vertical = 14.dp)) {
                            Txt(if (queue.loops) "Only this song goes round." else "Pick the songs that play after this one.", Type.body)
                            Act("Add songs", color = accent) { ui.layer = Layer.Add }
                        }
                    }
                    items(rows, key = { it.uri.toString() }) { t ->
                        ReorderableItem(reorder, key = t.uri.toString()) { dragging ->
                            // not saved: a song that was swiped away and added again starts fresh
                            val far = SwipeToDismissBoxDefaults.positionalThreshold
                            val swipe = remember {
                                SwipeToDismissBoxState(SwipeToDismissBoxValue.Settled, d, { v ->
                                    if (v != SwipeToDismissBoxValue.Settled) { h.gone(); ui.vm.unpick(t) }
                                    true
                                }, far)
                            }
                            SwipeToDismissBox(
                                swipe,
                                backgroundContent = {
                                    Box(Modifier.fillMaxSize().padding(horizontal = 24.dp), contentAlignment = if (swipe.dismissDirection == SwipeToDismissBoxValue.EndToStart) Alignment.CenterEnd else Alignment.CenterStart) {
                                        Txt("Remove", Type.act.copy(color = Ink.Dim))
                                    }
                                },
                            ) {
                                MovingRow(
                                    t, dragging, Modifier.draggableHandle(onDragStarted = { h.hold() }, onDragStopped = { h.drop() }),
                                    modifier = Modifier.press { h.start(); ui.vm.playPick(t) },
                                )
                            }
                        }
                    }
                }
            }
        }
        // the same place and the same words as in the player
        if (controls) Row(
            Modifier.fillMaxWidth().navigationBarsPadding().padding(start = 24.dp, end = 24.dp, bottom = 10.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Toggle("Repeat", queue.loops) { ui.vm.loopUpNext(!queue.loops) }
            Toggle("Clear", null) { ui.vm.clearUpNext() }
        }
    }
}

/** A song you can carry: the row everyone knows, with a handle where the length was. */
@Composable
fun MovingRow(track: Track, dragging: Boolean, handle: Modifier, modifier: Modifier = Modifier, extra: (@Composable () -> Unit)? = null) {
    val lift by animateFloatAsState(if (dragging) 1f else 0f, spring(0.8f, 600f), label = "lift")
    Row(
        Modifier.fillMaxWidth().height(72.dp)
            .graphicsLayer { scaleX = 1f + 0.02f * lift; scaleY = 1f + 0.02f * lift }
            .background(if (dragging) Color(0xFF0E0E10) else Ink.Black)
            .then(modifier)
            .padding(start = 24.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Cover(track, 50.dp, 7.dp)
        Spacer(Modifier.width(16.dp))
        Names(track, Modifier.weight(1f))
        extra?.invoke()
        // the lines end on the margin; the place to grab reaches past them
        Box(
            Modifier.width(60.dp).height(56.dp).semantics { contentDescription = "Drag to move" }.then(handle).padding(end = 24.dp),
            contentAlignment = Alignment.CenterEnd,
        ) { Glyph(Glyph.Grip, Ink.Dim) }
    }
}

@Composable
fun navPad(): PaddingValues {
    val d = LocalDensity.current
    return PaddingValues(bottom = with(d) { WindowInsets.navigationBars.getBottom(d).toDp() })
}

operator fun PaddingValues.plus(o: PaddingValues): PaddingValues = PaddingValues(
    start = calculateLeftPadding(androidx.compose.ui.unit.LayoutDirection.Ltr) + o.calculateLeftPadding(androidx.compose.ui.unit.LayoutDirection.Ltr),
    top = calculateTopPadding() + o.calculateTopPadding(),
    end = calculateRightPadding(androidx.compose.ui.unit.LayoutDirection.Ltr) + o.calculateRightPadding(androidx.compose.ui.unit.LayoutDirection.Ltr),
    bottom = calculateBottomPadding() + o.calculateBottomPadding(),
)
