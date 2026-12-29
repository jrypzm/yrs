// Pearl: the song's name in the player. It takes the size its length allows, and one that is still too long glides past.
package com.dn0ne.player.ui

import android.animation.ValueAnimator
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Easing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.sp
import com.dn0ne.player.R
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first

/** Milliseconds the beginning can be read before it sets off. */
private const val REST = 2400L
/** Seconds it takes to come up to speed, and to come to rest again. */
private const val RAMP = 0.9f

/** Softly up to speed, evenly along, softly to rest. [run] is the whole way in seconds. */
internal fun glide(run: Float) = Easing { f ->
    val t = f * run; val top = 1f / (run - RAMP)
    when {
        t < RAMP -> top * t * t / (2 * RAMP)
        t <= run - RAMP -> top * (t - RAMP / 2)
        else -> 1f - top * (run - t) * (run - t) / (2 * RAMP)
    }
}

/**
 * [left] is where the first letter stands, [base] the line it stands on, [room] how wide it may be: beyond that it fades.
 * [moves]: the player is open and there is music. A paused song still shows its whole name once.
 */
@Composable
internal fun SongName(name: String, left: Float, base: Float, room: Float, open: Boolean, moves: Boolean, modifier: Modifier = Modifier, scale: Float = 1f) {
    if (!ValueAnimator.areAnimatorsEnabled()) {
        // whoever wants nothing to move on this phone gets the name in two lines
        Txt(name, Type.big, modifier.spot(left - bearing(name, Type.big, R.font.dmsans_title_bold).first, base, last = true, room = room), maxLines = 2, overflow = TextOverflow.Ellipsis)
        return
    }
    val px = LocalDensity.current.density
    val measurer = rememberTextMeasurer(cacheSize = 0)
    val full = room + 4f * px
    val set: Pair<TextStyle, TextLayoutResult> = remember(name, room, scale, measurer, LocalDensity.current) {
        var size = 30f
        var made: Pair<TextStyle, TextLayoutResult>
        do {
            val style = Type.big.copy(fontSize = (size * scale).sp, textMotion = TextMotion.Animated, textDirection = TextDirection.Content)
            made = style to measurer.measure(name, style, maxLines = 1, softWrap = false); size -= 0.5f
        } while (made.second.size.width > full && size >= 25f)
        made
    }
    val words = set.second; val wide = words.size.width.toFloat()
    val from = left - bearing(name, set.first, R.font.dmsans_title_bold).first
    val way = if (wide > full) wide + 64f * px else 0f
    val back = words.getParagraphDirection(0) == ResolvedTextDirection.Rtl
    val gone = remember(name, way) { Animatable(0f) }
    val opened by rememberUpdatedState(open); val moving by rememberUpdatedState(moves)
    if (way > 0f) LaunchedEffect(name, way) {
        val run = way / (34f * px) + RAMP
        var first = true
        while (true) {
            gone.snapTo(0f)
            snapshotFlow { opened && (first || moving) }.first { it }
            delay(REST)
            gone.animateTo(way, tween((run * 1000).roundToInt(), easing = glide(run)))
            first = false
        }
    }
    Spacer(
        modifier.fillMaxSize().semantics { text = AnnotatedString(name) }.drawBehind {
            val y = base - words.firstBaseline
            if (way == 0f) { drawText(words, topLeft = Offset(from, y)); return@drawBehind }
            val x = gone.value
            val end = left + room
            // a name written from the right begins at the right and goes the other way
            val one = if (back) end - wide + x else from - x
            val soft = min(1f, min(x, way - x) / (14f * px))
            val a = left - 10f * px; val b = end + 2f * px; val s = b - a
            val near = Color.White.copy(alpha = 1f - soft)
            for (at in floatArrayOf(one, if (back) one - way else one + way)) {
                if (at > b || at + wide < 0f) continue
                val fade = if (back) Brush.horizontalGradient(0f to Color.Transparent, 26f * px / s to Color.White, 1f - 40f * px / s to Color.White, 1f to near, startX = a - at, endX = b - at)
                else Brush.horizontalGradient(0f to near, 26f * px / s to Color.White, 1f - 40f * px / s to Color.White, 1f to Color.Transparent, startX = a - at, endX = b - at)
                drawText(words, fade, topLeft = Offset(at, y))
            }
        }
    )
}
