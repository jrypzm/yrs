# Opalin for Android Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A lightweight, ad-free YouTube client APK for the Galaxy S24 Ultra, signed in to the owner's real account, porting Opaline's features plus the owner's extras, with 4K HDR playback.

**Architecture:** Two Gradle modules in `opalin/`: `:core` (pure Kotlin/JVM — Innertube transport, OAuth device flow, JSON parsers, stream selection, SponsorBlock/RYD, filters; unit-tested with JSON fixtures, no Android) and `:app` (Android — Compose UI, Media3 ExoPlayer, MediaSessionService, downloads, storage). Signed-in data uses the Innertube TVHTML5 client with `Authorization: Bearer` (ported from Opaline). Playback builds an in-memory DASH manifest from adaptive formats and plays it in ExoPlayer; streams come from a source chain: own ANDROID_VR client → NewPipe Extractor fallback.

**Tech Stack:** Kotlin 2.2.21, AGP 8.13.2, Gradle 8.14.3, compileSdk/targetSdk 36, minSdk 29, Compose BOM 2026.11.01, Media3 1.11.1, OkHttp 4.12, Coil 3, kotlinx-serialization-json, kotlinx-coroutines, WorkManager, DataStore, NewPipe Extractor v0.27.1 (JitPack), JUnit 4.

**Spec:** `docs/superpowers/specs/2026-12-14-opalin-android-design.md`

## Global Constraints

- Everything lives in `opalin/` and `.github/workflows/opalin.yml`; touch nothing else in `jrypzm/yrs`.
- Package / applicationId: `app.opalin`. App name shown on phone: "Opalin".
- Release APK target under ~10 MB, arm64-v8a only, R8 minify + resource shrink on.
- No ads, analytics, crash-reporting or tracking SDKs. Account tokens go only to Google hosts.
- Sideload signing key committed at `opalin/app/opalin-release.jks` (repo pattern, see `android/app/build.gradle.kts`).
- Release tag `opalin-1.0.<run>` (1080p stage) → `opalin-2.0.<run>` once 4K HDR works; `--latest` is NOT set (the repo's `yrs.apk` link relies on the Years release being latest).
- Credit Opaline, SponsorBlock, Return YouTube Dislike, NewPipe Extractor in About + `opalin/README.md`; GPL-3.0; "not affiliated with Google/YouTube".
- Context7 lookup before writing code against any library API (CLAUDE.md §1).
- Cloud sandbox IPs get "confirm you're not a bot" from YouTube: live playback is verified by the owner on the phone, not here. Unit tests use recorded/handwritten fixtures.

## Review Focus

1. **Expired/revoked token mid-session** → one silent refresh then retry; if refresh fails, drop to signed-out mode with a banner, never crash or loop. Test in Task 3 (`refreshesOn401ThenRetriesOnce`, `refreshFailureSignsOut`).
2. **Unknown/changed renderer JSON** (YouTube changes layout) → parser skips unknown items and returns what it understood, never throws. Test in Task 4 (`unknownRenderersAreSkipped`).
3. **Video with no 4K / no HDR / only muxed formats / live stream / age-restricted** → picks best available per quality rule; live uses HLS manifest URL; unplayable shows the reason string. Test in Task 6 (`fallsBackWhenNoAdaptive`, `liveUsesHls`, `unplayableCarriesReason`).
4. **Mobile data vs Wi-Fi switch during playback** → cap re-applies on next track selection without restarting. Test in Task 6 (`capForNetwork`).
5. **Blocked keyword / hidden Shorts with an empty result page** → feed keeps loading next continuation instead of showing empty. Test in Task 7 (`emptyAfterFilterRequestsMore`).

---

### Task 1: Project scaffold, CI workflow, signed release build

**Files:**
- Create: `opalin/settings.gradle.kts`, `opalin/build.gradle.kts`, `opalin/gradle.properties`, `opalin/gradle/wrapper/*` (wrapper 8.14.3), `opalin/core/build.gradle.kts`, `opalin/app/build.gradle.kts`, `opalin/app/proguard-rules.pro`, `opalin/app/src/main/AndroidManifest.xml`, `opalin/app/src/main/java/app/opalin/MainActivity.kt`, `opalin/app/opalin-release.jks`, `opalin/README.md`, `.github/workflows/opalin.yml`, `opalin/core/src/test/kotlin/app/opalin/core/SmokeTest.kt`

- [ ] Step 1: Write `SmokeTest.versionIsSet()` asserting `Opalin.VERSION.isNotBlank()`; run `cd opalin && gradle :core:test` → FAIL (unresolved).
- [ ] Step 2: Add `object Opalin { const val VERSION = "1.0" }` in `:core`; settings repos `google(), mavenCentral(), maven("https://jitpack.io")`; app: minify + shrinkResources, `ndk { abiFilters += "arm64-v8a" }`, versionCode/Name from `GITHUB_RUN_NUMBER` like `android/`.
- [ ] Step 3: Generate keystore: `keytool -genkeypair -keystore opalin/app/opalin-release.jks -alias opalin -keyalg RSA -keysize 2048 -validity 36500 -storepass opalin-sideload -keypass opalin-sideload -dname "CN=Opalin"`.
- [ ] Step 4: Workflow `opalin.yml` mirroring `android.yml`: trigger on `opalin/**` + itself + dispatch; JDK 17; gradle 8.14.3; `gradle :core:test :app:assembleRelease`; copy APK to `out/Opalin-1.0.<run>.apk`; `gh release create opalin-1.0.<run> --target sha` (no `--latest`).
- [ ] Step 5: Run `gradle :core:test :app:assembleRelease` locally (ANDROID_HOME=/opt/android-sdk) → BUILD SUCCESSFUL; note APK size.
- [ ] Step 6: Commit.

### Task 2: Innertube transport and client contexts

**Files:** Create `core/.../net/Http.kt`, `core/.../innertube/Clients.kt`, `core/.../innertube/Innertube.kt`; Test `core/src/test/.../InnertubeTest.kt`

**Interfaces — Produces:**
- `interface Http { suspend fun post(url: String, headers: Map<String,String>, body: String): HttpResponse; suspend fun get(url: String, headers: Map<String,String>): HttpResponse }`, `data class HttpResponse(val code: Int, val body: String)`; `OkHttpHttp(client: OkHttpClient): Http`.
- `enum class ClientKind { TV, WEB, ANDROID_VR }`, `data class ClientSpec(name, version, id: Int, userAgent, extra: Map<String,Any>)`.
- `class Innertube(http: Http, auth: TokenProvider?, visitor: VisitorStore)` with `suspend fun call(kind: ClientKind, endpoint: String, body: JsonObject, authed: Boolean): JsonObject` (endpoints `browse`, `next`, `search`, `player`, `like/like`, …; base `https://www.youtube.com/youtubei/v1/`).
- `fun interface TokenProvider { suspend fun bearer(forceRefresh: Boolean): String? }`.

- [ ] Step 1: Tests with a `FakeHttp` recording requests: `tvAuthedCallSendsBearerAndClientHeaders` (headers `Authorization: Bearer t`, `X-Youtube-Client-Name: 7`, body `context.client.clientName == "TVHTML5"`); `anonymousCallSendsVisitorId` (`X-Goog-Visitor-Id`); `refreshesOn401ThenRetriesOnce` (first 401 → `bearer(true)` → second call 200); `refreshFailureSignsOut` (bearer(true) returns null → throws `SignedOut`).
- [ ] Step 2: Run → FAIL. Step 3: Implement (TV version "7.20260311.12.00", WEB "2.20260206.01.00", ANDROID_VR "1.65.10" id 28 with Oculus Quest 3 device fields; versions in one place for easy bumping). Step 4: Run → PASS. Step 5: Commit.

### Task 3: OAuth device-code sign-in

**Files:** Create `core/.../auth/DeviceAuth.kt`, `core/.../auth/TokenStore.kt`; Test `DeviceAuthTest.kt`

**Interfaces — Produces:**
- `data class DeviceCode(val userCode: String, val verificationUrl: String, val deviceCode: String, val intervalSec: Int, val expiresInSec: Int)`
- `data class Tokens(val access: String, val refresh: String, val expiresAtMs: Long)`
- `interface TokenStore { fun load(): Tokens?; fun save(t: Tokens?) }`
- `class DeviceAuth(http: Http, store: TokenStore, clock: () -> Long) : TokenProvider` with `suspend fun start(): DeviceCode`, `suspend fun poll(code: DeviceCode): Tokens` (loops: `authorization_pending` → wait interval, `slow_down` → interval+5, `expired_token`/`access_denied` → throws), `suspend fun signOut()`, refresh when `now > expiresAtMs - 60s` or forced; every 12 h `refreshIfStale()`.
- Client id/secret scraped from `https://www.youtube.com/tv` base JS (TV user agent), as Opaline does: `suspend fun loadClientCredentials(): Pair<String,String>` with regexes kept in one constant; cached.
- Endpoints `https://www.youtube.com/o/oauth2/device/code` and `https://www.youtube.com/o/oauth2/token`; scope `http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content`; device grant type `http://oauth.net/grant_type/device/1.0`.

- [ ] Step 1: Tests: `startParsesUserCode`, `pollHandlesPendingThenSuccess`, `slowDownAddsFiveSeconds`, `refreshUsesRefreshToken`, `scrapesCredentialsFromTvJs` (fixture snippet). Step 2: FAIL. Step 3: Implement. Step 4: PASS. Step 5: Live check (sandbox): `loadClientCredentials()` + `start()` return a user code (no sign-in completed here). Step 6: Commit.

### Task 4: Feed parsing (TV browse: home, subscriptions, history, library) 

**Files:** Create `core/.../model/Models.kt`, `core/.../parse/TvParser.kt`, `core/.../api/YouTube.kt`; fixtures `core/src/test/resources/tv_home.json`, `tv_subs.json`; Test `TvParserTest.kt`

**Interfaces — Produces:**
- `data class VideoItem(val id: String, val title: String, val channel: String, val channelId: String?, val thumb: String, val durationText: String?, val viewsText: String?, val publishedText: String?, val isShort: Boolean, val isLive: Boolean, val progress: Float?)`
- `data class Shelf(val title: String?, val items: List<VideoItem>, val more: String?)`, `data class FeedPage(val shelves: List<Shelf>, val chips: List<Chip>, val next: String?)`, `data class Chip(val title: String, val token: String)`
- `class YouTube(innertube: Innertube)` with `suspend fun home(token: String? = null)`, `subscriptions(token)`, `history(token)`, `library()`, `watchLater(token)` → `FeedPage`.

- [ ] Step 1: Tests on fixtures: `homeShelvesParsed` (≥1 shelf, items with id/title/thumb), `continuationExtracted`, `shortsDetected`, `unknownRenderersAreSkipped` (inject `{"fooRenderer":{}}` → no throw, same item count). Fixtures: handcrafted from Opaline's renderer names (`tvBrowseRenderer`, `sectionListRenderer`, `shelfRenderer`, `horizontalListRenderer`, `gridRenderer`, `tileRenderer`). Step 2–4: FAIL → implement → PASS. Step 5: Commit.

### Task 5: Search, suggestions, channel, playlist, watch-next, comments, account actions

**Files:** Create `core/.../parse/WebParser.kt`, extend `YouTube.kt`; Test `WebParserTest.kt` + fixtures

**Interfaces — Produces (on `YouTube`):**
- `search(query: String, filter: SearchFilter = SearchFilter.ALL, token: String? = null): FeedPage`; `suggestions(q: String): List<String>` (`https://suggestqueries-clients6.youtube.com/complete/search?client=youtube&ds=yt&q=`)
- `channel(id: String, tab: ChannelTab, token: String?): ChannelPage(header: ChannelHeader, page: FeedPage)`; `playlist(id: String, token: String?): PlaylistPage`
- `next(videoId: String): WatchInfo(title, channel, channelId, avatar, subscribed: Boolean, likeStatus: LikeStatus, viewsText, dateText, description, chapters: List<Chapter(startMs, title)>, related: List<VideoItem>, commentsToken: String?)`
- `comments(token: String): CommentPage(items: List<Comment(author, avatar, text, likes, published)>, next)`
- `like(id)`, `dislike(id)`, `removeLike(id)`, `subscribe(channelId)`, `unsubscribe(channelId)`, `addToWatchLater(id)`, `removeFromWatchLater(id)` → `Boolean`.

- [ ] Step 1: Tests per parser on fixtures + `actionsPostCorrectBodies` via FakeHttp (`/like/like` body `target.videoId`; `/subscription/subscribe` `channelIds`; `/browse/edit_playlist` with `playlistId:"WL"`, `actions:[{action:"ACTION_ADD_VIDEO", addedVideoId}]`). `chaptersParsedFromDescriptionWhenNoMarkers` ("0:00 Intro\n1:23 Part"). Step 2–4. Step 5: Commit.

### Task 6: Streams, quality selection, DASH manifest

**Files:** Create `core/.../stream/Streams.kt`, `core/.../stream/VrSource.kt`, `core/.../stream/QualityRules.kt`, `core/.../stream/DashManifest.kt`; Test `StreamsTest.kt` + fixture `player_vr.json`

**Interfaces — Produces:**
- `data class Format(val itag: Int, val url: String, val mime: String, val codecs: String, val width: Int, val height: Int, val fps: Int, val bitrate: Int, val hdr: Boolean, val initRange: LongRange?, val indexRange: LongRange?, val audioTrackId: String?, val audioTrackName: String?, val isDefaultAudio: Boolean, val contentLength: Long?)`
- `data class StreamSet(val video: List<Format>, val audio: List<Format>, val muxed: List<Format>, val hlsUrl: String?, val durationMs: Long, val captions: List<Caption(lang, name, url, auto)>, val storyboard: Storyboard?, val unplayableReason: String?)`
- `interface StreamSource { val name: String; suspend fun load(videoId: String): StreamSet }`; `class SourceChain(sources: List<StreamSource>) : StreamSource` (first playable wins; logs each failure).
- `enum class Network { WIFI, CELLULAR }`; `data class QualityRule(val wifiMax: Int = 2160, val cellMax: Int = 1080, val preferHdr: Boolean = true)`; `fun QualityRule.capForNetwork(n: Network): Int`; `fun pickVideo(set: StreamSet, maxHeight: Int, preferHdr: Boolean, av1: Boolean): List<Format>` (all eligible reps ≤ cap, HDR first when preferred, AV1 only if `av1`).
- `fun buildDashManifest(set: StreamSet, video: List<Format>, audio: List<Format>): String` (static MPD, one AdaptationSet per codec family, `SegmentBase indexRange` + `Initialization range`).
- `Storyboard(urlTemplate, cols, rows, width, height, count, intervalMs)` with `fun frameAt(ms: Long): Triple<String /*url*/, Int /*col*/, Int /*row*/>`.

- [ ] Step 1: Tests: `parsesAdaptiveWithHdr` (VP9.2 `vp09.02` → hdr), `pickVideoRespectsCap`, `capForNetwork`, `prefersHdrWhenAvailable`, `fallsBackWhenNoAdaptive` (muxed only), `liveUsesHls`, `unplayableCarriesReason`, `manifestHasRangesAndAdaptationSets`, `storyboardFrameMath`.
- [ ] Step 2–4: FAIL → implement (VR source from Task 2's ANDROID_VR client; parse `storyboards.playerStoryboardSpecRenderer.spec`; captions from `captions.playerCaptionsTracklistRenderer`) → PASS. Step 5: Commit.

### Task 7: Extras in core — SponsorBlock, RYD, filters, NewPipe fallback

**Files:** Create `core/.../extra/SponsorBlock.kt`, `core/.../extra/Dislikes.kt`, `core/.../extra/Filters.kt`, `app/.../stream/NewPipeSource.kt` (lives in app: needs OkHttp downloader only, but kept out of core to keep core small); Tests in core.

**Interfaces — Produces:**
- `SponsorBlock(http).segments(videoId: String, categories: Set<String>): List<Segment(startMs, endMs, category, action)>` using `GET https://sponsor.ajay.app/api/skipSegments/<sha256(videoId)[0..4]>?categories=[...]` then keeping the entry whose `videoID == videoId`.
- `Dislikes(http).get(videoId): Votes(likes: Long, dislikes: Long)?` via `https://returnyoutubedislikeapi.com/votes?videoId=`.
- `data class FilterSettings(hideShorts: Boolean, blockedChannels: Set<String>, keywords: Set<String>)`; `fun FeedPage.filtered(f: FilterSettings): FeedPage`; `suspend fun YouTube.filteredPage(load: suspend (String?) -> FeedPage, f: FilterSettings, token: String?): FeedPage` (fetches next continuations until ≥1 item or no `next`, max 3 hops).
- `NewPipeSource(okHttp): StreamSource` mapping NewPipe `StreamInfo` video-only/audio streams + ItagItem ranges to `Format`.

- [ ] Step 1: Tests: `hashPrefixRequestAndExactMatch`, `dislikesParsed`, `hidesShortsAndBlocked`, `keywordCaseInsensitive`, `emptyAfterFilterRequestsMore`. Step 2–4. Step 5: Commit.

### Task 8: App shell — theme, navigation, settings, image loading, sign-in

**Files:** Create `app/.../App.kt` (Application: service container), `app/.../ui/theme/Theme.kt`, `app/.../ui/Nav.kt`, `app/.../data/Settings.kt` (DataStore), `app/.../data/KeystoreTokenStore.kt`, `app/.../ui/signin/SignInScreen.kt`, `app/.../ui/components/VideoCard.kt`

**Interfaces — Produces:** `class AppContainer(ctx)` exposing `youTube: YouTube`, `auth: DeviceAuth`, `streams: StreamSource`, `settings: SettingsRepo`, `sponsorBlock`, `dislikes`; `SettingsRepo.flow: Flow<AppSettings>` (theme `SYSTEM|LIGHT|DARK|AMOLED`, `quality: QualityRule`, `filters: FilterSettings`, sponsorBlock categories + mode, launchTab, autoplay, audio dub language).

- [ ] Step 1: JVM test `KeystoreTokenStore` is Android-only, so test serialization helper `TokensCodec.encode/decode` roundtrip in app unit test. Step 2–4.
- [ ] Step 5: UI: bottom bar tabs Home · Shorts · Subscriptions · Library; top bar with search + avatar/sign-in; AMOLED = pure `#000000` surfaces; sign-in screen shows big user code, "Open google.com/device" button (opens browser), copy button, polls until done.
- [ ] Step 6: `gradle :app:assembleDebug` → SUCCESS. Commit.

### Task 9: Feed, search, channel, playlist, library screens

**Files:** Create `app/.../ui/feed/FeedScreen.kt` (+ViewModel), `ui/search/SearchScreen.kt`, `ui/channel/ChannelScreen.kt`, `ui/playlist/PlaylistScreen.kt`, `ui/library/LibraryScreen.kt`

- [ ] Step 1: ViewModels take lambdas from `YouTube` so they're testable with fakes; test `FeedViewModelTest.loadsMoreAtEnd` and `.errorShowsRetry` (coroutines-test). Step 2–4.
- [ ] Step 5: Lazy lists with stable keys, Coil with size-limited requests (thumbnail width = card width), chip row on Home, pull-to-refresh, progress bar on watched videos, long-press menu (Watch later, Block channel, Not interested). Step 6: build + commit.

### Task 10: Player screen and playback service

**Files:** Create `app/.../player/PlaybackService.kt` (MediaSessionService), `player/PlayerController.kt`, `player/MediaItems.kt` (DASH data-URI + `MimeTypes.APPLICATION_MPD`), `ui/player/PlayerScreen.kt`, `ui/player/Gestures.kt`, `ui/player/SeekBar.kt` (chapters + storyboard preview), `ui/player/QualitySheet.kt`

- [ ] Step 1: Unit tests (JVM): `MediaItemsTest.dataUriIsDashMime`, `GesturesTest.doubleTapSideToSeekDelta` (left third −10 s, right third +10 s), `SeekBarTest.chapterAt`. Step 2–4.
- [ ] Step 5: ExoPlayer in service; track selection `setMaxVideoSize(cap)` re-applied on network change (ConnectivityManager callback); PiP via `enterPictureInPictureMode` on user-leave when playing; audio-only = disable video track; notification/lock screen from MediaSession; autoplay next related; queue; SponsorBlock skip in a position poller; RYD in metadata row; subtitles via `SubtitleConfiguration`; dubbed track selection by language; zoom-to-fill pinch (`RESIZE_MODE_ZOOM`); brightness/volume swipes; speed + sleep timer in sheet; "stats" overlay (res, codec, HDR, bitrate, dropped frames). History/resume: save positions locally (Room-free: DataStore/JSON) and report watch via player response `playbackTracking.videostatsPlaybackUrl` with bearer when signed in.
- [ ] Step 6: build + commit.

### Task 11: Shorts, downloads, settings, debug log, About

**Files:** Create `ui/shorts/ShortsScreen.kt` (VerticalPager, one player reused), `download/DownloadWorker.kt` (WorkManager; downloads chosen video + audio file pair + thumb + json metadata + subtitles to app storage; plays via `MergingMediaSource`), `ui/library/DownloadsScreen.kt`, `ui/settings/SettingsScreen.kt`, `debug/LogBuffer.kt` (ring buffer, share as text file via FileProvider), `ui/settings/AboutScreen.kt`

- [ ] Step 1: Tests: `LogBufferTest.keepsLastN`, `DownloadPlanTest.picksPairUnderCap`. Step 2–4. Step 5: build + commit.

### Task 12: Release 1.0 (up to 1080p) and screenshots

- [ ] Step 1: `gradle :core:test :app:testDebugUnitTest :app:assembleRelease` → all PASS, APK < 10 MB.
- [ ] Step 2: Paparazzi screen renders (as `android.yml` does) of Home, Player, Sign-in, Settings in light/dark/AMOLED; inspect them.
- [ ] Step 3: `superpowers:verification-before-completion`; push; watch the `opalin.yml` run via `gh api`; confirm release `opalin-1.0.<run>` has the APK. Hand to owner for on-phone test.

### Task 13: 4K HDR stage

- [ ] Step 1: From owner's debug log, see which source served and the max height offered. If ANDROID_VR gives 2160p HDR → enable by default, done.
- [ ] Step 2: Else implement signed-in TV source: n/sig solving with Rhino (already pulled by NewPipe Extractor) and SABR if required; test with recorded fixtures.
- [ ] Step 3: Release `opalin-2.0.<run>`.
