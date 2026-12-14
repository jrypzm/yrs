package app.opalin

import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import androidx.lifecycle.lifecycleScope
import android.Manifest
import android.app.PictureInPictureParams
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.snapshotFlow
import androidx.core.app.PictureInPictureModeChangedInfo
import androidx.core.content.ContextCompat
import androidx.core.util.Consumer
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import app.opalin.core.model.VideoItem
import app.opalin.data.AppSettings
import app.opalin.player.PlaybackService
import app.opalin.ui.OpalinApp
import app.opalin.ui.theme.OpalinTheme
import com.google.common.util.concurrent.ListenableFuture

@UnstableApi
class MainActivity : ComponentActivity() {
    private val state get() = container.playerState
    private var controller: ListenableFuture<MediaController>? = null
    private var settings = AppSettings()

    private val pipListener = Consumer<PictureInPictureModeChangedInfo> { info ->
        container.player.inPip = info.isInPictureInPictureMode
        // PiP ended while the activity is stopped: the person closed the PiP window, so stop playing.
        // (Expanding PiP back to full screen ends it while started, and keeps playing.)
        if (!info.isInPictureInPictureMode && !lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) container.player.exo.pause()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        addOnPictureInPictureModeChangedListener(pipListener)
        val c = container
        // Read the saved settings before the first frame (the system splash covers this ~10 ms), so the
        // first frame already has the right theme and opening tab instead of redrawing a moment later.
        lifecycleScope.launch {
            val first = c.settings.flow.first()
            settings = first
            show(c, first)
        }
        if (savedInstanceState == null) handleLink(intent)
    }

    private fun show(c: AppContainer, first: AppSettings) {
        setContent {
            val s by c.settings.flow.collectAsStateWithLifecycle(initialValue = first)
            settings = s
            LaunchedEffect(Unit) {
                // Connect to the playback service once something plays, so it can keep going in the
                // background and show lock-screen controls.
                snapshotFlow { state.video != null }.collect { playing -> if (playing) connect() }
            }
            LaunchedEffect(Unit) {
                // The player is only built once a video exists; don't build it just to read PiP state.
                snapshotFlow { Triple(state.fullscreen, state.expanded, state.video != null && c.player.inPip) }.collect { (full, _, pip) -> systemBars(!(full || pip)) }
            }
            LaunchedEffect(Unit) {
                snapshotFlow { state.video != null && state.expanded && c.player.isPlaying && !c.player.audioOnly }.collect { updatePip(it) }
            }
            OpalinTheme(s.theme) { OpalinApp(s, state) }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleLink(intent)
    }

    /** youtube.com / youtu.be links opened from the browser or shared from another app. */
    private fun handleLink(intent: Intent?) {
        val text = when (intent?.action) {
            Intent.ACTION_VIEW -> intent.dataString
            Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT)
            else -> null
        } ?: return
        val id = Links.videoId(text) ?: return
        state.open(VideoItem(id, ""), Links.startMs(text))
    }

    private fun connect() {
        if (controller != null) return
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        controller = MediaController.Builder(this, SessionToken(this, ComponentName(this, PlaybackService::class.java))).buildAsync()
    }

    private fun canPip() = packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun pipParams(auto: Boolean): PictureInPictureParams {
        val f = if (container.playerStarted) container.player.exo.videoFormat else null
        val ratio = if (f != null && f.width > 0 && f.height > 0) Rational(f.width, f.height) else Rational(16, 9)
        val clamped = when {
            ratio.toFloat() > 2.39f -> Rational(239, 100)
            ratio.toFloat() < 0.42f -> Rational(42, 100)
            else -> ratio
        }
        val b = PictureInPictureParams.Builder().setAspectRatio(clamped)
        if (Build.VERSION.SDK_INT >= 31) b.setAutoEnterEnabled(auto).setSeamlessResizeEnabled(true)
        return b.build()
    }

    private fun updatePip(auto: Boolean) {
        if (canPip()) runCatching { setPictureInPictureParams(pipParams(auto)) }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Before Android 12 there is no auto-enter: go to PiP when Home is pressed mid-video.
        if (state.video == null) return
        val p = container.player
        if (Build.VERSION.SDK_INT < 31 && canPip() && state.video != null && state.expanded && p.isPlaying && !p.audioOnly) {
            runCatching { enterPictureInPictureMode(pipParams(false)) }
        }
    }

    override fun onStop() {
        super.onStop()
        if (state.video != null && !settings.backgroundPlay && !isInPictureInPictureMode) container.player.exo.pause()
    }

    private fun systemBars(show: Boolean) {
        val ctl = WindowCompat.getInsetsController(window, window.decorView)
        if (show) ctl.show(WindowInsetsCompat.Type.systemBars())
        else {
            ctl.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            ctl.hide(WindowInsetsCompat.Type.systemBars())
        }
    }

    override fun onDestroy() {
        removeOnPictureInPictureModeChangedListener(pipListener)
        controller?.let { MediaController.releaseFuture(it) }
        controller = null
        super.onDestroy()
    }
}
