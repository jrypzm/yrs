package app.opalin.ui

import android.content.Context
import android.media.AudioManager
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performScrollToIndex
import androidx.lifecycle.Lifecycle
import androidx.media3.common.MediaItem
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.exoplayer.ExoPlayer
import app.opalin.RegisterComponentActivity
import app.opalin.TestMedia
import app.opalin.core.model.FeedPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import app.opalin.ui.player.PlayerState
import app.opalin.ui.shorts.ShortsDeps
import app.opalin.ui.shorts.ShortsScreen
import app.opalin.ui.shorts.shortsPlayer
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class ShortsScreenTest {
    @get:Rule(order = 0) val register = RegisterComponentActivity()
    @get:Rule(order = 1) val rule = createAndroidComposeRule<ComponentActivity>()

    private val requested = mutableListOf<String>()
    private var player: ExoPlayer? = null

    private fun page(from: Int, next: String?) = FeedPage(listOf(Shelf(null, (from until from + 3).map { VideoItem("s$it", "Short $it", isShort = true) })), next = next)

    private fun show() {
        val deps = ShortsDeps(
            loadPage = { t -> when (t) { null -> page(0, "p2"); "p2" -> page(3, "p3"); else -> page(6, null) } },
            streams = { v -> requested += v.id; null },
            newPlayer = { shortsPlayer(rule.activity, DefaultDataSource.Factory(rule.activity)).also { player = it } },
        )
        rule.setContent { CompositionLocalProvider(LocalPlayer provides PlayerState()) { ShortsScreen(signedIn = false, testDeps = deps) } }
        rule.waitUntil(5_000) { "s0" in requested }
    }

    @Test fun keepsPlayingAfterTheFirstBatch() {
        show()
        rule.waitForIdle()
        // The next batch loads in the background; scroll once it has arrived.
        rule.waitUntil(5_000) { runCatching { rule.onNode(hasScrollToIndexAction()).performScrollToIndex(4) }.isSuccess }
        rule.waitUntil(5_000) { "s4" in requested }
    }

    @Test fun pausesWhenTheAppGoesToTheBackground() {
        show()
        val p = player!!
        rule.runOnUiThread { p.play() }
        rule.activityRule.scenario.moveToState(Lifecycle.State.CREATED)
        assertFalse("Shorts audio must not loop on with no controls", p.playWhenReady)
    }

    @Test fun shortsPlayerTakesAudioFocus() {
        val ctx = rule.activity
        val p = shortsPlayer(ctx, DefaultDataSource.Factory(ctx))
        p.setMediaItem(MediaItem.fromUri(android.net.Uri.fromFile(TestMedia.wav(File(ctx.cacheDir, "s.wav")))))
        p.prepare(); p.play()
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        // Media3 asks for focus shortly after play(), so wait for it.
        rule.waitUntil(5_000) { shadowOf(Looper.getMainLooper()).idle(); shadowOf(am).lastAudioFocusRequest != null }
        assertNotNull("state=${p.playbackState} pwr=${p.playWhenReady} err=${p.playerError?.errorCodeName}", shadowOf(am).lastAudioFocusRequest)
        p.release()
    }
}
