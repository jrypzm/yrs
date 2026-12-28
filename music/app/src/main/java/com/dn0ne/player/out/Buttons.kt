// Pearl outside the app. What happens when a button on a widget is pressed.
package com.dn0ne.player.out

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dn0ne.player.MainActivity
import com.dn0ne.player.PlaybackService
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import org.koin.core.component.KoinComponent
import org.koin.core.component.get

enum class Press { Play, Next, Love }

private const val PRESS = "app.years.music.press."

internal fun pressed(intent: Intent?): Press? =
    intent?.action?.takeIf { it.startsWith(PRESS) }?.removePrefix(PRESS)?.let { a -> Press.entries.firstOrNull { it.name == a } }

/** Playing goes straight to the player, which may have to be woken; the rest needs no player at all. */
internal fun press(ctx: Context, what: Press): PendingIntent {
    val how = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    return when (what) {
        Press.Play, Press.Next -> PendingIntent.getForegroundService(ctx, 0, Intent(ctx, PlaybackService::class.java).setAction(PRESS + what.name), how)
        Press.Love -> PendingIntent.getBroadcast(ctx, 0, Intent(ctx, Buttons::class.java).setAction(PRESS + what.name), how)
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
        if (pressed(intent) != Press.Love) return
        val front = PlaybackService.running?.front
        val now = front?.now ?: Now.kept(context) ?: return
        // the heart answers the finger; the list is written after
        val after = now.copy(loved = !now.loved)
        if (front != null) front.love(after.loved) else { Now.keep(context, after); Widgets.touch(context, after) }
        val hold = goAsync()
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val lists = get<PlaylistRepository>()
                val track = get<TrackRepository>().getTracks().firstOrNull { it.uri.toString() == now.song } ?: return@launch
                val all = lists.getPlaylists().first()
                if (after.loved != (all.firstOrNull { it.name == LOVED }?.trackList?.any { it.uri == track.uri } == true)) lists.toggleLoved(track, all)
            } finally {
                hold.finish()
            }
        }
    }
}
