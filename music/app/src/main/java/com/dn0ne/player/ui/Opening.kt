// Pearl. The lily that opens the app, every time it is opened.
package com.dn0ne.player.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.CubicBezierEasing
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
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.max
import com.dn0ne.player.BuildConfig
import com.dn0ne.player.R
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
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
    private var left = false
    private var errand = false

    fun started() { times++ }
    fun sentAway() { errand = true }
    fun hidden(turning: Boolean, screenOn: Boolean) { left = screenOn && !turning && !errand }
    fun shown() {
        if (left) times++
        left = false
    }
    fun returned() { errand = false }
}

@Composable
fun Opening(opener: Opener) {
    if (opener.times > 0) key(opener.times) { Lily() }
}

/**
 * The flower. It is a picture made of dots, so each of its dots is one dot of the screen, or two, or three, and it is put down exactly
 * on them: then every one is sharp. It is never made larger or turned, only shown.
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

/** Out of black, there for a moment, and gone. */
@Composable
private fun Lily() {
    var over by remember { mutableStateOf(false) }
    if (over) return
    val night = remember { Animatable(1f) }                        // the black behind, and everything with it
    val flower = remember { Animatable(0f) }
    var hurry by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        // the first pictures after a start take the longest; the lily waits for them
        repeat(3) { withFrameNanos { } }
        launch { flower.animateTo(1f, tween(550, easing = Gently)) }
        withTimeoutOrNull(1250) { snapshotFlow { hurry }.first { it } }     // a touch sends it off early
        // the flower goes a little ahead of the black, so no song shows through it
        launch { flower.animateTo(0f, tween(if (hurry) 110 else 300, easing = Gently)) }
        delay(if (hurry) 60 else 220)
        night.animateTo(0f, tween(if (hurry) 140 else 340, easing = Gently))
        over = true
    }
    Box(
        Modifier.fillMaxSize().testTag("opening").graphicsLayer { alpha = night.value }.background(Ink.Black).pointerInput(Unit) {
            awaitEachGesture { awaitFirstDown().consume(); hurry = true }
        },
        Alignment.Center,
    ) { Flower(Modifier.graphicsLayer { alpha = flower.value }) }
}
private val Gently = CubicBezierEasing(0.4f, 0f, 0.6f, 1f)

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
