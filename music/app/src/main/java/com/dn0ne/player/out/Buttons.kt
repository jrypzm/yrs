// Pearl outside the app. What happens when a button on a widget is pressed.
package com.dn0ne.player.out

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews
import com.dn0ne.player.MainActivity
import com.dn0ne.player.PlaybackService
import kotlinx.coroutines.flow.first
import org.koin.core.component.get

enum class Press { Play }

private const val PRESS = "app.years.music.press."

internal fun pressed(intent: Intent?): Press? =
    intent?.action?.takeIf { it.startsWith(PRESS) }?.removePrefix(PRESS)?.let { a -> Press.entries.firstOrNull { it.name == a } }

private const val FROM = "widget"

/** The widget it came from. */
internal fun from(intent: Intent?): Int = intent?.getIntExtra(FROM, 0) ?: 0

/** What the switch was turned to; null when it was only a press. */
internal fun wanted(intent: Intent?): Boolean? =
    if (Build.VERSION.SDK_INT >= 31 && intent?.hasExtra(RemoteViews.EXTRA_CHECKED) == true) intent.getBooleanExtra(RemoteViews.EXTRA_CHECKED, false) else null

/** Goes straight to the player, which may have to be woken. The home screen adds which way the switch was turned, so it must be able to. */
internal fun press(ctx: Context, what: Press, widget: Int = 0): PendingIntent = PendingIntent.getForegroundService(
    ctx, widget, Intent(ctx, PlaybackService::class.java).setAction(PRESS + what.name).putExtra(FROM, widget),
    PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE,
)

internal fun open(ctx: Context): PendingIntent = PendingIntent.getActivity(
    ctx, 0, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
)
