// Pearl hears the song it plays: how strong the bass is, at the very moment it leaves the phone.
// It listens to its own sound on its way out, so it needs no microphone. That costs a thousandth of one core.
package com.dn0ne.player

import android.content.Context
import android.media.AudioTrack
import android.os.Build
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionParameters
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.exp
import kotlin.math.sqrt

object Ear {
    private const val KEPT = 1024
    private const val STEP = 60                 // sixty times a second
    private val times = LongArray(KEPT) { Long.MIN_VALUE }
    private val levels = FloatArray(KEPT)
    private var next = 0
    private var moment = 0L
    private var momentAt = 0L

    private var rate = 0; private var channels = 0; private var encoding = C.ENCODING_INVALID
    private var every = 1; private var group = 1; private var held = 0; private var sum = 0f
    private var one = 0f; private var two = 0f; private var soft = 0f
    private var energy = 0f; private var counted = 0; private var perStep = 1
    /** The loudest bass of the last while: a quiet song moves the light as much as a loud one. */
    private var top = FLOOR; private var fall = 1f
    private const val FLOOR = 0.03f

    @Synchronized fun format(rate: Int, channels: Int, encoding: Int) {
        // the next song is prepared seconds before this one is over: what was heard of this one still counts until then
        if (rate == this.rate && channels == this.channels && encoding == this.encoding) return
        this.rate = rate; this.channels = channels; this.encoding = encoding
        every = (rate / 40_000).coerceAtLeast(1)
        group = (rate / every / 5000).coerceAtLeast(1)
        val slow = rate.toFloat() / every / group
        soft = 1f - exp(-2f * Math.PI.toFloat() * 150f / slow)
        perStep = (slow / STEP).toInt().coerceAtLeast(1)
        fall = exp(-1f / (STEP * 9f))
        held = 0; sum = 0f; one = 0f; two = 0f; energy = 0f; counted = 0
    }

    @Synchronized fun clear() {
        momentAt = maxOf(momentAt, System.nanoTime())
        times.fill(Long.MIN_VALUE); next = 0; held = 0; sum = 0f; one = 0f; two = 0f; energy = 0f; counted = 0
    }

    /** What is playing out right now, on the sound's own clock. */
    @Synchronized fun at(us: Long, now: Long) { moment = us; momentAt = now }

    private var stopped = 1L
    /** The sound itself starts or stops, a moment after it was asked to. */
    @Synchronized fun runs(on: Boolean, now: Long) { stopped = if (on) 0L else now; if (on) momentAt = maxOf(momentAt, now) }
    /** Milliseconds the sound has gone on since the player last looked: while it rests, that is up to a second. */
    @Synchronized fun since(now: Long): Long = (((if (stopped != 0L) stopped else now) - momentAt) / 1_000_000L).coerceIn(0L, 1_500L)

    /** The phone's own sound chip has the song, packed as it is: nothing is heard here, and the player itself knows the moment. */
    @Volatile var away = false

    /** With the battery saver there is no light to move. */
    @Volatile var deaf = false

    @Synchronized fun hear(buffer: ByteBuffer, us: Long) {
        if (deaf || rate <= 0 || channels <= 0) return
        val b = buffer.duplicate().order(ByteOrder.nativeOrder())
        val size = when (encoding) { C.ENCODING_PCM_16BIT -> 2; C.ENCODING_PCM_24BIT -> 3; C.ENCODING_PCM_32BIT, C.ENCODING_PCM_FLOAT -> 4; else -> return }
        val frame = size * channels
        val frames = b.remaining() / frame
        var p = b.position()
        for (i in 0 until frames step every) {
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
            p += frame * every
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
        val t = moment + ((now - momentAt) / 1000).coerceIn(0L, 1_500_000L)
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

/**
 * The way out for the sound, with an ear held to it. Nothing about the sound itself is touched.
 *
 * It also lets the phone rest: up to [DEEP] seconds of sound lie ready, and nothing new is taken until only [LOW] are left. So a
 * song is unpacked in one go every few seconds instead of in crumbs all the time. Pausing and jumping are as quick as ever: what
 * lies ready is then simply held, or thrown away.
 */
@OptIn(UnstableApi::class)
internal class Listened(out: AudioSink) : ForwardingAudioSink(out) {
    private var pcm = false
    private var rate = 0; private var frame = 0
    private var last = Long.MIN_VALUE; private var lastEnds = 0L
    private var until = Long.MIN_VALUE                          // the sound handed over so far ends here
    private var filling = true

    override fun configure(inputFormat: Format, specifiedBufferSize: Int, outputChannels: IntArray?) {
        super.configure(inputFormat, specifiedBufferSize, outputChannels)
        pcm = inputFormat.sampleMimeType == MimeTypes.AUDIO_RAW; Ear.away = !pcm
        if (pcm) {
            rate = inputFormat.sampleRate; frame = Util.getPcmFrameSize(inputFormat.pcmEncoding, inputFormat.channelCount)
            Ear.format(rate, inputFormat.channelCount, inputFormat.pcmEncoding)
        }
    }

    override fun handleBuffer(buffer: ByteBuffer, presentationTimeUs: Long, encodedAccessUnitCount: Int): Boolean {
        if (!pcm) return super.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        val fresh = presentationTimeUs != last
        // a piece that was begun is always finished
        if (fresh && !filling) {
            val at = super.getCurrentPositionUs(false)
            if (at != AudioSink.CURRENT_POSITION_NOT_SET && until - at > LOW_US) return false
            filling = true
        }
        // the same piece may be offered several times before there is room for it
        if (fresh) {
            last = presentationTimeUs; lastEnds = presentationTimeUs + buffer.remaining() / frame * 1_000_000L / rate
            Ear.hear(buffer, presentationTimeUs)
        }
        val taken = super.handleBuffer(buffer, presentationTimeUs, encodedAccessUnitCount)
        if (taken) until = lastEnds else if (until != Long.MIN_VALUE && deep(until)) filling = false
        return taken
    }

    /** Full, and not merely slow to begin. */
    private fun deep(until: Long): Boolean {
        val at = super.getCurrentPositionUs(false)
        return at != AudioSink.CURRENT_POSITION_NOT_SET && until - at > LOW_US + 500_000L
    }

    override fun getCurrentPositionUs(sourceEnded: Boolean): Long {
        val us = super.getCurrentPositionUs(sourceEnded)
        if (us != AudioSink.CURRENT_POSITION_NOT_SET) Ear.at(us, System.nanoTime())
        return us
    }

    override fun play() { super.play(); Ear.runs(true, System.nanoTime()) }
    override fun pause() { super.pause(); Ear.runs(false, System.nanoTime()) }

    private fun anew() { last = Long.MIN_VALUE; until = Long.MIN_VALUE; filling = true; Ear.clear() }
    override fun handleDiscontinuity() { super.handleDiscontinuity(); filling = true }
    override fun flush() { super.flush(); anew() }
    override fun reset() { super.reset(); anew() }

    companion object { const val DEEP = 8; const val LOW_US = 2_000_000L }
}

@OptIn(UnstableApi::class)
internal class Heard(context: Context) : DefaultRenderersFactory(context) {
    init {
        // From Android 17 on a song can be unpacked right here instead of in another program, which saves handing every crumb to and fro.
        // Android does not do so by itself yet. Should one of them fail, the usual one takes over.
        setMediaCodecSelector { type, secure, tunnel -> MediaCodecSelector.DEFAULT.getDecoderInfos(type, secure, tunnel).sortedByDescending { it.name.startsWith("c2.android.inproc.") } }
        setEnableDecoderFallback(true)
    }

    override fun buildAudioSink(context: Context, enableFloatOutput: Boolean, enableAudioOutputPlaybackParams: Boolean): AudioSink =
        Listened(
            DefaultAudioSink.Builder(context).setEnableFloatOutput(enableFloatOutput).setEnableAudioOutputPlaybackParameters(enableAudioOutputPlaybackParams)
                .setAudioTrackBufferSizeProvider { least, encoding, mode, frame, rate, bits, speed ->
                    val usual = DefaultAudioSink.AudioTrackBufferSizeProvider.DEFAULT.getBufferSizeInBytes(least, encoding, mode, frame, rate, bits, speed)
                    // all apps' sound shares one small shelf: very fine recordings get fewer seconds, not more room
                    if (mode != DefaultAudioSink.OUTPUT_MODE_PCM) usual else maxOf(usual, minOf(Listened.DEEP * rate * frame, SHELF) / frame * frame)
                }
                .setAudioTrackProvider { config, attributes, session, ctx ->
                    DefaultAudioSink.AudioTrackProvider.DEFAULT.getAudioTrack(config, attributes, session, ctx).also {
                        // Android would wait until all of it is full; a quarter of a second is plenty to begin with
                        if (Build.VERSION.SDK_INT >= 31 && !config.offload && it.state == AudioTrack.STATE_INITIALIZED) runCatching { it.setStartThresholdInFrames((it.sampleRate / 4).coerceIn(1, it.bufferCapacityInFrames)) }
                    }
                }
                .build()
        )

    private companion object { const val SHELF = 1_600_000 }
}

/**
 * A player that rests knows only where the song was when it last looked. This one always knows where it is: everything that shows
 * a time, or remembers one, asks here.
 */
@OptIn(UnstableApi::class)
internal class Punctual(private val engine: ExoPlayer) : ForwardingPlayer(engine) {
    private var said = -1L
    init {
        engine.addListener(object : Player.Listener {
            override fun onPositionDiscontinuity(from: Player.PositionInfo, to: Player.PositionInfo, reason: Int) { said = -1L }
            override fun onMediaItemTransition(item: MediaItem?, reason: Int) { said = -1L }
        })
    }
    override fun getCurrentPosition(): Long {
        val at = engine.currentPosition
        if (engine.playbackState != Player.STATE_READY || Ear.away) { said = -1L; return at }
        val end = engine.duration
        val now = (at + Ear.since(System.nanoTime())).let { if (end != C.TIME_UNSET) minOf(it, maxOf(at, end)) else it }
        // for a blink around a pause the two halves of the player disagree; a song that only plays never goes back
        if (said < 0L || now >= said || said - now > 1_600L) said = now
        return said
    }
    override fun getContentPosition(): Long = currentPosition
}

/**
 * With the battery saver the phone's sound chip may unpack the song by itself, if it can and without gaps between songs, and the processor
 * sleeps on. Nothing of Pearl's needs to hear the song then. A phone that can't plays as before.
 */
@OptIn(UnstableApi::class)
internal fun rests(player: Player, on: Boolean) {
    val want = TrackSelectionParameters.AudioOffloadPreferences.Builder()
        .setAudioOffloadMode(if (on && Build.VERSION.SDK_INT >= 31) TrackSelectionParameters.AudioOffloadPreferences.AUDIO_OFFLOAD_MODE_ENABLED else TrackSelectionParameters.AudioOffloadPreferences.AUDIO_OFFLOAD_MODE_DISABLED)
        .setIsGaplessSupportRequired(true).build()
    val now = player.trackSelectionParameters
    if (now.audioOffloadPreferences != want) player.trackSelectionParameters = now.buildUpon().setAudioOffloadPreferences(want).build()
}

/** The player, as Pearl always makes it: it wakes the phone only when there is something to do. */
@OptIn(UnstableApi::class)
internal fun player(context: Context): ExoPlayer = ExoPlayer.Builder(context, Heard(context)).experimentalSetDynamicSchedulingEnabled(true)
    // while there is sound Android keeps the phone awake by itself
    .setWakeMode(C.WAKE_MODE_NONE).build()
