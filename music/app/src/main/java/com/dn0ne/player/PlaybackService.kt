package com.dn0ne.player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.audiofx.Equalizer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.OptIn
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.MediaStyleNotificationHelper
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.out.Front
import com.dn0ne.player.out.Press
import com.dn0ne.player.out.open
import com.dn0ne.player.out.pressed
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.koin.android.ext.android.get
import java.lang.Exception

private class EqualizerSettings(context: Context) {
    private val sharedPreferences =
        context.getSharedPreferences("equalizer-settings", Context.MODE_PRIVATE)

    private val isEnabledKey = "is-equalizer-enabled"
    private val bandFrequenciesKey = "band-frequencies"
    private val lowerLevelLimitKey = "lower-level-limit"
    private val upperLevelLimitKey = "upper-level-limit"
    private val bandLevelsKey = "band-levels"

    var isEnabled: Boolean
        get() = sharedPreferences.getBoolean(isEnabledKey, false)
        set(value) {
            with(sharedPreferences.edit()) {
                putBoolean(isEnabledKey, value)
                apply()
            }
        }

    var bandFrequencies: List<String>?
        get() = sharedPreferences.getString(bandFrequenciesKey, null)
            ?.let { Json.decodeFromString(it) }
        set(value) {
            with(sharedPreferences.edit()) {
                putString(bandFrequenciesKey, value?.let { Json.encodeToString(it) })
                apply()
            }
        }

    var lowerLevelLimit: Int
        get() = sharedPreferences.getInt(lowerLevelLimitKey, 0)
        set(value) {
            with(sharedPreferences.edit()) {
                putInt(lowerLevelLimitKey, value)
                apply()
            }
        }

    var upperLevelLimit: Int
        get() = sharedPreferences.getInt(upperLevelLimitKey, 0)
        set(value) {
            with(sharedPreferences.edit()) {
                putInt(upperLevelLimitKey, value)
                apply()
            }
        }

    var bandLevels: List<Short>?
        get() = sharedPreferences.getString(bandLevelsKey, null)
            ?.let { Json.decodeFromString(it) }
        set(value) {
            with(sharedPreferences.edit()) {
                putString(bandLevelsKey, value?.let { Json.encodeToString(it) })
                apply()
            }
        }
}

class EqualizerController(context: Context) {
    private val _settings = EqualizerSettings(context)
    private var _audioSessionId: Int? = null
    var equalizer: Equalizer? = null
        private set

    init {
        firstLaunchInit()
    }

    private val _isEqEnabled = MutableStateFlow(_settings.isEnabled)
    val isEqEnabled = _isEqEnabled.asStateFlow()
    fun updateIsEqEnabled(value: Boolean) {
        _isEqEnabled.update { value }
        _settings.isEnabled = value

        _audioSessionId?.let {
            updateEqualizer(it)
        }
    }

    private val _bandFrequencies = MutableStateFlow<List<String>?>(_settings.bandFrequencies)
    val bandFrequencies = _bandFrequencies.asStateFlow()

    private val _lowerLevelLimit = MutableStateFlow<Short>(_settings.lowerLevelLimit.toShort())
    val lowerLevelLimit = _lowerLevelLimit.asStateFlow()

    private val _upperLevelLimit = MutableStateFlow<Short>(_settings.upperLevelLimit.toShort())
    val upperLevelLimit = _upperLevelLimit.asStateFlow()

    private val _bandLevels = MutableStateFlow(_settings.bandLevels)
    val bandLevels = _bandLevels.asStateFlow()
    fun updateBandLevels(levels: List<Short>) {
        _bandLevels.update { levels }
        _settings.bandLevels = levels

        _audioSessionId?.let {
            updateEqualizer(it)
        }
    }

    fun updateEqualizer(audioSessionId: Int) {
        equalizer?.release()

        _audioSessionId = audioSessionId

        if (!_settings.isEnabled) return

        equalizer = Equalizer(Int.MAX_VALUE, audioSessionId).apply {
            enabled = true

            _settings.bandLevels?.forEachIndexed { band, level ->
                setBandLevel(band.toShort(), level)
            }
        }
    }

    fun releaseEqualizer() {
        equalizer?.release()
        equalizer = null
    }

    fun resetBandLevels() {
        _settings.bandLevels?.let { bandLevels ->
            val defaultLevels = List<Short>(bandLevels.size) { 0 }
            _settings.bandLevels = defaultLevels
            _bandLevels.update {
                defaultLevels
            }
        }

        _audioSessionId?.let {
            updateEqualizer(it)
        }
    }

    private fun firstLaunchInit() {
        if (_settings.bandFrequencies == null || _settings.bandLevels == null) {
            try {
                val audioTrack = AudioTrack.Builder()
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setSampleRate(44100)
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(AudioTrack.getMinBufferSize(44100, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT))
                    .build()

                Equalizer(0, audioTrack.audioSessionId).run {
                    enabled = false

                    val defaultLevels = List<Short>(numberOfBands.toInt()) { 0 }
                    _settings.bandLevels = defaultLevels

                    val bandFreqs = List(numberOfBands.toInt()) {
                        getBandFreqRange(it.toShort()).joinToString("-") {
                            (it / 1000).toString()
                        } + "Hz"
                    }
                    _settings.bandFrequencies = bandFreqs

                    val lowerLevelLimit = bandLevelRange[0]
                    _settings.lowerLevelLimit = lowerLevelLimit.toInt()

                    val upperLevelLimit = bandLevelRange[1]
                    _settings.upperLevelLimit = upperLevelLimit.toInt()

                    release()
                }

                audioTrack.release()
            } catch (e: Exception) {
                Log.e("FIRST LAUNCH EQUALIZER INITIALIZATION", e.message, e)
            }
        }
    }
}

class PlaybackService : MediaSessionService() {
    private var mediaSession: MediaSession? = null
    private val equalizerController = get<EqualizerController>()
    private val saved = get<SavedPlayerState>()
    private val handler = Handler(Looper.getMainLooper())
    private var broken = 0
    lateinit var front: Front
        private set

    /** Remember the moment now and then, so even a sudden stop loses only seconds. */
    private val keep = object : Runnable {
        override fun run() {
            saveMoment()
            if (mediaSession?.player?.isPlaying == true) handler.postDelayed(this, KEEP_MS)
        }
    }

    private fun saveMoment() {
        val player = mediaSession?.player ?: return
        val uri = player.currentMediaItem?.mediaId?.takeIf { it.isNotEmpty() } ?: return
        saved.saveMoment(uri, player.currentPosition)
    }

    @OptIn(UnstableApi::class)
    override fun onCreate() {
        super.onCreate()

        val shouldHandleAudioFocus = get<Settings>().handleAudioFocus
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        val player = ExoPlayer.Builder(this)
            .setAudioAttributes(audioAttributes, shouldHandleAudioFocus)
            .setHandleAudioBecomingNoisy(true)
            .build()

        player.addListener(object : Player.Listener {
            @OptIn(UnstableApi::class)
            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_READY || playbackState == Player.STATE_BUFFERING) {
                    val audioSessionId = player.audioSessionId
                    if (audioSessionId != C.AUDIO_SESSION_ID_UNSET) {
                        equalizerController.updateEqualizer(audioSessionId)
                    }
                }
            }
        })
        player.addListener(object : Player.Listener {
            override fun onEvents(p: Player, events: Player.Events) {
                if (events.containsAny(Player.EVENT_IS_PLAYING_CHANGED, Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_POSITION_DISCONTINUITY)) {
                    saveMoment()
                    handler.removeCallbacks(keep)
                    if (p.isPlaying) { broken = 0; handler.postDelayed(keep, KEEP_MS) }
                }
            }

            // A file that can't be played: step over it instead of falling silent, but never circle forever.
            override fun onPlayerError(error: PlaybackException) {
                Log.w("PlaybackService", "Could not play ${player.currentMediaItem?.mediaId}", error)
                if (++broken > MAX_BROKEN || !player.hasNextMediaItem()) return
                player.seekToNextMediaItem()
                player.prepare()
                player.play()
            }
        })

        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        mediaSession = MediaSession.Builder(this, player)
            .setSessionActivity(pendingIntent)
            .build()

        setMediaNotificationProvider(DefaultMediaNotificationProvider(this).apply { setSmallIcon(R.drawable.ic_shell) })
        // 1.0.20 had a notification of its own; its channel goes with it
        getSystemService(NotificationManager::class.java).deleteNotificationChannel("playing")
        front = Front(this, player, get(), get(), get())
        front.start()
        running = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        pressed(intent)?.let { act(it) }
        return super.onStartCommand(intent, flags, startId)
    }

    /** A button outside the app. Pearl may not have been running: then the last list is put back first. */
    @OptIn(UnstableApi::class)
    private fun act(press: Press) {
        val player = mediaSession?.player ?: return
        // Android gives a woken service a few seconds to show itself, whatever comes of the press
        if (!player.isPlaying) runCatching {
            ServiceCompat.startForeground(this, DefaultMediaNotificationProvider.DEFAULT_NOTIFICATION_ID, awake(), if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK else 0)
            handler.removeCallbacks(rest); handler.postDelayed(rest, 4_000L)
        }.onFailure { Log.w("PlaybackService", "Could not come forward", it) }
        if (player.mediaItemCount == 0) {
            val last = saved.read() ?: return
            val at = last.at.takeIf { last.uris.getOrNull(it) == last.current } ?: last.uris.indexOf(last.current).coerceAtLeast(0)
            if (last.uris.isEmpty()) return
            player.setMediaItems(last.uris.map { mediaItemOf(Uri.parse(it)) }, at, if (last.uris[at] == last.current) last.position else 0L)
            player.repeatMode = if (last.rest != null) Player.REPEAT_MODE_ALL else when (saved.playbackMode) { PlaybackMode.RepeatOne -> Player.REPEAT_MODE_ONE; PlaybackMode.Repeat -> Player.REPEAT_MODE_ALL; else -> Player.REPEAT_MODE_OFF }
        }
        when (press) {
            Press.Play -> if (player.playWhenReady && (player.playbackState == Player.STATE_READY || player.playbackState == Player.STATE_BUFFERING)) player.pause() else {
                if (player.playbackState == Player.STATE_IDLE) player.prepare()
                if (player.playbackState == Player.STATE_ENDED) player.seekToDefaultPosition()
                player.play()
            }
            Press.Next -> if (player.hasNextMediaItem()) player.seekToNextMediaItem()
            else -> Unit
        }
        saveMoment()
    }

    /** The phone's own music card, for the moment before the player draws it itself. */
    @OptIn(UnstableApi::class)
    private fun awake(): Notification {
        val channel = DefaultMediaNotificationProvider.DEFAULT_CHANNEL_ID
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(channel, getString(DefaultMediaNotificationProvider.DEFAULT_CHANNEL_NAME_RESOURCE_ID), NotificationManager.IMPORTANCE_LOW)
        )
        return NotificationCompat.Builder(this, channel).setSmallIcon(R.drawable.ic_shell).setContentTitle(front.now?.name ?: getString(R.string.app_name)).setContentText(front.now?.who)
            .setContentIntent(open(this)).setStyle(MediaStyleNotificationHelper.MediaStyle(mediaSession!!)).build()
    }

    /** Nothing came of it: step back again. */
    private val rest = Runnable {
        val player = mediaSession?.player ?: return@Runnable
        if (player.playWhenReady && player.playbackState != Player.STATE_IDLE) return@Runnable
        ServiceCompat.stopForeground(this, if (player.playbackState == Player.STATE_IDLE) ServiceCompat.STOP_FOREGROUND_REMOVE else ServiceCompat.STOP_FOREGROUND_DETACH)
        if (player.playbackState == Player.STATE_IDLE) stopSelf()
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        saveMoment()
        val player = mediaSession?.player ?: return

        if (!player.playWhenReady
            || player.mediaItemCount == 0
            || player.playbackState == Player.STATE_ENDED
        ) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        running = null
        saveMoment()
        handler.removeCallbacksAndMessages(null)
        front.stop()
        equalizerController.releaseEqualizer()
        mediaSession?.run {
            player.release()
            release()
            mediaSession = null
        }
        super.onDestroy()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? =
        mediaSession

    companion object {
        /** The player, while there is one. */
        @Volatile var running: PlaybackService? = null
            private set
        private const val KEEP_MS = 10_000L
        private const val MAX_BROKEN = 5
    }
}
