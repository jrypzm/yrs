# Opalin for Android — Design

Date: 2026-12-14
Status: approved by owner 2026-12-14

## 1. Intent and the why

The owner uses **Opaline** (github.com/verback2308/Opaline, GPL-3.0, formerly YTLite) on an iPhone 6s
every day and loves it: light, smooth, no ads, signed in to their real YouTube account. They want the
same experience on their **Samsung Galaxy S24 Ultra** as a sideloaded APK called **Opalin**, built from
scratch in a new GitHub repo, and taking advantage of the phone: **4K and HDR playback**.

Success = it feels as simple, clean and smooth as Opaline does on the 6s, shows the owner's real home
feed and subscriptions, and plays 4K HDR videos properly on the S24 Ultra.

## 2. Goals

Feature set = Opaline's features plus the owner-approved extras (all "starred" items):

**Account (real YouTube account)**
- Sign in exactly the way Opaline does: TV-style device code (show code, user enters it at
  google.com/device). The owner has confirmed this method works reliably for them.
- Real home feed (with category chips where available), real subscriptions feed, watch history
  (synced to the account, resume position), library/playlists, Watch Later.
- Like / dislike, subscribe / unsubscribe, add to Watch Later / playlist — written to the account.

**Browse**
- Search with live suggestions, search history, filters.
- Channel pages, playlists, related videos, read-only comments.
- Shorts tab with full-screen vertical viewer (can be turned off).

**Player**
- Up to **2160p (4K) and HDR** where the video offers it; 1080p60 and below otherwise.
- Quality rules set once: e.g. best (4K HDR) on Wi-Fi, 1080p on mobile data; manual override per video.
- Double-tap left/right to skip, swipe on left/right edge for brightness/volume, pinch to zoom-to-fill
  on the 19.5:9 screen.
- Chapters drawn on the seek bar; preview thumbnails while scrubbing (storyboards).
- Background play, audio-only mode, picture-in-picture, media notification and lock-screen controls.
- Subtitles/captions, dubbed audio track switching (auto-pick the owner's language).
- Autoplay next, replay/previous/next, a "play next" queue.

**Less junk**
- No ads, no tracking.
- SponsorBlock (auto-skip or skip button per category) and Return YouTube Dislike counts.
- Hide Shorts everywhere; block channels and keywords from feeds.

**Saving**
- Downloads up to 4K with thumbnail, description and subtitles; offline playback.

**Look**
- Simple and clean like Opaline; light + dark, with a **true-black AMOLED** dark mode.
- Smooth scrolling at 120 Hz; thumbnails load progressively so lists never stutter.

## 3. Non-goals

- No Play Store release; personal sideload only.
- No iOS, tablet-specific layout, Android TV, or Wear OS for now.
- No posting comments in v1 (read-only, like Opaline).
- No ads, analytics, crash reporting or any third-party tracking SDK.

## 4. Anti-goals (failure even if it "works")

- Feels heavy or laggy: slow cold start, janky scrolling, big APK full of libraries.
- Cluttered UI that drifts toward the official YouTube app's density.
- 4K "supported" but actually capped at 1080p, or HDR that looks washed out.
- Sending the owner's account tokens, cookies or watch history to any server other than Google's own.
  (SponsorBlock and Return YouTube Dislike lookups by video ID are accepted, as in Opaline; SponsorBlock
  uses its hash-prefix lookup so the full video ID is not sent — builder's call.)

## 5. Constraints

- Target device: Galaxy S24 Ultra (Android 14/15, One UI). minSdk can be high (e.g. 29) — no need to
  support old phones.
- License: Opalin's own code is GPL-3.0 because it ports Opaline's logic (reading Opaline's source is
  allowed and expected). Credit Opaline, SponsorBlock, Return YouTube Dislike in the README and the
  About screen. State "not affiliated with Google/YouTube; personal use".
- YouTube can change its private API at any time; the app must fail gracefully (clear error, keep
  working logged-out / keep cached data) instead of crashing.
- Lightweight: release APK target **under ~10 MB** (arm64-v8a only), cold start under ~1 s on the S24.
- APK is built by GitHub Actions and published as a GitHub Release **in the existing `jrypzm/yrs`
  repo** (owner's decision): own folder `opalin/` and own workflow `.github/workflows/opalin.yml`,
  following the repo's existing pattern (see `android/` + `android.yml`). Nothing else in the repo is
  touched.

## 6. How Opaline does it (findings from its source, to port)

- **Sign-in:** OAuth device flow using YouTube TV's own public client (credentials scraped from
  youtube.com/tv's base JS at runtime, not hard-coded). Scope `http://gdata.youtube.com` +
  `youtube-paid-content`. Polls the token endpoint (handles `authorization_pending`, `slow_down`),
  refreshes on expiry, on 401, and every 12 h. Token sent as `Authorization: Bearer`.
- **Signed-in API calls** use the Innertube **TVHTML5** client (WEB client rejects the TV token).
  Home `FEwhat_to_watch`, subscriptions `FEsubscriptions`, history `FEhistory`, `/next` for related,
  `/like/*`, `/subscription/*`, `/browse/edit_playlist`, `/feedback`.
- **Playback:** the signed-in TV client's streams need the "n"/signature challenge solved by running
  YouTube's player JavaScript. Opaline does this on-device in JavaScriptCore (remote helper only on
  old iOS). Anonymous fallback client returns adaptive streams with direct URLs.
- **Feed loading:** shelves + per-shelf continuations; Shorts detected by shelf title/icon.

## 7. Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (picked)** | Native **Kotlin + Jetpack Compose**, **Media3 ExoPlayer** for playback, own small Innertube client ported from Opaline, an on-device JS engine for the n/sig challenge | Compose gives the polished, smooth, modern UI fast; ExoPlayer handles DASH, VP9/AV1 and HDR automatically on the S24. Adds a few MB vs. zero-dependency, still well under 10 MB with R8. |
| B | Native Kotlin + classic Android Views, no Compose | Closest to Opaline's "no frameworks" purity and slightly smaller, but much slower to build the polished UI and animations. |
| C | Cross-platform (Flutter / React Native) | Heavier APK, extra layer between the app and the hardware video decoders; works against "lightweight" and makes 4K HDR harder. Dropped. |

The owner handed the "how" to the builder; **A** is the builder's call, for the reasons above.

Within A, **library policy**: keep dependencies minimal — AndroidX core/Compose/Media3/Room (or
plain SQLite)/WorkManager, OkHttp, an image loader (Coil), a small JS engine. Using the
**NewPipe Extractor** library (GPL-3.0, compatible) is allowed as a fallback for stream extraction /
challenge solving if it proves more reliable than a hand-written solver; the builder decides.

## 8. Key risk to resolve first (spike)

**Getting 4K HDR stream URLs while signed in.** Opaline found the signed-in TV client returns
SABR-only streams (no plain URLs) and needs challenge solving; the anonymous client gives plain
adaptive URLs. Before building screens, a throwaway spike must prove, on Android, which client
combination returns **2160p VP9.2/AV1 HDR** adaptive streams playable in ExoPlayer, and whether SABR
must be implemented. The account features (feed, likes, history) do not depend on this — they use the
TV client with the bearer token — so playback can use whichever client gives the best streams, passing
the token only where needed (e.g. history/resume reporting, age-restricted videos).

## 9. Delivery, repo and testing (builder's calls unless noted)

- Scope = every item in section 2; nothing else from Opaline needs to be hunted down.
- Delivered in stages, each one an installable APK the owner tries on the S24:
  1. Spike: sign-in + home feed + playback quality test (proves section 8).
  2. Core: home, subscriptions, search, channel, player with all player features, account actions.
  3. Extras: Shorts, downloads, SponsorBlock/RYD, filters, queue, settings polish.
- Repo: folder `opalin/` in `jrypzm/yrs`, workflow `opalin.yml` that builds a signed release APK on
  push to `opalin/**` and publishes a GitHub Release tagged `opalin-<version>` (plus CI screenshots,
  as `android.yml` does).
- Signing: one personal sideload keystore committed in `opalin/app/`, the same way `android/` does it,
  so every build updates the previous install.
- Install: owner downloads the APK from the Release page. No in-app updater in v1.
- **Release order (owner's decision):** as soon as the full app works at up to 1080p, publish it so the
  owner can test on the S24; keep building until 4K HDR works and publish that as the next release.
  The owner tests every release on the phone and reports back / sends debug logs.
- Diagnostics: a Settings → Debug screen with "Share debug log" and a stats overlay, so the owner can
  send back logs (no crash-reporting SDK).

## 10. Left to the builder

Package structure, exact libraries and versions (check current docs), caching strategy, download
engine, the exact visual design within "clean like Opaline, AMOLED dark", the solver implementation,
icons, and the test strategy. The builder shows the owner screenshots (from CI or an emulator) before
calling the UI done.
