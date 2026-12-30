// Pearl. Focus mode: the phone upright, one song. The cover runs from edge to edge, goes out of
// focus on its way down and ends as a glow of its own colours that sinks into black.
package com.dn0ne.player.ui

import androidx.compose.animation.core.animateFloatAsState
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import kotlin.math.exp
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.BlendMode
import android.os.Build
import android.util.Log
import android.text.format.DateFormat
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
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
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
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import coil3.SingletonImageLoader
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import java.util.Locale
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import kotlin.math.max
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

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
        h.jump(way)
        ui.vm.onEvent(PlayerScreenEvent.OnSeekTo((player.currentPosition + way * 2_000L).coerceIn(0L, (end - 500L).coerceAtLeast(0L))))
    }
    val love by rememberUpdatedState {
        h.love(!loved)
        ui.vm.toggleLoved(track, playlists)
        ui.say(if (loved) "Removed from Loved" else "Added to Loved")
    }
    BackHandler { leave() }
    val locked = rememberLocked(ui)
    // over the lock screen the phone goes dark as it always does
    DisposableEffect(state.isPlaying, locked) { view.keepScreenOn = state.isPlaying && !locked; onDispose { view.keepScreenOn = false } }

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
                if (locked && pull.value == 0f && v < -900f) ui.outside.unlock()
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
                val room = right - left - (if (locked) 104f else 48f) * px
                if (locked) Clock(min(w, (hh * 0.62f).roundToInt()).toFloat(), name - 36f * font * px, w / 2f)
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
                            modifier = Modifier.spot(left - bearing(t.name, style, R.font.dmsans_title_bold).first, name, last = true, room = room),
                        )
                        Txt(
                            t.who, who, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.spot(left - bearing(t.who, who, R.font.dmsans_medium).first, artist, room = room)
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
                if (locked) Box(
                    Modifier.middle(right - 58f * px, (name + artist) / 2f - 11f * px).size(56.dp)
                        .semantics { contentDescription = if (loved) "Remove from Loved" else "Love"; role = Role.Button }.press(shrink = true) { love() },
                    Alignment.Center,
                ) { Glyph(if (loved) Glyph.HeartFull else Glyph.Heart, Ink.White, Modifier.graphicsLayer { scaleX = 1.25f; scaleY = 1.25f }) }
                Timeline(position, track.duration.toLong(), left, right, line, times, Type.time.copy(color = Soft)) { ui.vm.onEvent(PlayerScreenEvent.OnSeekTo(it)) }
            }
        }
        Toast(ui, 14.dp)
    }
}

/** Asked again whenever the screen comes back, and when the phone is opened under it. */
@Composable
private fun rememberLocked(ui: Ui): Boolean {
    var locked by remember { mutableStateOf(ui.outside.locked()) }
    val ctx = LocalContext.current
    val owner = LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val look = LifecycleEventObserver { _, _ -> locked = ui.outside.locked() }
        val opened = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { locked = ui.outside.locked() } }
        owner.lifecycle.addObserver(look)
        ContextCompat.registerReceiver(ctx, opened, IntentFilter(Intent.ACTION_USER_PRESENT), ContextCompat.RECEIVER_NOT_EXPORTED)
        onDispose { owner.lifecycle.removeObserver(look); ctx.unregisterReceiver(opened) }
    }
    return locked
}

/** The time, in the dark between the cover and the name, where it can be read whatever the cover is. */
@Composable
private fun Clock(from: Float, to: Float, x: Float) {
    val ctx = LocalContext.current
    val px = LocalDensity.current.density
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { now = System.currentTimeMillis(); delay(60_000 - now % 60_000 + 20) } }
    val room = (to - from) / px
    if (room < 90f) return
    val size = min(96f, room * 0.42f)
    val time = remember(now / 60_000) { DateFormat.format(if (DateFormat.is24HourFormat(ctx)) "HH:mm" else "h:mm", now).toString() }
    val day = remember(now / 60_000) { DateFormat.format(DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEEdMMMM"), now).toString() }
    val base = from + (room / 2f + size * 0.36f - 17f) * px
    with(LocalDensity.current) {
        Txt(time, Type.word.copy(fontSize = size.dp.toSp(), letterSpacing = (-0.02).em, fontFeatureSettings = "'kern' 0", color = Ink.White), Modifier.spot(x, base, 0.5f), maxLines = 1)
        Txt(day, Type.artist.copy(fontSize = 16.5.dp.toSp(), color = Ink.White), Modifier.spot(x, base + 32f * px, 0.5f), maxLines = 1)
    }
}

/** Grey would sink into a coloured light; white you can see a little through does not. */
internal val Soft = Color(0xA6FFFFFF)

/** What a cover becomes: the picture itself, and a small, very soft copy the living light is taken from. */
internal class Melt(val still: ImageBitmap, val soft: Bitmap, /** What white stands for in the soft copy. */ val most: Float)

/** How far the cover reaches from the edge it starts at. */
internal fun reach(w: Int, h: Int, side: Boolean) = if (side) min(h, (w * 0.475f).roundToInt()) else min(w, (h * 0.62f).roundToInt())

/** The middle square of a cover, as everywhere else in the app, and everything that becomes of it below, or beside it: see [melt]. */
private fun picture(b: Bitmap, w: Int, h: Int, even: Boolean, side: Boolean): Melt {
    val high = reach(w, h, side)
    val wide = if (side) h else w
    var s = min(b.width, b.height)
    var square = if (b.width == b.height) b else Bitmap.createBitmap(b, (b.width - s) / 2, (b.height - s) / 2, s, s)
    if (s > wide) { square = Bitmap.createScaledBitmap(square, wide, wide, true); s = wide }
    var p = IntArray(s * s)
    square.getPixels(p, 0, s, 0, 0, s, s)
    if (side) p = turned(p, s, s)
    var o = melt(p, s, wide, high, if (side) w else h, even, side)
    if (side) o = turned(o, h, w)
    val (soft, most) = softly(o, w, h, high, side)
    return Melt(Bitmap.createBitmap(o, w, h, Bitmap.Config.ARGB_8888).apply { setHasAlpha(false) }.asImageBitmap(), soft, most)
}

/** Rows become columns, block by block, which is many times faster than line by line. */
internal fun turned(p: IntArray, w: Int, h: Int): IntArray {
    val o = IntArray(p.size)
    for (y0 in 0 until h step 32) for (x0 in 0 until w step 32)
        for (y in y0 until min(y0 + 32, h)) for (x in x0 until min(x0 + 32, w)) o[x * h + y] = p[y * w + x]
    return o
}

/** The whole picture, small and far out of focus. */
private fun softly(p: IntArray, w: Int, h: Int, high: Int, side: Boolean): Pair<Bitmap, Float> {
    val cw = (w * DOTS.toFloat() / high).roundToInt().coerceAtLeast(2); val ch = (h * DOTS.toFloat() / high).roundToInt().coerceAtLeast(2)
    var a = FloatArray(cw * ch * 3)
    for (y in 0 until ch) for (x in 0 until cw) {
        val x0 = x * w / cw; val x1 = (x + 1) * w / cw; val y0 = y * h / ch; val y1 = (y + 1) * h / ch
        var r = 0; var g = 0; var b = 0; var n = 0
        for (v in y0 until y1 step 2) for (u in x0 until x1 step 2) { val c = p[v * w + u]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255; n++ }
        val o = (y * cw + x) * 3; a[o] = r.toFloat() / n; a[o + 1] = g.toFloat() / n; a[o + 2] = b.toFloat() / n
    }
    val sigma = 9f; val far = 27; val k = FloatArray(far + 1) { exp(-it * it / (2f * sigma * sigma)) }
    for (across in listOf(true, false)) {
        val out = FloatArray(a.size); val n = if (across) cw else ch
        for (y in 0 until ch) for (x in 0 until cw) {
            var r = 0f; var g = 0f; var b = 0f; var all = 0f
            for (d in -far..far) {
                val at = mirror((if (across) x else y) + d, n); val q = (if (across) y * cw + at else at * cw + x) * 3; val m = k[abs(d)]
                r += a[q] * m; g += a[q + 1] * m; b += a[q + 2] * m; all += m
            }
            val o = (y * cw + x) * 3; out[o] = r / all; out[o + 1] = g / all; out[o + 2] = b / all
        }
        a = out
    }
    // only what lies past the cover is ever asked for. It is dark there, so all 256 steps go to what is really used
    var most = 1f
    for (y in 0 until ch) for (x in 0 until cw) if ((if (side) x else y) > 70) for (c in 0..2) most = maxOf(most, a[(y * cw + x) * 3 + c])
    val k2 = 255f / most
    fun part(v: Float) = (v * k2 + 0.5f).toInt().coerceIn(0, 255)
    // where the light cannot be worked out while drawing, it already fades towards the cover here
    if (Build.VERSION.SDK_INT < 33) for (y in 0 until ch) for (x in 0 until cw) { val m = ease3(((if (side) x else y) - 82f) / 57f); for (c in 0..2) a[(y * cw + x) * 3 + c] *= m }
    val o = IntArray(cw * ch) { (255 shl 24) or (part(a[it * 3]) shl 16) or (part(a[it * 3 + 1]) shl 8) or part(a[it * 3 + 2]) }
    return Bitmap.createBitmap(o, cw, ch, Bitmap.Config.ARGB_8888).apply { setHasAlpha(false) } to most / 255f
}

private val dusk = Array(21) { val k = it / 20f; k to Color.Black.copy(alpha = k * k * (3f - 2f * k)) }

/** The last few pictures, so that opening the player or going back a song shows them at once. Emptied when Pearl leaves the screen. */
internal object Melted {
    private val kept = object : LinkedHashMap<String, Melt>(4, 0.75f, true) { override fun removeEldestEntry(e: Map.Entry<String, Melt>) = size > 3 }
    private val one = Mutex()
    private fun key(t: Track, w: Int, h: Int, even: Boolean, side: Boolean) = "${t.art.song}#${t.art.changed}#$w#$h#$even#$side"
    fun get(t: Track, w: Int, h: Int, even: Boolean, side: Boolean): Melt? = synchronized(kept) { kept[key(t, w, h, even, side)] }
    fun forget() = synchronized(kept) { kept.clear() }

    /** One at a time: two at once would only make both late. */
    suspend fun make(ctx: Context, t: Track, w: Int, h: Int, even: Boolean, side: Boolean): Melt? = get(t, w, h, even, side) ?: withContext(Dispatchers.IO) {
        one.withLock {
            get(t, w, h, even, side) ?: runCatching {
                val result = SingletonImageLoader.get(ctx).execute(artRequest(ctx, t.art, min(min(w, h), 1440)).allowHardware(false).build())
                (result as? SuccessResult)?.image?.toBitmap()?.let { picture(it, w, h, even, side) }
            }.onFailure { Log.w("Pearl", "No glow for ${t.name}", it) }.getOrNull()?.also { synchronized(kept) { kept[key(t, w, h, even, side)] = it } }
        }
    }
}

/** The song whose picture is shown. It changes only when the new picture is whole, and the next song's is made ahead, so one light simply becomes the other. */
@Composable
internal fun pictured(ui: Ui, t: Track, w: Int, h: Int, side: Boolean): Track {
    if (Saver.on) return t
    val ctx = LocalContext.current
    var shown by remember { mutableStateOf(t) }
    LaunchedEffect(t.uri, w, h, side) {
        // a slow phone never keeps the old picture for long
        val made = launch { Melted.make(ctx, t, w, h, true, side) }
        withTimeoutOrNull(900) { made.join() }
        shown = t
        made.join(); delay(600)
        val player = ui.vm.player ?: return@LaunchedEffect
        val i = player.nextMediaItemIndex
        if (i < 0 || i >= player.mediaItemCount || i == player.currentMediaItemIndex) return@LaunchedEffect
        val id = player.getMediaItemAt(i).mediaId
        ui.vm.playbackState.value.queue.items.firstOrNull { it.track.uri.toString() == id }?.let { Melted.make(ctx, it.track, w, h, true, side) }
    }
    return shown
}

/** The battery saver's picture: the cover in a box, on black. Black costs this kind of screen nothing. */
@Composable
private fun Boxed(t: Track, w: Int, h: Int, side: Boolean) {
    val d = LocalDensity.current; val px = d.density
    val s = (if (side) h * 0.76f else min(w - 48f * px, h - 330f * px)).coerceAtLeast(96f * px)
    val x = if (side) (reach(w, h, true) * 1.08f - s) / 2f else (w - s) / 2f
    val y = if (side) (h - s) / 2f else max((h - 270f * px - s) / 2f, 30f * px)
    Box(Modifier.fillMaxSize()) {
        Box(Modifier.offset { IntOffset(x.roundToInt(), y.roundToInt()) }.size(with(d) { s.toDp() }).clip(RoundedCornerShape(12.dp))) { Art(t, s.roundToInt(), Modifier.fillMaxSize()) }
    }
}

/** The cover and the light it gives. In [Focus] the glow also dims when paused; [even] is the player's, [side] the player's on its side: see [melt]. */
@Composable
internal fun Light(t: Track, w: Int, h: Int, playing: Boolean, even: Boolean = false, side: Boolean = false) {
    if (Saver.on) { Boxed(t, w, h, side); return }
    val ctx = LocalContext.current
    val d = LocalDensity.current
    val pulse = LocalPulse.current
    // only a very wide screen cuts into the cover
    val high = reach(w, h, side)
    val top = high * (if (side) 0.52f else if (even) 0.40f else 0.55f)
    val picture by produceState(remember(t.uri, w, h, side) { Melted.get(t, w, h, even, side) }, t.uri, w, h, side) { value = Melted.make(ctx, t, w, h, even, side) }
    // the first time a cover is seen its glow comes up softly, not at once
    val risen by animateFloatAsState(if (picture != null) 1f else 0f, tween(420), label = "risen")
    val dim = remember { Animatable(if (playing) 0f else 1f) }
    LaunchedEffect(playing) { dim.animateTo(if (playing) 0f else 1f, tween(if (playing) 1100 else 700, easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f))) }
    val brush = remember(top, high, side) { if (side) Brush.horizontalGradient(*dusk, startX = top, endX = high.toFloat()) else Brush.verticalGradient(*dusk, startY = top, endY = high.toFloat()) }
    Box(Modifier.fillMaxSize()) {
        val p = picture
        if (p == null || risen < 1f) {
            val wide = if (side) high else w; val tall = if (side) h else high
            Art(t, maxOf(wide, tall), Modifier.size(with(d) { wide.toDp() }, with(d) { tall.toDp() }))
            Box(Modifier.fillMaxSize().drawBehind { drawRect(brush) })
        }
        if (p != null) {
            // dot for dot: nothing is enlarged on the way to the screen
            val shown = Modifier.fillMaxSize().graphicsLayer { alpha = risen }
            // made when a graphics chip first asks for it: nothing else can draw the living light
            val living = remember(p) { lazy(LazyThreadSafetyMode.NONE) { if (Build.VERSION.SDK_INT >= 33) runCatching { Living(p.still.asAndroidBitmap(), p.soft, p.most, high, side).let { it to ShaderBrush(it.shader) } }.onFailure { Log.w("Pearl", "No living light", it) }.getOrNull() else null } }
            Box(shown.drawBehind {
                pulse.beat.longValue
                val alive = if (Build.VERSION.SDK_INT >= 33 && drawContext.canvas.nativeCanvas.isHardwareAccelerated) living.value else null
                if (Build.VERSION.SDK_INT >= 33 && alive != null) { alive.first.set(pulse, dims = even); drawRect(alive.second) } else {
                    drawImage(p.still, dstSize = IntSize(p.still.width, p.still.height), filterQuality = if (even) FilterQuality.Low else FilterQuality.None)
                    // an older Android: the same light, laid over the picture, swelling with the bass
                    val much = if (Build.VERSION.SDK_INT >= 33) 0f else pulse.live * (0.06f + 0.34f * pulse.bass) * p.most
                    if (much > 0f) drawImage(p.soft.asImageBitmap(), dstSize = IntSize(w, h), alpha = much, filterQuality = FilterQuality.Low, blendMode = BlendMode.Plus)
                }
            })
            if (!even) Box(Modifier.fillMaxSize().graphicsLayer { alpha = dim.value * 0.35f }.drawBehind { drawRect(brush) })
        }
    }
}
