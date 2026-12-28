// Pearl outside the app. What happens when a button on a widget or on the notification is pressed.
package com.dn0ne.player.out

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dn0ne.player.MainActivity
import com.dn0ne.player.PlaybackService
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.playback.PlaybackMode
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.get

enum class Press { Play, Next, Back, Love, Repeat }

private const val PRESS = "app.years.music.press."

internal fun pressed(intent: Intent?): Press? =
    intent?.action?.takeIf { it.startsWith(PRESS) }?.removePrefix(PRESS)?.let { a -> Press.entries.firstOrNull { it.name == a } }

/** Playing goes straight to the player, which may have to be woken; the rest needs no player at all. */
internal fun press(ctx: Context, what: Press): PendingIntent {
    val how = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    return when (what) {
        Press.Play, Press.Next, Press.Back -> PendingIntent.getForegroundService(ctx, 0, Intent(ctx, PlaybackService::class.java).setAction(PRESS + what.name), how)
        Press.Love, Press.Repeat -> PendingIntent.getBroadcast(ctx, 0, Intent(ctx, Buttons::class.java).setAction(PRESS + what.name), how)
    }
}

internal fun open(ctx: Context): PendingIntent = PendingIntent.getActivity(
    ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

/** Loved is an ordinary playlist with a reserved name, so it travels with the rest. */
suspend fun PlaylistRepository.toggleLoved(track: Track, all: List<Playlist>) {
    val loved = all.firstOrNull { it.name == LOVED }
    when {
        loved == null -> insertPlaylist(Playlist(name = LOVED, trackList = listOf(track)))
        loved.trackList.any { it.uri == track.uri } -> updatePlaylistTrackList(loved, loved.trackList.filter { it.uri != track.uri })
        else -> updatePlaylistTrackList(loved, listOf(track) + loved.trackList)
    }
}

class Buttons : BroadcastReceiver(), KoinComponent {
    override fun onReceive(context: Context, intent: Intent) {
        val what = pressed(intent) ?: return
        val service = PlaybackService.running
        if (what == Press.Repeat && service != null) { service.nextMode(); return }
        val hold = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val now = service?.front?.now ?: Now.kept(context) ?: return@launch
                val after = if (what == Press.Repeat) {
                    val saved = get<SavedPlayerState>()
                    saved.playbackMode = saved.playbackMode.next
                    now.copy(mode = saved.playbackMode)
                } else {
                    val lists = get<PlaylistRepository>()
                    val track = get<TrackRepository>().getTracks().firstOrNull { it.uri.toString() == now.song } ?: return@launch
                    val all = lists.getPlaylists().first()
                    lists.toggleLoved(track, all)
                    now.copy(loved = all.firstOrNull { it.name == LOVED }?.trackList?.any { it.uri == track.uri } != true)
                }
                // a running player hears of the change by itself
                if (service == null) { Now.keep(context, after); Widgets.draw(context, after) }
            } finally {
                hold.finish()
            }
        }
    }
}
