# yrs. pins for Android: speed, sign-in and video plan (researched 2026-12-21)

Research only; nothing here is built yet. Sources: two web-research passes (Maven/Google Maven metadata, Android
docs and blogs, live probes of Pinterest's servers) plus a read of our own code. **[verified]** = checked against
Maven metadata, source code or Pinterest's live servers; **[doc]** = official docs/blogs; **[inference]** = reasoning,
to be measured on the S24 Ultra.

## 1. What is wrong in our code today (read from the source)

| # | Problem | Where | Effect |
|---|---|---|---|
| 1 | The JSON reply (often hundreds of KB) is parsed and every Pin is built **on the main thread**: the network call hops to IO, but parsing runs back on the screen's Main scope | `Pinterest.get()`, `pins()`, `Paged.load()` | slow first pins, stutter while paging |
| 2 | Every app start downloads Pinterest's **whole home page HTML** just to read a version string, at the same moment as the first feed request; "You" downloads it again for the username | `Account.refreshVersionIfNeeded()`, `whoami()` | the first feed competes for bandwidth |
| 3 | On a 403, `touch()` downloads the home page again, waits 150 ms, retries; a second 403 **signs you out silently** and throws you back to Welcome | `Pinterest.get()` → `sessionRejected()` | likely "sign-in doesn't work": you sign in, the first Home request is refused twice, the app logs you out |
| 4 | Sign-in is only detected when a page **finishes loading**; Pinterest's login is a single-page app that may never fire that, so you must find and tap Done. Links like `intent://` / `pinterest://` show error pages. Google sign-in is blocked inside any app's web view by Google | `LoginRoute` | stuck on the login page |
| 5 | Video opens a **separate player**, a new ExoPlayer per tap, on Android's old `HttpURLConnection` with ExoPlayer's own user agent, HLS chosen even when a plain MP4 exists, nothing preloaded, no error logging | `PinRoute.open()`, `VideoRoute`, `Pin.video` | slow or never starts; no way to see why |
| 6 | No saved feed: every cold start waits for the network before showing anything | — | blank screen on launch |
| 7 | Thumbnails are fetched only for tiles being composed; no prefetch of the next page's pictures; 140 ms crossfade on every network picture | `PinGrid`, Coil setup | tiles pop in while scrolling |
| 8 | No app-specific Baseline/Startup Profile (only the libraries' own) | build | first launches and first scrolls run un-compiled code |

## 2. Latest versions (December 2026) [verified from Maven metadata]

| Library | Ours | Latest stable |
|---|---|---|
| AGP / Gradle | 8.13.2 / 8.14.3 | 9.5.3 / 9.9.4 |
| Kotlin | 2.2.21 | 2.5.0 |
| Compose BOM | 2025.10.01 | 2026.12.00 (Compose 1.13.1, needs compileSdk 37.1) |
| Coil | 3.3.0 | 3.7.0 (needs Kotlin ≥ 2.3) |
| OkHttp | 4.12.0 | 5.5.1 (+ okhttp-brotli 5.5.1) |
| Media3 | 1.8.0 | 1.11.2 (1.12.0 is only a release candidate) |
| Baseline Profile plugin / benchmark-macro | — | 1.5.0 |

Order matters: Kotlin first (Coil 3.7 needs it), then compileSdk 37.1 for Compose 1.13.

## 3. Facts found about Pinterest's servers [verified, live probes]

- `i.pinimg.com` sizes: `236x` ≈ 12 KB, `474x` ≈ 36 KB, `564x` ≈ 47 KB, `736x` ≈ 70 KB, `1200x`, `originals`.
  No AVIF/WebP: JPEG only. `cache-control: max-age=31536000, immutable`, so pictures can be cached forever.
- `www.pinterest.com` answers with **Brotli** when asked (smaller JSON than gzip); zstd is not offered.
- Both hosts advertise **HTTP/3** (`alt-svc: h3`). Real-world gains are mixed (one team: −50 % image connection time,
  P90 request time 2 % worse; another: Cronet start-up > 800 ms in 10 % of cases) → measure, don't assume.

## 4. The plan, by impact

### A. Sign-in that works and never silently logs you out
1. While the login page is open, check the cookies twice a second (and on every in-page URL change), so the app
   switches over the moment you're signed in. No Done hunting.
2. Keep non-web links (`intent://`, `pinterest://`, app-store links) out of the web view.
3. A clear line on the login screen: "Sign in with your email and password. Google sign-in can't run inside apps."
   (A Google-linked Pinterest account can set a password in Pinterest's settings or via "Forgot password".)
4. A 403 never signs you out silently: one refresh-and-retry, then a visible "Sign-in expired. Sign in again"
   banner with a button.
5. Drop the start-up home-page download; read the version only if a request fails.
6. A small **Diagnostics** sheet (in Account): last requests with status codes and timings, sign-in cookie
   present yes/no, last video error. One screenshot of it tells us exactly what failed on your phone.

### B. Ultra-fast loading
1. **Parse off the main thread** (`Dispatchers.Default`). [big, inference]
2. **Instant cold start**: save page 1 of Home (and recent searches) to disk; show it in the first frame,
   refresh in the background and swap in. Start the Home request in `Application.onCreate`, before any UI. [big]
3. **Stay ahead**: request page N+1 as soon as page N arrives; prefetch its first ~10 thumbnails with
   `imageLoader.enqueue(...)` at the same size as the tiles. [big]
4. **Warm connections** to `www.pinterest.com` and `i.pinimg.com` at launch (a tiny HEAD request), so TLS is
   open before the first real request. [medium]
5. **Brotli** for the JSON (`okhttp-brotli` 5.5.1). [medium, verified Pinterest supports it]
6. **Bigger prefetch window** in the grid: Compose 1.13 `LazyLayoutCacheWindow(aheadFraction = 1f, behindFraction = 0.5f)`
   passed to `LazyVerticalStaggeredGrid`. [medium, doc]
7. **App Baseline + Startup Profile** generated in CI on an emulator (`androidx.baselineprofile` 1.5.0), covering
   launch and scrolling 2–3 pages. Google: ~30 % faster code from first launch [doc]. Caveat: for an APK
   installed by hand, Android compiles the profile at the next idle maintenance run, not at install [doc].
8. **Coil 3.7**: no crossfade for cached pictures, ~100 ms or none otherwise; 25 % memory cache; 400 MB disk
   cache; optionally the new `coil-network-httpengine` (Android's built-in engine, HTTP/3) — A/B measured. [medium]
9. **Toolchain upgrade** to the versions in §2 (needed for 6 and 8). [small directly, enables the rest]
10. Thumbnails stay `474x` (matches the ~530 px column on 1080 px); `236x` as a far-ahead placeholder.

### C. Video that plays in place, nearly instantly
1. **Inline**: tap ▶ on the pin's picture and it plays right there — Media3 1.11.2 `ContentFrame` with the
   pin's picture as the "shutter", so the picture stays until the first video frame is drawn (no black flash).
   Full screen only if you ask (a button on the video). [big, verified in Media3 source]
2. **Preload before the tap**: when a pin page opens (and when a video tile is on screen in the grid), start
   loading its first ~3 s with `DefaultPreloadManager`, so ▶ starts from memory. [big, doc; Instagram/Facebook use it]
3. **One shared player** (Media3 `PlayerPool` / reuse), surface attached before `prepare()`. [big–medium, doc]
4. **Faster source**: plain MP4 (`V_720P`/`V_EXP4`) first when the pin has one (one request), HLS otherwise;
   OkHttp data source sharing the app's connections and the browser user agent; a disk cache so replays are
   instant; a lower first bitrate so the first segment is small. [medium, inference: measure tap→first frame]
5. **See failures**: `EventLogger` + a visible message with the exact reason (HTTP 403, decoder, timeout).
   Media3 ≥ 1.9 also raises `StuckPlayerException` instead of spinning forever. [diagnostic]
6. Optional: muted autoplay of the most visible video tile in the grid, one at a time (costs data/battery).

### D. Look (from your SF Pro request)
SF Pro may only ship on Apple platforms, so the closest legal match is **Inter** (Text + Display cuts, switching at
20 sp like SF Pro Text/Display, with Inter's size-based tracking), iOS's dark greys, big left-aligned titles on
the tab screens, an iPhone-style tab bar, a slim search field. Started in code, not yet built or checked.

## 5. How we'll know it's faster
In-app timings (shown in Diagnostics): app start → first pins drawn, pull-to-refresh → pins, tap ▶ → first video
frame. CI emulator records the same plus frame timing; the real numbers come from your S24 Ultra.
