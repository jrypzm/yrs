// Pearl outside the app. The notification: Pearl's own card while the phone is open, and the phone's own music card while
// it is locked, because that is the one the lock screen and Samsung's Now Bar know how to show.
package com.dn0ne.player.out

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.text.format.DateUtils
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.OptIn
import androidx.core.app.NotificationCompat
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.CommandButton
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaNotification
import androidx.media3.session.MediaSession
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.ui.Face
import com.dn0ne.player.ui.Painter
import com.google.common.collect.ImmutableList

@OptIn(UnstableApi::class)
class Notice(private val ctx: Context, private val now: () -> Now?, private val locked: () -> Boolean) : MediaNotification.Provider {
    private val manager = ctx.getSystemService(NotificationManager::class.java)
    private val phones = DefaultMediaNotificationProvider.Builder(ctx).setNotificationId(PHONE).setChannelId(CHANNEL).setChannelName(R.string.now_playing).build()
        .apply { setSmallIcon(R.drawable.ic_shell) }
    private var parts: Parts? = null

    init {
        manager.createNotificationChannel(NotificationChannel(CHANNEL, ctx.getString(R.string.now_playing), NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
    }

    /** Pearl's card needs leave to post; the phone's own music card does not, so there is always one of the two. */
    fun own() = !locked() && parts != null && now() != null && manager.areNotificationsEnabled() &&
        manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE

    fun dress(p: Parts) { parts = p }

    override fun createNotification(
        session: MediaSession, buttons: ImmutableList<CommandButton>, actions: MediaNotification.ActionFactory, changed: MediaNotification.Provider.Callback,
    ): MediaNotification {
        val n = now(); val p = parts
        return if (own() && n != null && p != null) MediaNotification(OWN, card(ctx, n, p)) else phones.createNotification(session, buttons, actions, changed)
    }

    override fun handleCustomCommand(session: MediaSession, action: String, extras: Bundle) = false

    /** The one that is not in use goes, so the song is never there twice. */
    fun tidy() { manager.cancel(if (own()) PHONE else OWN) }

    /** For the moment a press has woken the player and nothing plays yet: Android wants to see something at once. */
    fun first(): Pair<Int, Notification> {
        val n = now(); val p = parts
        return if (n != null && p != null && own()) OWN to card(ctx, n, p) else OWN to plain(ctx).setContentTitle(n?.name ?: ctx.getString(R.string.app_name)).build()
    }

    /** Pictures that last as long as the song. */
    class Parts(val light: Bitmap, val cover: Bitmap, val title: Bitmap, val coverLow: Bitmap, val titleLow: Bitmap, val back: Bitmap, val next: Bitmap, val repeat: Bitmap)

    companion object {
        const val CHANNEL = "playing"
        const val PHONE = 1001
        const val OWN = 1002

        fun parts(ctx: Context, painter: Painter, now: Now, face: Face): Parts {
            // what is left for the name beside the cover, on a phone that keeps a margin for its own sign
            val room = (ctx.resources.configuration.screenWidthDp - 280f).coerceIn(90f, 260f)
            fun Bitmap.sent() = if (Build.VERSION.SDK_INT >= 31) asShared() else this      // handed over once, not copied with every step of the line
            return Parts(
                painter.light(face, 230f, 166f, 14f, 14f, 100f).sent(), painter.cover(face, 100f, 12f).sent(), painter.title(face, room, 19f, 14f, 21f).sent(),
                painter.cover(face, 38f, 7f).sent(), painter.title(face, room + 40f, 15.5f, 12.5f, 16.5f).sent(),
                painter.word("Back", Painter.WHITE).sent(), painter.word("Next", Painter.WHITE).sent(),
                painter.word(word(now.mode), if (now.mode == PlaybackMode.Off) Painter.OFF else now.accent).sent(),
            )
        }

        private fun plain(ctx: Context) = NotificationCompat.Builder(ctx, CHANNEL).setSmallIcon(R.drawable.ic_shell)
            .setContentIntent(open(ctx)).setVisibility(NotificationCompat.VISIBILITY_PUBLIC).setOnlyAlertOnce(true).setShowWhen(false)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE).setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            // the frame around the card is black as well, while music plays
            .setColor(0xFF000000.toInt()).setColorized(true)

        fun card(ctx: Context, now: Now, p: Parts): Notification {
            val low = RemoteViews(ctx.packageName, R.layout.card_notice_low).apply {
                setImageViewBitmap(R.id.card_cover, p.coverLow); setImageViewBitmap(R.id.card_title, p.titleLow)
                setImageViewResource(R.id.card_play, if (now.playing) R.drawable.card_pause else R.drawable.card_play)
                setContentDescription(R.id.card_play, ctx.getString(if (now.playing) R.string.pause else R.string.play))
                setContentDescription(R.id.card_root, "${now.name}, ${now.who}")
                setOnClickPendingIntent(R.id.card_play, press(ctx, Press.Play))
            }
            val full = RemoteViews(ctx.packageName, R.layout.card_notice).apply {
                setImageViewBitmap(R.id.card_light, p.light); setImageViewBitmap(R.id.card_cover, p.cover); setImageViewBitmap(R.id.card_title, p.title)
                setImageViewBitmap(R.id.card_back, p.back); setImageViewBitmap(R.id.card_next, p.next); setImageViewBitmap(R.id.card_repeat, p.repeat)
                setContentDescription(R.id.card_repeat, said(now.mode)); setContentDescription(R.id.card_root, "${now.name}, ${now.who}")
                state(ctx, this, now); tint(this, now.accent)
                setOnClickPendingIntent(R.id.card_play, press(ctx, Press.Play)); setOnClickPendingIntent(R.id.card_next, press(ctx, Press.Next))
                setOnClickPendingIntent(R.id.card_back, press(ctx, Press.Back)); setOnClickPendingIntent(R.id.card_repeat, press(ctx, Press.Repeat))
                setOnClickPendingIntent(R.id.card_love, press(ctx, Press.Love))
                // while it plays the phone counts by itself; standing still, the time is only written down
                val at = now.moment(); val rest = (now.duration - at).coerceAtLeast(0L); val here = SystemClock.elapsedRealtime()
                val runs = if (now.playing) View.VISIBLE else View.GONE; val stands = if (now.playing) View.GONE else View.VISIBLE
                setViewVisibility(R.id.card_gone, runs); setViewVisibility(R.id.card_left, runs)
                setViewVisibility(R.id.card_gone_still, stands); setViewVisibility(R.id.card_left_still, stands)
                setChronometer(R.id.card_gone, here - at, null, now.playing)
                setChronometer(R.id.card_left, here + rest, "−%s", now.playing); setChronometerCountDown(R.id.card_left, true)
                // written as the phone counts, so nothing jumps on pause
                setTextViewText(R.id.card_gone_still, DateUtils.formatElapsedTime(at / 1000)); setTextViewText(R.id.card_left_still, "−" + DateUtils.formatElapsedTime(rest / 1000))
            }
            return plain(ctx).setContentTitle(now.name).setContentText(now.who).setCustomContentView(low).setCustomBigContentView(full)
                .setStyle(NotificationCompat.DecoratedCustomViewStyle()).setOngoing(now.playing).build()
        }
    }
}
