// Pearl. The player with the phone on its side: the cover dissolves sideways into its own light, and the song stands in it.
// After a few seconds only the song is left; a touch brings the rest back.
package com.dn0ne.player.ui

import android.view.accessibility.AccessibilityManager
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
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
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Milliseconds the small things stay after a touch. */
private const val STAY = 3000L

/** Wide enough for the cover and the words beside each other. */
internal fun lies(size: IntSize, density: Float) = size.width >= size.height * 1.5f && size.height >= 280 * density

@Composable
internal fun Side(ui: Ui, position: State<Long>, whole: IntSize) {
    val state by ui.calm.collectAsState()
    var last by remember { mutableStateOf(state.currentTrack) }
    state.currentTrack?.let { last = it }
    val track = last ?: return

    val scope = rememberCoroutineScope()
    val h = rememberHaptics()
    val d = LocalDensity.current
    val px = d.density
    val view = LocalView.current
    val playlists by ui.vm.playlists.collectAsState()
    val loved = playlists.firstOrNull { it.name == LOVED }?.trackList?.any { it.uri == track.uri } == true
    val f = { ui.expand.value }

    fun toggle() = ui.vm.onEvent(if (state.isPlaying) PlayerScreenEvent.OnPauseClick else PlayerScreenEvent.OnPlayClick)
    fun next() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToNextClick)
    fun previous() = ui.vm.onEvent(PlayerScreenEvent.OnSeekToPreviousClick)
    fun leave(v: Float = 0f) { scope.launch { if (ui.stand) ui.rise() else ui.expand.animateTo(0f, spring(0.9f, 320f), initialVelocity = v) } }
    BackHandler(ui.stand && ui.panel == null && ui.layer == Layer.None) { leave() }

    // chosen from the menu it stands there to be looked at: awake while the music plays
    DisposableEffect(state.isPlaying, ui.stand) { view.keepScreenOn = state.isPlaying && ui.stand; onDispose { view.keepScreenOn = false } }

    // the small things: there after a touch and while it is paused, gone a few seconds later
    val ctx = LocalContext.current
    var touched by remember { mutableIntStateOf(0) }
    var all by remember { mutableStateOf(true) }
    val busy = ui.panel != null || ui.layer != Layer.None
    LaunchedEffect(touched, state.isPlaying, track.uri, busy) {
        all = true
        // someone who hears the screen instead of seeing it could not find what is gone
        val heard = ctx.getSystemService(AccessibilityManager::class.java)?.isTouchExplorationEnabled == true
        if (state.isPlaying && !busy && !heard) { delay(STAY); all = false }
    }

    // the same words for hours wear a screen: every minute they move by a hair
    var minute by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); minute++ } }
    val drift = listOf(0 to 0, 1 to 1, 2 to 0, 1 to -1, 0 to -2, -1 to -1, -2 to 0, -1 to 1)[minute % 8]

    val swipe = remember { Animatable(0f) }
    val hint = remember { Animatable(0f) }
    var way by remember { mutableIntStateOf(1) }
    fun jump(to: Int) {
        val player = ui.vm.player ?: return
        val end = (ui.vm.playbackState.value.currentTrack?.duration ?: return).toLong()
        h.jump(to)
        ui.vm.onEvent(PlayerScreenEvent.OnSeekTo((player.currentPosition + to * 2_000L).coerceIn(0L, (end - 500L).coerceAtLeast(0L))))
        way = to
        scope.launch { hint.snapTo(1f); hint.animateTo(0f, tween(420, 260)) }
    }

    val w = whole.width.toFloat(); val hh = whole.height.toFloat()
    val drag = rememberDraggableState { dy -> scope.launch { ui.expand.snapTo((ui.expand.value - dy / hh).coerceIn(0f, 1f)) } }
    Box(
        Modifier.fillMaxSize().testTag("side")
            .graphicsLayer { translationY = (1f - f().coerceAtMost(1f)) * hh; alpha = (f() / 0.25f).coerceIn(0f, 1f) }
            .background(Ink.Black)
            .pointerInput(Unit) {
                awaitPointerEventScope { while (true) { val e = awaitPointerEvent(PointerEventPass.Initial); if (e.changes.any { it.pressed != it.previousPressed }) touched++ } }
            }
            .draggable(drag, Orientation.Vertical, onDragStopped = { v ->
                if (v > 900f || (v > -650f && f() < 0.72f)) leave(-v / hh) else ui.expand.animateTo(1f, spring(0.86f, 300f), initialVelocity = -v / hh)
            })
            .pointerInput(Unit) {
                var total = 0f; var caught = false
                detectHorizontalDragGestures(
                    onDragStart = { total = 0f; caught = false },
                    onDragEnd = {
                        val far = abs(total) > 72f * px
                        if (far) { h.skip(); if (total < 0) next() else previous() }
                        scope.launch { swipe.animateTo(0f, spring(0.86f, 300f)) }
                    },
                    onDragCancel = { scope.launch { swipe.animateTo(0f, spring(0.86f, 300f)) } },
                ) { change, dx ->
                    change.consume(); total += dx
                    if ((abs(total) > 72f * px) != caught) { caught = !caught; h.caught(caught) }
                    scope.launch { swipe.snapTo(total * 0.25f) }
                }
            }
    ) {
        // the picture goes under the camera, the words keep clear of it
        AnimatedContent(
            pictured(ui, track, whole.width, whole.height, true), contentKey = { it.uri }, label = "side",
            transitionSpec = { fadeIn(tween(620, easing = FastOutSlowInEasing)) togetherWith fadeOut(tween(620, 200)) },
            modifier = Modifier.fillMaxSize().graphicsLayer {
                val pull = swipe.value; val more = 1f + 2f * abs(pull) / w
                transformOrigin = TransformOrigin(0.5f, 0.5f); scaleX = more; scaleY = more; translationX = pull
            },
        ) { t -> Light(t, whole.width, whole.height, true, even = true, side = true) }

        val high = reach(whole.width, whole.height, true).toFloat()
        val u = hh / 412f                                             // one step of the plan this is drawn from
        val s = (u / px).coerceIn(0.84f, 1.5f)
        val free = WindowInsets.displayCutout.getRight(d, LocalLayoutDirection.current)
        val left = high * 1.165f
        val right = w - max(48f * u, free + 20f * px)
        val font = d.fontScale
        // larger letters push the lines apart, from the name outward
        val name = 206f * u - (font - 1f) * 14f * px
        val who = name + 23f * s * px * font
        val line = max(268f * u, who + 34f * px); val times = line + (14.5f + 9.5f * font) * s * px
        val row = max(346f * u, times + 44f * px).coerceAtMost(hh - 58f * px); val foot = hh - 26f * u
        val half = MARK / 2f * px
        val room = right - left - 46f * px

        Box(Modifier.width(with(d) { high.toDp() }).fillMaxHeight()
            .pointerInput(Unit) { detectTapGestures(onDoubleTap = { o -> jump(if (o.x < size.width / 2f) -1 else 1) }) }
            .semantics {
                contentDescription = "Cover"
                customActions = listOf(CustomAccessibilityAction("Forward 2 seconds") { jump(1); true }, CustomAccessibilityAction("Back 2 seconds") { jump(-1); true })
            }
        ) { Way(hint.value, way, free = true) }

        Box(Modifier.fillMaxSize().graphicsLayer { translationX = drift.first * px; translationY = drift.second * px }) {
            val settled by remember { derivedStateOf { ui.expand.value > 0.99f } }
            AnimatedContent(
                track, Modifier.fillMaxSize(), contentKey = { it.uri }, label = "words",
                transitionSpec = { fadeIn(tween(320, 120)) togetherWith fadeOut(tween(160)) },
            ) { t ->
                Box(Modifier.fillMaxSize()) {
                    SongName(t.name, left, name, room, open = settled, moves = state.isPlaying && !busy && !Saver.on, scale = s)
                    val style = Type.artist.copy(fontSize = Type.artist.fontSize * s, color = Soft)
                    Txt(t.who, style, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.spot(left - bearing(t.who, style, R.font.dmsans_medium).first, who, room = room))
                }
            }
            PlayPause(
                state.isPlaying, 84.dp, (42f - MARK / 2f).dp, Modifier.middle(right - half, (name + who) / 2f - 12f * u),
                scale = min(1.15f * s, 1.5f), onNext = ::next, onPrevious = ::previous,
            ) { toggle() }
            Timeline(position, track.duration.toLong(), left, right, line, times, Type.time.copy(fontSize = Type.time.fontSize * s, color = Soft), Color(0x3DFFFFFF)) { ui.vm.onEvent(PlayerScreenEvent.OnSeekTo(it)) }

            AnimatedVisibility(all, enter = fadeIn(tween(260)), exit = fadeOut(tween(900, easing = FastOutSlowInEasing))) {
                Box(Modifier.fillMaxSize()) {
                    IconTap(Glyph.Down, "Close player", Modifier.middle(left + half, 30f * u + 4f * px)) { leave() }
                    IconTap(Glyph.More, "Song details", Modifier.middle(right - half, 30f * u + 4f * px)) { ui.panel = Panel.Info(track) }
                    val act = Type.act.copy(fontSize = Type.act.fontSize * s)
                    Row(Modifier.spot(left - bearing("U", act, R.font.dmsans_semibold).first, row)) {
                        Toggle("Up next", null, act.fontSize) { ui.layer = Layer.UpNext }
                        Spacer(Modifier.width(30.5.dp))
                        val mode = state.playbackMode
                        Toggle(if (mode == PlaybackMode.RepeatOne) "Repeat one" else "Repeat", mode != PlaybackMode.Off, act.fontSize) { ui.vm.setPlaybackMode(mode.next) }
                    }
                    Heart(loved, Modifier.middle(right - half, row - 5f * s * px)) { h.love(!loved); ui.vm.toggleLoved(track, playlists) }
                    var quality by remember { mutableStateOf("") }
                    LaunchedEffect(track.data) { quality = ""; quality = quality(track) }
                    Txt(quality, Type.caps.copy(color = Color(0x73FFFFFF)), maxLines = 1, modifier = Modifier.spot((left + right) / 2f, foot, 0.5f))
                }
            }
        }
    }
}
