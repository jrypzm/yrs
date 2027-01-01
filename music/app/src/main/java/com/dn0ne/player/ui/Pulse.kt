// Pearl. The glow is alive while the music plays: it drifts, and swells softly with the bass. The cover itself never moves.
package com.dn0ne.player.ui

import android.animation.ValueAnimator
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.RuntimeShader
import android.graphics.Shader
import android.os.PowerManager
import android.os.SystemClock
import androidx.annotation.RequiresApi
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.dn0ne.player.Ear
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.sin
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.callbackFlow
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
    /** 0 still, 1 moving, and softly from one to the other. */
    var live = 0f; private set
    /** 0 while the music plays, 1 when it is paused: then it is darker as well. */
    var dark = 0f; private set
    private var toLive = 0f; private var toDark = 0f; private var swell = 0f; private var last = 0L

    /** One step. Everything is eased twice, so nothing ever starts, stops or turns with a jerk. False once it has come to rest. */
    fun step(now: Long, playing: Boolean, moves: Boolean, heard: Float): Boolean {
        // after a hiccup the light goes on from where it was; it never leaps to catch up
        val dt = if (last == 0L) 0.016f else ((now - last) / 1e9f).coerceIn(0f, 0.036f); last = now
        toDark += ((if (playing) 0f else 1f) - toDark) * near(dt, 0.28f); dark += (toDark - dark) * near(dt, 0.28f)
        toLive += ((if (moves) 1f else 0f) - toLive) * near(dt, 0.28f); live += (toLive - live) * near(dt, 0.28f)
        time += dt * live
        // where nothing can be heard it breathes by itself
        val b = if (!moves) 0f else if (heard < 0f) 0.34f + 0.16f * sin(time * 0.9f) else heard
        swell += (b - swell) * near(dt, if (b > swell) 0.10f else 0.62f)
        bass += (swell - bass) * near(dt, 0.10f)
        val wants = if (playing) 0f else 1f
        val rests = !moves && live < 0.002f && bass < 0.002f && abs(dark - wants) < 0.002f
        if (rests) { live = 0f; toLive = 0f; dark = wants; toDark = wants; bass = 0f; swell = 0f; last = 0L }
        beat.longValue++
        return !rests
    }
    private fun near(dt: Float, tau: Float) = 1f - exp(-dt / tau)
    fun waits() { last = 0L }
}

val LocalPulse = staticCompositionLocalOf { Pulse() }

/** Is the phone told to save its battery? Then the light keeps still. */
private fun saving(ctx: Context) = callbackFlow {
    val power = ctx.getSystemService(PowerManager::class.java)
    val told = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { trySend(power.isPowerSaveMode) } }
    ContextCompat.registerReceiver(ctx, told, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED)
    trySend(power.isPowerSaveMode)
    awaitClose { ctx.unregisterReceiver(told) }
}.distinctUntilChanged()

/** How long after the last touch the light slows its steps, and what the steps are. */
private const val ALONE = 12_000L
private const val SIXTY = 16_666_667L
private const val THIRTY = 33_333_333L

/** Runs only while a player is on the screen. */
@Composable
internal fun rememberPulse(ui: Ui, pacer: Pacer): Pulse {
    val pulse = remember { Pulse() }
    val owner = LocalLifecycleOwner.current
    val ctx = LocalContext.current
    LaunchedEffect(ui, owner) {
        owner.repeatOnLifecycle(Lifecycle.State.STARTED) {
            ui.touched = SystemClock.uptimeMillis()
            try {
                combine(
                    ui.calm.map { it.isPlaying }.distinctUntilChanged(),
                    snapshotFlow { ui.focus || (ui.expand.value > 0f && ui.layer == Layer.None) }.distinctUntilChanged(),
                    saving(ctx).combine(snapshotFlow { Saver.on }) { phone, pearl -> phone || pearl },
                ) { playing, seen, saves -> Triple(playing, seen, saves) }.collectLatest { (playing, seen, saves) ->
                    pulse.waits(); ui.lit = false
                    if (!seen) return@collectLatest
                    val moves = playing && !saves && ValueAnimator.areAnimatorsEnabled()
                    ui.lit = moves
                    var asked = 0L; var drawn = 0L
                    while (true) {
                        val more = withFrameNanos { now ->
                            // Sixty even steps a second while someone is there. Left alone it takes thirty: it moves so slowly that
                            // the eye finds no difference, and the phone does half the work.
                            val step = if (SystemClock.uptimeMillis() - ui.touched > ALONE) THIRTY else SIXTY
                            if (now - drawn < step - 4_000_000L) return@withFrameNanos true
                            drawn = now
                            if (now - asked > 400_000_000L) { asked = now; pacer.steady() }
                            // the line goes along, in the same picture
                            ui.tick?.invoke(now)
                            pulse.step(now, playing, moves, if (moves) Ear.level(now) else 0f)
                        }
                        if (!more) break
                        if (SystemClock.uptimeMillis() - ui.touched > ALONE) delay(20)
                    }
                }
            } finally { ui.lit = false }
        }
    }
    return pulse
}

/** How many dots of the small, soft copy one side of the cover is. All distances below are in these. */
internal const val DOTS = 103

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
        // everything that is the same for the whole picture is worked out here, once, and not again for every dot
        val t = p.time; val b = p.bass; val l = p.live; val turn = 2f * Math.PI.toFloat()
        fun round(v: Float) = (v / turn).let { it - kotlin.math.floor(it) }
        shader.setFloatUniform("waves", round(t * 0.55f), round(t * 0.42f))
        shader.setFloatUniform("shift", l * -(5f + 34f * b), l * 4.5f, l * 8f, l * 5f * sin(t * 0.7f + 2f))
        shader.setFloatUniform("one", 150f + 18f * sin(t * 0.37f), 34f + 20f * sin(t * 0.53f + 1f))
        shader.setFloatUniform("two", 178f + 16f * cos(t * 0.31f), 76f + 16f * cos(t * 0.47f))
        shader.setFloatUniform("three", 120f + 10f * sin(t * 0.6f), 88f)
        shader.setFloatUniform("swell", l * (0.12f + 0.85f * b), l * 0.10f)
        shader.setFloatUniform("dim", if (dims) 0.32f * p.dark else 0f)
    }
}

private const val LIGHT = """
uniform shader still;
uniform shader soft;
uniform float unit;
uniform float most;
uniform float side;
uniform float2 waves;
uniform float4 shift;
uniform float2 one;
uniform float2 two;
uniform float2 three;
uniform float2 swell;
uniform float dim;

float grain(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
// a wave and a round spot of light, without the slow functions: both are smooth to the eye and beyond
float wave(float t) { float s = fract(t) - 0.5; return s * (16.0 * abs(s) - 8.0); }
float spot(float2 p, float2 c, float r) { float2 d = (p - c) * r; float k = max(1.0 - dot(d, d), 0.0); return k * k * k; }

half4 main(float2 p) {
    half4 c = still.eval(p);
    float2 u = p / unit;
    // along: away from the cover. across: beside it
    float2 a = side > 0.5 ? u : u.yx;
    float m = smoothstep(82.0, 139.0, a.x);
    float k = clamp((a.x - 85.0) / 70.0, 0.0, 1.0);
    float2 q = a + float2(shift.x * k + shift.y * wave(a.x * 0.0041882 + waves.x), shift.z * wave(a.x * 0.0026526 + waves.y) + shift.w);
    float3 g = float3(soft.eval(side > 0.5 ? q : q.yx).rgb) * most;
    float s = spot(a, one, 0.0125) + 0.9 * spot(a, two, 0.0144) + 0.7 * spot(a, three, 0.0156);
    float y = max(dot(g, float3(0.3333)), 0.01);
    // it grows ever more slowly towards a light the words can still be read on. No branch here: any edge in the sum is an edge on the screen
    float room = 84.0 - y;
    room = 0.5 * (room + sqrt(room * room + 400.0));
    float more = y * (s * swell.x - swell.y);
    float over = max(more, 0.0) / room;
    g *= 1.0 + more / (y * sqrt(1.0 + over * over));
    float3 o = mix(float3(c.rgb) * 255.0, g, m) * (1.0 - m * dim);
    // what falls between two steps of brightness is spread, so no rings show; black stays black
    o += (grain(p) + grain(p + 61.7) - 1.0) * m * clamp(max(o.r, max(o.g, o.b)) / 3.0, 0.0, 1.0);
    return half4(half3(clamp(o, 0.0, 255.0) / 255.0), 1.0);
}
"""
