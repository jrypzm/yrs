# Code audit: why "yrs. pins" (pins-ios) loads slowly on weak Wi-Fi and while scrolling

Scope: read-only audit of `/home/user/Nrw/pins-ios/Sources` at HEAD `82e7cb0148eb014f4559350fbf741c1287f468e8` (branch `ccr-0f838bf2-6wcpbx`, 2026-12-25). Every code claim cites `file:line` relative to `pins-ios/Sources/`. Code citations are written as `[Grid.swift:593](pins-ios/Sources/Grid.swift)`. "Live measurement" means a signed-out `curl` run from this container on 2026-12-25 against the public Pinterest endpoints the app calls (query "cats"). The container is not an iPhone on weak Wi-Fi, so the byte counts carry over to a phone but the timings do not. Apple API behaviour was checked with Context7 (`/websites/developer_apple_foundation`), which returns developer.apple.com pages.

Reference numbers used below (live measurement, 6 sample pins from a search reply):
- i.pinimg.com tile sizes: **236x ≈ 8.6–16 KB (avg ≈ 12.8 KB)**, **345x ≈ 14–30 KB (avg ≈ 21.7 KB)**, **474x ≈ 21–52 KB (avg ≈ 34.7 KB)**, **736x ≈ 36–141 KB (avg ≈ 79 KB)**. Every file was a **progressive JPEG** (SOF2 marker). `Cache-Control: max-age=31536000, immutable`. Served by Fastly/Akamai with `cdn-cache: HIT`. `alt-svc: h3=":443"` was advertised. Replies came over HTTP/2. `.webp`/`.avif` URL variants returned 403, and `Accept: image/avif,image/webp` still returned JPEG. The `/345x/` folder returned 200 and a CDN HIT for all 6 samples.
- BaseSearchResource page (25 requested, 23 returned) with the desktop-Safari UA: **245,813 bytes raw, 44,562 bytes with brotli**. Median item ≈ 7.4 KB of JSON. The largest field per pin is `board` (≈3.8 KB), ahead of `story_pin_data` (≈1.2 KB) and `images` (≈0.6 KB).
- `https://www.pinterest.com/` HTML (used for the cookie refresh and the username lookup): **1,149,565 bytes raw, ≈99,894 bytes with brotli** (signed out).
- `www.pinterest.com` also advertises `alt-svc: h3=":443"` and answers with `content-encoding: br`.

---

## 1. URLSession configuration and transport

### Takeaway
The app uses two plain ephemeral sessions (API and pictures) with no cache, a 20 s *idle* timeout, no resource timeout and no request priorities. The per-host connection caps (4 and 6/8) that are meant to protect visible tiles do nothing over HTTP/2. As a result, every visible tile, every prefetch and every carousel neighbour downloads at the same moment and splits the weak link evenly between them.

### Cited Findings
- API session: `URLSessionConfiguration.ephemeral`, `urlCache = nil`, `.reloadIgnoringLocalCacheData`, cookies off, `httpMaximumConnectionsPerHost = 4`, `timeoutIntervalForRequest = 20`, `waitsForConnectivity = false`. No `timeoutIntervalForResource`, no `allowsConstrainedNetworkAccess`/`allowsExpensiveNetworkAccess` handling and no `multipathServiceType`. — [Net.swift:27-37](pins-ios/Sources/Engine/Net.swift)
- Each API request also sets `req.timeoutInterval = 20`. — [Client.swift:68](pins-ios/Sources/Core/Client.swift)
- Picture session: a separate ephemeral session, `urlCache = nil`, `httpMaximumConnectionsPerHost = lowRAM ? 6 : 8`, `timeoutIntervalForRequest = 20`, headers `User-Agent: safariUA` and `Accept: image/jpeg,image/*;q=0.8`. No resource timeout. — [Pictures.swift:50-58](pins-ios/Sources/Engine/Pictures.swift)
- Other separate sessions exist for saving and archiving (`Manage.swift:11-18`, `Archive.swift:36-42`) and for HLS assembly (`HLS.swift:10-16`), each with 30 s timeouts. They are not on the browsing path.
- Pictures are fetched with `session.data(from: u)` ([Pictures.swift:126](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:157](pins-ios/Sources/Engine/Pictures.swift)). No `URLSessionTask.priority` is set anywhere (grep finds no `.priority` on any task). The Swift `Task` that owns each download is always created at `.userInitiated`, whether the caller is a visible cell or a prefetch. — [Pictures.swift:103](pins-ios/Sources/Engine/Pictures.swift)
- Apple's docs say `httpMaximumConnectionsPerHost` covers HTTP/1.1 connections only: "HTTP/2 and later run multiple requests over a single connection and thus ignore this property." The default is 6. — [Apple: httpMaximumConnectionsPerHost](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/httpmaximumconnectionsperhost)
- i.pinimg.com and www.pinterest.com both answered over HTTP/2 and advertise HTTP/3 through `alt-svc`. — live measurement (curl `http_version=2`, `alt-svc: h3=":443";ma=604800`)
- If no priority is set, a task runs at `defaultPriority` (0.5). Priority "provides only a hint" to the host, and "not all networking protocols respond to changes after a task has started." — [Apple: URLSessionTask.priority](https://developer.apple.com/documentation/foundation/urlsessiontask/priority)
- `timeoutIntervalForRequest` is the time to wait *for additional data*, and its timer "is reset whenever new data arrives." `timeoutIntervalForResource` (default **7 days**) caps the whole transfer. — [Apple: timeoutIntervalForRequest](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/timeoutintervalforrequest), [Apple: timeoutIntervalForResource](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/timeoutintervalforresource)
- `URLRequest.assumesHTTP3Capable` "Enables QUIC racing without HTTP/3 service discovery. Defaults to false." The app never sets it. — [Apple: URLRequest.assumesHTTP3Capable](https://developer.apple.com/documentation/foundation/urlrequest)
- `allowsConstrainedNetworkAccess` relates to Low Data Mode. Apple says: "Limit your app's use of constrained network access to user-initiated tasks, and put off discretionary tasks." The app has no Low Data Mode or expensive-network logic. Its "Saver mode" (`Adapt.lean`) only looks at Low Power Mode and thermal state. — [Apple: allowsConstrainedNetworkAccess](https://developer.apple.com/documentation/foundation/nsurlrequest/allowsconstrainednetworkaccess); [Diag.swift:95-103](pins-ios/Sources/Engine/Diag.swift)
- Before each signed-in API request the client calls `await cookies.header()` ([Client.swift:122](pins-ios/Sources/Core/Client.swift)). That hops to the **main actor** and reads `WKWebsiteDataStore.default().httpCookieStore.allCookies()` ([Net.swift:48-52](pins-ios/Sources/Engine/Net.swift), [Net.swift:61](pins-ios/Sources/Engine/Net.swift)). After each signed-in reply, `absorb` hops to main again when there is a Set-Cookie header ([Client.swift:138](pins-ios/Sources/Core/Client.swift), [Net.swift:63-67](pins-ios/Sources/Engine/Net.swift)).
- `Pictures.warm()` sends one `HEAD https://i.pinimg.com/` at launch to open the picture connection early. — [Pictures.swift:252-256](pins-ios/Sources/Engine/Pictures.swift), called from [Warm.swift:16](pins-ios/Sources/Engine/Warm.swift)

### Inferences
- **The 6/8-connection cap does not limit concurrency.** i.pinimg.com is HTTP/2, so the comment "6 connections on a 2 GB phone" has no effect. Every tile load in flight (visible cells, up to 12/24 prefetches, carousel neighbours, the upgrade from 236x to 474x) runs as a parallel stream over one connection. All of them have the same priority (0.5) and the same Swift priority (`.userInitiated`, [Pictures.swift:103](pins-ios/Sources/Engine/Pictures.swift)). On a weak link they share the bandwidth roughly evenly (assuming the CDN schedules equal-weight streams fairly), so a visible tile finishes no sooner than a prefetch for a tile three screens down. Worked example: 8 visible tiles plus 24 prefetches at 474x is 32 × 34.7 KB ≈ 1.1 MB. On a link that really moves about 1 Mbit/s (~125 KB/s), the visible tiles finish together at about **9 s**. That matches the reported "10 seconds". Visible tiles alone at 474x would take ≈2.2 s, at 345x ≈1.4 s and at 236x ≈0.8 s.
- **No resource timeout.** A slow transfer that keeps trickling bytes never hits the 20 s idle timeout and may run for minutes. For the API this is serious, because the grid allows only one page request at a time (section 2).
- **The idle timeout is too long for weak Wi-Fi and too short for a real stall.** 20 s of total silence before giving up makes the screen look frozen. The usual remedy is a short connect/idle timeout with a fast retry, plus a resource cap.
- **The main-actor cookie read on every API call** puts a main-thread hop and a WebKit IPC call ahead of each page request. If the main thread is busy laying out cells during a fling, the page request goes out late. At cold start, the first `allCookies()` call may also have to wait for WebKit's networking process to come up. Both costs are plausible but were not measured on a device.
- Better alternatives:
  1. Explicit task priorities: visible tiles `URLSessionTask.highPriority`, prefetch `lowPriority`, raised to high when the cell actually appears.
  2. A real concurrency limit for pictures in the app itself (a small scheduler that runs visible tiles first, LIFO by scroll direction, at most about 4–6 downloads at once on weak links), because HTTP/2 makes `httpMaximumConnectionsPerHost` meaningless.
  3. `timeoutIntervalForResource` of about 15–30 s for pictures and API calls, and a shorter request timeout (about 8–10 s) with one automatic retry.
  4. Reading cookies once and keeping them in memory (refreshed on Set-Cookie) instead of calling WebKit on every request.
  5. `assumesHTTP3Capable = true` for i.pinimg.com and www.pinterest.com, which both advertise h3. QUIC handles lossy Wi-Fi better (no TCP head-of-line blocking across streams). This is an inference, not measured here.
  6. A `NWPathMonitor` check (`isConstrained`/`isExpensive`) plus measured throughput to switch to smaller pictures and shallower prefetch.

### Gaps
- Whether iOS's URLSession turns `URLSessionTask.priority` into HTTP/2 or HTTP/3 stream priorities, and whether Fastly/Akamai honour them, is not documented in the pages retrieved. Apple calls priority "only a hint".
- Whether the iOS 15 async `data(from:)` passes the Swift `Task` priority on to the URLSessionTask priority was not confirmed in Apple's docs.
- The latency of `WKWebsiteDataStore.httpCookieStore.allCookies()` on an iPhone 6s was not measured.

---

## 2. Retry logic, timeouts and serial chains

### Takeaway
There is **no retry for network errors at all**. A single failed or timed-out page request **switches infinite scroll off for good** (until pull-to-refresh), and a failed tile stays a flat colour until it is scrolled away and back. Only one page request may be in flight, and it has no resource timeout, so one slow request blocks all further paging.

### Cited Findings
- Client: a `URLError` is logged and turned into `APIError.offline("Couldn't reach Pinterest…")` straight away. There is no retry or backoff. — [Client.swift:126-135](pins-ios/Sources/Core/Client.swift)
- The only retry is for 401/403 on signed-in calls. It runs `refreshSession()` and retries once. If that is refused again, it marks the session expired and, when `canGuest`, sends a **third** request signed out. These steps run one after another. — [Client.swift:140-153](pins-ios/Sources/Core/Client.swift)
- `refreshSession` is `Account.touch()`, which downloads the full `https://www.pinterest.com/` HTML page to rotate cookies. — [Net.swift:120-127](pins-ios/Sources/Engine/Net.swift), wired in at [Net.swift:73](pins-ios/Sources/Engine/Net.swift). That page is ≈1.15 MB raw / ≈100 KB brotli (live measurement, signed out).
- Grid paging: `load(first:)` refuses to start while `loading != nil`, so only one page request is ever in flight. — [Grid.swift:559](pins-ios/Sources/Grid.swift)
- **On any failure, `self.more = false`.** After that, `keepAhead()` never loads again ([Grid.swift:685](pins-ios/Sources/Grid.swift)). The user is told only when the grid is empty or it was the first page; a failed page 2+ is silent. — [Grid.swift:591-595](pins-ios/Sources/Grid.swift)
- There is no automatic retry when connectivity returns (`waitsForConnectivity = false`, [Net.swift:35](pins-ios/Sources/Engine/Net.swift); no `NWPathMonitor` anywhere in the sources).
- Picture failure: `produce` returns `nil` on any network error or non-2xx status ([Pictures.swift:155-158](pins-ios/Sources/Engine/Pictures.swift)). The cell's task just returns ([Grid.swift:267](pins-ios/Sources/Grid.swift)), so the tile keeps its placeholder colour with no retry and no indicator.
- "More like this" on a pin page asks `API.related` first. Only if that fails or comes back empty does it send `API.search`, so the two run serially. — [PinPage.swift:214-215](pins-ios/Sources/PinPage.swift)
- `API.boards`/`API.myPins` first await `me()` → `Account.whoami()`. On first use that downloads the full pinterest.com HTML page to find the username, serially, before the real request. — [API.swift:16-21](pins-ios/Sources/Engine/API.swift), [API.swift:77-82](pins-ios/Sources/Engine/API.swift), [Net.swift:131-146](pins-ios/Sources/Engine/Net.swift)

### Inferences
- **This is the most likely cause of "it won't load properly".** On weak Wi-Fi, page *n* hits `.timedOut` or `.networkConnectionLost` once and the feed silently stops growing. The user reaches the bottom and waits forever. Pull-to-refresh is the only way out, and it throws away the scroll position because `reload()` replaces everything ([Grid.swift:545-556](pins-ios/Sources/Grid.swift)).
- A slow page holds `loading` for as long as the transfer trickles (no resource timeout), so nothing else can load. Better: a 10–15 s resource timeout, then 2–3 automatic retries with jittered exponential backoff (for example 0.5 s, 1.5 s, 4 s), then an inline "Tap to retry" footer. Also retry when `NWPathMonitor` reports the path as satisfied again.
- Per-tile retry: when a tile fails, retry once after a short delay. Also retry tiles that are visible but empty whenever scrolling stops (`upgradeVisible` already walks the visible cells at [Grid.swift:807-813](pins-ios/Sources/Grid.swift) but skips tiles that already have a picture or are marked sharp).
- The 401/403 path can cost three round trips plus a ~100 KB compressed HTML page before one feed page shows. A cheaper refresh endpoint, or reusing rotated cookies from earlier replies, would cut that on weak links.

### Gaps
- How often Pinterest actually returns 403 for rotated CSRF tokens in practice (that is, how often the slow path runs) is not knowable from code. The Diagnostics screen logs status codes (`RequestLog`, [Client.swift:84-90](pins-ios/Sources/Core/Client.swift)), but no device logs were available.

---

## 3. Image pipeline: sizes, decode, caches, placeholders

### Takeaway
Decode is already sensible: ImageIO downsampling off the main thread to exact pixels, with corners baked in. The slowness comes from the bytes and the scheduling:
- 474x JPEGs (~35 KB) for every tile, even on weak links. A 345x file (~22 KB) matches a 2-column 6s tile almost exactly.
- A second download (236x then 474x) after every fling. The upgrade **cancels the small picture already on its way**.
- No progressive display, although Pinterest serves progressive JPEGs.
- One FIFO decode queue shared by prefetch and visible tiles.
- A memory key that ties each decoded bitmap to one exact tile size, so the pin page never reuses the grid tile.

### Cited Findings
- Variant choice: `gridPicture(sharp:)` returns **474x (`medium`) when sharp and 236x (`small`) when not** ([Models.swift:130](pins-ios/Sources/Core/Models.swift)). The pin page uses **736x (`large`)** ([Models.swift:132](pins-ios/Sources/Core/Models.swift)). The parser maps `236x/170x` → small, `474x/564x` → medium, `736x/600x` → large, `orig` → original ([Models.swift:197](pins-ios/Sources/Core/Models.swift)). Multi-photo thumbnails use 474x ([Models.swift:206](pins-ios/Sources/Core/Models.swift), [Models.swift:214](pins-ios/Sources/Core/Models.swift), [Models.swift:219](pins-ios/Sources/Core/Models.swift)).
- When a tile asks for small and when it asks for sharp: a cell requests sharp when `!flinging && !Adapt.lean` ([Grid.swift:879](pins-ios/Sources/Grid.swift)). The fling flag turns on above 2600 pt/s and off below 900 pt/s ([Grid.swift:798](pins-ios/Sources/Grid.swift)). When scrolling settles, `upgradeVisible()` calls `upgrade` on every visible non-sharp cell ([Grid.swift:804-813](pins-ios/Sources/Grid.swift)). `upgrade` → `load(sharp: true)` → `task?.cancel()` ([Grid.swift:255-258](pins-ios/Sources/Grid.swift), [Grid.swift:265](pins-ios/Sources/Grid.swift)), and that cancels the in-flight 236x download. With no other waiter, the flight is cancelled and its bytes thrown away ([Pictures.swift:139-145](pins-ios/Sources/Engine/Pictures.swift)).
- `show()` looks in memory only for the **sharp** size. If it is missing, it sets `picture.image = nil` and starts a load ([Grid.swift:214-220](pins-ios/Sources/Grid.swift)). A 236x tile already decoded in memory (for example, prefetched during a fling) is not shown while the 474x loads.
- Pixel needs: the tile request is the tile size in points × screen scale ([Pictures.swift:23-26](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:176-179](pins-ios/Sources/Grid.swift)). With 2 columns and a 10 pt gap ([Grid.swift:20-21](pins-ios/Sources/Grid.swift)), a 375 pt-wide 6s tile is about 172 pt × 2 = **~345 px wide**. 474x therefore downloads about 1.9× the pixels needed, and 236x is under-resolved. Live measurement: the `/345x/` folder exists for all 6 sampled pins (CDN HIT) and averages ≈21.7 KB against ≈34.7 KB for 474x (−37%).
- Decode: `CGImageSourceCreateWithData` with `ShouldCache: false`, then `CGImageSourceCreateThumbnailAtIndex` with `ThumbnailMaxPixelSize`, `WithTransform` and `ShouldCacheImmediately` ([Pictures.swift:179-197](pins-ios/Sources/Engine/Pictures.swift)). Tiles are then **redrawn into a second `CGContext`** with a `UIBezierPath` rounded clip and `.high` interpolation ([Pictures.swift:200-219](pins-ios/Sources/Engine/Pictures.swift)). Each tile is decoded once and then rasterized a second time.
- Decode queue: **one serial `DispatchQueue` at `.userInitiated`** ([Pictures.swift:60](pins-ios/Sources/Engine/Pictures.swift)). Every request (visible, prefetch, carousel neighbour, pin page, Looks/Vision via `Looks.image`, [Looks.swift:13-15](pins-ios/Sources/Engine/Looks.swift)) is queued FIFO through `decoder.async` ([Pictures.swift:163-167](pins-ios/Sources/Engine/Pictures.swift)).
- Memory cache: an `NSCache` of decoded bitmaps with `totalCostLimit` **44 MB on 2 GB phones and 160 MB otherwise** ([Pictures.swift:43-48](pins-ios/Sources/Engine/Pictures.swift)); the comment says "about 70 tiles" on a 6s. The cost is `bytesPerRow × height` ([Pictures.swift:170-171](pins-ios/Sources/Engine/Pictures.swift)). The key includes fill/fit, width, height and corner ([Pictures.swift:34](pins-ios/Sources/Engine/Pictures.swift)).
- The memory cache is cleared completely every time the app goes to the background ([App.swift:195](pins-ios/Sources/App.swift)) and on every memory warning, both app-wide and per screen ([App.swift:199](pins-ios/Sources/App.swift), [Grid.swift:1273-1277](pins-ios/Sources/Grid.swift), [Search.swift:180-183](pins-ios/Sources/Search.swift), [Screens.swift:880-883](pins-ios/Sources/Screens.swift)).
- Disk cache: original bytes are kept under Caches/yrs-pictures with FNV-1a names ([Pictures.swift:84-89](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:224-228](pins-ios/Sources/Engine/Pictures.swift)), written on a serial utility queue ([Pictures.swift:61](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:160](pins-ios/Sources/Engine/Pictures.swift)). The cap is 250 MB, trimmed to 80% at launch by enumerating every file ([Pictures.swift:231-249](pins-ios/Sources/Engine/Pictures.swift), [App.swift:38](pins-ios/Sources/App.swift)). Disk reads happen inside `produce` on a Swift `Task`, **not on the main thread** ([Pictures.swift:153-154](pins-ios/Sources/Engine/Pictures.swift)). The offline store is checked as a second file read ([Store.swift:370](pins-ios/Sources/Engine/Store.swift)).
- Placeholder: the cell's `contentView.layer.backgroundColor` is the pin's `dominant_color`, darkened ([Grid.swift:190](pins-ios/Sources/Grid.swift), [Style.swift:17-21](pins-ios/Sources/Style.swift)). The picture fades in over 0.18 s ([Grid.swift:268-272](pins-ios/Sources/Grid.swift)). There is no blurhash or low-quality preview.
- No progressive or incremental decoding: `session.data(from:)` waits for the whole body before decoding ([Pictures.swift:157-163](pins-ios/Sources/Engine/Pictures.swift)). Live measurement: all sampled 474x files are progressive JPEGs.
- Pin page: `loadPicture` tries a quick path, `PictureRequest.fit(gridURL, maxPoints: …)`, to show "the grid's tile … in memory already" ([PinPage.swift:596-600](pins-ios/Sources/PinPage.swift)). But the grid stores tiles under `PictureRequest.tile(...)`, whose key looks like `f{w}x{h}r{corner}|url` ([Pictures.swift:23-26](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:34](pins-ios/Sources/Engine/Pictures.swift)). The `fit` key looks like `w{px}x{px}r0|url`, so **the quick path never hits**. Only the tapped pin gets an instant picture, through the Hero hand-off ([PinPage.swift:399](pins-ios/Sources/PinPage.swift), [Grid.swift:934-935](pins-ios/Sources/Grid.swift)). Neighbour pins reached by swiping show a flat colour until the 736x file (~79 KB average) arrives.
- After the pin page picture arrives, the palette is extracted on a detached utility task (`Palette.extract(Looks.pixels(... side: 40))`), off the main thread. — [PinPage.swift:609-619](pins-ios/Sources/PinPage.swift)
- Carousel tiles in the grid load the photo on screen **and its neighbour(s)** (page ± 1) at tile size and 474x straight away, ignoring the fling and saver states ([Carousel.swift:193-212](pins-ios/Sources/Carousel.swift), [Grid.swift:198-208](pins-ios/Sources/Grid.swift)). A size change clears all three slots ([Carousel.swift:143-145](pins-ios/Sources/Carousel.swift)).

### Inferences
- **On weak Wi-Fi, the fling-then-settle cycle makes tiles appear *later* than doing nothing.** Fast scroll requests 236x. Settling cancels those half-downloaded 236x files and starts 474x files that are 2.5–3× bigger, all competing (section 1). The fix: never cancel a small picture that is already loading, show it as soon as it lands, and start the sharp one only once every visible tile has *some* picture. Better still, skip the two-step scheme on slow links and fetch 345x once.
- **Choose the size from need and network.** Use 345x for 2 columns at @2x; 236x when constrained or slow, and for 3–4 columns at @2x (≈115 pt × 2 = 230 px); 474x only at @3x or on a fast link. Even on a fast link, a 345x-first policy saves ~37% of tile bytes on 2× phones. Stop requesting 736x for pin-page neighbours until they are actually swiped to.
- **Progressive rendering is a cheap win.** Read the body as it streams (data-task delegate or `bytes(from:)`) and feed it to `CGImageSourceCreateIncremental`/`CGImageSourceUpdateData`. A recognizable preview then appears after a fraction of the bytes. This needs a decode on each update, so throttle it (for example at 25%, 60% and 100%).
- **Memory key reuse:** look up "any decoded copy of this URL (or a smaller variant)" before showing a flat colour. Keep a URL → best-available-image index so the pin page and changes to the column count can show the tile at once and replace it later. Fix the pin page quick path to look up the grid's `tile` key.
- **Decode queue priority:** split into a visible lane and a prefetch lane (two serial queues, or an `OperationQueue` with `queuePriority`), or drop prefetch decodes that are no longer near the screen. A visible tile should never wait behind 24 prefetch decodes. The second rasterization pass also roughly doubles CPU per tile. It could be avoided by drawing the corners as a cheap overlay or mask, or by drawing straight from the decoded thumbnail into the final context in one pass (the thumbnail step already downsamples).
- **Background purge:** `forget()` on every trip to the background means returning to the app re-decodes every tile from disk through the single serial queue. A visible jank or flash after app switching is likely on a 6s. Consider purging only on memory warnings, or keeping the visible screen's tiles.

### Gaps
- Exact decode and redraw time per tile on an A9 was not measured. Diagnostics records hitches ([Diag.swift:50-90](pins-ios/Sources/Engine/Diag.swift)) but not decode times.
- Whether `/345x/` exists for *every* pin (including very old ones) is not proven; 6/6 samples worked. A fallback to 474x on 403/404 would be needed.
- `/170x/` returned a 302 redirect (live measurement), so it should not be relied on.

---

## 4. Prefetch

### Takeaway
Prefetch is on, but it is effectively unthrottled and unprioritized. On weak links it steals bandwidth from the tiles the user is looking at. It also often fetches the wrong size, so the work is wasted.

### Cited Findings
- `prefetchDataSource = self`, `isPrefetchingEnabled = true`. — [Grid.swift:487-488](pins-ios/Sources/Grid.swift)
- `prefetchItemsAt` takes `indexPaths.prefix(Adapt.prefetchDepth)` from **each batch UIKit hands over** ([Grid.swift:1311-1313](pins-ios/Sources/Grid.swift)). The depth is `lean ? 6 : (lowRAM ? 12 : 24)` ([Diag.swift:106](pins-ios/Sources/Engine/Diag.swift)). There is no global count of prefetches in flight; the `prefetching` dictionary only dedupes by pin id ([Grid.swift:394](pins-ios/Sources/Grid.swift), [Grid.swift:1315](pins-ios/Sources/Grid.swift)).
- Prefetch size: `PinCell.request(p, size:, sharp: !flinging && !Adapt.lean)` **at prefetch time** ([Grid.swift:1317](pins-ios/Sources/Grid.swift)). The cell later asks again using the fling state at *display* time ([Grid.swift:879](pins-ios/Sources/Grid.swift)). The memory key and the in-flight dedupe key both include the URL and size ([Pictures.swift:34](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:100-106](pins-ios/Sources/Engine/Pictures.swift)), so a mismatch means a second download.
- Multi-photo pins prefetch only the first thumbnail ([Grid.swift:1316](pins-ios/Sources/Grid.swift)). The grid cell then also loads the neighbour slide ([Carousel.swift:196](pins-ios/Sources/Carousel.swift)).
- Cancellation: `cancelPrefetchingForItemsAt` cancels the wrapper task ([Grid.swift:1327-1333](pins-ios/Sources/Grid.swift)). That reaches `withTaskCancellationHandler` → `release`, which cancels the flight only when no other waiter remains ([Pictures.swift:108-112](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:139-145](pins-ios/Sources/Engine/Pictures.swift)).
- Priority: the wrapper task is a plain `Task {}` from the main actor ([Grid.swift:1319](pins-ios/Sources/Grid.swift)). `Pictures.prefetch` uses `.utility` ([Pictures.swift:136](pins-ios/Sources/Engine/Pictures.swift)), but the shared flight it starts is always `.userInitiated` ([Pictures.swift:103](pins-ios/Sources/Engine/Pictures.swift)). The network task has the default priority in every case (section 1).
- Saver mode (`lean`) = Low Power Mode or thermal `.serious`/`.critical`, or the user's setting ([Diag.swift:95-103](pins-ios/Sources/Engine/Diag.swift)). Network quality plays no part.

### Inferences
- During a fling, prefetches go out as 236x. When the fling ends (`flinging = false`), those cells appear and request 474x. The prefetched 236x is neither used nor shown (section 3), so the prefetch bandwidth was wasted *and* it delayed the 474x for visible tiles.
- `prefix(depth)` per batch does not bound the depth. UIKit calls `prefetchItemsAt` many times while scrolling, so the number in flight can grow well past 12/24 until cancellations arrive.
- Better: one picture scheduler that knows the visible index range and the scroll direction:
  - cap prefetches in flight (for example 2–4 on weak links, 8 on good ones);
  - give prefetches `lowPriority` and promote them when the cell appears;
  - prefetch the *same* size the cell will request (decide size by network class, not fling state);
  - prefetch bytes only (no decode) for items more than a screen away, decoding just in time.

### Gaps
- How many index paths UIKit actually passes per `prefetchItemsAt` call on iOS 15–26 is not documented in the pages retrieved, so the true number in flight was not measured.

---

## 5. Paging and JSON payload

### Takeaway
Paging asks for 25 pins only when fewer than ~3 screens remain, with exactly one request in flight and no buffered next page. JSON is parsed off the main thread, but in full (≈245 KB per page) on one actor, and search uses no slimmer `field_set_key`. Until today's commit, Pinterest answered the iPhone UA with **5 pins per page**, which made paging five times chattier.

### Cited Findings
- Trigger: `keepAhead()` loads the next page when `remaining < bounds.height * 3`. It runs on every `scrollViewDidScroll` and after each page lands. — [Grid.swift:682-686](pins-ios/Sources/Grid.swift), [Grid.swift:790-791](pins-ios/Sources/Grid.swift), [Grid.swift:590](pins-ios/Sources/Grid.swift)
- One request in flight (`guard more, loading == nil`), and the bookmark comes from the previous reply. — [Grid.swift:559-562](pins-ios/Sources/Grid.swift), [Grid.swift:585](pins-ios/Sources/Grid.swift)
- Page sizes / field sets: home `field_set_key: "hf_grid"` (no page_size) [API.swift:26-30](pins-ios/Sources/Engine/API.swift); search `page_size: 25`, **no field_set_key**, `redux_normalize_feed: true` [API.swift:46-52](pins-ios/Sources/Engine/API.swift); user pins `grid_item` [API.swift:57](pins-ios/Sources/Engine/API.swift); related `page_size: 25` [API.swift:68](pins-ios/Sources/Engine/API.swift), [API.swift:72](pins-ios/Sources/Engine/API.swift); board feed `react_grid_pin`, 25 [API.swift:87](pins-ios/Sources/Engine/API.swift); boards 50 [API.swift:81](pins-ios/Sources/Engine/API.swift); single pin `detailed` [API.swift:120](pins-ios/Sources/Engine/API.swift).
- User agent: the API now uses desktop Safari, because "With an iPhone user agent Pinterest answers with its mobile-web reply: five pins a page instead of 25" (commit a799e0e, 2026-12-25). — [Net.swift:15-19](pins-ios/Sources/Engine/Net.swift)
- Parse: `JSONSerialization.jsonObject` of the whole body, then `Feed.pins`, runs inside the `PinterestClient` actor (off main, but one actor for every request). — [Client.swift:109-112](pins-ios/Sources/Core/Client.swift), [Client.swift:154](pins-ios/Sources/Core/Client.swift), [Models.swift:334-352](pins-ios/Sources/Core/Models.swift). The parsed `Pin` keeps only about 20 fields ([Models.swift:75-98](pins-ios/Sources/Core/Models.swift)).
- Live measurement (signed-out search, desktop UA): 23 results; 245,813 B raw / 44,562 B brotli. The `board` sub-object is the heaviest per-pin field (≈3.8 KB); the app only reads `board.name` and `board.id` ([Models.swift:237-240](pins-ios/Sources/Core/Models.swift)).
- Per-cell extra API calls: `cellForItemAt` → `fillSlides(p)` sends `API.pin(id)` with `field_set_key: "detailed"` for every multi-photo pin whose reply left pages out. These go out during scroll, in parallel with paging, with no limit beyond deduping by id. — [Grid.swift:888](pins-ios/Sources/Grid.swift), [Grid.swift:893-909](pins-ios/Sources/Grid.swift), [API.swift:118-122](pins-ios/Sources/Engine/API.swift)
- Insertion: new pages go in with `performBatchUpdates { insertItems }` without animation ([Grid.swift:631-645](pins-ios/Sources/Grid.swift)). A first page or refresh uses `reloadData()` ([Grid.swift:620-628](pins-ios/Sources/Grid.swift)). Masonry only lays out the new items ([Grid.swift:29-47](pins-ios/Sources/Grid.swift)).

### Inferences
- Image bytes dwarf JSON bytes. One page of 25 tiles at 474x is ≈870 KB against ≈45 KB of JSON (brotli), so JSON slimming is secondary. The *timing* of paging matters more. At 667 pt per 6s screen, "3 screens" is ≈2,000 pt, which a fling covers in under a second. On a link where a page takes 2–5 s, the user hits the end.
- Better:
  1. Request the next page as soon as the previous one lands (always keep one page buffered in memory, or insert it straight away; the layout cost is tiny).
  2. Base the trigger on time (estimated scroll speed × page latency), not a fixed 3 screens.
  3. Retry pages automatically (section 2).
  4. Try `field_set_key` values for search that drop `board`, `pinner`, `story_pin_data` blocks and the like (needs live verification, since Pinterest may ignore them).
- `fillSlides` puts an extra, heavier `detailed` request on the network for each multi-photo pin as it scrolls past. On weak links these compete with the next page. Defer them until scrolling stops, or until the user opens or swipes the carousel.
- Parsing ~245 KB into a `[String: Any]` tree on the actor is likely tens of milliseconds on an A9. It is not a 10 s problem, but `Codable` structs for just the needed fields, or a streaming parser, would cut allocations.

### Gaps
- The JSON size of the signed-in home feed (`hf_grid`) could not be measured (no signed-in session in this container).
- No numeric-id pin came back signed out, so the size of the `PinResource detailed` reply was not measured (the request returned 400 without a valid id).

---

## 6. Cold start, Warm.swift and background refresh

### Takeaway
Cold start is designed well: page 1 is requested before the UI is built and last launch's page 1 JSON is shown at once. But the cached pins' **pictures are not guaranteed to be on disk**, the background refresh saves new JSON without downloading its pictures, and the fresh page then **replaces** the cached tiles, so the screen re-blanks while new pictures download.

### Cited Findings
- `Warm.start()` is called first in `didFinishLaunching`. It warms the picture connection and, if signed in, starts `API.home(nil)`. — [App.swift:18](pins-ios/Sources/App.swift), [Warm.swift:15-19](pins-ios/Sources/Engine/Warm.swift)
- `HomeFeedVC` uses `Warm.freshHome()` for page 1 and `Warm.cachedHome()` as the seed. — [Screens.swift:121-128](pins-ios/Sources/Screens.swift)
- The seed is decoded off the main thread from Caches/home-v2.json ([Warm.swift:31-37](pins-ios/Sources/Engine/Warm.swift)) and shown with `replace(with:)` ([Grid.swift:520-529](pins-ios/Sources/Grid.swift)). Each fresh page 1 overwrites the file ([Warm.swift:22-28](pins-ios/Sources/Engine/Warm.swift), [Warm.swift:39-45](pins-ios/Sources/Engine/Warm.swift)).
- When page 1 arrives: if the user has not scrolled more than half a screen into the seed, **the seed is replaced** with `replace` → `reloadData` ([Grid.swift:572-581](pins-ios/Sources/Grid.swift)). Otherwise the page is held behind a "New pins" pill ([Grid.swift:574-577](pins-ios/Sources/Grid.swift), [Grid.swift:843-851](pins-ios/Sources/Grid.swift)).
- Background refresh: a `BGAppRefreshTask`, earliest every 3 h ([App.swift:128-132](pins-ios/Sources/App.swift)), only calls `Warm.freshHome()`, which saves JSON ([App.swift:117-126](pins-ios/Sources/App.swift)). It does not download pictures.
- Only the home feed has a seed. Search, boards, profile and related pins start empty, showing "Loading…" ([Grid.swift:560](pins-ios/Sources/Grid.swift)).
- `KeptFiles.warm()` starts reading saved, notes and hidden files at launch ([App.swift:17](pins-ios/Sources/App.swift), [Store.swift:83-87](pins-ios/Sources/Engine/Store.swift)). If any value is read before the warm-up finishes, the getter **reads and decodes the file synchronously on the main actor** ([Store.swift:23-29](pins-ios/Sources/Engine/Store.swift)). `cellForItemAt` calls `Saved.contains(p)` for every tile ([Grid.swift:880](pins-ios/Sources/Grid.swift), [Store.swift:249](pins-ios/Sources/Engine/Store.swift)), and the saved file can hold up to 4,000 full `Pin` entries ([Store.swift:234-236](pins-ios/Sources/Engine/Store.swift)).
- `Pictures.shared.trimDisk()` runs at launch on the same serial queue that writes pictures to disk ([App.swift:38](pins-ios/Sources/App.swift), [Pictures.swift:231-249](pins-ios/Sources/Engine/Pictures.swift)).

### Inferences
- **The seed re-blank:** Pinterest's home feed changes between requests, so fresh page 1 is mostly different pins. On weak Wi-Fi the user sees cached tiles, then page 1 arrives after a few seconds, `reloadData` swaps in 25 new pins, and every tile goes back to a flat colour while ~870 KB of 474x downloads. Better: keep the seed and *append* the fresh pins below it (or always use the pill), and only swap pictures that are already decoded.
- **After a background refresh, the seed's pictures were never downloaded**, so the instant start becomes colours-only. Better: in the BG task, also fetch the first ~10–12 tiles at the size the grid will ask for (small byte budget) into the disk cache.
- The synchronous fallback read of `saved-v1.json` on main during the first `cellForItemAt` (if the warm-up has not finished) is a plausible cold-start hitch on a 6s. Each `Saved.record` also copies and re-encodes the whole 4,000-entry dictionary ([Store.swift:255-277](pins-ios/Sources/Engine/Store.swift)), but that encode runs on a background queue ([Store.swift:62-69](pins-ios/Sources/Engine/Store.swift)).
- Non-home screens could seed from a small per-query or per-board cache, using the same file approach as `Warm`.

### Gaps
- How long `Kept.read` takes on a full 4,000-entry `saved-v1.json` on an A9 was not measured, and neither was how often the race with the warm-up is lost.

---

## 7. Main-thread work during scroll

### Takeaway
Per-frame main-thread work is light. Layout is incremental with a binary search, new pages are inserted rather than reloaded, and tiles are pre-rounded opaque bitmaps. Scroll *smoothness* is not the main problem; *network scheduling* is. A few small costs remain per cell.

### Cited Findings
- Masonry appends frames only for new items and finds visible items by binary search. — [Grid.swift:29-62](pins-ios/Sources/Grid.swift), [Layout.swift](pins-ios/Sources/Core/Layout.swift) (`MasonryMath`)
- `cellForItemAt` does the following for every displayed cell ([Grid.swift:873-890](pins-ios/Sources/Grid.swift)):
  - builds the accessibility label string ([Grid.swift:193-196](pins-ios/Sources/Grid.swift));
  - looks up `Saved.contains` (computes `imageKey` by splitting the URL, [Models.swift:111-114](pins-ios/Sources/Core/Models.swift));
  - creates fresh `UIAccessibilityCustomAction` closures ([Grid.swift:983-995](pins-ios/Sources/Grid.swift));
  - may start a `fillSlides` network task ([Grid.swift:888](pins-ios/Sources/Grid.swift)).
- Filtering on page insert: `FeedFilter.allows` per pin. This includes `LikelyAI.guess` string scans when `hideAI` is on, and `p.domain`, which parses a `URL` ([Smart.swift:198-236](pins-ios/Sources/Core/Smart.swift), [Models.swift:116-119](pins-ios/Sources/Core/Models.swift)). `Hidden.filter` rebuilds four `Set`s from arrays on every access ([Store.swift:176-185](pins-ios/Sources/Engine/Store.swift)), and that happens in `arranged` and `append` ([Grid.swift:601-617](pins-ios/Sources/Grid.swift), [Grid.swift:637](pins-ios/Sources/Grid.swift)).
- `scrollViewDidScroll` does `keepAhead`, positions the pill and estimates speed: cheap ([Grid.swift:790-802](pins-ios/Sources/Grid.swift)). `FrameMeter` runs a `CADisplayLink` in tracking mode only ([Diag.swift:58-63](pins-ios/Sources/Engine/Diag.swift)).
- Palette and Vision work runs off the main thread (detached task / `Looks.queue`). — [PinPage.swift:615-618](pins-ios/Sources/PinPage.swift), [Looks.swift:10-22](pins-ios/Sources/Engine/Looks.swift)
- Carousel grid tiles use 3 recycled image views, and `show()` calls `layoutIfNeeded()` synchronously. — [Carousel.swift:112-121](pins-ios/Sources/Carousel.swift)
- The API path hops to the main actor twice per signed-in request (cookie read and absorb; section 1), and `Diag.add` hops to main once per request ([Net.swift:74](pins-ios/Sources/Engine/Net.swift)).

### Inferences
- None of these explain 10 s waits. They are micro-costs, worth trimming (cache `Hidden.filter` until `Hidden.changed`, cache `imageKey`/`domain` in the `Pin` value, build accessibility actions lazily) but low priority next to network scheduling.
- The visible-tile decode can wait behind prefetch decodes on the single serial queue (section 3). That is off-main latency, not a hitch, but it does delay when a tile appears.

### Gaps
- No device trace (Instruments/Time Profiler) was available to quantify per-cell main-thread time.

---

## 8. Serial waits: things that wait on other things

### Takeaway
Several hidden chains turn one slow step into a long wait: page n+1 waits for page n (and for a resource that never times out), sign-in recovery waits for a 1 MB HTML page, "More like this" waits for related before search, boards wait for the username lookup, and the pin page's 736x picture competes with the related grid, its prefetches and the video.

### Cited Findings
- Pages: single in-flight load, the next bookmark comes from the previous page, and a failure stops paging. — [Grid.swift:559-595](pins-ios/Sources/Grid.swift)
- Auth: 403 → `Account.touch()` (full HTML) → retry → guest retry. — [Client.swift:140-153](pins-ios/Sources/Core/Client.swift), [Net.swift:120-127](pins-ios/Sources/Engine/Net.swift)
- Username: `me()` → `whoami()` → fetches the pinterest.com HTML before boards or saved pins. — [API.swift:16-21](pins-ios/Sources/Engine/API.swift), [Net.swift:131-146](pins-ios/Sources/Engine/Net.swift)
- Related, then search fallback, serially. — [PinPage.swift:214-215](pins-ios/Sources/PinPage.swift)
- Pin page at once: the header picture (736x fit) [PinPage.swift:590-607](pins-ios/Sources/PinPage.swift); the related grid (PinVC is a GridVC with `deferFirstLoad`, which loads on `viewWillAppear`) [PinPage.swift:59](pins-ios/Sources/PinPage.swift), [Grid.swift:533-538](pins-ios/Sources/Grid.swift); video autoplay in `viewDidAppear` [PinPage.swift:236-240](pins-ios/Sources/PinPage.swift). All start together, with equal priority.
- Video: `AVQueuePlayer` with `automaticallyWaitsToMinimizeStalling = true`, an `AVPlayerLooper`, and `preferredForwardBufferDuration` 8 s (4 s in saver mode). The candidate list is tried one after another on failure. — [Video.swift:54-59](pins-ios/Sources/Engine/Video.swift), [Video.swift:89-116](pins-ios/Sources/Engine/Video.swift)
- Pictures do **not** wait for the API once URLs are known. But the seed's pictures and the fresh page's pictures are only requested after the corresponding JSON lands (no URL-level prefetch from the BG task; section 6).

### Inferences
- On a pin page over weak Wi-Fi, the 736x hero (≈79 KB) shares the link with up to 25 related tiles, their prefetches and an 8 s video buffer, so the main picture is starved. Better: load the hero (and video) first, and delay the related grid's pictures until the hero has finished or the user scrolls down.
- `AVPlayerLooper` builds several replica items from the template. With remote progressive MP4 and no shared cache, this may mean extra downloads per loop. This is unverified and would need a device check.

### Gaps
- `AVPlayerLooper`'s network behaviour with remote, uncached MP4 was not checked against Apple docs in this session.

---

## 9. Ranked findings by expected impact on "tiles don't appear for ~10 s on weak Wi-Fi while scrolling"

### Takeaway
The 10-second experience is mostly **bandwidth sharing with no priorities**, made worse by **wasted and cancelled downloads** and **oversized tiles**, while **one failure permanently stops paging**. JSON size and main-thread work are minor.

### Cited Findings (ranked; each item cites the code)
1. **Unprioritized, uncapped parallel downloads over HTTP/2.** The connection caps are ignored on HTTP/2, all tasks run at the default priority and the same `.userInitiated` Swift priority, and prefetch depth is per-batch rather than global. Visible tiles share bandwidth with every prefetch and carousel neighbour. Worked estimate: ≈9 s for visible tiles at about 1 Mbit/s with 24 prefetches against ≈2.2 s alone. — [Pictures.swift:54](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:103](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:157](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:1311-1323](pins-ios/Sources/Grid.swift), [Diag.swift:106](pins-ios/Sources/Engine/Diag.swift); [Apple: httpMaximumConnectionsPerHost](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/httpmaximumconnectionsperhost)
2. **A failed page permanently stops infinite scroll (`more = false`), silently, with no retry, backoff or reconnect handling.** — [Grid.swift:591-595](pins-ios/Sources/Grid.swift), [Client.swift:132-135](pins-ios/Sources/Core/Client.swift), [Net.swift:35](pins-ios/Sources/Engine/Net.swift)
3. **The fling → settle upgrade cancels half-loaded 236x files and restarts at 474x (2.5–3× the bytes); cached small copies are never shown; prefetch size depends on fling state, so prefetches are wasted.** — [Grid.swift:214-220](pins-ios/Sources/Grid.swift), [Grid.swift:255-258](pins-ios/Sources/Grid.swift), [Grid.swift:265](pins-ios/Sources/Grid.swift), [Grid.swift:798-813](pins-ios/Sources/Grid.swift), [Grid.swift:1317](pins-ios/Sources/Grid.swift)
4. **Oversized tiles: 474x (≈34.7 KB) where ≈345 px is needed; 345x averages ≈21.7 KB (−37%); 236x ≈12.8 KB. No network-aware size choice (Low Data Mode, measured throughput).** — [Models.swift:130](pins-ios/Sources/Core/Models.swift), [Diag.swift:95-106](pins-ios/Sources/Engine/Diag.swift); live measurement
5. **No resource timeout and a 20 s idle timeout: a trickling page request blocks all paging; a stuck tile holds its slot.** — [Net.swift:34](pins-ios/Sources/Engine/Net.swift), [Pictures.swift:55](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:559](pins-ios/Sources/Grid.swift); [Apple: timeoutIntervalForResource](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/timeoutintervalforresource)
6. **Paging trigger at 3 screens with one page in flight and none buffered.** — [Grid.swift:682-686](pins-ios/Sources/Grid.swift). Historic: an iPhone UA gave **5 pins per page** until commit a799e0e (today), so builds before today paged five times as often. — [Net.swift:15-19](pins-ios/Sources/Engine/Net.swift)
7. **No progressive display, although the JPEGs are progressive; the placeholder is a flat dominant colour only.** — [Pictures.swift:157-167](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:190](pins-ios/Sources/Grid.swift); live measurement
8. **Failed tiles never retry while on screen.** — [Pictures.swift:155-158](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:267](pins-ios/Sources/Grid.swift), [Grid.swift:809](pins-ios/Sources/Grid.swift)
9. **Cold start: the seed is replaced by the fresh page (all tiles re-blank); the BG refresh saves JSON without pictures; only home is seeded.** — [Grid.swift:572-581](pins-ios/Sources/Grid.swift), [App.swift:117-126](pins-ios/Sources/App.swift), [Screens.swift:121-128](pins-ios/Sources/Screens.swift)
10. **The single FIFO decode queue is shared by visible, prefetch, pin-page and Vision work, with a two-pass rasterization per tile.** — [Pictures.swift:60](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:163-167](pins-ios/Sources/Engine/Pictures.swift), [Pictures.swift:197-219](pins-ios/Sources/Engine/Pictures.swift), [Looks.swift:13-15](pins-ios/Sources/Engine/Looks.swift)
11. **The pin page's quick-picture path never hits (key mismatch), so swiped-to pins wait for 736x; the hero competes with the related grid and video.** — [PinPage.swift:596-600](pins-ios/Sources/PinPage.swift), [Pictures.swift:34](pins-ios/Sources/Engine/Pictures.swift), [PinPage.swift:236-240](pins-ios/Sources/PinPage.swift)
12. **Per-cell `fillSlides` `detailed` requests during scroll compete with paging.** — [Grid.swift:888](pins-ios/Sources/Grid.swift), [Grid.swift:893-909](pins-ios/Sources/Grid.swift)
13. **Every signed-in request reads WebKit cookies on the main actor; 403 recovery downloads the full pinterest.com HTML (≈100 KB brotli / 1.15 MB raw); boards and saved pins wait on an HTML username lookup the first time.** — [Client.swift:122](pins-ios/Sources/Core/Client.swift), [Net.swift:48-52](pins-ios/Sources/Engine/Net.swift), [Net.swift:120-146](pins-ios/Sources/Engine/Net.swift)
14. **Memory cache purged on every trip to the background; tiles keyed to an exact size (a column change re-decodes everything).** — [App.swift:195](pins-ios/Sources/App.swift), [Pictures.swift:34](pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:667-679](pins-ios/Sources/Grid.swift)
15. **JSON weight ≈245 KB raw / ≈45 KB brotli per search page, parsed fully on one actor; no slim `field_set_key` for search.** — [API.swift:46-52](pins-ios/Sources/Engine/API.swift), [Client.swift:154](pins-ios/Sources/Core/Client.swift); live measurement
16. **Minor main-thread costs per cell and a possible synchronous first read of `saved-v1.json` on main.** — [Grid.swift:873-890](pins-ios/Sources/Grid.swift), [Store.swift:23-29](pins-ios/Sources/Engine/Store.swift), [Store.swift:249](pins-ios/Sources/Engine/Store.swift)

### Inferences (the fix list, in the same order of impact)
- **A. Build a picture scheduler** (it replaces the current fire-and-forget model):
  - visible tiles first, with `URLSessionTask.priority = highPriority`;
  - prefetch at `lowPriority`, promoted when the cell appears;
  - cap downloads in flight in the app (≈4 on weak links, ≈8 on good ones), ordered LIFO in the scroll direction;
  - cancel prefetches that leave a ~2-screen window;
  - prefetch the same URL and size the cell will use.
- **B. Never cancel a picture that is partly downloaded just to upgrade it.** Show any cached copy of the URL family at once, and upgrade only when the link is fast and all visible tiles already show something.
- **C. Pick the tile size by need and network:**
  - 345x for 2 columns at @2x;
  - 236x on constrained or expensive paths (`NWPathMonitor`) or when measured throughput is low, and for 3–4 columns at @2x;
  - 474x only at @3x or on a fast link;
  - fall back to 474x if 345x fails.
- **D. Paging:** automatic retries with jittered backoff, then a "tap to retry" footer. Never set `more = false` on transient errors. Retry when the network path recovers. Keep one page buffered or fetch ahead as soon as a page lands. Use a 10–15 s resource timeout.
- **E. Timeouts:** `timeoutIntervalForResource` of about 15–30 s, a request timeout of about 8–10 s plus one retry, and `assumesHTTP3Capable = true` for i.pinimg.com and www.pinterest.com (both advertise h3).
- **F. Progressive JPEG rendering** with `CGImageSourceCreateIncremental` on streamed bytes, and a dominant-colour or blurred-preview placeholder.
- **G. Cold start:** keep the seed and append fresh pins below it, and download the first ~12 tile images in the BG refresh. Fix the pin page quick key to reuse the grid tile. Load the pin-page hero before the related grid's pictures.
- **H. Smaller wins:**
  - two-lane decode, or priority on the decode queue, and a single-pass corner draw;
  - cookies cached in memory;
  - defer `fillSlides` until scrolling stops;
  - cache `Hidden.filter`/`imageKey`;
  - keep the visible tiles' decoded images when going to the background.

### Gaps
- None of the timings above were measured on an iPhone 6s over real weak Wi-Fi. The 9 s / 2.2 s figures are arithmetic from measured byte sizes, assuming ~1 Mbit/s of throughput and an even bandwidth split across HTTP/2 streams. A device run with Network Link Conditioner ("3G"/"Very Bad Network" profiles) and the app's own Diagnostics `RequestLog` timings would confirm or adjust the ranking.
- Whether Pinterest's CDN honours HTTP/2 or HTTP/3 stream priorities is unknown, so an app-side cap is the dependable lever.
