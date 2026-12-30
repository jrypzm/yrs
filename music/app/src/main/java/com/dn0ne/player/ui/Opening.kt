// Pearl. The lily that opens the app, every time it is opened.
package com.dn0ne.player.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max
import com.dn0ne.player.BuildConfig
import com.dn0ne.player.R
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/**
 * When the lily shows: on a fresh start, and on coming back from another app or the home screen.
 * Not after a turn of the phone, not after the screen was only off, and not after something Pearl itself opened.
 */
class Opener {
    /** Counts the openings; 0 is none yet. */
    var times by mutableIntStateOf(0)
        private set
    /** The first one takes over from Android's own opening picture, so the lily is already there. */
    var fresh = false
        private set
    /** Android's own opening picture is gone; only now is anything that moves here seen. */
    var uncovered by mutableStateOf(false)
        private set
    private var left = false
    private var errand = false

    fun started() { fresh = true; times++ }
    fun uncover() { uncovered = true }
    fun sentAway() { errand = true }
    fun hidden(turning: Boolean, screenOn: Boolean) { left = screenOn && !turning && !errand }
    fun shown() {
        if (left) { fresh = false; times++ }
        left = false
    }
    fun returned() { errand = false }
}

@Composable
fun Opening(opener: Opener) {
    if (opener.times > 0) key(opener.times) { Lily(opener) }
}

/**
 * The flower. It is a picture made of dots, so each of its dots is one dot of the screen, or two, or three, and it is put down exactly
 * on them: then every one is sharp.
 */
@Composable
fun Flower(modifier: Modifier = Modifier) {
    val picture = ImageBitmap.imageResource(R.drawable.lily)
    Spacer(modifier.layout { m, c ->
        val n = dots(c.maxWidth, c.maxHeight, picture.width, picture.height)
        val p = m.measure(Constraints.fixed(picture.width * n, picture.height * n))
        layout(p.width, p.height) { p.place(0, 0) }
    }.drawBehind { drawImage(picture, dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()), filterQuality = FilterQuality.None) })
}

/** How many dots of the screen each dot of the picture gets, in a room this large. */
internal fun dots(w: Int, h: Int, pw: Int, ph: Int): Int =
    max(1, min((w * 0.74f / pw).roundToInt(), min((w * 0.88f / pw).toInt(), (h * 0.72f / ph).toInt())))

/**
 * It grows and turns a little while it is there, quick at first, then ever slower, and comes to rest upright with every dot of it exactly
 * on the dots of the screen: moving it is soft, at rest it is as sharp as it can be.
 */
@Composable
private fun Lily(opener: Opener) {
    val fresh = remember { opener.fresh }
    var over by remember { mutableStateOf(false) }
    if (over) return
    val night = remember { Animatable(if (fresh) 1f else 0f) }     // the black behind, and everything with it
    val flower = remember { Animatable(if (fresh) 1f else 0f) }
    val bloom = remember { Animatable(0f) }
    var hurry by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        // the first pictures of a fresh start take the longest; the lily waits for them, then moves smoothly
        if (fresh) withTimeoutOrNull(700) { snapshotFlow { opener.uncovered }.first { it } }
        repeat(if (fresh) 3 else 1) { withFrameNanos { } }
        launch { bloom.animateTo(1f, tween(1300, easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f))) }
        launch { night.animateTo(1f, tween(110, easing = LinearEasing)) }
        launch { flower.animateTo(1f, tween(260)) }
        withTimeoutOrNull(1200) { snapshotFlow { hurry }.first { it } }     // a touch sends it off early
        // the flower goes a little ahead of the black, so no song shows through it
        launch { flower.animateTo(0f, tween(if (hurry) 110 else 260, easing = LinearEasing)) }
        night.animateTo(0f, tween(if (hurry) 180 else 440, easing = CubicBezierEasing(0.6f, 0f, 0.6f, 1f)))
        over = true
    }
    val small = ImageBitmap.imageResource(R.drawable.lily)
    val first = with(LocalDensity.current) { SPLASH.dp.toPx() }
    val end = remember(first) { rest(first, small.width) }
    // where the end is larger than the picture, its dots are made larger first, so they stay dots
    val picture = remember(end) { if (end <= small.width * 1.05f) small else android.graphics.Bitmap.createScaledBitmap(small.asAndroidBitmap(), small.width * 2, small.height * 2, false).asImageBitmap() }
    Box(
        Modifier.fillMaxSize().testTag("opening").graphicsLayer { alpha = night.value }.background(Ink.Black).pointerInput(Unit) {
            awaitEachGesture { awaitFirstDown().consume(); hurry = true }
        }.drawBehind {
            val k = bloom.value; val from = first * (if (fresh) 1f else 0.85f) / end
            val w = end.roundToInt(); val h = (end * small.height / small.width).roundToInt()
            val x = ((size.width - w) / 2).roundToInt(); val y = ((size.height - h) / 2).roundToInt()
            withTransform({ val c = Offset(x + w / 2f, y + h / 2f); rotate(-TURN * (1 - k), c); (from + (1 - from) * k).let { scale(it, it, c) } }) {
                drawImage(picture, dstOffset = IntOffset(x, y), dstSize = IntSize(w, h), alpha = flower.value, filterQuality = FilterQuality.Low)
            }
        },
    )
}
/** How wide the flower is in Android's own opening picture (res/drawable/opening.xml): one goes over into the other without a jump. */
private const val SPLASH = 172
private const val TURN = 10f
/** How wide it is in the end: a third larger, or what is near that and gives each of its dots one dot of the screen, or one and a half, or two… */
internal fun rest(first: Float, picture: Int): Float {
    val whole = picture * ((first * 1.35f / picture * 2).roundToInt() / 2f).coerceAtLeast(1f)
    return if (whole / first in 1.2f..1.6f) whole else first * 1.35f
}

/** The lily, the name in chalk, and which Pearl this is. */
@Composable
fun AboutPage(ui: Ui, bottom: Dp) {
    Box(Modifier.fillMaxSize().background(Ink.Black)) {
        BoxWithConstraints(Modifier.fillMaxSize().statusBarsPadding().padding(top = 28.dp, bottom = bottom), Alignment.Center) {
            val low = maxHeight < 480.dp
            // the name is always a little narrower than the flower, however large the flower comes out on this screen
            val d = LocalDensity.current
            val flower = with(d) { (611 * dots(constraints.maxWidth, constraints.maxHeight * 3 / 4, 611, 651)).toDp() }
            Column(Modifier.fillMaxWidth(), Arrangement.Center, Alignment.CenterHorizontally) {
                if (!low) { Flower(Modifier.weight(1f, false)); Spacer(Modifier.height(48.dp)) }
                Image(painterResource(R.drawable.name), "Pearl", Modifier.width(max(flower * 0.78f, 172.dp)))
                Spacer(Modifier.height(if (low) 12.dp else 44.dp))
            }
            Txt(BuildConfig.VERSION_NAME, Type.small, modifier = Modifier.align(Alignment.BottomCenter))
        }
        Bar("", start = { BackTap(ui) })
    }
}
