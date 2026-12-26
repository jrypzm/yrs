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
import androidx.compose.foundation.layout.requiredSize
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.dn0ne.player.R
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
    private var left = false
    private var errand = false

    fun started() { fresh = true; times++ }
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
    if (opener.times > 0) key(opener.times) { Lily(opener.fresh) }
}

@Composable
private fun Lily(fresh: Boolean) {
    var over by remember { mutableStateOf(false) }
    if (over) return
    val night = remember { Animatable(if (fresh) 1f else 0f) }     // the black behind, and everything with it
    val flower = remember { Animatable(if (fresh) 1f else 0f) }
    val bloom = remember { Animatable(0f) }
    var hurry by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        // the first pictures of a fresh start take the longest; the lily waits for them, then moves smoothly
        if (fresh) repeat(3) { withFrameNanos { } }
        launch { bloom.animateTo(1f, tween(1500, easing = CubicBezierEasing(0.2f, 0.7f, 0.2f, 1f))) }
        launch { night.animateTo(1f, tween(110, easing = LinearEasing)) }
        launch { flower.animateTo(1f, tween(260)) }
        withTimeoutOrNull(1100) { snapshotFlow { hurry }.first { it } }     // a touch sends it off early
        // the flower goes a little ahead of the black, so no song shows through it
        launch { flower.animateTo(0f, tween(if (hurry) 110 else 260, easing = LinearEasing)) }
        night.animateTo(0f, tween(if (hurry) 180 else 440, easing = CubicBezierEasing(0.6f, 0f, 0.6f, 1f)))
        over = true
    }
    Box(
        Modifier.fillMaxSize().testTag("opening").graphicsLayer { alpha = night.value }.background(Ink.Black).pointerInput(Unit) {
            awaitEachGesture { awaitFirstDown().consume(); hurry = true }
        },
        Alignment.Center,
    ) {
        Image(
            painterResource(R.drawable.lily), null,
            // 288 is the size of Android's own opening picture: one goes over into the other without a jump
            Modifier.requiredSize(288.dp).graphicsLayer {
                val size = if (fresh) 1f + 0.35f * bloom.value else 0.85f + 0.5f * bloom.value
                scaleX = size; scaleY = size
                rotationZ = 10f * bloom.value
                alpha = flower.value
            },
        )
    }
}
