// Pearl hears the song it plays: how strong the bass is, at the very moment it leaves the phone.
// It listens to its own sound on its way out, so it needs no microphone, and only while someone is looking.
package com.dn0ne.player

import android.content.Context
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.exp
import kotlin.math.sqrt

object Ear {
    /** Is there a glow on the screen that wants to know? */
    @Volatile var listening = false

    private const val KEPT = 1024
    private const val STEP = 60                 // sixty times a second
    private val times = LongArray(KEPT) { Long.MIN_VALUE }
    private val levels = FloatArray(KEPT)
    private var next = 0
    private var moment = 0L
    private var momentAt = 0L

    private var rate = 0; private var channels = 0; private var encoding = C.ENCODING_INVALID
    private var group = 1; private var held = 0; private var sum = 0f
    private var one = 0f; private var two = 0f; private var soft = 0f
    private var energy = 0f; private var counted = 0; private var perStep = 1
    /** The loudest bass of the last while: a quiet song moves the light as much as a loud one. */
    private var top = FLOOR; private var fall = 1f
    private const val FLOOR = 0.03f

    @Synchronized fun format(rate: Int, channels: Int, encoding: Int) {
        this.rate = rate; this.channels = channels; this.encoding = encoding
        group = (rate / 5000).coerceAtLeast(1)
        val slow = rate.toFloat() / group
        soft = 1f - exp(-2f * Math.PI.toFloat() * 150f / slow)
        perStep = (slow / STEP).toInt().coerceAtLeast(1)
        fall = exp(-1f / (STEP * 9f))
        clear()
    }

    @Synchronized fun clear() {
        times.fill(Long.MIN_VALUE); next = 0; held = 0; sum = 0f; one = 0f; two = 0f; energy = 0f; counted = 0
    }

    /** What is playing out right now, on the sound's own clock. */
    @Synchronized fun at(us: Long, now: Long) { moment = us; momentAt = now }

    @Synchronized fun hear(buffer: ByteBuffer, us: Long) {
        if (rate <= 0 || channels <= 0) return
        val b = buffer.duplicate().order(ByteOrder.nativeOrder())
        val size = when (encoding) { C.ENCODING_PCM_16BIT -> 2; C.ENCODING_PCM_24BIT -> 3; C.ENCODING_PCM_32BIT, C.ENCODING_PCM_FLOAT -> 4; else -> return }
        val frame = size * channels
        val frames = b.remaining() / frame
        var p = b.position()
        for (i in 0 until frames) {
            // the first two channels are enough for the bass
            for (c in 0 until minOf(2, channels)) {
                val q = p + c * size
                sum += when (encoding) {
                    C.ENCODING_PCM_16BIT -> b.getShort(q) / 32768f
                    C.ENCODING_PCM_24BIT -> ((b.get(q + 2).toInt() shl 8) or (b.get(q + 1).toInt() and 255)) / 32768f
                    C.ENCODING_PCM_32BIT -> b.getInt(q) / 2147483648f
                    else -> b.getFloat(q)
                }
            }
            p += frame
            if (++held < group) continue
            val s = sum / (group * minOf(2, channels)); held = 0; sum = 0f
            one += (s - one) * soft; two += (one - two) * soft
            energy += two * two
            if (++counted < perStep) continue
            val loud = sqrt(energy / counted); energy = 0f; counted = 0
            top = maxOf(loud, top * fall, FLOOR)
            times[next] = us + i * 1_000_000L / rate; levels[next] = (loud / top).coerceIn(0f, 1f)
            next = (next + 1) % KEPT
        }
    }

    /** 0 to 1, or less than 0 when nothing was heard for this moment. */
    @Synchronized fun level(now: Long): Float {
        val t = moment + ((now - momentAt) / 1000).coerceIn(0L, 400_000L)
        var after = -1
        for (k in 1..KEPT) {
            val i = (next - k + KEPT) % KEPT
            if (times[i] == Long.MIN_VALUE) return -1f
            if (times[i] <= t) {
                if (t - times[i] > 250_000L) return -1f
                if (after < 0) return levels[i]
                val gap = (times[after] - times[i]).coerceAtLeast(1L)
                return levels[i] + (levels[after] - levels[i]) * ((t - times[i]).toFloat() / gap).coerceIn(0f, 1f)
            }
            after = i
        }
        return -1f
    }
}

/** The way out for the sound, with an ear held to it. Nothing about the sound itself is touched. */
@OptIn(UnstableApi::class)
internal class Listened(out: AudioSink) : ForwardingAudioSink(out) {
    private var pcm = false
    private var last = Long.MIN_VALUE

    override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        super.configure(inputFormat, specifiedBufferSize, outputChannels)
        pcm = inputFormat.sampleMimeType == MimeTypes.AUDIO_RAW
        if (pcm) Ear.format(inputFormat.sampleRate, inputFormat.channelCount, inputFormat.pcmEncoding)
    }

    override fun handleBuffer(buffer: ByteBuffer, presentationTimeUs: Long, encodedAccessUnitCount: Int): Boolean {
        // the same piece may be offered several times before there is room for it
        if (Ear.listening && pcm && presentationTimeUs != last) { last = presentationTimeUs; Ear.hear(buffer, presentationTimeUs) }
        return super.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
    }

    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val us = super.getCurrentPositionUs(sourceEnded)
        if (us != AudioSink.CURRENT_POSITION_NOT_SET) Ear.at(us, System.nanoTime())
        return us
    }

    override fun flush() { super.flush(); last = Long.MIN_VALUE; Ear.clear() }
    override fun reset() { super.reset(); last = Long.MIN_VALUE; Ear.clear() }
}

@OptIn(UnstableApi::class)
internal class Heard(context: Context) : DefaultRenderersFactory(context) {
    override fun buildAudioSink(context: Context, enableFloatOutput: Boolean, enableAudioTrackPlaybackParams: Boolean): AudioSink? =
        super.buildAudioSink(context, enableFloatOutput, enableAudioTrackPlaybackParams)?.let(::Listened)
}
