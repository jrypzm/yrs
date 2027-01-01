package com.dn0ne.player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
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
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaNotification
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import androidx.media3.session.MediaStyleNotificationHelper
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.core.data.Settings
import com.dn0ne.player.out.Front
import com.dn0ne.player.out.Press
import com.dn0ne.player.out.from
import com.dn0ne.player.out.open
import com.dn0ne.player.out.pressed
import com.dn0ne.player.out.wanted
import com.google.common.collect.ImmutableList
import org.koin.android.ext.android.get
import java.lang.Exception

class PlaybackService : MediaSessionService() {
    private var mediaSession: MediaSession? = null
    private val saved = get<SavedPlayerState>()
    private val handler = Handler(Looper.getMainLooper())
    private var broken = 0
    lateinit var front: Front
        private set

    /** Remember the moment now and then, so even a sudden stop loses only seconds. */
    private val keep = object : Runnable {
        override fun run() {
            saveMoment()
            if (mediaSession?.player?.isPlaying == true) handler.postDelayed(this, keepFor())
        }
    }

    /** With the screen off nobody jumps about, and a pause is remembered at once anyway. */
    private fun keepFor() = if (getSystemService(PowerManager::class.java).isInteractive) KEEP_MS else 120_000L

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

        val player = Punctual(player(this).apply {
            setAudioAttributes(audioAttributes, shouldHandleAudioFocus)
            setHandleAudioBecomingNoisy(true)
        })

        player.addListener(object : Player.Listener {
            override fun onEvents(p: Player, events: Player.Events) {
                if (events.containsAny(Player.EVENT_IS_PLAYING_CHANGED, Player.EVENT_MEDIA_ITEM_TRANSITION, Player.EVENT_POSITION_DISCONTINUITY)) {
                    saveMoment()
                    handler.removeCallbacks(keep)
                    if (p.isPlaying) { broken = 0; handler.postDelayed(keep, keepFor()) }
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
            // whoever shows the time reckons it from when the song began; told every three seconds, the phone never really sleeps
            .setPeriodicPositionUpdateEnabled(false)
            .build()

        setMediaNotificationProvider(Card(DefaultMediaNotificationProvider(this).apply { setSmallIcon(R.drawable.ic_shell) }))
        // 1.0.20 had a notification of its own; its channel goes with it
        getSystemService(NotificationManager::class.java).deleteNotificationChannel("playing")
        front = Front(this, player, get(), get()) { mediaSession?.let { onUpdateNotification(it, false) } }
        front.start()
        running = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        pressed(intent)?.let { front.turned(from(intent)); act(it, wanted(intent)) }
        return super.onStartCommand(intent, flags, startId)
    }

    /** A button outside the app. Pearl may not have been running: then the last list is put back first. */
    @OptIn(UnstableApi::class)
    private fun act(press: Press, want: Boolean?) {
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
            Press.Play -> {
                val plays = player.playWhenReady && (player.playbackState == Player.STATE_READY || player.playbackState == Player.STATE_BUFFERING)
                // a switch says what it wants; turned quickly back and forth, the last word counts
                if (plays == (want ?: !plays)) return
                if (plays) { player.pause(); saveMoment(); return }
                if (player.playbackState == Player.STATE_IDLE) player.prepare()
                if (player.playbackState == Player.STATE_ENDED) player.seekToDefaultPosition()
                player.play()
            }
        }
        saveMoment()
    }

    /** The phone's music card, unless the phone is locked and only Pearl's widget is wanted there. */
    @OptIn(UnstableApi::class)
    private inner class Card(private val usual: MediaNotification.Provider) : MediaNotification.Provider {
        override fun createNotification(s: MediaSession, b: ImmutableList<CommandButton>, a: MediaNotification.ActionFactory, c: MediaNotification.Provider.Callback) =
            if (front.quiet()) MediaNotification(DefaultMediaNotificationProvider.DEFAULT_NOTIFICATION_ID, hidden()) else usual.createNotification(s, b, a, c)
        override fun handleCustomCommand(s: MediaSession, action: String, extras: Bundle) = usual.handleCustomCommand(s, action, extras)
        override fun getNotificationChannelInfo() = usual.notificationChannelInfo
    }

    /** Playing needs a sign to Android, but not one that anybody sees: it is no music card, and Pearl may not post others. */
    private fun hidden(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("quiet", getString(R.string.app_name), NotificationManager.IMPORTANCE_MIN))
        return NotificationCompat.Builder(this, "quiet").setSmallIcon(R.drawable.ic_shell).setContentTitle(getString(R.string.app_name))
            .setContentIntent(open(this)).setVisibility(NotificationCompat.VISIBILITY_SECRET).setPriority(NotificationCompat.PRIORITY_MIN).setShowWhen(false).build()
    }

    /** The phone's own music card, for the moment before the player draws it itself. */
    @OptIn(UnstableApi::class)
    private fun awake(): Notification {
        if (front.quiet()) return hidden()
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
        private const val KEEP_MS = 30_000L
        private const val MAX_BROKEN = 5
    }
}
