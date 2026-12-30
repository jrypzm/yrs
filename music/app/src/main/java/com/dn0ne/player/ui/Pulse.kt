// Pearl. The glow is alive while the music plays: it drifts, and swells softly with the bass. The cover itself never moves.
package com.dn0ne.player.ui

import android.animation.ValueAnimator
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import androidx.annotation.RequiresApi
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.dn0ne.player.Ear
import kotlin.math.exp
import kotlin.math.sin
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map

/** One for the whole app, so that the light goes on as it was when the phone is turned or the song changes. */
class Pulse {
    /** Changes with every picture: whoever draws the light reads it. */
    val beat = mutableLongStateOf(0L)
    var time = 2f; private set
    var bass = 0f; private set
    /** 0 paused, 1 playing, and softly from one to the other. */
    var live = 0f; private set
    private var toLive = 0f; private var swell = 0f; private var last = 0L

    /** One step. Everything is eased twice, so nothing ever starts, stops or turns with a jerk. False once it has come to rest. */
    fun step(now: Long, playing: Boolean, heard: Float): Boolean {
        // after a hiccup the light goes on from where it was; it never leaps to catch up
        val dt = if (last == 0L) 0.016f else ((now - last) / 1e9f).coerceIn(0f, 0.034f); last = now
        val want = if (playing) 1f else 0f
        toLive += (want - toLive) * near(dt, 0.28f); live += (toLive - live) * near(dt, 0.28f)
        time += dt * live
        // where nothing can be heard it breathes by itself
        val b = if (!playing) 0f else if (heard < 0f) 0.34f + 0.16f * sin(time * 0.9f) else heard
        swell += (b - swell) * near(dt, if (b > swell) 0.10f else 0.62f)
        bass += (swell - bass) * near(dt, 0.10f)
        val rests = !playing && live < 0.002f && bass < 0.002f
        if (rests) { live = 0f; toLive = 0f; bass = 0f; swell = 0f; last = 0L }
        beat.longValue++
        return !rests
    }
    private fun near(dt: Float, tau: Float) = 1f - exp(-dt / tau)
    fun waits() { last = 0L }
}

val LocalPulse = staticCompositionLocalOf { Pulse() }

/** Runs only while a player is on the screen, once for each picture the screen shows. */
@Composable
internal fun rememberPulse(ui: Ui, pacer: Pacer): Pulse {
    val pulse = remember { Pulse() }
    val owner = LocalLifecycleOwner.current
    LaunchedEffect(ui, owner) {
        if (!ValueAnimator.areAnimatorsEnabled()) return@LaunchedEffect
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            try {
                combine(
                    ui.calm.map { it.isPlaying }.distinctUntilChanged(),
                    snapshotFlow { ui.focus || (ui.expand.value > 0f && ui.layer == Layer.None) }.distinctUntilChanged(),
                ) { playing, seen -> playing to seen }.collectLatest { (playing, seen) ->
                    Ear.listening = playing && seen
                    pulse.waits()
                    if (!seen) return@collectLatest
                    var asked = 0L
                    while (true) {
                        val more = withFrameNanos { now ->
                            // sixty even steps a second: more would cost battery and look the same on a light this soft
                            if (now - asked > 400_000_000L) { asked = now; pacer.steady() }
                            pulse.step(now, playing, if (playing) Ear.level(now) else 0f)
                        }
                        if (!more) break
                    }
                }
            } finally { Ear.listening = false }
        }
    }
    return pulse
}

/** How many dots of the small, soft copy one side of the cover is. All distances below are in these. */
internal const val DOTS = 103

/** Only a test ever turns it off. */
internal var shines = true

/** Drawn by the phone's graphics chip. Left alone, it is the picture it was given. */
@RequiresApi(33)
internal class Living(still: Bitmap, soft: Bitmap, most: Float, high: Int, side: Boolean) {
    val shader = RuntimeShader(LIGHT).apply {
        setInputShader("still", BitmapShader(still, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP))
        setInputShader("soft", BitmapShader(soft, Shader.TileMode.MIRROR, Shader.TileMode.MIRROR).apply { filterMode = BitmapShader.FILTER_MODE_LINEAR })
        setFloatUniform("unit", high.toFloat() / DOTS)
        setFloatUniform("most", most * 255f)
        setFloatUniform("side", if (side) 1f else 0f)
    }
    /** [dims]: paused, it gets darker as well as quiet. */
    fun set(p: Pulse, dims: Boolean) {
        shader.setFloatUniform("time", p.time); shader.setFloatUniform("bass", p.bass); shader.setFloatUniform("live", p.live)
        shader.setFloatUniform("dim", if (dims) 0.32f * (1f - p.live) else 0f)
    }
}

private const val LIGHT = """
uniform shader still;
uniform shader soft;
uniform float unit;
uniform float most;
uniform float side;
uniform float time;
uniform float bass;
uniform float live;
uniform float dim;

float grain(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float spot(float2 p, float2 c, float r) { float2 d = p - c; return exp(-dot(d, d) / (2.0 * r * r)); }

half4 main(float2 p) {
    half4 c = still.eval(p);
    float2 u = p / unit;
    // along: away from the cover. across: beside it
    float2 a = side > 0.5 ? u : u.yx;
    float m = smoothstep(82.0, 139.0, a.x);
    if (m <= 0.0) return c;
    float k = clamp((a.x - 85.0) / 70.0, 0.0, 1.0);
    float2 q = a + live * float2(-(5.0 + 34.0 * bass) * k + 4.5 * sin(a.x / 38.0 + time * 0.55),
                                 8.0 * sin(time * 0.42 + a.x / 60.0) + 5.0 * sin(time * 0.7 + 2.0));
    float3 g = float3(soft.eval(side > 0.5 ? q : q.yx).rgb) * most;
    float s = spot(a, float2(150.0 + 18.0 * sin(time * 0.37), 34.0 + 20.0 * sin(time * 0.53 + 1.0)), 30.0)
      + 0.9 * spot(a, float2(178.0 + 16.0 * cos(time * 0.31), 76.0 + 16.0 * cos(time * 0.47)), 26.0)
      + 0.7 * spot(a, float2(120.0 + 10.0 * sin(time * 0.6), 88.0), 24.0);
    float gain = 1.0 + live * (s * (0.12 + 0.85 * bass) - 0.10);
    float y = max(dot(g, float3(0.3333)), 0.01);
    // it grows ever more slowly towards a light the words can still be read on. No branch here: any edge in the sum is an edge on the screen
    float room = 84.0 - y;
    room = 0.5 * (room + sqrt(room * room + 400.0));
    float more = y * (gain - 1.0);
    float over = max(more, 0.0) / room;
    g *= 1.0 + more / (y * sqrt(1.0 + over * over));
    float3 o = mix(float3(c.rgb) * 255.0, g, m) * (1.0 - m * dim);
    // what falls between two steps of brightness is spread, so no rings show; black stays black
    o += (grain(p) + grain(p + 61.7) - 1.0) * m * clamp(max(o.r, max(o.g, o.b)) / 3.0, 0.0, 1.0);
    return half4(half3(clamp(o, 0.0, 255.0) / 255.0), 1.0);
}
"""
