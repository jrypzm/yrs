# yrs. pins for iPhone: modern rewrite plan (researched 2026-12-24)

Research only; nothing here is built yet. Sources: a full read of our app (`Sources/*.swift`, 4,079 lines), the
Android speed research (`../pins-android/SPEED-PLAN.md`), and two fresh research passes: Apple/Swift/GitHub docs, and
about 40 polite logged-out probes of Pinterest's live servers. **[verified]** = read in official docs or source, or
seen live; **[inference]** = reasoning, to be measured on the iPhone 6s.

Goal: **the same look** (black, white text, the one red accent, two-column picture grid with 16 pt corners and 10 pt
gaps, minimal pin screen with ⋯ menu, tab bar), rebuilt on a modern engine, ultra fast and light, and
**smooth at 60 fps on an iPhone 6s** (A9, 2 GB RAM, 750×1334, iOS 15.8).

## 1. What our app does today

Native UIKit, no libraries, about 600 KB, built with plain `swiftc -Osize` on GitHub Actions, iOS 15+.
Signed in: home feed, your pins and boards, save / move / unsave, boards (create, rename, secret, delete, merge,
remove duplicates, sections, more ideas), select many and act on all, download a whole board to Photos, save
photos and videos (HLS too, with audio). Signed out: search (Pins, Boards, People, Videos). Ads are filtered out.

## 2. What is wrong in it today (read from the source)

| # | Problem | Where | Effect on a 6s |
|---|---|---|---|
| 1 | A 403 twice signs you out silently; sign-in is only noticed when a page finishes loading, so you hunt for "Done" | `Pinterest.get`, `LoginVC` | "sign-in doesn't stick" |
| 2 | Every start downloads Pinterest's whole home page (version string), and again for your username | `Account.refreshVersionIfNeeded`, `whoami` | the first feed waits for bandwidth |
| 3 | Pin objects are built on the main thread when a page arrives | `pins()` in callbacks | a stutter at every new page |
| 4 | Each new page calls `reloadData()` and the layout recomputes every frame of every pin; `layoutAttributesForElements` walks all pins | `GridVC.load`, `Masonry` | hitches grow the longer you scroll |
| 5 | Pictures read back from disk are handed to the screen still compressed, so they decode on the main thread at display time | `Images.get` disk path | stutter scrolling over cached pictures |
| 6 | Rounded corners use `shouldRasterize` on a view whose picture keeps changing, so it re-renders off screen for every new tile | `PinCell` | GPU hitches on a fast flick |
| 7 | Every downloaded picture is re-compressed to JPEG before it's saved to the cache | `Images.get` | wasted CPU on every tile |
| 8 | The grid uses the 236-pixel picture while a 6s column is ~345 pixels wide | `PinCell.show` | blurry tiles |
| 9 | Video opens a separate full-screen player, a new `AVPlayer` per tap, with nothing preloaded | `PinVC.play` | slow to start |
| 10 | Cold start shows nothing until the network answers | — | blank screen on launch |

## 3. Facts found (December 2026)

**Apple / toolchain** [verified]
- `macos-latest` is now macOS 26 with **Xcode 26.6 / Swift 6.3**. Xcode 26–27 still deploy to **iOS 15** (the floor), so
  the 6s stays supported. Pin `Xcode_26.6` in CI so a future Xcode can't silently drop iOS 15.
- iOS 15 has async/await, actors, task groups and AsyncStream in the OS. Swift 6 strict concurrency and typed throws
  are compile-time only. **Not usable** on iOS 15: Observation (`@Observable`, iOS 17), `InlineArray`/`Span`
  producers (iOS 26). **Don't enable** the `NonisolatedNonsendingByDefault` feature: it crashes older runtimes.
- WWDC21 "blazing fast collection views": prefetch is automatic on iOS 15 and gives each cell up to twice the time;
  do the work in prefetch; decode with `prepareForDisplay` / `byPreparingThumbnail` on a **serial** queue; never
  update a captured cell from a callback, reconfigure by id; diffable apply without animation no longer reloads.
- Hitch budget at 60 Hz is 16.67 ms; under 5 ms of hitches per second of scrolling is "good".
- URLSession on iOS 15: async `data(from:)`; **HTTP/3 is automatic** (via Alt-Svc) on the device; HTTP/2 multiplexes.
  Brotli decoding by URLSession on iOS 15 is unconfirmed, so it has to be checked on the phone.
- iOS 15 decodes JPEG, PNG, HEIC and WebP; **not** AVIF (iOS 16) or JPEG XL (iOS 17). The A9 decodes H.264 and
  **HEVC in hardware**.
- **TrollStore supports iOS 15 on the 6s** (permanent install, no 7-day re-signing; installers: TrollInstallerX for
  15.5–15.8.6, TrollRestore for 15.8.7–15.8.8). Free Apple ID signing (7 days, 3 apps) still works too.

**Pinterest** [verified-live]
- The website's `/resource/…Resource/get/` endpoints still work. The only header Pinterest checks is
  `X-Pinterest-PWS-Handler`; `X-APP-VERSION` is not needed. Replies are **Brotli** (24 KB instead of 119 KB), HTTP/2,
  with HTTP/3 offered. No rate limiting seen.
- Pinterest's own site now also uses GraphQL (Relay) for pin pages, alongside the resource API. There's no sign the
  resource API is being retired, and gallery-dl (updated 2026-12-22) still uses only resources.
- **Changed — signed out:** `RelatedModulesResource` now says "Login required"; `RelatedPinFeedResource` still works,
  but only with numeric pin ids. Signed out, most pins now come back with `e1_…` ids that no endpoint will look up,
  so "More like this" has to fall back to a word search for those. Signed-in behaviour is still to be checked.
- Pictures: `236x` ≈ 9 KB, `474x` ≈ 21 KB, `564x`, `736x` ≈ 36 KB, `1200x`, `originals`; **JPEG only** (no WebP/AVIF);
  cached forever (`immutable`).
- Video: plain unsigned URLs that never expire. `V_720P` MP4, HLS (2 s fMP4 segments), and a new **HEVC ladder**
  (`240w` ≈ 50 KB, `360w`, `540w`, `720w`). The A9 plays HEVC in hardware, so a 240w/360w HEVC clip is a tiny
  instant preview.
- Ads: no promoted pins appeared signed out; **shopping modules (`shop_tab_upsell`) get through our filter** and
  show product pins in search.

## 4. Genius ideas

1. **Opens already full.** Save the first page of Home (pins plus their small pictures) on every refresh; the next
   launch draws it in the very first frame, then swaps in the fresh feed. The Home request starts before any screen
   exists.
2. **Scroll-speed-aware pictures.** While you flick, tiles load the 9 KB `236x` (instant); the moment the scroll
   slows, the tiles on screen upgrade to the sharp `474x`. Sharp when you look, instant when you fly.
3. **Zero work on the main thread at display time.** Pictures are decoded at exactly the tile's pixel size with the
   **rounded corners baked into the bitmap**, on one background queue, so the GPU only ever composites plain
   squares-with-transparent-corners. No `shouldRasterize`, no off-screen passes.
4. **Raw bytes on disk.** Pinterest's files never change, so we keep the original JPEG bytes (no re-compressing)
   and a tiny index, with a size cap.
5. **An infinite grid that never reloads.** Pages are appended by inserting items; the masonry keeps its frames and
   finds visible tiles by binary search, so page 50 is as fast as page 1.
6. **Always one page ahead.** Page N+1 is requested the moment page N arrives, and its first pictures are prefetched.
7. **Video that plays right where it is.** Tap ▶ and it plays inline on the pin's picture (picture stays until the
   first frame, no black flash). One shared player. First frames from the tiny HEVC 360w (hardware-decoded on the
   A9), switching to 720p. Pin pages preload the start of their video before you tap.
8. **Sign-in that just works** (as on Android): noticed within half a second, no "Done" hunting, never a silent
   sign-out, a clear "sign-in expired" banner instead; no home-page downloads.
9. **A Diagnostics screen with a built-in smoothness meter**: last requests with timings, sign-in state, video
   errors, and a live frame meter (hitch milliseconds per second while you scroll), so one screenshot from your 6s
   tells us exactly how smooth it is.
10. **Adapts to the phone's state.** Low Power Mode or a hot phone → smaller prefetch and no preloading; low memory →
    drop picture caches first.
11. **Smarter logged-out "More like this"**: related pins for numeric ids, word search for `e1_` ids, never a dead end.
12. **Block shopping modules too**, not just promoted pins.
13. **Permanent install** on the 6s with TrollStore (no 7-day expiry); Sideloadly/AltStore still work.

## 5. How it gets built (my recommendation)

**Approach A — new engine, same screens (recommended).** Rewrite everything under the screens in modern Swift 6.3:
async/await and actors for networking (one `PinterestClient` actor), a picture pipeline actor (download → decode with
baked corners → memory/disk cache, with request de-duplication and cancellation), a feed store, the incremental
masonry, the shared video player. Then rebuild each screen on it in UIKit with diffable data sources, keeping every
colour, size, gap, font and menu exactly as now. Still no libraries, still built with `swiftc -Osize`.

**Approach B — fix the hot spots in place.** Keep today's callback code and patch the ten problems one by one.
Faster to write, but it isn't the "fully modern code" you asked for, and the callback tangle stays.

**Not recommended — SwiftUI, or our own server.** SwiftUI on iOS 15 is noticeably slower than UIKit on an A9 for an
image grid. A server in the middle would add a hop to every request, would need your Pinterest sign-in to pass through
it, costs money, and could be blocked by Pinterest. Pinterest's own servers are already fast (Brotli, HTTP/2/3), so
the speed has to come from the app.

## 6. How we'll know

CI: build for iOS 15 with Xcode 26.6, run on a simulated iPhone SE (6s screen) and take screenshots of home, search, a
pin, a board and inline video, and measure memory (as today). On your 6s: the Diagnostics screen's start-to-first-pins
time, tap-to-first-video-frame, and the hitch meter while scrolling.
