package app.opalin.player

import app.opalin.net.friendlyError
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.trackselection.AdaptiveTrackSelection
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.exoplayer.upstream.DefaultBandwidthMeter
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import app.opalin.core.stream.Caption
import app.opalin.download.DownloadStore
import app.opalin.download.Downloaded
import java.util.Locale
import app.opalin.AppContainer
import app.opalin.core.extra.Segment
import app.opalin.core.extra.Votes
import app.opalin.core.innertube.Clients
import app.opalin.core.model.AccountState
import app.opalin.core.model.LikeStatus
import app.opalin.core.model.VideoItem
import app.opalin.core.model.WatchInfo
import app.opalin.core.stream.Format
import app.opalin.core.stream.Network as Net
import app.opalin.core.stream.StreamSet
import app.opalin.core.stream.buildDashManifest
import app.opalin.core.stream.pickAudio
import app.opalin.core.stream.pickVideo
import app.opalin.data.AppSettings
import app.opalin.data.SkipMode
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import kotlin.random.Random

/**
 * The single ExoPlayer and everything around one watch session: loading streams, picking
 * quality per network, SponsorBlock, captions, dubs, autoplay, resume and history pings.
 * State is Compose state, mutated on the main thread only.
 */
@UnstableApi
class PlayerController(private val ctx: Context, private val c: AppContainer) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate + CoroutineExceptionHandler { _, e -> c.log.log("player task failed: ${e.message}") })
    private val state = c.playerState
    var settings = AppSettings()
        private set

    /** Reads data: manifests and files locally, googlevideo over the app's OkHttp. */
    val dataSource = c.mediaDataSource

    private val caps by lazy { DeviceCaps.detect(ctx) }
    private val bandwidthMemory = BandwidthMemory(ctx)
    private val bandwidth = DefaultBandwidthMeter.Builder(ctx).apply {
        // Start each video near the quality the connection managed last time, not a generic guess.
        bandwidthMemory.get(currentNetwork(ctx))?.let { setInitialBitrateEstimate(it) }
    }.build()

    val exo: ExoPlayer = ExoPlayer.Builder(ctx)
        .setMediaSourceFactory(DefaultMediaSourceFactory(dataSource))
        .setLoadControl(DefaultLoadControl.Builder().setBufferDurationsMs(15_000, 50_000, 1_000, 2_000).setPrioritizeTimeOverSizeThresholds(true).build())
        .setBandwidthMeter(bandwidth)
        // Step up in quality after 5 s of good throughput instead of the default 10 s.
        .setTrackSelector(DefaultTrackSelector(ctx, AdaptiveTrackSelection.Factory(5_000, 25_000, 25_000, 0.7f)))
        .setHandleAudioBecomingNoisy(true)
        // Background streaming keeps Wi-Fi awake too (the 1.9+ default only holds a CPU lock).
        .setWakeMode(C.WAKE_MODE_NETWORK)
        // Calls, navigation prompts and other players pause us (and we pause them).
        .setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
        .setSeekBackIncrementMs(Gestures.SEEK_MS)
        .setSeekForwardIncrementMs(Gestures.SEEK_MS)
        .build()

    // ---- what the screens read ----
    var streams by mutableStateOf<StreamSet?>(null); private set
    var info by mutableStateOf<WatchInfo?>(null); private set
    var account by mutableStateOf(AccountState()); private set
    var votes by mutableStateOf<Votes?>(null); private set
    var segments by mutableStateOf<List<Segment>>(emptyList()); private set
    var skipPrompt by mutableStateOf<Segment?>(null); private set
    var error by mutableStateOf<String?>(null); private set
    var loading by mutableStateOf(false); private set
    var isPlaying by mutableStateOf(false); private set
    /** Playing or about to (buffering with play pressed): the screen should stay on. */
    var keepAwake by mutableStateOf(false); private set
    var buffering by mutableStateOf(false); private set
    var positionMs by mutableLongStateOf(0L); private set
    var durationMs by mutableLongStateOf(0L); private set
    var bufferedMs by mutableLongStateOf(0L); private set
    var cues by mutableStateOf(""); private set
    var network by mutableStateOf(currentNetwork(ctx)); private set

    /** Representations in the current manifest, best first (for the quality menu). */
    var videoFormats by mutableStateOf<List<Format>>(emptyList()); private set
    /** null = automatic (cap from the network rule). */
    var manualHeight by mutableStateOf<Int?>(null); private set
    var audioOnly by mutableStateOf(false); private set
    var speed by mutableStateOf(1f); private set
    var captionLang by mutableStateOf<String?>(null); private set
    var audioLang by mutableStateOf<String?>(null); private set
    var sleepAtMs by mutableStateOf<Long?>(null); private set
    var loop by mutableStateOf(false); private set
    var showStats by mutableStateOf(false)
    /** Whether the 250 ms position/SponsorBlock/sleep timer is running. */
    val tickerActive: Boolean get() = tickerJob?.isActive == true
    private var tickerJob: Job? = null
    var inPip by mutableStateOf(false)

    private var current: VideoItem? = null
    private var loadStartedAt = 0L
    private var readyLogged = false
    private var resolvedAfterMs = -1L
    private var skipped = mutableSetOf<Segment>()
    private var loadJob: Job? = null
    private var pinged = false
    private var triedFallback = false
    private var hdrOff = false
    private val history = ArrayDeque<VideoItem>()
    private val cpn = (1..16).map { "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"[Random.nextInt(64)] }.joinToString("")

    init {
        exo.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) {
                isPlaying = playing
                // The timer only runs while playing: nothing to track when paused or idle.
                if (playing) {
                    if (tickerJob?.isActive != true) tickerJob = scope.launch { ticker() }
                } else {
                    tickerJob?.cancel()
                    positionMs = exo.currentPosition
                    saveResume()
                    bandwidthMemory.save(network, bandwidth.bitrateEstimate)
                }
            }

            override fun onRenderedFirstFrame() {
                if (loadStartedAt > 0) c.log.log("timing ${current?.id}: first frame in ${SystemClock.elapsedRealtime() - loadStartedAt} ms")
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) = updateAwake()

            override fun onPlaybackStateChanged(s: Int) {
                buffering = s == Player.STATE_BUFFERING
                updateAwake()
                if (s == Player.STATE_READY) {
                    if (loadStartedAt > 0 && !readyLogged) {
                        readyLogged = true
                        c.log.log("timing ${current?.id}: ready in ${SystemClock.elapsedRealtime() - loadStartedAt} ms (streams in ${resolvedAfterMs} ms)")
                    }
                    durationMs = exo.duration.coerceAtLeast(0)
                    if (!pinged) { pinged = true; ping(streams?.playbackUrl) }
                }
                if (s == Player.STATE_ENDED) onEnded()
            }

            override fun onPlayerError(e: PlaybackException) = onError(e)

            override fun onCues(cueGroup: CueGroup) {
                cues = cueGroup.cues.joinToString("\n") { it.text?.toString().orEmpty() }.trim()
            }
        })
        scope.launch { c.settings.flow.collect { s -> val old = settings; settings = s; if (old.quality != s.quality) applyTracks() } }
        scope.launch {
            snapshotFlow { state.video to state.generation }.collect { (v, _) -> if (v == null) stop() else load(v) }
        }
        watchNetwork()
    }

    // ---- loading ----

    private fun load(v: VideoItem, keepPosition: Long? = null) {
        saveResume()
        current?.takeIf { it.id != v.id }?.let { history.addLast(it); if (history.size > 50) history.removeFirst() }
        current = v
        loadJob?.cancel()
        if (keepPosition == null) {
            streams = null; info = null; votes = null; segments = emptyList(); skipPrompt = null
            account = AccountState(); skipped = mutableSetOf(); pinged = false; triedFallback = false
            hdrOff = false; manualHeight = null; audioLang = settings.dubLanguage
            captionLang = null; positionMs = 0; durationMs = 0; cues = ""
            // Stop but keep a (re-labelled) item: an empty playlist drops the notification and the
            // foreground service, and the next video could then not start with the screen off.
            exo.stop()
            if (exo.mediaItemCount > 0) runCatching {
                exo.replaceMediaItem(0, exo.getMediaItemAt(0).buildUpon().setMediaId(v.id).setMediaMetadata(meta(v)).build())
            }
        }
        error = null
        loading = true
        loadStartedAt = SystemClock.elapsedRealtime(); readyLogged = false; resolvedAfterMs = -1
        val linkStart = state.startAtMs.also { state.startAtMs = null }
        loadJob = scope.launch {
            val infoJob = async { attempt { withContext(Dispatchers.IO) { c.youTube.next(v.id) } }.onFailure { c.log.log("next ${v.id}: ${it.message}") }.getOrNull() }
            val sbJob = async { attempt { c.sponsorBlock.segments(v.id, settings.sponsorCategories) }.getOrDefault(emptyList()) }
            val votesJob = async { if (settings.dislikes) attempt { c.dislikes.get(v.id) }.getOrNull() else null }
            val accJob = async { if (c.auth.isSignedIn) attempt { c.youTube.accountState(v.id) }.getOrNull() else null }

            val local = if (keepPosition == null) withContext(Dispatchers.IO) { DownloadStore.find(ctx, v.id) } else null
            if (local != null) {
                streams = StreamSet(source = "Downloaded", captions = local.captions.map { (lang, f) -> Caption(lang, Locale.forLanguageTag(lang).displayLanguage.ifBlank { lang }, Uri.fromFile(f).toString(), false) })
                prepareLocal(v, local, linkStart ?: c.resume.get(v.id))
                loading = false
                info = infoJob.await(); segments = sbJob.await(); votes = votesJob.await(); accJob.await()?.let { account = it }
                return@launch
            }
            val set = streams?.takeIf { keepPosition != null } ?: attempt { c.source(settings.source).load(v.id) }
                .onFailure { c.log.log("load ${v.id}: ${it.message}") }
                .getOrElse { StreamSet.unplayable(friendlyError(it)) }
            resolvedAfterMs = SystemClock.elapsedRealtime() - loadStartedAt
            c.log.log("streams ${v.id} via ${set.source} in ${resolvedAfterMs} ms: video=${set.video.size} audio=${set.audio.size} muxed=${set.muxed.size} hls=${set.hlsUrl != null} max=${set.video.maxOfOrNull { it.height }}")
            if (!set.isPlayable) {
                error = set.unplayableReason ?: "This video can't be played"
                loading = false
            } else {
                streams = set
                if (keepPosition == null && settings.captionsByDefault) captionLang = defaultCaption(set)
                prepare(v, set, keepPosition ?: linkStart ?: c.resume.get(v.id))
                loading = false
            }
            info = infoJob.await()
            // Opened from a link: the title only arrives with the watch page; give it to the notification.
            val i = info
            if (v.title.isBlank() && i != null && exo.mediaItemCount > 0 && exo.currentMediaItem?.mediaId == v.id) {
                runCatching { exo.replaceMediaItem(0, exo.getMediaItemAt(0).buildUpon().setMediaMetadata(meta(v.copy(title = i.title, channel = i.channel))).build()) }
            }
            segments = sbJob.await()
            votes = votesJob.await()
            accJob.await()?.let { account = it }
        }
    }

    private fun prepare(v: VideoItem, set: StreamSet, startMs: Long) {
        error = null
        val codecs = Codecs.decide(settings.quality.preferHdr && !hdrOff, settings.av1 && !hdrOff, caps)
        val built = buildItem(v, set, codecs.preferHdr, codecs.av1, audioLang)
        if (built == null) {
            error = "No playable format for this video"
            return
        }
        videoFormats = built.formats
        exo.setMediaItem(built.item, startMs)
        applyTracks()
        exo.playbackParameters = exo.playbackParameters.withSpeed(speed)
        exo.prepare()
        exo.play()
    }

    private fun meta(v: VideoItem) = MediaMetadata.Builder()
        .setTitle(v.title)
        .setArtist(v.channel)
        .setArtworkUri(Uri.parse("https://i.ytimg.com/vi/${v.id}/hqdefault.jpg"))
        .build()

    /** Offline: the downloaded video and audio files played side by side. */
    private fun prepareLocal(v: VideoItem, d: Downloaded, startMs: Long) {
        videoFormats = emptyList()
        val subs = d.captions.map { (lang, f) ->
            MediaItem.SubtitleConfiguration.Builder(Uri.fromFile(f)).setMimeType(MimeTypes.TEXT_VTT).setLanguage(lang).setLabel(lang).build()
        }
        val item = MediaItem.Builder().setMediaId(v.id).setUri(Uri.fromFile(d.video)).setMediaMetadata(meta(v.copy(title = d.title.ifBlank { v.title }))).setSubtitleConfigurations(subs).build()
        val videoSrc = DefaultMediaSourceFactory(dataSource).createMediaSource(item)
        val src = d.audio?.let { a ->
            MergingMediaSource(videoSrc, ProgressiveMediaSource.Factory(dataSource).createMediaSource(MediaItem.fromUri(Uri.fromFile(a))))
        } ?: videoSrc
        exo.setMediaSource(src, startMs)
        applyTracks()
        exo.playbackParameters = exo.playbackParameters.withSpeed(speed)
        exo.prepare()
        exo.play()
    }

    class Built(val item: MediaItem, val formats: List<Format>)

    /** The MediaItem for a stream set: a DASH manifest of one codec family, or HLS/muxed. */
    fun buildItem(v: VideoItem, set: StreamSet, preferHdr: Boolean, av1: Boolean, audioLang: String?): Built? {
        val b = MediaItem.Builder().setMediaId(v.id).setMediaMetadata(meta(v))
        val subs = set.captions.map { cap ->
            MediaItem.SubtitleConfiguration.Builder(Uri.parse(cap.url.replace(Regex("&fmt=[^&]*"), "") + "&fmt=vtt"))
                .setMimeType(MimeTypes.TEXT_VTT)
                .setLanguage(cap.lang)
                .setLabel(cap.name)
                .setId(cap.lang + if (cap.auto) "-auto" else "")
                .build()
        }
        val ranged = { f: Format -> f.initRange != null && f.indexRange != null }
        val video = pickVideo(set.copy(video = set.video.filter(ranged)), 4320, preferHdr, av1)
        val audio = pickAudio(set.copy(audio = set.audio.filter(ranged)), audioLang).let { a ->
            // One codec family keeps ExoPlayer from hopping between containers.
            val mime = a.firstOrNull()?.mime?.substringBefore(';')
            a.filter { it.mime.substringBefore(';') == mime }
        }
        return when {
            set.isLive && set.hlsUrl != null -> Built(b.setUri(set.hlsUrl).setMimeType(MimeTypes.APPLICATION_M3U8).build(), emptyList())
            video.isNotEmpty() && audio.isNotEmpty() -> Built(
                b.setUri(MediaItems.dashDataUri(buildDashManifest(set, video, audio)))
                    .setMimeType(MimeTypes.APPLICATION_MPD)
                    .setSubtitleConfigurations(subs)
                    .build(),
                video,
            )
            set.hlsUrl != null -> Built(b.setUri(set.hlsUrl).setMimeType(MimeTypes.APPLICATION_M3U8).build(), emptyList())
            set.dashUrl != null -> Built(b.setUri(set.dashUrl).setMimeType(MimeTypes.APPLICATION_MPD).build(), emptyList())
            set.muxed.isNotEmpty() -> Built(b.setUri(set.muxed.maxBy { it.height }.url).setSubtitleConfigurations(subs).build(), emptyList())
            else -> null
        }
    }

    /** The device language's captions, else English, preferring human-made over auto. */
    private fun defaultCaption(set: StreamSet): String? {
        val langs = listOf(Locale.getDefault().language, "en")
        return langs.firstNotNullOfOrNull { l -> set.captions.sortedBy { it.auto }.firstOrNull { it.lang.substringBefore('-') == l } }?.lang
            ?: set.captions.firstOrNull { !it.auto }?.lang
    }

    /** Re-applies the quality cap, audio-only and captions without reloading. */
    private fun applyTracks() {
        val cap = manualHeight ?: settings.quality.capForNetwork(network)
        exo.trackSelectionParameters = exo.trackSelectionParameters.buildUpon()
            .clearViewportSizeConstraints() // 4K on a 1440p screen is still 4K
            .setMaxVideoSize(Int.MAX_VALUE, cap)
            .setMinVideoSize(0, manualHeight ?: 0)
            .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, audioOnly)
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, captionLang == null)
            .setPreferredTextLanguage(captionLang?.substringBefore("-auto"))
            .setSelectUndeterminedTextLanguage(false)
            .build()
    }

    // ---- controls the screens call ----

    fun togglePlay() {
        if (exo.playbackState == Player.STATE_ENDED) exo.seekTo(0)
        if (exo.isPlaying) exo.pause() else { if (exo.playbackState == Player.STATE_IDLE) exo.prepare(); exo.play() }
    }

    fun seekBy(ms: Long) = seekTo((exo.currentPosition + ms).coerceAtLeast(0))

    fun seekTo(ms: Long) {
        exo.seekTo(ms)
        positionMs = ms
        // Seeking into a segment by hand means the person wants to watch it.
        skipped.addAll(segments.filter { ms in it.startMs until it.endMs })
    }

    /** While the seek bar is dragged: live frames without decoder flushes on every move. */
    fun scrubTo(ms: Long) {
        if (!exo.isScrubbingModeEnabled) exo.setScrubbingModeEnabled(true)
        exo.seekTo(ms)
        positionMs = ms
    }

    fun endScrub(ms: Long) {
        exo.setScrubbingModeEnabled(false)
        seekTo(ms)
    }

    fun setQuality(height: Int?) { manualHeight = height; applyTracks() }
    fun changeSpeed(s: Float) { speed = s; exo.playbackParameters = exo.playbackParameters.withSpeed(s) }
    fun changeAudioOnly(on: Boolean) { audioOnly = on; applyTracks() }
    fun setCaptions(lang: String?) { captionLang = lang; applyTracks() }
    fun changeLoop(on: Boolean) { loop = on; exo.repeatMode = if (on) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF }
    fun sleepIn(minutes: Int?) { sleepAtMs = minutes?.let { SystemClock.elapsedRealtime() + it * 60_000L } }

    fun changeAudioLang(lang: String?) {
        audioLang = lang
        val v = current ?: return
        load(v, keepPosition = exo.currentPosition)
    }

    fun skipNow() {
        val s = skipPrompt ?: return
        skipped += s
        skipPrompt = null
        exo.seekTo(s.endMs)
    }

    fun next() {
        val cur = current ?: return
        val n = Autoplay.next(state.queue, info?.related.orEmpty(), autoplay = true, current = cur.id) ?: return
        state.advance(n)
    }

    fun previous() {
        if (exo.currentPosition > 3_000 || history.isEmpty()) { seekTo(0); return }
        val prev = history.removeLast()
        current = null // don't push the current one back onto history
        state.advance(prev)
    }

    fun retry() { current?.let { triedFallback = false; load(it) } }

    // ---- account actions ----

    fun toggleLike(dislike: Boolean) {
        val id = current?.id ?: return
        val before = account
        val target = if (dislike) LikeStatus.DISLIKE else LikeStatus.LIKE
        val now = if (before.like == target) LikeStatus.NONE else target
        account = before.copy(like = now)
        scope.launch {
            val ok = when (now) {
                LikeStatus.LIKE -> c.youTube.like(id)
                LikeStatus.DISLIKE -> c.youTube.dislike(id)
                LikeStatus.NONE -> c.youTube.removeLike(id)
            }
            if (!ok) account = before
        }
    }

    fun toggleSubscribe() {
        val ch = info?.channelId ?: current?.channelId ?: return
        val before = account
        account = before.copy(subscribed = !before.subscribed)
        scope.launch {
            val ok = if (before.subscribed) c.youTube.unsubscribe(ch) else c.youTube.subscribe(ch)
            if (!ok) account = before
        }
    }

    // ---- internals ----

    private fun updateAwake() {
        keepAwake = exo.playWhenReady && (exo.playbackState == Player.STATE_READY || exo.playbackState == Player.STATE_BUFFERING)
    }

    private fun onEnded() {
        saveResume()
        if (loop) return
        val cur = current ?: return
        Autoplay.next(state.queue, info?.related.orEmpty(), settings.autoplay, cur.id)?.let { state.advance(it) }
    }

    private fun onError(e: PlaybackException) {
        c.log.log("playback error ${current?.id} (${streams?.source}): ${e.errorCodeName} ${e.cause?.message ?: e.message}")
        val v = current ?: return
        val pos = exo.currentPosition
        if (streams?.source == "Downloaded") { error = "Couldn't play the downloaded file (${e.errorCodeName})"; return }
        when {
            // A decoder that can't take HDR/AV1: fall back to SDR VP9/AVC from the same streams.
            e.errorCode in PlaybackException.ERROR_CODE_DECODER_INIT_FAILED..PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED && !hdrOff -> {
                hdrOff = true
                streams?.let { prepare(v, it, pos) }
            }
            // Expired or refused stream URLs: ask the next source once.
            !triedFallback && settings.source == "Auto" -> {
                triedFallback = true
                loading = true
                scope.launch {
                    val set = attempt { c.source("NewPipe").load(v.id) }.getOrNull()
                    if (current?.id != v.id) return@launch // the person moved on; leave the new video alone
                    loading = false
                    if (set != null && set.isPlayable) {
                        streams = set.copy(source = "NewPipe")
                        prepare(v, streams!!, pos)
                    } else error = "Playback failed (${e.errorCodeName})"
                }
            }
            else -> error = "Playback failed (${e.errorCodeName})"
        }
    }

    private suspend fun ticker() {
        var n = 0
        while (true) {
            delay(250)
            if (current == null) continue
            positionMs = exo.currentPosition
            bufferedMs = exo.bufferedPosition
            if (exo.duration > 0) durationMs = exo.duration
            val seg = SeekMath.segmentAt(segments, positionMs, skipped)
            when {
                seg == null -> skipPrompt = null
                settings.skipMode == SkipMode.AUTO && exo.isPlaying -> {
                    skipped += seg
                    exo.seekTo(seg.endMs)
                    c.log.log("skipped ${seg.category} ${seg.startMs}-${seg.endMs}")
                }
                settings.skipMode == SkipMode.BUTTON -> skipPrompt = seg
            }
            sleepAtMs?.let { if (SystemClock.elapsedRealtime() >= it) { exo.pause(); sleepAtMs = null } }
            if (++n % 20 == 0 && exo.isPlaying) saveResume()
        }
    }

    private fun saveResume() {
        val v = current ?: return
        if (streams?.isLive == true || exo.currentMediaItem == null) return
        c.resume.put(v.id, exo.currentPosition, exo.duration.coerceAtLeast(0))
    }

    /** Marks the video watched in the account's history, like the official apps do. */
    private fun ping(url: String?) {
        if (url == null || !c.auth.isSignedIn) return
        scope.launch(Dispatchers.IO) {
            runCatching {
                val token = c.auth.bearer(false) ?: return@runCatching
                val req = Request.Builder().url("$url&ver=2&cpn=$cpn&cmt=0&el=detailpage")
                    .header("Authorization", "Bearer $token")
                    .header("User-Agent", Clients.ANDROID_VR.userAgent)
                    .build()
                c.okHttp.newCall(req).execute().use { c.log.log("history ping ${it.code}") }
            }.onFailure { c.log.log("history ping failed: ${it.message}") }
        }
    }

    private fun watchNetwork() {
        val cm = ctx.getSystemService(ConnectivityManager::class.java) ?: return
        cm.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(n: Network, caps: NetworkCapabilities) {
                val type = if (caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)) Net.WIFI else Net.CELLULAR
                scope.launch { if (type != network) { network = type; applyTracks() } }
            }
        })
    }

    private fun stop() {
        saveResume()
        loadJob?.cancel()
        current = null
        history.clear()
        exo.stop()
        exo.clearMediaItems()
        streams = null; info = null; error = null; loading = false
    }

    /** Text for the stats-for-nerds overlay. */
    fun stats(): String {
        val v = exo.videoFormat
        val a = exo.audioFormat
        return buildString {
            append("Source: ${streams?.source ?: "-"}\n")
            if (v != null) append("Video: ${v.width}x${v.height}@${v.frameRate.toInt()} ${v.codecs ?: v.sampleMimeType} ${v.bitrate / 1000} kbps")
            v?.colorInfo?.let { if (it.colorTransfer == C.COLOR_TRANSFER_ST2084 || it.colorTransfer == C.COLOR_TRANSFER_HLG) append(" HDR") }
            append('\n')
            if (a != null) append("Audio: ${a.codecs ?: a.sampleMimeType} ${a.bitrate / 1000} kbps ${a.language ?: ""}\n")
            append("Network: $network, cap ${manualHeight ?: settings.quality.capForNetwork(network)}p\n")
            append("Buffer: ${(bufferedMs - positionMs).coerceAtLeast(0) / 1000}s")
            exo.videoDecoderCounters?.let { append(", dropped ${it.droppedBufferCount}") }
        }
    }
}

/** Wi-Fi or other unmetered networks count as Wi-Fi for the quality rule. */
internal fun currentNetwork(ctx: Context): Net {
    val cm = ctx.getSystemService(ConnectivityManager::class.java) ?: return Net.WIFI
    val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return Net.WIFI
    return if (caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)) Net.WIFI else Net.CELLULAR
}
