# iOS fast image-heavy masonry feed: networking and image-pipeline best practice (UIKit, iOS 15+, iPhone 6s / A9 / 2 GB, no third-party dependencies)

Research date: 2026-12-25. Tool calls: about 16 (web search, web fetch, Context7 for Nuke). Several Apple developer documentation pages (TN3102, `httpMaximumConnectionsPerHost`, the WWDC18 session 219 page) and the Pinterest Medium post returned no usable body text (JS-rendered page or HTTP 403). Where that happened, the facts come from search-result summaries of the same primary source, and the citation says so. Context7 worked for `/kean/nuke`, which documents Nuke 14. I did not query Context7 for Apple's frameworks (no budget left), so the Apple API facts below come from WWDC pages and searches, not Context7.

Important platform note for the report writer (inference, not verified this session): the iPhone 6s (A9) cannot go past iOS 15, because iOS 16 dropped A9 devices. So every iOS 16/17+ technique below (AVIF decode, for example) never runs on the target device. The iOS 15 fallback is the path that matters on the 6s.

## 1. How large production feed apps make image feeds feel instant (placeholders, progressive loading, prefetch, prioritisation, cancellation, HTTP/3)

### Takeaway
Big apps share four patterns:
- an inline placeholder delivered with the feed JSON (Facebook: about 200 bytes; ThumbHash: about 21 bytes, including aspect ratio);
- all image decoding and processing off the main thread, with duplicate downloads coalesced (Pinterest's PINRemoteImage and AsyncDisplayKit rewrite);
- progressive or low-quality-first delivery (Facebook iOS progressive JPEG: about 10% less data and a good image about 15% faster);
- a modern transport: Pinterest moved iOS image and API traffic to HTTP/3, and about 70% of its iOS image traffic ran over HTTP/3 as of early 2023.

Public Pinterest material from 2023–2026 on iOS image loading is scarce. Most Pinterest iOS posts date from 2016–2018.

### Cited Findings
- Pinterest's iOS app sends images and API calls through Cronet with HTTP/3. Their February 2023 post says about 70% of iOS image traffic is over HTTP/3 and that HTTP/3 with Cronet "improved core network metrics (round-trip latency and reliability)". The text gives no percentage, only a graph. The post itself returned 403, so this comes from search summaries of it — [Pinterest Engineering, "Pinterest is now on HTTP/3" (Feb 2023)](https://medium.com/pinterest-engineering/pinterest-is-now-on-http-3-608fb5581094); [DZone summary](https://dzone.com/articles/pinterests-transition-to-http3-a-boost-in-performa)
- Pinterest's 2016 iOS rewrite moved image downloading, GIF decoding and model processing to background threads, on AsyncDisplayKit. In testing, they tied this to about 10× better touch responsiveness and scrolling smoothness. Older source, but the principle still holds — [Re-architecting Pinterest's iOS app](https://medium.com/pinterest-engineering/re-architecting-pinterest-039-s-ios-app-e0a2d34a6ac2)
- Pinterest's PINRemoteImage coalesces downloads, cache fetches and image-processing operations, supports progressive JPEG, and downloaded more than 3 billion images a day into the iOS app (older figure). Pinterest also replaced TMCache with PINCache, a non-deadlocking memory and disk cache, after reports of app hangs — [Making Pinterest blog](https://pingineering.tumblr.com/); [Open-sourcing PINCache](https://pingineering.tumblr.com/post/112057905219/test)
- Pinterest converted GIFs to video. This cut load time, improved playback smoothness and reduced crashes, because GIF decoding on iOS used a lot of memory — [Improving GIF performance on Pinterest](https://medium.com/pinterest-engineering/improving-gif-performance-on-pinterest-8dad74bf92f1)
- Facebook for iOS (2015) adopted progressive JPEG with its own progressive renderer: about 10% less data, and a "good" image about 15% faster. The cost is extra CPU, because each scan level is decoded and rendered again. They rejected WebP at the time because it can't render progressively — [Adopting Progressive JPEG in Facebook for iOS (2015)](https://engineering.fb.com/2015/01/28/ios/faster-photos-in-facebook-for-ios/)
- Facebook shows a blurred preview built from about 200 bytes carried in the initial API response, before the CDN image arrives. The standard JPEG header alone is several times larger than that budget, so they strip the header and keep a fixed one — [The technology behind preview photos (2015)](https://engineering.fb.com/2015/08/06/android/the-technology-behind-preview-photos/)
- ThumbHash encodes luminance, two colour channels, optional alpha, and the approximate aspect ratio. The demo hash is about 21 bytes. Compared with BlurHash it keeps more detail in the same space, gives more accurate colours, supports alpha and encodes aspect ratio. BlurHash at 3×3, 4×3 or 3×4 components is roughly the size of a base64 ThumbHash. ThumbHash has no tuning parameters. Reference implementations exist in JS, Rust, Swift and Java — [evanw/thumbhash demo page](https://evanw.github.io/thumbhash/)
- Medium's web blurred-thumbnail placeholders are about 2 kB — [How Medium does progressive image loading](https://jmperezperez.com/medium-image-progressive-loading-placeholder/)
- Meta has rolled QUIC out across its apps — [How Facebook is bringing QUIC to billions (2020)](https://engineering.fb.com/networking-traffic/how-facebook-is-bringing-quic-to-billions/)

### Inferences
- For a masonry feed, the most valuable placeholder is one that fixes the tile height before any image bytes arrive. Width and height (or the aspect ratio) in the feed JSON avoid layout jumps, and a dominant colour or ThumbHash gives instant visual content. ThumbHash's Swift reference file is one dependency-free source file. It could be vendored into a single `swiftc` build, subject to its licence.
- Pinterest's HTTP/3 gain came from server/CDN support plus Cronet. On iOS 15+, URLSession speaks HTTP/3 natively (see section 3), so an app on URLSession gets the same benefit only if the image host serves HTTP/3.

### Gaps
- I found no 2023–2026 Pinterest, Instagram, X, Lyft, Airbnb or Uber engineering post with concrete numbers on iOS image prefetch distance, request prioritisation or tile-size selection.
- The Pinterest HTTP/3 post body (403) couldn't be read directly. Its latency figures exist only as a graph.
- I found nothing public on how Pinterest picks 236x vs 474x vs originals tiles on iOS.

## 2. Image pipeline best practice (Nuke / Kingfisher / SDWebImage, ImageIO downsampling, off-main decode, coalescing, priorities, caches, progressive decoding)

### Takeaway
The current Nuke docs (Nuke 14, via Context7) give a concrete recipe:
- decode and downsample off the main thread, at the display size;
- coalesce identical requests;
- run downloads through a priority queue: 6 concurrent, with slots reserved for visible images and prefetch capped at 2 concurrent;
- change priority or cancel as cells move off screen;
- keep a memory cache of decoded bitmaps (about 15% of RAM) plus a disk cache of original bytes.

For non-JPEG sources, resizing after a full decode wastes memory. ImageIO's thumbnail API decodes straight at the target size: 7 MB versus 191 MB peak in Nuke's HEIC test.

### Cited Findings
- **Decoded size:** a decoded bitmap costs 4 bytes per pixel. A 6000×4000 image is about 92 MB. Downsample, or the memory cache will thrash — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Resize vs thumbnail:**
  - `ImageProcessors.Resize` decodes the full image first, except for JPEG. For large non-JPEG images, use `ImageRequest.ThumbnailOptions`, which decodes at the target size through ImageIO thumbnailing.
  - Peak memory for 12 MP HEIC, 16 at a time: 191 MB with resize vs 7 MB with thumbnail. JPEG is the same either way — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Lazy decoding:** UIKit decodes `UIImage` lazily at display time, on the main thread. Nuke force-decompresses in the background to avoid scroll stutter, and skips this for images it has already processed — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Apple's version of the same point:** "When an image view tries to commit a new image, it must first prepare the image for display on the main thread". Large images miss the commit deadline and cause hitches.
  - Fix: `UIImage.prepareForDisplay(completionHandler:)` / `preparingForDisplay()` (iOS 15) off the main thread, then assign on main.
  - Thumbnails: `prepareThumbnail(of:completionHandler:)` / `byPreparingThumbnail(ofSize:)` (iOS 15) scale to the destination size, "saving a lot of CPU time and memory".
  - Prepared images hold raw pixels: cache them sparingly and store the original bytes on disk, not prepared bitmaps — [WWDC21 "Make blazing fast lists and collection views"](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **ImageIO downsampling recipe** (WWDC18 "Image and Graphics Best Practices", session 219; older, still valid):
  - `CGImageSourceCreateWithURL`/`WithData` with `kCGImageSourceShouldCache: false`;
  - then `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceCreateThumbnailFromImageAlways: true`, `kCGImageSourceShouldCacheImmediately: true`, `kCGImageSourceCreateThumbnailWithTransform: true` and `kCGImageSourceThumbnailMaxPixelSize` = view points × screen scale;
  - decode on a bounded (serial or few-threaded) queue to avoid GCD thread explosion.
  - The session page didn't render, so these option names come from the fetcher's background summary of the talk, not page text — [WWDC18 session 219](https://developer.apple.com/videos/play/wwdc2018/219/)
- **Coalescing:** on by default. Requests for the same URL share one download, and one resize when their processors match. Shared work is cancelled only when every requester has cancelled. Switch: `isTaskCoalescingEnabled` — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md); [Context7 /kean/nuke](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Priority and cancellation:** cancelling an `ImageTask` frees its network and CPU work immediately. You can change `task.priority` on outstanding tasks: the guide lowers it for views that go off screen and raises it when they return — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Concurrency numbers:**
  - `dataLoadingQueue` runs up to 6 downloads at once. Requests below `.normal` priority get at most 3 of those slots (`reservedTaskCount`). A download that has started can't be interrupted.
  - The guide suggests reserving 4 slots for large feed or gallery images (`TaskQueue(maxConcurrentTaskCount: 6, reservedTaskCount: 4)`), and 0–2 when fast thumbnail scrolling needs prefetch to keep up.
  - `ImagePrefetcher` runs at `.low` priority, `maxConcurrentRequestCount` = 2 — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Rate limiter removed:** Nuke 14 dropped it. A priority-ordered queue that cancels pending work for free makes a separate rate limiter counterproductive: it "could … delay work or run a prefetch ahead of an image on screen" — [Nuke 14 Migration Guide (Context7)](https://github.com/kean/nuke/blob/main/Documentation/Migrations/Nuke%2014%20Migration%20Guide.md)
- **Same request everywhere:** a prefetcher and a view must issue the same request (same processors and thumbnail options). Otherwise the cache key differs and the image loads twice — [Nuke troubleshooting (Context7)](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Essentials/troubleshooting.md)
- **Memory cache:**
  - `ImageCache` defaults to 15% of device memory, capped at 768 MB. It clears on memory warning and trims in the background. Eviction is CLOCK (approximate LRU, no reordering on read).
  - High memory use "is nearly always oversized images" — [Nuke optimize skill (Context7)](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md); [performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Disk cache:**
  - Default is `URLCache` (honours `Cache-Control`, ETag/Last-Modified revalidation), limited to 150 MB in Nuke's default pipeline. A `no-store` response isn't kept. By default it doesn't serve stale data offline: use `.returnCacheDataDontLoad`, then refresh.
  - For URLs whose content never changes, the custom `DataCache` (`.withDataCache`, e.g. 500 MB) is faster: non-blocking writes, parallel reads and writes, works offline, no revalidation.
  - `dataCachePolicy = .automatic` stores the processed (resized) image when each URL is shown at one size, so a relaunch skips the resize — [Nuke optimize skill (Context7)](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md); [performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Progressive decoding:** `isProgressiveDecodingEnabled` delivers blurry previews that sharpen as data arrives — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md). Facebook measured the CPU cost of re-decoding each scan — [Facebook 2015](https://engineering.fb.com/2015/01/28/ios/faster-photos-in-facebook-for-ios/)
- **Resumable downloads:** on by default. A partial download resumes on the next load when the server supports Range requests and ETag/Last-Modified — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Resize/decompression memory:** a Nuke issue notes that both operations allocate full bitmaps, and reports a regression that broke the skip-redundant-decompression optimisation — [kean/Nuke issue #776](https://github.com/kean/Nuke/issues/776)
- **Nuke 9 design:** a dependency graph of tasks (processed image → decoded image → data). By default the disk cache keeps only original data — [Nuke 9 post](https://kean.github.io/post/nuke-9)

### Inferences
- On a 2 GB iPhone 6s, Nuke's 15% default works out to roughly 300 MB of decoded bitmaps. Given iOS's per-app memory limits on 2 GB devices, a hand-rolled cache should probably sit well below that (about 100–150 MB, the cost example in the Nuke docs being 100 MB). Size it by bytes (`width × height × 4`), not by item count. An `NSCache` with `totalCostLimit` is the dependency-free equivalent. Not measured this session.
- A dependency-free pipeline can copy Nuke's design with stdlib/Foundation only. The pieces:
  - a single `URLSession` for images;
  - a dictionary of in-flight tasks keyed by URL plus target pixel size (coalescing);
  - a priority-ordered pending queue with about 6 active slots, about 4 reserved for visible cells and prefetch at most 2 (`URLSessionTask.priority` set high for visible, low for prefetch);
  - ImageIO thumbnail decode on a bounded `OperationQueue` (maxConcurrent 2 on a dual-core A9);
  - `NSCache` for decoded images;
  - a disk cache of original or downsampled bytes.
- Tile pixel size for a 2-column masonry feed on a 375 pt-wide 2× screen: about 180 pt × 2 ≈ 360 px wide. A 236 px tile is too small at 2×, and a 474 px tile is the right order of magnitude. Downsample anything larger.

### Gaps
- I didn't fetch Kingfisher or SDWebImage docs separately (call budget). Their equivalents (`DownsamplingImageProcessor`, `SDImageCoderDecodeThumbnailPixelSize`) are not verified here.
- I found no published per-device memory-cache sizing for 2 GB devices from Apple.
- The WWDC18 session 219 page body didn't render. The exact talk figures (e.g. its "2048×1536 image ≈ 10 MB" example) are unverified.

## 3. URLSession tuning (HTTP/2, HTTP/3/QUIC, connections per host, timeouts, waitsForConnectivity, priority, Low Data Mode, NWPathMonitor, TLS 1.3, warm-up)

### Takeaway
On iOS 15+:
- HTTP/3 is on by default in URLSession, but only for hosts that advertise it via `Alt-Svc`. `URLRequest.assumesHTTP3Capable` tries it on the first request.
- Latency is RTT × number of round trips. TLS 1.2 over TCP needs about 4 round trips before the first response byte, so connection reuse (one long-lived session), TLS 1.3 and HTTP/3 matter far more on slow Wi-Fi than raw bandwidth does.
- Set `waitsForConnectivity` so requests wait out brief outages instead of failing.
- `multipathServiceType = .handover` smooths Wi-Fi↔cellular changes.

### Cited Findings
- **HTTP/3 default:** URLSession has HTTP/3 on by default in iOS 15 / macOS Monterey with no code changes, but "URLSession won't use HTTP/3 unless it was advertised", normally through the `Alt-Svc` response header — [WWDC21 "Accelerate networking with HTTP/3 and QUIC"](https://developer.apple.com/videos/play/wwdc2021/10094/)
- **`assumesHTTP3Capable`:** set it on the `URLRequest` to try HTTP/3 on the first transaction. Servers must implement draft 29 or later. HTTP/3 doesn't work in the Simulator. The technote body didn't render, so this comes from the search summary of TN3102 — [TN3102: HTTP/3 in your app](https://developer.apple.com/documentation/technotes/tn3102-http3-in-your-app)
- **Latency model (WWDC22):**
  - Responsiveness = RTT × number of round trips. TLS 1.2 over TCP needs about 4 round trips before the first response packet.
  - Bandwidth has diminishing returns: going from 1 to 2 Mbps cut page load by almost 40%, with negligible gains past 4 Mbps. Each 20 ms of latency removed improved load time linearly.
  - Adopting IPv6, TLS 1.3 and HTTP/3 "can reduce latency significantly".
  - Median HTTP/3 request completion was a little over half that of HTTP/1, in RTT multiples (Safari data). About 20% of web traffic used HTTP/3 within a year — [WWDC22 "Reduce networking delays for a more responsive app"](https://developer.apple.com/videos/play/wwdc2022/10078/)
- **Connection migration:** `URLSessionConfiguration.multipathServiceType = .handover` (or on `NWParameters`) avoids reconnection stalls on Wi-Fi↔cellular handoff — [WWDC22 10078](https://developer.apple.com/videos/play/wwdc2022/10078/)
- **Server buffers:** oversized server buffers (bufferbloat) delay new requests behind stale data. In Apple's case study, cutting the TCP buffer from 4 MB to 128 KB, the TLS buffer from 256 KB to 16 KB and the HTTP buffer from 4 MB to 256 KB restored instant response. Settings shown: `TCP_NOTSENT_LOWAT` 128 KB, `TCP_NODELAY`, `TCP_FASTOPEN`, dynamic TLS record sizes — [WWDC22 10078](https://developer.apple.com/videos/play/wwdc2022/10078/)
- **Measuring:** the `networkQuality` tool (macOS Monterey / iOS 15+) measures responsiveness (RPM = 60000 / RTT ms) — [WWDC22 10078](https://developer.apple.com/videos/play/wwdc2022/10078/)
- **Connection reuse:** reusing an open connection skips the `connect` and `secureConnection` phases. Nuke's sample diagnostics show `h2` over TLS 1.3 — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **`waitsForConnectivity`:** Nuke recommends setting it so requests wait for connectivity instead of failing immediately — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **HTTP/3 can be slower:** an Apple developer forum thread reports HTTP/3 slowdowns in an iOS app under specific network conditions, which go away on a personal hotspot — [Apple Developer Forums thread 802184](https://developer.apple.com/forums/thread/802184). A Glide/Cronet thread reports HTTP/3 image loads slower than HTTP/1.1 or HTTP/2 in one setup — [Glide group](https://groups.google.com/g/glidelibrary/c/NtUDVGwYWyM)
- **Cloudflare (October 2026):** HTTP/3 "is faster with some work and help from Cloudflare", meaning the gain depends on server tuning. I saw the headline only, not the body — [DevClass, Oct 2026](https://www.devclass.com/devops/2026/10/31/http/3-is-faster-with-some-work-and-help-from-cloudflare/5306786)

### Inferences
- **One session:** create one long-lived `URLSession` for all image traffic, and one for the API, never one per request. That way HTTP/2 or HTTP/3 multiplexes everything over one warm connection per host. The WWDC22 latency model implies each new TLS 1.2/TCP connection costs about 4 RTTs, which can be 1+ s on a 300 ms-RTT bad Wi-Fi link.
- **Connections per host:** with HTTP/2 or HTTP/3, requests to a host multiplex over a single connection. Raising `httpMaximumConnectionsPerHost` mainly matters for HTTP/1.1 hosts. Concurrency should be controlled by the app's own priority queue (Nuke uses 6 active), not by the connection pool.
- **Warm-up:** at launch, fire a cheap request (`HEAD`, or the first feed page) to the image CDN host so DNS, TCP/QUIC and TLS are done before the first tile is needed. This follows from the round-trip model. I found no Apple doc naming a pre-connect API for URLSession.
- **Timeouts:** on lossy Wi-Fi, a short per-request idle timeout (`timeoutIntervalForRequest`, e.g. 10–15 s) with one quick retry beats waiting out the long default. Visible-tile retries should be cancelled when the cell leaves the screen. Unverified: the defaults are 60 s for request and 7 days for resource (general knowledge, not fetched this session).
- **Low Data Mode:** the `URLRequest`/`URLSessionConfiguration` `allowsConstrainedNetworkAccess` and `allowsExpensiveNetworkAccess` flags (iOS 13+), and `NWPathMonitor`'s `NWPath.isConstrained` / `isExpensive`, can drive the choice of smaller tiles. These API names are general knowledge; no source was fetched this session.
- **Checking the protocol:** `URLSessionTaskTransactionMetrics.networkProtocolName` (`"h3"`, `"h2"`, `"http/1.1"`) in `urlSession(_:task:didFinishCollecting:)` shows which protocol the image CDN actually negotiates. Source: fetcher background knowledge, not page text.

### Gaps
- Default value of `httpMaximumConnectionsPerHost` on iOS: the Apple page didn't render, and the fetcher's guess ("6 on iOS, 4 on macOS") conflicts with my recollection of the docs ("6 in macOS, 4 in iOS"). Treat as unverified and set it explicitly if it matters.
- No source fetched on TLS 1.3 0-RTT support in URLSession, or on whether URLSession exposes any pre-connect API.
- `URLSessionTask.priority` semantics over HTTP/2 or HTTP/3 (whether it maps to stream priority) are not verified.

## 4. Adaptive quality and formats (bandwidth-based tile size, WebP/HEIC/AVIF on iOS)

### Takeaway
- **WebP:** ImageIO/UIImage decode it natively from iOS 14, with early bugs (iOS 14 ignored ICC profiles; iOS 14.3 failed to read some files).
- **AVIF:** native decode arrived in iOS 16 (some sources say 16.4), so it's unavailable on an iPhone 6s capped at iOS 15.
- **Savings:** AVIF is typically 30–50% smaller than JPEG and WebP about 22–30% smaller.
- **Biggest lever:** requesting a tile-sized rendition. A larger-than-needed original wastes many times more bytes than any format switch saves.

### Cited Findings
- **WebP on iOS:** Apple's ImageIO decodes WebP from iOS 14 / macOS 11. Third-party libwebp wrappers (WebPKit) cover older systems — [Apple Developer Forums thread 699842](https://developer.apple.com/forums/thread/699842); [WebPKit](https://www.github.com/TimOliver/WebPKit)
- **iOS 14 WebP bugs:**
  - Embedded ICC profiles were ignored, so Display-P3 images looked desaturated (WebKit bug, still listed NEW) — [WebKit bug 216645](https://bugs.webkit.org/show_bug.cgi?id=216645)
  - Some WebP files couldn't be read in iOS 14.3, though they worked in 14.2, and Cloudinary disabled WebP for affected clients — [WebKit bug 219977](https://bugs.webkit.org/show_bug.cgi?id=219977)
- **WebP on watchOS:** a later forum thread reports `UIImage(data:)` WebP failing on watchOS 10 while working on iOS — [Apple Developer Forums thread 740283](https://developer.apple.com/forums/thread/740283)
- **AVIF on iOS:** AOMedia says AVIF decodes out of the box on iOS 16 / macOS Ventura — [AOMedia AVIF blog](https://aomedia.org/blog%20posts/avif-meet-the-next-level-image-file-format/); [iDownloadBlog](https://www.idownloadblog.com/?p=912588). A 2026 DEV post gives iOS 16.4 (March 2023) as the start, so the sources conflict on 16.0 vs 16.4 — [DEV, "Is AVIF ready for production in 2026"](https://dev.to/swapfileio/is-avif-ready-for-production-in-2026-browser-support-and-real-trade-offs-4ani)
- **Format savings:**
  - AVIF is typically 30–50% smaller than JPEG at the same perceived quality — [Cloudinary AVIF vs JPEG](https://cloudinary.com/guides/image-formats/avif-vs-jpeg)
  - 2026 browser-side benchmark: AVIF about half the JPEG size at q50 and about 43% smaller at q90; WebP about 22–30% smaller — [DEV benchmark 2026](https://dev.to/_544bf5cbd223c35a49756/-avif-vs-webp-vs-jpeg-real-compression-benchmarks-browser-side-2026-79d)
  - Smashing cites up to 81% savings in one Squoosh example. Complex decoding can slow rendering — [Smashing Magazine 2021](https://smashingmagazine.com/2021/09/modern-image-formats-avif-webp/)
- **HEIF disk storage:** to save disk space, Nuke can re-encode cached images as HEIF (`ImageEncoders.ImageIO` with `isHEIFPreferred`) — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Bandwidth vs latency:** past about 4 Mbps, more bandwidth barely changes load time; latency dominates — [WWDC22 10078](https://developer.apple.com/videos/play/wwdc2022/10078/)

### Inferences
- **6s fallback:** on the iPhone 6s (iOS 15 max), the useful formats are JPEG (progressive or baseline), WebP (iOS 14+ native) and HEIC. Use AVIF only behind an `if #available(iOS 16, *)` check, or better, decide by probing `CGImageSourceCopyTypeIdentifiers()` at runtime. The 6s always takes the JPEG/WebP path.
- **Adaptive tile size:** pick the rendition by measured throughput and `NWPath.isConstrained` / Low Data Mode.
  - Default: the smallest CDN rendition at or above the tile's pixel width (about 360–474 px on a 2× two-column layout).
  - Bad network or Low Data Mode: drop one size step and upgrade later only for the focused or detail view.
  - Measuring throughput from `URLSessionTaskMetrics` (bytes / transfer duration) avoids extra probes.
- **The common "dumb" waste:** requesting originals for tiles. A 1000+ px original for a 360 px tile carries about 7× the pixels, so typically several times the bytes, plus far more decode memory. A format switch saves only 25–50%.

### Gaps
- I found no source on whether the feed's image host (the app's CDN) can serve WebP/AVIF by `Accept` header or URL suffix. That's an app/backend question for the codebase researcher.
- I found no measured decode-time comparison of WebP vs JPEG vs HEIC on A9 hardware.

## 5. Offline-first / stale-while-revalidate feed, and JSON parsing cost

### Takeaway
Show the last cached feed instantly at launch from disk (cached JSON plus cached tile bytes), then refresh in the background.
- `URLCache` follows `Cache-Control` and won't serve stale data offline by default. You need an explicit `.returnCacheDataDontLoad` (or `.returnCacheDataElseLoad`) read, then a network refresh, or an app-managed file cache.
- I found no 2023–2026 benchmark of Codable vs `JSONSerialization` on A9-class hardware.

### Cited Findings
- **`URLCache`:** it honours `Cache-Control` / ETag / Last-Modified, and by default doesn't serve stale data offline. To show cached data, request with `.returnCacheDataDontLoad`, then issue a second request to refresh — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Custom disk cache:** for immutable URLs, a custom data cache works offline with no revalidation round trip, and is faster than `URLCache` — [Nuke optimize skill (Context7)](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md)
- **Diffable data source:** from iOS 15, applying a snapshot without animation applies only the differences (before iOS 15 it fell back to `reloadData`). So swapping a cached feed for a fresh one is cheap on iOS 15 — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Facebook's inline preview:** about 200 bytes carried in the initial API response, which makes cached-feed placeholders free once the JSON is cached — [Facebook preview photos](https://engineering.fb.com/2015/08/06/android/the-technology-behind-preview-photos/)

### Inferences
- **Launch pattern:**
  1. At launch, read `feed-cache.json` on a background queue, decode it, apply the snapshot (no animation), and show tiles from the disk image cache.
  2. In parallel, fetch page 1 and diff it in.
  3. Fetch the next page when the user is about 1–2 screens from the end, not at the end. Don't load pages serially after the visible images finish.
- **JSON on A9:** for large feed responses, decode off the main thread and decode only the fields the tile needs (id, image URL per size, width/height, dominant colour or hash). Smaller payloads cut both transfer and parse time. Unverified: Codable is generally reported slower than `JSONSerialization` for large payloads, so it should be measured with `os_signpost` on the device.

### Gaps
- No current, sourced benchmark of Codable vs `JSONSerialization` vs manual parsing on A9. Not found in the time available.
- No sourced guidance on feed-cache TTLs from the big apps.

## 6. Collection view performance (prefetching, reuse and cancellation, main-thread decode and layout, diffable updates, os_signpost/MetricKit)

### Takeaway
Use `UICollectionViewDataSourcePrefetching` to start downloads and cancel them, and do heavy work before cells are visible. iOS 15 cell prefetching gives up to about 2× the time per cell with no code change.
- Never capture the cell in an image completion handler; use `snapshot.reconfigureItems` (iOS 15).
- Decode and prepare off the main thread (`prepareForDisplay` / `prepareThumbnail(of:)`).
- Measure with `os_signpost` (Nuke emits signpost intervals when diagnostics are on).

### Cited Findings
- **iOS 15 cell prefetching:** built-in when you build with the iOS 15 SDK. It gives apps "up to twice the amount of time to prepare each cell, without causing any hitches". A prefetched cell may never display, so "don't wait until a cell is visible to perform any heavy work" — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Data-source prefetching:** `collectionView(_:prefetchItemsAt:)` starts loads, and `collectionView(_:cancelPrefetchingForItemsAt:)` cancels them — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Registration and updates:**
  - Create `CellRegistration` once, outside the cell provider. Creating it inside means cells never get reused.
  - Update async images with `snapshot.reconfigureItems([id])`, which reuses the existing cell, instead of `reloadItems` or capturing the cell — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Commit deadline:** missing it causes a commit hitch; the per-frame budget shrinks at higher refresh rates. Derived: about 16.7 ms at 60 Hz, which is the iPhone 6s rate — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Prefetch hygiene:** prefetch requests must use the same processors and size as display requests. Otherwise the memory cache fills with unused variants and images load twice — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md); [Nuke troubleshooting](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Essentials/troubleshooting.md)
- **Off-screen priority:** lower `ImageTask.priority` for views that go off screen and raise it when they return. Cancellation frees resources immediately — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Diagnostics:** `isDiagnosticsEnabled` produces `ImageTask.Metrics` and `os_signpost` intervals. Signposts log full URLs as `.public`, so disable them in production (`signpostLog = nil`) — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Create URLs off main:** `URL` creation can be expensive, so do it off the main thread (e.g. while decoding the feed) — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)

### Inferences
- **Masonry layout:** compute tile heights from the JSON width and height when the feed is parsed, off the main thread, and cache the layout attributes. Never compute heights from downloaded images: that forces a relayout and a visible jump when the image lands.
- **Cell lifecycle:**
  - `prepareForReuse`: cancel the cell's image task, or lower its priority if prefetch still wants it, and reset to the placeholder colour or hash synchronously.
  - On completion: check that the cell still represents the same item id before assigning the image.
- **Measuring on the 6s:** MetricKit (`MXMetricManager`, iOS 13+) gives hitch and launch metrics from real devices. `os_signpost` intervals around "feed JSON decode", "tile decode" and "first tile visible" make the 6s bottleneck visible in Instruments. API availability is from general knowledge; not fetched this session.

### Gaps
- I found no sourced prefetch-distance number (how many screens ahead) from the big apps. Nuke's numbers are concurrency limits, not distance.
- MetricKit specifics (`MXAnimationMetric` scroll-hitch rate) were not verified this session.

## 7. Common "dumb" anti-patterns that make feeds slow

### Takeaway
The sources point to the same culprits:
- full-size images for tiles and main-thread decode;
- no cancellation or priority, so off-screen and prefetch work starves visible tiles;
- separate prefetch and display requests that double-load;
- rate limiters or serial queues that delay visible images;
- new connections per request (4 RTTs each on TLS 1.2/TCP);
- caches that are too small or ignore immutable URLs, which re-download after eviction;
- caching prepared bitmaps on disk;
- servers with bloated buffers or no HTTP/3.

### Cited Findings
- **Full-size images for tiles:** decoded memory is 4 bytes per pixel; resizing non-JPEG after a full decode peaked at 191 MB vs 7 MB with thumbnail decode — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Main-thread decode:** UIKit prepares images on the main thread at commit time, which causes hitches — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/). Pinterest got about 10× smoother scrolling by moving decode and network to background threads — [Pinterest 2016](https://medium.com/pinterest-engineering/re-architecting-pinterest-039-s-ios-app-e0a2d34a6ac2)
- **No priority or reserved slots:** a started download can't be interrupted, so unlimited prefetch can fill every slot ahead of on-screen images. Nuke reserves slots and caps prefetch at 2 — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **Extra limiter queue:** a rate limiter ahead of the priority queue "could … delay work or run a prefetch ahead of an image on screen", which is why Nuke 14 removed it — [Nuke 14 migration guide](https://github.com/kean/nuke/blob/main/Documentation/Migrations/Nuke%2014%20Migration%20Guide.md)
- **Prefetch/display mismatch:** different processors or thumbnail options mean a different cache key, and a double download — [Nuke troubleshooting](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Essentials/troubleshooting.md)
- **Cache too small:** if images fall out of the cache during use, the limit is too small; the symptom is "from network" for images already seen this session. A `no-store` response is never disk-cached by `URLCache` — [Nuke optimize skill](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md); [troubleshooting](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Essentials/troubleshooting.md)
- **Prepared bitmaps on disk:** they're large and poor for disk; store the original — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Capturing cells in async completions:** reused cells end up showing the wrong image — [WWDC21 10252](https://developer.apple.com/videos/play/wwdc2021/10252/)
- **Connection setup cost and server bufferbloat:** TLS 1.2/TCP costs about 4 round trips before the first response, and oversized server buffers delay new requests — [WWDC22 10078](https://developer.apple.com/videos/play/wwdc2022/10078/)
- **Failing on brief outages:** without `waitsForConnectivity`, requests fail instead of waiting — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)
- **GIF decode for animated content:** memory-heavy and slow; Pinterest switched to video — [Pinterest GIF post](https://medium.com/pinterest-engineering/improving-gif-performance-on-pinterest-8dad74bf92f1)

### Inferences
- **Checklist** for the codebase researcher to compare against the pins-ios image and network code:
  1. one shared `URLSession` per host role;
  2. a tile-sized URL chosen by pixel width;
  3. ImageIO thumbnail decode off main, bounded concurrency;
  4. in-flight coalescing map;
  5. visible = high priority, prefetch = low, at most 2 concurrent;
  6. cancel or deprioritise in `didEndDisplaying` / `prepareForReuse` / `cancelPrefetchingForItemsAt`;
  7. `NSCache` sized by bytes;
  8. persistent disk cache for immutable CDN URLs, kept across launches;
  9. aspect ratio and placeholder from JSON;
  10. cached feed at launch, then refresh;
  11. next page fetched well before the end;
  12. `waitsForConnectivity` with short request timeouts;
  13. measure `networkProtocolName` to confirm h2/h3.
- **Long retries:** long timeouts plus blind retries on a lossy link hold slots that visible tiles need. Retries should be capped (e.g. 1) and cancelled when the tile leaves the screen. This follows from the slot model above; no source gives a specific number.

### Gaps
- No single 2023–2026 source catalogues feed anti-patterns with measured costs. The list above is assembled from Nuke docs, WWDC and Pinterest/Facebook posts.
- Timeout and retry numbers (e.g. 10–15 s) are my recommendation, not sourced.
