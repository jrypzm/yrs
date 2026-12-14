package app.opalin

import android.content.Context
import app.opalin.core.api.YouTube
import app.opalin.core.auth.DeviceAuth
import app.opalin.core.extra.Dislikes
import app.opalin.core.extra.SponsorBlock
import app.opalin.core.innertube.Innertube
import app.opalin.core.net.OkHttpHttp
import app.opalin.core.stream.SourceChain
import app.opalin.core.stream.StreamSource
import app.opalin.core.stream.VrSource
import app.opalin.data.KeystoreTokenStore
import app.opalin.data.PrefsVisitorStore
import app.opalin.data.ResumeStore
import app.opalin.player.PlayerController
import app.opalin.ui.player.PlayerState
import app.opalin.data.SettingsRepo
import app.opalin.debug.LogBuffer
import app.opalin.stream.NewPipeSource
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import okhttp3.Cache
import okhttp3.OkHttpClient
import java.io.File
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Composition root: every service the screens use, created once. */
class AppContainer(context: Context) {
    private val appContext: Context = context.applicationContext
    val log = LogBuffer()
    val okHttp: OkHttpClient = OkHttpClient.Builder()
        .cache(Cache(File(context.cacheDir, "http"), 20L * 1024 * 1024))
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()
    private val http = OkHttpHttp(okHttp)
    private val tokens = KeystoreTokenStore(context)
    val auth = DeviceAuth(http, tokens)

    private val _signedIn = MutableStateFlow(auth.isSignedIn)
    val signedIn: StateFlow<Boolean> = _signedIn
    fun refreshSignIn() { _signedIn.value = auth.isSignedIn; if (auth.isSignedIn) sessionEnded.value = false }

    /** True after Google rejected the saved sign-in mid-session; the app shows a banner until dismissed. */
    val sessionEnded = MutableStateFlow(false)

    /** For work that must outlive the screen that started it (a sheet that closes right after a tap). */
    val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate + CoroutineExceptionHandler { _, e -> log.log("background task failed: ${e.message}") })

    init {
        // Google rejected the saved sign-in (revoked, password changed): drop to signed-out mode.
        auth.onSignedOut = { log.log("sign-in rejected by Google; signed out"); _signedIn.value = false; sessionEnded.value = true }
    }

    val innertube = Innertube(http, auth, PrefsVisitorStore(context), hl = Locale.getDefault().language.ifBlank { "en" }, gl = Locale.getDefault().country.ifBlank { "US" })
    val youTube = YouTube(innertube, signedIn = { auth.isSignedIn })
    val settings = SettingsRepo(context)
    val sponsorBlock = SponsorBlock(http)
    val dislikes = Dislikes(http)

    private val vr = VrSource(innertube)
    private val newPipe = NewPipeSource(okHttp)
    val sources: Map<String, StreamSource> = mapOf(
        "Auto" to SourceChain(listOf(vr, newPipe)) { log.log(it) },
        vr.name to vr,
        newPipe.name to newPipe,
    )
    fun source(name: String): StreamSource = sources[name] ?: sources.getValue("Auto")

    val resume = ResumeStore(appContext)
    val playerState = PlayerState()
    /** The one ExoPlayer and everything around it; created on first playback. */
    val player: PlayerController by lazy { PlayerController(appContext, this) }
}
