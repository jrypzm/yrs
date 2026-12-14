package app.opalin

import android.content.ComponentName
import android.content.Intent
import androidx.media3.session.MediaSessionService
import androidx.test.core.app.ApplicationProvider
import app.opalin.player.PlaybackService
import org.junit.rules.ExternalResource
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ServiceController

/**
 * Robolectric's bindService hands back nothing unless told which service answers: register
 * the real PlaybackService so the media session is built like on a phone, and destroy it after.
 */
class ServiceRule : ExternalResource() {
    private var service: ServiceController<PlaybackService>? = null

    override fun before() {
        val app = ApplicationProvider.getApplicationContext<App>()
        val intent = Intent(MediaSessionService.SERVICE_INTERFACE).setClass(app, PlaybackService::class.java)
        service = Robolectric.buildService(PlaybackService::class.java, intent).create()
        shadowOf(app).setComponentNameAndServiceForBindService(ComponentName(app, PlaybackService::class.java), service!!.get().onBind(intent))
    }

    override fun after() { service?.destroy() }
}
