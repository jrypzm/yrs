// yrs. music: modified from Lotus by dn0ne (GPL-3.0).
package com.dn0ne.player

import android.Manifest
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.graphics.Color
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.lifecycleScope
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.core.data.MusicScanner
import com.dn0ne.player.setup.data.SetupState
import com.dn0ne.player.ui.FoldersList
import com.dn0ne.player.ui.MusicApp
import com.dn0ne.player.ui.Full
import com.dn0ne.player.ui.Opener
import com.dn0ne.player.ui.Opening
import com.dn0ne.player.ui.Outside
import com.dn0ne.player.ui.Pace
import com.dn0ne.player.ui.Pins
import com.dn0ne.player.ui.Welcome
import com.dn0ne.player.ui.WelcomeUi
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.koin.android.ext.android.get
import org.koin.androidx.viewmodel.ext.android.getViewModel

class MainActivity : ComponentActivity() {
    private var controller: ListenableFuture<MediaController>? = null
    private var granted by mutableStateOf(false)
    private var ready by mutableStateOf(false)
    private val opener = Opener()

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        if (turning) turning = false else opener.started()
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
        )
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false

        val vm = getViewModel<PlayerViewModel>()
        if (vm.player == null) {
            val token = SessionToken(application, ComponentName(application, PlaybackService::class.java))
            val future = MediaController.Builder(application, token).buildAsync()
            controller = future
            future.addListener({ runCatching { vm.player = future.get() } }, MoreExecutors.directExecutor())
        }
        val setup = get<SetupState>()
        val pins = Pins(applicationContext)
        val scanner = get<MusicScanner>()
        granted = hasMusicAccess()
        ready = setup.isComplete && granted

        val ask = registerForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
            granted = ok || hasMusicAccess()
            if (granted) vm.rereadLibrary()
            if (!granted) {
                Toast.makeText(this, getString(R.string.grant_permission_in_settings), Toast.LENGTH_LONG).show()
                startActivity(
                    Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            }
        }
        // Pearl's own notification needs a yes. Asked once; with a no the phone's usual music card stays.
        val tell = registerForActivityResult(ActivityResultContracts.RequestPermission()) { }
        fun askToTell() {
            val notes = getSharedPreferences("asked", MODE_PRIVATE)
            if (Build.VERSION.SDK_INT < 33 || notes.getBoolean("notifications", false) || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) return
            notes.edit().putBoolean("notifications", true).apply()
            tell.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
        if (ready) lifecycleScope.launch { delay(2_200); askToTell() }        // after the lily
        val pickFolder = registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            uri ?: return@registerForActivityResult
            val path = pathOf(uri)
            vm.onFolderPicked(path)
            lifecycleScope.launch { scanner.scanFolder(path); vm.rereadLibrary() }
        }
        val pickList = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            uri ?: return@registerForActivityResult
            val name = Uri.decode(uri.toString()).substringAfterLast('/').substringBeforeLast('.')
            runCatching { contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) } }
                .getOrNull()?.let { vm.parseM3U(name, it) }
        }
        val musicPermission = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE

        val outside = object : Outside {
            override fun pickFolder() { runCatching { pickFolder.launch(null) } }
            override fun pickPlaylist() { runCatching { pickList.launch(arrayOf("audio/x-mpegurl", "audio/mpegurl", "application/vnd.apple.mpegurl", "application/x-mpegurl")) } }
            override fun pace(pace: Pace) = setPace(pace)
            override fun full(mode: Full) = setFull(mode)
            override fun locked() = getSystemService(KeyguardManager::class.java).isKeyguardLocked
            override fun unlock() = getSystemService(KeyguardManager::class.java).requestDismissKeyguard(this@MainActivity, null)
            override fun askForMusic() { if (hasMusicAccess()) granted = true else ask.launch(musicPermission) }
        }
        val find: suspend () -> Map<String, Int> = { get<TrackRepository>().getFoldersWithAudio() }

        if (ready && vm.settings.scanOnAppLaunch.value) lifecycleScope.launch { scanner.refreshMedia(showMessages = false) }

        setContent {
            Box {
                if (ready) {
                    MusicApp(vm, pins, outside, find)
                } else {
                    val welcome = remember(granted) {
                        WelcomeUi(granted, ask = { outside.askForMusic() }, pick = { outside.pickFolder() }) {
                            val ui = remember { com.dn0ne.player.ui.Ui(vm, pins, outside, androidx.compose.foundation.pager.PagerState { 3 }, androidx.compose.foundation.lazy.LazyListState(), androidx.compose.foundation.lazy.grid.LazyGridState(), androidx.compose.foundation.lazy.LazyListState(), lifecycleScope) }
                            FoldersList(ui, find)
                        }
                    }
                    Welcome(welcome) {
                        setup.isComplete = true
                        ready = true
                        vm.rereadLibrary()
                        askToTell()
                        lifecycleScope.launch { scanner.refreshMedia(showMessages = false); vm.rereadLibrary() }
                    }
                }
                Opening(opener)
            }
        }
        handle(intent)
    }

    override fun onStart() {
        super.onStart()
        opener.shown()
        if (!granted && hasMusicAccess()) { granted = true; getViewModel<PlayerViewModel>().rereadLibrary() }
        getViewModel<PlayerViewModel>().setVisible(true)
    }

    override fun onResume() {
        super.onResume()
        opener.returned()
    }

    override fun onStop() {
        turning = isChangingConfigurations
        opener.hidden(turning, screenOn = getSystemService(PowerManager::class.java).isInteractive)
        getViewModel<PlayerViewModel>().setVisible(false)
        super.onStop()
    }

    /** Everything this screen opens itself comes through here: the folder picker, the phone's settings. */
    @Deprecated("Deprecated in Java")
    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        opener.sentAway()
        @Suppress("DEPRECATION")
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onDestroy() {
        // keep the connection across rotation; let it go only when the app is really closing
        if (isFinishing) controller?.let { MediaController.releaseFuture(it) }
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    private fun handle(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        val vm = getViewModel<PlayerViewModel>()
        MediaScannerConnection.scanFile(this, arrayOf(uri.path), arrayOf("audio/*")) { _, _ -> vm.playTrackFromUri(uri) }
    }

    private fun hasMusicAccess(): Boolean = checkSelfPermission(
        if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO else Manifest.permission.READ_EXTERNAL_STORAGE
    ) == PackageManager.PERMISSION_GRANTED

    private var full = Full.Off

    private fun setFull(mode: Full) {
        full = mode
        // Focus stays when the phone is locked: it is the lock screen then. Nothing else of the app does.
        if (Build.VERSION.SDK_INT >= 27) setShowWhenLocked(mode == Full.Focus)
        requestedOrientation = when (mode) {
            Full.Landscape -> ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            Full.Focus -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            Full.Off -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
        bars()
    }

    private fun bars() = WindowCompat.getInsetsController(window, window.decorView).run {
        systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (full != Full.Off) hide(WindowInsetsCompat.Type.systemBars()) else show(WindowInsetsCompat.Type.systemBars())
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // Android may bring its bars back while another window was in front
        if (hasFocus && full != Full.Off) bars()
    }

    /** Pass the wanted speed on to the screen. At rest there is no wish, and a still picture lets it idle. */
    @Suppress("DEPRECATION")
    private fun setPace(pace: Pace) {
        runCatching {
            val display = if (Build.VERSION.SDK_INT >= 30) display else windowManager.defaultDisplay
            display ?: return
            val now = display.mode
            val modes = display.supportedModes.filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            val mode = when (pace) {
                Pace.Rest -> null
                Pace.Steady -> modes.minByOrNull { kotlin.math.abs(it.refreshRate - 60f) }
                Pace.Fast -> modes.maxByOrNull { it.refreshRate }
            }
            if (Build.VERSION.SDK_INT >= 35) window.isFrameRatePowerSavingsBalanced = pace != Pace.Fast
            window.attributes = window.attributes.also { it.preferredDisplayModeId = mode?.modeId ?: 0; it.preferredRefreshRate = mode?.refreshRate ?: 0f }
        }
    }

    private fun pathOf(uri: Uri): String {
        val decoded = Uri.decode(uri.toString())
        val volume = decoded.substringAfter("tree/").substringBefore(':').takeIf { it != "primary" } ?: "emulated/0"
        val path = decoded.substringAfterLast(':')
        return "/storage/$volume/$path".trimEnd('/')
    }

    private companion object {
        /** The phone was turned, so the next start is not an opening. */
        var turning = false
    }
}
