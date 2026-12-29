// Pearl: modified from Lotus by dn0ne (GPL-3.0). Every symbol: sharp corners, one line thickness.
package com.dn0ne.player.ui

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.util.lerp

/** The width the arrow, the dots, the pause and the heart all share. */
const val MARK = 17.167f

private fun icon(name: String, w: Float, h: Float, fills: List<String> = emptyList(), strokes: List<String> = emptyList(), width: Float = 2f): ImageVector {
    val b = ImageVector.Builder(name, w.dp, h.dp, w, h)
    fills.forEach { b.addPath(addPathNodes(it), fill = SolidColor(Color.White)) }
    strokes.forEach {
        b.addPath(
            addPathNodes(it), stroke = SolidColor(Color.White), strokeLineWidth = width,
            strokeLineCap = StrokeCap.Butt, strokeLineJoin = StrokeJoin.Miter, strokeLineMiter = 10f,
        )
    }
    return b.build()
}

private fun dot(x: Float) = "M${x - 1.717f} 1.717a1.717 1.717 0 1 0 3.434 0a1.717 1.717 0 1 0 -3.434 0z"

// drawn on a grid of 60 across, the size it has on the phone it was designed on
private const val HEART = "M8.58 14.61 2.2 8.24A4.12 4.12 0 0 1 8.04 2.4L8.58 2.95 9.13 2.4A4.12 4.12 0 0 1 14.96 8.24L8.58 14.61Z"

object Glyph {
    val More = icon("more", MARK, 3.434f, fills = listOf(dot(1.717f), dot(8.583f), dot(15.45f)))
    val Down = icon("down", MARK, 10.3f, strokes = listOf("M0.707 0.707 8.583 8.583 16.46 0.707"))
    val Back = icon("back", 10.3f, MARK, strokes = listOf("M9.29 0.707 1.414 8.583 9.29 16.46"))
    val Heart = icon("heart", MARK, 16.3f, strokes = listOf(HEART))
    val HeartFull = icon("heartFull", MARK, 16.3f, fills = listOf(HEART), strokes = listOf(HEART))
    val Grip = icon("grip", 12.6f, 6f, strokes = listOf("M0 0.7H12.6M0 5.3H12.6"), width = 1.4f)
    val Plus = icon("plus", 14f, 14f, strokes = listOf("M7 0V14M0 7H14"), width = 1.8f)
    val Check = icon("check", 15f, 11.4f, strokes = listOf("M0.65 5.3 5.4 10.05 14.35 0.65"), width = 1.8f)
    val Close = icon("close", 11f, 11f, strokes = listOf("M0.6 0.6 10.4 10.4M10.4 0.6 0.6 10.4"), width = 1.6f)
}

@Composable
fun Glyph(icon: ImageVector, color: Color, modifier: Modifier = Modifier) {
    Image(icon, contentDescription = null, colorFilter = ColorFilter.tint(color), modifier = modifier.size(icon.defaultWidth, icon.defaultHeight))
}

private val glide = CubicBezierEasing(0.65f, 0f, 0.35f, 1f)

/**
 * Two bars, as far apart as they are wide, that lean together into a triangle.
 * The right edge of both shapes sits [inset] from the right edge of the box; [fromLeft], the same on the left.
 */
@Composable
fun PlayPause(
    playing: Boolean, box: Dp, inset: Dp, modifier: Modifier = Modifier, scale: Float = 1f, fromLeft: Boolean = false,
    onNext: (() -> Unit)? = null, onPrevious: (() -> Unit)? = null, onClick: () -> Unit,
) {
    val h = rememberHaptics()
    val t by animateFloatAsState(if (playing) 0f else 1f, tween(220, easing = glide), label = "play")
    val path = remember { Path() }
    Box(
        modifier.size(box)
            .semantics {
                contentDescription = if (playing) "Pause" else "Play"
                role = Role.Button
                customActions = listOfNotNull(
                    onNext?.let { CustomAccessibilityAction("Next song") { it(); true } },
                    onPrevious?.let { CustomAccessibilityAction("Previous song") { it(); true } },
                )
            }
            .press(shrink = true, onDown = { h.down() }) { h.up(!playing); onClick() },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val u = MARK / 60f * scale * density
            val right = size.width - inset.toPx(); val cy = size.height / 2f
            val w = 93.5f; val half = 54f
            // each corner: where it is in the pause, where it goes in the play (measured from the right edge)
            fun shape(vararg c: Float) {
                path.rewind()
                for (i in 0 until 4) {
                    val x = if (fromLeft) inset.toPx() + lerp(60f - c[i * 4], w - c[i * 4 + 2], t) * u else right - lerp(c[i * 4], c[i * 4 + 2], t) * u
                    val y = cy + lerp(c[i * 4 + 1], c[i * 4 + 3], t) * u
                    if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
                }
                path.close()
                drawPath(path, Color.White)
            }
            shape(60f, -60f, w, -half, 40f, -60f, w / 2 - 1.2f, -half / 2 + 0.693f, 40f, 60f, w / 2 - 1.2f, half / 2 - 0.693f, 60f, 60f, w, half)
            shape(20f, -60f, w / 2 + 1.2f, -half / 2 - 0.693f, 0f, -60f, 0f, 0f, 0f, 60f, 0f, 0f, 20f, 60f, w / 2 + 1.2f, half / 2 + 0.693f)
        }
    }
}
