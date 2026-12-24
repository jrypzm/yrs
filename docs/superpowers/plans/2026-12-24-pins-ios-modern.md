# yrs. pins iPhone, modern engine — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild yrs. pins for iPhone on a modern Swift 6.3 engine (async/await, actors), same look, 60 fps on an iPhone 6s.

**Architecture:** An actor-based Pinterest client and picture pipeline under UIKit screens that keep today's look. Pure
logic (JSON → models, ad filter, masonry maths, `.directory`-style helpers) lives in files with no UIKit import so it can be
unit-tested on Linux with the Swift 6.3 toolchain. UIKit code compiles only on CI (macOS 26, Xcode 26.6).

**Tech Stack:** Swift 6.3, UIKit, AVFoundation, Photos, WebKit (sign-in only), ImageIO. No libraries. `swiftc -Osize -wmo`.

**Spec:** `pins-ios/PLAN.md` (approach A, all of §4).

## Global Constraints

- Deployment target `arm64-apple-ios15.0`; CI pins `DEVELOPER_DIR=/Applications/Xcode_26.6.app`.
- Swift 6 language mode; do **not** enable `NonisolatedNonsendingByDefault`. No Observation, no `InlineArray`/`Span`.
- No third-party code. App bundle id `com.yrs.pins`, name "yrs. pins", display "pins", same icons.
- Look unchanged: black background, `Style` colours (text 0.92 white, dim 0.52, faint 0.14, card 0.10, accent
  rgb(0.90,0.12,0.22)), grid gap 10 pt, tile corner 16 pt, two columns, dark UI, tab bar Home / Search / You.
- Only header Pinterest requires on GETs: `X-Pinterest-PWS-Handler`; keep Safari UA. No start-up home-page download.

## Review Focus

- A signed-in request refused twice → a visible "sign-in expired" banner, never a silent sign-out (test: client state
  machine on Linux with a fake transport).
- Signed-out pin with an `e1_…` id → "More like this" falls back to word search, never an error screen (test on Linux).
- `shop_tab_upsell` stories and promoted pins never reach the grid (test on Linux with fixture JSON).
- Thousands of pins appended → masonry `visible(in:)` stays correct at page boundaries (test on Linux).
- Video pin with only HLS, only HEVC ladder, or only `V_720P` → the right URL is chosen (test on Linux).

---

### Task 1: Pure core (Linux-tested)
**Files:** Create `pins-ios/Sources/Core/Models.swift` (Pin, Board, Person, Section, `Feed.pins(from:)`, ad/shop filter,
video choice), `Core/Layout.swift` (`MasonryMath`: append heights → frames, `visible(in:)` binary search),
`Core/Wire.swift` (resource URL + form building, reply parsing → `(data, bookmark)`); tests in `pins-ios/Tests/`.
Run: `swiftc` build of Core + Tests on Linux → all pass.

### Task 2: Engine (CI-compiled)
**Files:** `Engine/Client.swift` (actor `Pinterest`: `get/post` async throws, auth cookies, absorb, one refresh+retry,
`SessionState` expired flag, Diag timings), `Engine/Account.swift` (@MainActor sign-in state), `Engine/API.swift` (every
endpoint today's app uses, async), `Engine/Images.swift` (actor pipeline: dedupe, raw bytes on disk, decode at pixel size
with baked 16 pt corners on one serial queue, NSCache), `Engine/Video.swift` (shared AVPlayer inline host),
`Engine/HLS.swift` (port), `Engine/Diag.swift` (request log + CADisplayLink hitch meter), `Engine/Warm.swift` (home
page 1 started at launch, saved to disk for the next cold start).

### Task 3: Screens on the engine
**Files:** `UI/*` — Grid (diffable data source, incremental masonry, scroll-speed-aware 236x→474x, prefetch, page ahead),
tabs, Welcome, Search (+scopes), Login (cookie polling), Pin (inline video), Boards, Sections, Viewer, Toast,
Diagnostics, management (archive, merge, dedup, photo saver) ported to async.

### Task 4: Build + CI + verify
Update `build.sh` (subfolders), workflow (pin Xcode 26.6, run Linux-free tests on macOS too), `screens.sh` demos
(home cached, search, pin, video, diag). Push; read build log; fix; screenshots; memory numbers; release.
