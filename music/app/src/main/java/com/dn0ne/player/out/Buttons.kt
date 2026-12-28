// Pearl outside the app. What happens when a button on a widget is pressed.
package com.dn0ne.player.out

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.dn0ne.player.MainActivity
import com.dn0ne.player.PlaybackService
import kotlinx.coroutines.flow.first
import org.koin.core.component.get

enum class Press { Play, Next }

private const val PRESS = "app.years.music.press."

internal fun pressed(intent: Intent?): Press? =
    intent?.action?.takeIf { it.startsWith(PRESS) }?.removePrefix(PRESS)?.let { a -> Press.entries.firstOrNull { it.name == a } }

/** Goes straight to the player, which may have to be woken. */
internal fun press(ctx: Context, what: Press): PendingIntent = PendingIntent.getForegroundService(
    ctx, 0, Intent(ctx, PlaybackService::class.java).setAction(PRESS + what.name), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)

internal fun open(ctx: Context): PendingIntent = PendingIntent.getActivity(
    ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)
