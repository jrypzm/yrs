# yrs. pins for Android: research (2026-12-21)

Research only; nothing is built yet. The goal is a faithful Android port of `pins-ios/` (our own app, keeping
its own name "yrs. pins" and its own "yrs. p." icon, no Pinterest logos or look), tuned for the Galaxy S24 Ultra.
Facts marked *unverified* came from web research and need checking on the phone.

## 1. What the iOS app does (source: pins-ios/Sources, ~4,200 lines)

| iOS file | What it holds | Android equivalent |
|---|---|---|
| App.swift | root swap signed-in/out, demo modes, memory release | `MainActivity`, `enableEdgeToEdge()`, Compose root |
| Net.swift | Pin/Board/Person/Section models, Account (cookies, CSRF, self-healing 403 retry, whoami), Pinterest resource API (GET/POST), ad filter, HLS→MP4, image cache | `Api.kt` (OkHttp), `Account.kt` (WebView `CookieManager` + OkHttp `CookieJar`), `Models.kt`, `Hls.kt` (MediaExtractor + MediaMuxer), Coil 3 |
| Screens.swift | tabs (Home, Search, Boards, You), welcome, sign-in WebView, pin page + "More like this" (related, search fallback), save photo/video, boards grid + long-press menu (download all, sections, more ideas, merge, dedup, rename, secret, delete), board picker, full-screen zoom viewer | Compose screens, Navigation 3, `ModalBottomSheet` menus, `HorizontalPager` + zoom viewer, Media3 player |
| Grid.swift | 2-column masonry, prefetch, multi-select (unlimited, survives paging), bulk unsave/move/save to Photos/save to board, long-press menu | `LazyVerticalStaggeredGrid`, `aspectRatio` from API sizes, floating toolbar for bulk actions |
| Search.swift | scope switcher Pins · Boards · People · Videos, boards grid, people list, compact counts | segmented `ButtonGroup`/tabs |
| Sections.swift | list/create/delete sections | list screen |
| Archive.swift | whole-board download: parallel fetch, batched Photos writes, full-res candidates, skip videos | download job with notification, MediaStore `Pictures/yrs. pins/<board>` |
| Manage.swift | PhotoSaver, BoardMerge, BoardDedup | same logic in Kotlin coroutines |
| Toast.swift | non-blocking capsule message | Compose overlay toast |

The Pinterest side ports nearly line for line: `/resource/<Name>/get/` and `/create|update|delete/` with
`X-CSRFToken`, `X-Pinterest-PWS-Handler`, `X-Pinterest-Source-Url`, bookmarks paging, `gated: false` search,
cookie absorption from every signed-in reply, one `touch()` + retry on the first 403, step down to signed-out on a
second 403. Endpoints used: UserHomefeedResource, BaseSearchResource (pins/videos/boards/users),
UserActivityPinsResource, RelatedModulesResource, BoardsResource, BoardFeedResource, BoardSectionsResource,
BoardSectionPinsResource, BoardContentRecommendationResource, UserPinsResource, RepinResource, PinResource,
BoardResource, BoardSectionResource, BoardSectionEditResource.

User agent: iOS sends Safari's. Android should send the WebView's own (`WebSettings.getDefaultUserAgent`) on every
request, so the login and the API calls look like the same browser.

## 2. Galaxy S24 Ultra

- Snapdragon 8 Gen 3 for Galaxy, 12 GB RAM; 6.8" 1440×3120 LTPO AMOLED, 1–120 Hz; ships at FHD+ (1080×2340).
- Runs One UI 8.5 (Android 16) and, since Oct 2026, One UI 9 (Android 17) *(rollout dates unverified)*.
- dp width, corner radius and cutout size: *unverified*; read at runtime (insets, `Display.getRoundedCorner`).
- S Pen = stylus pointer with hover: `Modifier.hoverable` gives a hover highlight on pins for free.

## 3. Decisions for the build

- **Separate project** `pins-android/` with its own workflow `.github/workflows/pins-android.yml` and its own
  release tag `pins-android`, so the existing `android/` app and its pipeline are untouched.
- **Toolchain** (versions from the research, re-check with Context7 at build time): Gradle 9.9.x, AGP 9.5.x with
  built-in Kotlin, JDK 17, compileSdk 37, targetSdk 36, minSdk 31, arm64-v8a only, R8 + resource shrinking.
  Fallback if AGP 9 misbehaves in CI: the repo's proven Gradle 8.11.1 / AGP 8.7.3 / Kotlin 2.1.0 / SDK 35 stack.
- **Libraries**: Compose BOM 2026.12.00, Material 3 1.5.0, Navigation 3, Coil 3.7.0, OkHttp 5.5.1,
  kotlinx.serialization or `org.json` (built in, mirrors the iOS dictionary style), Media3 ExoPlayer + HLS for video,
  WorkManager 2.12.0. Risk: coil-network-okhttp is built against OkHttp 4.12; test, else let Coil use its own client.
- **Look**: true-black AMOLED theme like iOS (`#000`), white text, the one red accent for primary actions, system
  font (respects the One UI font), bottom bar in portrait, navigation rail in landscape/DeX, haptics on long-press
  and selection, rounded 16 dp pin tiles, edge-to-edge with pins scrolling under the bars.
- **Smoothness**: stable keys + `contentType`, `aspectRatio` set before the image loads (no reflow), thumbnail
  URLs in the grid, full size only in the viewer, bigger prefetch window, `preferredFrameRate(High)` while scrolling
  and during transitions, baseline profile if CI can run an emulator.
- **Saving**: MediaStore with `RELATIVE_PATH` + `IS_PENDING`, no storage permission. Photos to
  `Pictures/yrs. pins/<board>`, videos to `Movies/yrs. pins`.
- **Whole-board download**: user-initiated job (Android 14+) or a foreground `CoroutineWorker` (dataSync) with a
  progress notification and a Stop action, resumable per image. Ask for notification permission first; offer the
  battery "Unrestricted" setting, since One UI's Sleeping apps can kill background work.
- **Videos**: direct MP4 (V_720P) first; HLS fMP4 segments joined, audio muxed with `MediaMuxer` (no ffmpeg).
- **Back**: predictive back (enforced at targetSdk 36) via Navigation 3 / `BackHandler`.
- **Signing**: own sideload keystore for this app, stored so every build can update the last install.
- **Screenshots in CI**: Paparazzi 2.0.0-alpha06 supports AGP 9.4; else an emulator job at S24 Ultra size.

## 4. Open risks

1. Pinterest's private endpoints can change, and a custom client may be against their terms (same as the iOS app).
2. Paparazzi on AGP 9 is alpha; screenshot job may need the emulator route.
3. 120 Hz during flings in Compose on One UI 9 is unconfirmed: check with Developer options → Show refresh rate.
4. Samsung battery management can still stop long downloads: resumable progress + settings walkthrough.
5. Google sign-in won't run inside a WebView: email/password sign-in (as on iOS) works.
