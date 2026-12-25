# Proven iOS image-grid tricks from image-library authors and performance practitioners (for a no-dependency UIKit app on iPhone 6s / iOS 15)

Research date: 2026-12-25. About 27 tool calls: Context7 for Nuke 14, Kingfisher and SDWebImage, plus web search and fetch. This note builds on the two earlier files and does not repeat them: `reports/Pins iPhone loading speed and bugs.md` and `research_notes/Pins iPhone loading speed and bugs/ios_fast_feed_best_practice.md`. Those already cover Nuke's 6/2 queue, the removal of the rate limiter, the 191 MB vs 7 MB HEIC resize result, the WWDC21/22 sessions, ThumbHash's size, and Facebook's progressive JPEG and 200-byte preview.

**Fetches that failed** (say so in the report):
- `kean.blog/post/image-pipeline` and `kean.blog/post/nuke-7` returned 404, so I couldn't read the original Nuke 7 rate-limiter and progressive-decoding write-up.
- The Image-Frameworks-Benchmark repo publishes its results only as chart images, so I have no numbers from it.
- Texture's preloading page gives its default range sizes only in an image.

**Context7 coverage:**
- **Covered:** Nuke 14 (`/kean/nuke`), Kingfisher (`/onevcat/kingfisher`) and SDWebImage (`/sdwebimage/sdwebimage`).
- **Not checked with Context7:** Apple frameworks (URLSession, ImageIO, UIKit). Those facts come from Apple pages, forums and practitioner posts.

## 1. Nuke internals worth copying (coalescing, priorities, prefetcher, disk cache)

### Takeaway
Nuke's newest guidance (Nuke 14, 2025–2026) adds a few details to what the earlier notes covered:
- run the prefetcher at `.low` priority, 2 at a time, and pause it when another screen covers the grid or when `NWPath.isConstrained` is true;
- prefetch to disk only (`destination: .diskCache`) to skip decoding;
- for immutable CDN URLs, use a custom `DataCache` instead of `URLCache`. The reason given is architectural (non-blocking writes, reads in parallel with writes, works offline, never revalidates). Kean has never published a timing number for it.

### Cited Findings
- **Prefetcher behaviour:** `ImagePrefetcher` "runs at `.low`, 2 at a time, and cancels what's left when it's deallocated, so keep one per screen". Set `isPaused = true` "when another screen covers it, or when `NWPath.isConstrained` says the user is saving data". `ImagePrefetcher(destination: .diskCache)` "skips the decode, which suits large images". (Nuke 14 docs, 2025–2026) — [Nuke optimize skill via Context7](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md)
- **`.withDataCache`:** recommended "for images that never change at a URL; it is faster, works offline, and avoids revalidation". With `dataCachePolicy = .automatic` it "stores the processed image for requests with processors, so a relaunch skips resizing and the disk holds less". Example size: 500 MB. (Nuke 14) — [Nuke optimize skill via Context7](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md)
- **DataCache vs URLCache:** Nuke's own docs call `DataCache` only "a bit faster than `URLCache`", with more control, at the cost that "images never get validated". (Nuke 14) — [ImagePipeline extension docs via Context7](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Extensions/ImagePipeline-Extension.md)
- **Why DataCache is faster:** it was introduced in Nuke 7.4 as a custom LRU disk cache. It "uses non-blocking writes, and allows reads to be parallel to writes and each other. This significantly improves performance." The post gives no timings. (2020) — [Nuke 9 post, kean.blog](https://kean.github.io/post/nuke-9)
- **Memory cache on background:** Nuke's `ImageCache` "automatically removes most of the cached images when the app goes to the background or receives a memory pressure warning". (Nuke 14) — [ImagePipeline extension docs via Context7](https://github.com/kean/nuke/blob/main/Documentation/Nuke.docc/Extensions/ImagePipeline-Extension.md). Compare this with the earlier report's fix 6, which says not to wipe on *every* background. Nuke does trim on background, but only "most", and it keeps the original bytes on disk.
- **Priority under coalescing:** in Nuke, a shared (coalesced) work item runs at the highest priority among the requests registered to it. Nuke 9 can also store progressive previews in the memory cache. (2020; via search summary of the post) — [Nuke 9 post](https://kean.github.io/post/nuke-9)
- **Debugging misses:** launch with `NUKE_DIAGNOSTICS_LOG=1` to see why an image didn't load or came from the network. A dependency-free app can copy the idea as a debug flag that logs the source of each tile (memory, disk or network). (Nuke 14 library rules) — [Context7 /kean/nuke](https://github.com/kean/nuke)

### Inferences
- **Disk cache for pins tiles:** i.pinimg.com sized URLs are content-addressed (hash in the path) and cached for a year at the edge (measured in the earlier report). So they are exactly the "never change at a URL" case Nuke recommends `DataCache` for. A dependency-free copy is a folder of files named by URL hash plus an LRU trim pass. It skips `URLCache`'s 5%-per-response rule (section 3) and its revalidation logic.
- **Disk-only prefetch:** prefetch 2–3 screens ahead into disk only (no decode), and decode only for the next roughly one screen. This keeps the A9's two cores free for on-screen decodes.
- **Pause on constrained paths:** pausing prefetch on `NWPath.isConstrained` (Low Data Mode, iOS 13+) is a low-effort copy of Nuke's behaviour.

### Gaps
- I found no published Kean timing for DataCache vs URLCache. Both his posts and the Nuke docs make only qualitative claims ("a bit faster", "significantly improves").
- I couldn't read the original Nuke 7 post (404), which explained the old rate limiter's numbers.
- The Image-Frameworks-Benchmark repo (Nuke, Kingfisher, SDWebImage, PINRemoteImage and others) measures main-thread `cellForRow` cost in calls per second, but its numbers are only in chart images. The README says only that AlamofireImage scores low because most of its work runs on the main thread — [Image-Frameworks-Benchmark](https://github.com/ynechaev/Image-Frameworks-Benchmark)

## 2. Kingfisher and SDWebImage: downsampling, memory on 2 GB devices, pitfalls

### Takeaway
- **Default memory caches are big:** both libraries default to a large share of RAM (Kingfisher: 25% of device memory, no count limit).
- **Thumbnail decoding:** both now decode straight to thumbnail size through ImageIO instead of decoding and then resizing. SDWebImage added this in 5.5.0 because full decode plus transform could allocate 2 × 381 MB for one 10000² image.
- **Memory-saving trade-offs:** SDWebImage's documented memory-saving options carry visible costs. With no memory cache, cells flash on reuse. With no forced decode, the frame rate drops.

### Cited Findings
- **Kingfisher recipe:** `DownsamplingImageProcessor(size: imageView.size)` + `.scaleFactor(UIScreen.main.scale)` + `.cacheOriginalImage`. It "downsamples the high-resolution images to a certain size before loading to memory", and keeping the original avoids re-downloading at another size — [Kingfisher performance tips via Context7](https://github.com/onevcat/kingfisher/blob/master/Sources/Documentation.docc/Topics/Topic_PerformanceTips.md); [Kingfisher cheat sheet](https://github.com/onevcat/kingfisher/wiki/Cheat-Sheet)
- **Kingfisher memory defaults:** `memoryStorage.config.totalCostLimit` defaults to 25% of device memory with no `countLimit`. The docs show limits such as 300 MB / 150 images, or 50 MB memory and 200 MB disk in the development guide — [Kingfisher cache docs via Context7](https://github.com/onevcat/kingfisher/blob/master/Sources/Documentation.docc/CommonTasks/CommonTasks_Cache.md); [development.md](https://github.com/onevcat/kingfisher/blob/master/docs/development.md)
- **Kingfisher 5 notes:** the 25% cap and a memory-cache expiry (about 5 minutes since last access) arrived in Kingfisher 5. Older versions had no limit. The downsampling processor must be first in the processor chain. This comes from a search summary of the release notes, so confirm the exact expiry wording — [New In Kingfisher 5](https://github.com/onevcat/Kingfisher/wiki/New-In-Kingfisher-5)
- **Where Kingfisher jank comes from:** when images are larger than the image view, "iOS needs to manipulate large UIImage objects, which can cause observable stuttering". The processor resizes them in the background. Rule of thumb: don't load more than container × screen scale (100 pt at 3× → 300 px). Stack Overflow, about 2019 — [SO 54082478 (mirror)](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/54082478/main-thread-blocking-on-scroll-and-kingfisher-setting-the-image)
- **SDWebImage thumbnail decoding (5.5.0):** previously "SDWebImage will try to decode the full pixel image". With a transformer, a 10000×10000 image "already allocated 381MB in RAM, and have to allocated another 381MB for temp buffer". The fix is the `.imageThumbnailPixelSize` context option (point size × screen scale), which decodes only at that size using ImageIO or the codec's own thumbnail support — [SDWebImage wiki: Advanced Usage via Context7](https://github.com/sdwebimage/sdwebimage/wiki/Advanced-Usage)
- **SDWebImage `scaleDownLargeImages`:** in 5.5.0+ it maps to a bytes limit, 60 MB by default on iOS, which means about 3966×3966 px — [SDWebImage wiki: Advanced Usage](https://github.com/sdwebimage/sdwebimage/wiki/Advanced-Usage)
- **SDWebImage "aggressive memory reduction" recipe and its costs:**
  - `maxMemoryCost = 1024*1024*4*20` (about 20 one-megapixel images);
  - `shouldCacheImagesInMemory = false` ("may cause cell-reusing flash because disk query is async");
  - `shouldUseWeakMemoryCache = false` ("may see blank when return from background");
  - `diskCacheReadingOptions = .mappedIfSafe` (mmap disk reads);
  - `.avoidDecodeImage` ("may reduce the frame rate").

  Source: [SDWebImage wiki: Common Problems via Context7](https://github.com/sdwebimage/sdwebimage/wiki/Common-Problems)
- **Oversized decode in practice:** a developer found that decoding 1600×1600 PNGs, not their own code, caused stutter on both an iPhone 5s and an iPhone X. Smaller images fixed it. Apple forums, undated — [Apple Developer Forums 106483](https://developer.apple.com/forums/thread/106483)
- **Cells not reused:** one report of memory growth during fast scrolling turned out to be cells that were never actually reused — [Apple Developer Forums 668888](https://developer.apple.com/forums/thread/668888)

### Inferences
- **2 GB memory cap:** on a 2 GB iPhone 6s, the libraries' defaults (Kingfisher 25% ≈ 500 MB, Nuke 15% ≈ 300 MB) exceed what an app can safely hold alongside AVPlayer and WebKit. A hand-rolled cache should cap decoded tiles by bytes. A 344×(about 500) px tile is about 0.7 MB decoded, so 60–100 MB holds roughly 90–140 tiles, several screens.
- **Weak cache:** SDWebImage's "weak memory cache" is a cheap trick worth copying. Keep a `NSMapTable` of weak references alongside the strong cache, so images still held by visible cells survive a purge. That fixes the "blank when returning from background" symptom.
- **mmap reads:** reading disk-cache files with `Data(contentsOf:options: .mappedIfSafe)` avoids copying the bytes into the heap before ImageIO reads them.

### Gaps
- I found no Kingfisher or SDWebImage issue with measured load times on an iPhone 6s or other 2 GB device. The issue search returned general cases only.
- I found no current Kingfisher vs SDWebImage vs Nuke head-to-head numbers in readable form.

## 3. Memory caches: NSCache quirks vs a custom LRU, URLCache limits

### Takeaway
- **NSCache is unreliable as an image cache:** its eviction order is undefined ("definitely not LRU"). Practitioners report that it evicts freshly inserted objects and drops everything when the app goes to the background unless the objects adopt `NSDiscardableContent`.
- **The alternative:** several authors (Christian Tietze; Nick Lockwood's LRUCache, updated August 2025) replaced it with a Dictionary plus doubly linked list LRU.
- **URLCache size rule:** URLCache won't store a response larger than about 5% of its disk capacity.

### Cited Findings
- **Apple's position:** `NSCache` may evict when over `totalCostLimit`, and "the order in which the cache evicts objects is not guaranteed". Apple warns that tuning cost values to force behaviour "could be detrimental" — [Apple: NSCache.totalCostLimit](https://developer.apple.com/documentation/foundation/nscache/totalcostlimit)
- **Practitioner reports (2025):**
  - Christian Tietze: NSCache's "eviction strategy is not defined, and it's definitely not LRU". He saw newly fetched objects evicted immediately while stale ones stayed, and says it fails as a memory cap.
  - Matthias Maurberger (2020): NSCache "will drop your objects like hot potatoes as soon as your app gets backgrounded"; the workaround is `NSDiscardableContent`.

  Sources: [Michael Tsai, "NSCache and LRUCache" (May 2025)](https://mjtsai.com/blog/2025/05/09/nscache-and-lrucache); [Maurberger 2020](https://sudrocket.de/blog/2020/10/how-to-make-nscache-do-its-job/)
- **LRU alternative:** Nick Lockwood's [LRUCache](https://github.com/nicklockwood/LRUCache) is a Dictionary plus linked list, made `Sendable` in August 2025. Implementation caveat: letting ARC free a long chain of linked-list nodes can overflow the stack, so free the nodes in a loop or use `unowned` links — [Tsai 2025](https://mjtsai.com/blog/2025/05/09/nscache-and-lrucache)
- **Kean's 2016 findings** (old but still cited):
  - Since iOS 7, NSCache doesn't evict automatically unless `totalCostLimit` or `countLimit` is set.
  - Use cost = `bytesPerRow × height`.
  - Suggested limit: 20% of RAM on devices with more than 512 MB.
  - NSCache "evicts objects rather frequently".
  - `URLCache` stores only responses of status 200–299 that are no larger than about 5% of the disk cache size.
  - `URLCache`'s memory tier holds raw `NSData`, so a separate decoded-image cache is needed.
  - Clear the decoded cache immediately on memory warning.
  - `httpMaximumConnectionsPerHost` limits connections, not tasks.

  Source: [kean.blog "Image Caching" (Jan 2016)](https://kean.blog/post/image-caching)
- **Nuke's eviction:** Nuke's own `ImageCache` uses CLOCK eviction (approximate LRU without reordering on read). Already in the earlier note — [Nuke optimize skill](https://github.com/kean/nuke/blob/main/Skills/nuke-optimize/SKILL.md)

### Inferences
- **Custom tile cache:** a dependency-free LRU keyed by "URL + pixel size", with byte cost and `UIApplication.didReceiveMemoryWarningNotification` handling, is predictable. It also lets the app keep tiles across a trip to the background, which NSCache may silently drop. That matters for the earlier report's fix 6 (stop wiping on background). If the app keeps NSCache, part of the "re-fade after background" symptom may be NSCache's own background purge, not only the app's explicit wipe. This needs checking on a device.
- **Small URLCache:** if pins-ios uses a small custom `URLCache`, the 5% rule could silently refuse to cache larger responses, such as 736x pin-page images or JSON pages.

### Gaps
- Apple doesn't document NSCache's background behaviour. The reports are anecdotal (2011–2025), and I found no 2024–2026 measurement on iOS 15.

## 4. Decoding and downsampling: what is measured (ImageIO vs UIKit vs prepare APIs)

### Takeaway
- **Two different goals:** to cut *memory* for big sources, ImageIO's thumbnail decode wins (191 MB vs 7 MB in Nuke's HEIC test). For *raw speed* resizing one huge JPEG, NSHipster measured UIKit's `UIGraphicsImageRenderer` (0.142 s), Core Graphics (0.172 s) and ImageIO (0.162 s) as roughly equal on an iPhone 7, with Core Image and vImage about 16–18× slower.
- **The main-thread cost:** commit-time decoding on the main thread is the cost to remove. A 7952×5304 JPEG hung the main thread for "almost a whole second" in `CA::Layer::prepare_commit`.
- **Small images:** for pins' already-small 345x JPEGs, the main gain is decoding off-main (forced decode or `preparingForDisplay`, iOS 15), not downsampling.

### Cited Findings
- **NSHipster benchmark** (iPhone 7, iOS 12.2, 12,000 px NASA image, about 20 MB; May 2019):
  - UIKit `UIGraphicsImageRenderer` 0.1420 s;
  - Core Graphics `CGContext` 0.1722 s;
  - Image I/O thumbnail 0.1616 s;
  - Core Image 2.4983 s;
  - vImage 2.3126 s.
  - Core Graphics results were the same across `CGInterpolationQuality` values. The article cites Apple's advice to use Core Graphics or Image I/O, not Core Image, for downsampling.

  Source: [NSHipster "Image Resizing Techniques" (2019)](https://nshipster.com/image-resizing)
- **Main-thread decode** (JuniperPhoton, August 2025): assigning a 7952×5304 JPEG to a `UIImageView` blocked the main thread for "almost a whole second", decoding in `AppleJPEGReadPlugin` under `CA::Layer::prepare_commit`.
  - Many small images, e.g. 200×200 in a grid, "can still cause hitches".
  - After `prepareForDisplay` / `prepareThumbnail` the main thread no longer decodes (no timing given).
  - Tool used: Time Profiler flame chart.

  Source: [JuniperPhoton, "Inspect & optimize Image Decoding timing in iOS" (Aug 2025)](https://juniperphoton.substack.com/p/inspect-and-optimize-image-decoding)
- **Apple on `preparingForDisplay()`:** it decodes synchronously and returns a display-ready image. Apple advises calling it off the main thread and using a *serial* queue rather than a concurrent one when decoding many images (search summary of Apple's doc page) — [Apple: UIImage.preparingForDisplay()](https://developer.apple.com/documentation/uikit/uiimage/preparingfordisplay())
- **Optimized `CGImageSource` path** (Max Seelemann, April 2026):
  - A 12 MP JPEG thumbnailed in about 26 ms on macOS, "almost 30 times faster" than his naive approach.
  - Recommended keys: `kCGImageSourceCreateThumbnailFromImageAlways` (`FromImageIfAbsent` still logged errors), `kCGImageSourceCreateThumbnailWithTransform` (EXIF orientation) and `kCGImageSourceThumbnailMaxPixelSize`. Léo Natan added `kCGImageSourceShouldCache` / `kCGImageSourceShouldCacheImmediately`.
  - Pitfalls: some ImageIO calls fail on certain files or OS versions, so keep a fallback chain. Some throw C++ exceptions, which Objective-C must catch with `@catch (...)`.
  - Brent Simmons (NetNewsWire) found a `CGImageSourceCreateImageAtIndex` bug with 4-bit palette ICO files and switched to `CreateThumbnailAtIndex`.

  Sources: [Michael Tsai, "Fast Thumbnails With CGImageSource" (Apr 2026)](https://mjtsai.com/blog/2026/04/19/fast-thumbnails-with-cgimagesource/); [macguru.dev](https://macguru.dev/fast-thumbnails-with-cgimagesource/)
- **`UIGraphicsImageRenderer` vs the legacy API:** basically the same speed as legacy `UIGraphicsBeginImageContextWithOptions` when wide colour is off. Redraw-based resizing still needs the full-size decode first — [gist dklinzh](https://gist.github.com/dklinzh/a4f6c68b5a2c570059f14081209419b9)
- **JPEG resize is cheap in Nuke:** Nuke's `Resize` processor doesn't need a full decode for JPEG, unlike other formats, because ImageIO can downscale JPEG while decoding. Thumbnail and resize give the same peak memory for JPEG (already in the earlier note) — [Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)

### Inferences
- **pins tiles:** a 345×(about 500) px progressive JPEG needs no downsampling at all. Decode it at native size off the main thread (ImageIO `CGImageSourceCreateImageAtIndex` + `kCGImageSourceShouldCacheImmediately`, or `UIImage.preparingForDisplay()` on iOS 15), then assign on main.
- **Corner rounding:** a second `UIGraphicsImageRenderer` pass to round corners costs a full redraw per tile, and the earlier report found two drawing passes per tile. `layer.cornerRadius` + `masksToBounds` on the image view, or a pre-rounded container, avoids the extra bitmap. Offscreen-render cost is a known trade-off, and I found no 2022–2026 measured number for it on A9 (gap).
- **Queue width:** Apple recommends a serial queue for many `preparingForDisplay` calls. On a two-core A9, one serial lane for visible tiles plus one for prefetch matches both Apple and the earlier report's fix 11.

### Gaps
- No A9-specific decode timings for 345 px or 474 px progressive JPEGs were found. Hardware JPEG decoding on A9 is not documented publicly, and NSHipster's iPhone 7 (A10) numbers are for a 12,000 px image.
- No 2022–2026 measurement of `byPreparingThumbnail(ofSize:)` vs ImageIO thumbnail was found.
- No measured cost of `cornerRadius`/mask vs pre-rendered rounding vs `CALayer.contents` vs `UIImageView` was found in this budget.

## 5. Progressive JPEG rendering

### Takeaway
Progressive rendering is proven at scale: Facebook measured about 10% less data and a good image about 15% faster (2015, in the earlier note), and Nuke and PINRemoteImage both ship it. The cost is a re-decode per scan. Progressive JPEGs typically have about 10 scans, so decode only at a few chosen points, and only for visible tiles.

### Cited Findings
- **Scan count:** a progressive JPEG is typically encoded with about 10 scans, so the image goes from blurry to sharp over about 10 refinements. A Mozilla bug notes that libjpeg smoothing only works as intended when only complete scans are displayed (search summaries) — [Cloudinary "Progressive JPEGs and green Martians"](https://cloudinary.com/blog/progressive_jpegs_and_green_martians); [Mozilla bug 1588310](https://bugzilla.mozilla.org/show_bug.cgi?id=1588310)
- **Library support:** Nuke enables progressive decoding with `isProgressiveDecodingEnabled`, and since Nuke 9 previews can go in the memory cache. PINRemoteImage supports progressive JPEG (earlier note) — [Nuke 9](https://kean.github.io/post/nuke-9)

### Inferences
- **Doing it without a library:** feed bytes as they arrive into `CGImageSourceCreateIncremental` with `CGImageSourceUpdateData(source, data, false)`. Create a preview only when enough new bytes have arrived (e.g. every 25–33% of `expectedContentLength`), at most 2 previews per tile, and only for on-screen tiles at high priority. That bounds the extra decode CPU on the A9. These are the ImageIO API names; the thresholds are my recommendation, not a measured number.
- **On a 35 KB tile:** at 125 KB/s a 345x tile takes about 0.17 s alone, so progressive previews mainly help when many tiles share the link (the 9 s case). The download scheduler is still the bigger win.

### Gaps
- I couldn't fetch Nuke's description of how often it re-decodes partial data (kean.blog posts 404). Context7 returned no progressive-decoding internals.

## 6. URLSession: priority mapping, HTTP/2 limits, Brotli, HTTP/3, classic vs modern loader

### Takeaway
- **No proof that priority reaches HTTP/2:** there is still no Apple statement that `URLSessionTask.priority` maps to HTTP/2 or HTTP/3 stream priority. A July–August 2026 Apple forums thread asked exactly this and got no answer on it. HTTP/2 priority trees are deprecated (RFC 9218), and many servers ignore them.
- **`httpMaximumConnectionsPerHost` is HTTP/1-only:** an Apple DTS engineer confirmed this in August 2026, and Apple plans to document it.
- **Brotli in URLSession:** still unconfirmed by Apple.
- **The dependable control:** an in-app queue that limits how many image tasks are running at once.

### Cited Findings
- **Apple DTS on connections and loaders** (Apple Developer Forums thread 839864, July–August 2026):
  - The original question was whether `URLSessionTask.priority` influences HTTP/2 stream weighting. It was never answered.
  - The accepted DTS answer: "`HTTPMaximumConnectionsPerHost` applies only to HTTP/1" and Apple plans to document this (radar 98788661).
  - Under the "classic loader", only two upload bodies transmitted at a time on one HTTP/2 connection. DTS called this "an internal limit that's unrelated to the task count".
  - Setting `usesClassicLoadingMode = NO` let all four uploads transmit. DTS said Apple's focus is the modern loader.

  Source: [Apple Developer Forums 839864](https://developer.apple.com/forums/thread/839864)
- **What `priority` is:** the default priority is 0.5 (`defaultPriority`), and the low and high constants are "hints", not guarantees — [Apple: URLSessionTask.priority](https://developer.apple.com/documentation/foundation/urlsessiontask/priority)
- **WebKit's mapping:** a WebKit patch sets the `NSURLSessionTask` priority from the request priority and describes this as mapping to HTTP/2 request prioritisation. This is secondary evidence; it doesn't confirm what CFNetwork sends on the wire — [WebKit bug 169115](https://bugs.webkit.org/show_bug.cgi?id=169115)
- **HTTP/2 priorities in practice:** RFC 9218 (June 2022) deprecates the RFC 7540 priority tree, notes that many servers did not act on HTTP/2 priority signals, and says servers may ignore client priority — [RFC 9218](https://www.rfc-editor.org/rfc/rfc9218)
- **Brotli:**
  - Apple's Compression framework has a Brotli decoder, which allows manual decoding.
  - One developer reports a dynamic-link failure using Brotli from Compression before iOS 16, even though it is documented as iOS 13+.
  - An older Apple forum answer says NSURLSession always sends `gzip` in `Accept-Encoding`, with no mention of `br`.

  So I found no Apple confirmation that URLSession sends or decodes `br`. Sources: [Apple: COMPRESSION_BROTLI](https://developer.apple.com/documentation/compression/compression_brotli); [Apple Developer Forums 732868](https://developer.apple.com/forums/thread/732868); [Apple Developer Forums 106104](https://developer.apple.com/forums/thread/106104)

### Inferences
- **Classic loader on the 6s:** the iPhone 6s on iOS 15 necessarily runs the classic loader (the forum poster's iOS 17 deployment target still needed a classic fallback). The two-stream limit was observed for *upload bodies*. Whether downloads on the classic loader are also limited per connection is unknown and worth measuring on the 6s: log the start and end times of each tile task.
- **The in-app queue:** because neither the connection cap nor task priority is a reliable control on HTTP/2, the app's own limit on concurrent tasks (Nuke's design) is the only knob the app fully owns. Still set `task.priority` (high for visible, low for prefetch): it is free, and WebKit treats it as meaningful.
- **Checking Brotli:** log `response.value(forHTTPHeaderField: "Content-Encoding")` and the request's `Accept-Encoding` in Diagnostics. The earlier report already recommends this, and this research found nothing that settles it.

### Gaps
- No practitioner write-up with measured `assumesHTTP3Capable` results on iOS 15 was found in this budget.
- No sourced pre-connect API exists for URLSession. A warm-up request remains an inference from the round-trip model.
- `waitsForConnectivity` pitfalls: no new source beyond Nuke's recommendation. Note that it applies only before the connection is made, not to stalls mid-transfer (general knowledge, unverified here).
- No new source on Network Link Conditioner practice or a MetricKit image-latency recipe.

## 7. Texture / AsyncDisplayKit lessons (Pinterest-originated)

### Takeaway
Texture's core lesson, still valid in 2026, is three ranges around the viewport:
- **Preload** (fetch data or bytes);
- **Display** (decode images and rasterise text off-main *before* visible);
- **Visible.**

The leading ranges are larger than the trailing ones and flip with scroll direction. The rest of Texture's machinery is unnecessary on iOS 15, where UIKit's own cell prefetching plus off-main `preparingForDisplay` covers the Display range.

### Cited Findings
- **The three ranges:**
  - Preload: "gathered from an external source", such as an API or disk.
  - Display: "image decoding" and text rasterisation.
  - Visible: at least 1 px on screen.
  - Ranges are measured in screenfuls; leading is larger than trailing and swaps when scroll direction changes.
  - A node used outside a range controller "won't have its state updated" and can flash.
  - No measured benefits are given, and the default sizes appear only in an image.

  Source: [Texture: Intelligent Preloading](https://texturegroup.org/docs/intelligent-preloading.html)
- **Pinterest's 2016 move to AsyncDisplayKit** (off-main image download, decode and model processing): about 10× better touch responsiveness (earlier note) — [Pinterest Engineering 2016](https://medium.com/pinterest-engineering/re-architecting-pinterest-039-s-ios-app-e0a2d34a6ac2)

### Inferences
- **Ranges as a scheduler:** tie prefetch to scroll direction. Download (disk-only) about 2 screens ahead and decode about 1 screen ahead in the direction of travel. Trailing work drops to about 0.5 screen and is cancelled beyond about 2 screens. This is the earlier report's fix 2 expressed as Texture's ranges.

### Gaps
- Texture's numeric default ranges are only in a diagram I couldn't read. IGListKit wasn't researched (its value is diffing and data flow, not image speed).

## 8. Placeholders: ThumbHash vs BlurHash decode cost, dominant colour

### Takeaway
- **No iOS timing exists:** no published Swift/iOS benchmark compares ThumbHash and BlurHash decode times.
- **Indirect evidence:** CPU BlurHash is expensive at large output sizes (3.27 s for a 3840×2560 decode at 9×9 components on M1 Max). ThumbHash's reference decoder is about 18 µs in Rust (1.5 µs optimised).
- **Practice:** decode the placeholder into a tiny bitmap (about 32×32) and let the image view scale it up, or use a dominant colour, which costs nothing.

### Cited Findings
- **BlurHash on CPU vs Metal** (Craft, June 2025, M1 Max, XCTest):
  - Original CPU BlurHash decoding a 3840×2560 output at 9×9 components: 3.267 s; Metal: 0.013 s. The article's table says "25x", but the arithmetic is about 250x.
  - Encoding 3648×5472: 32.2 s vs 0.154 s.

  Source: [Craft "BlurHash Meets Metal" (2025)](https://www.craft.do/blog/blurhash-meets-metal)
- **ThumbHash in Rust:** decode is about 18.3 µs for the stock crate vs 1.5 µs for fast-thumbhash, on unspecified hardware — [fast-thumbhash](https://docs.rs/crate/fast-thumbhash/0.2.0)
- **Output size:** decode BlurHash into a very small image (about 32×32 or 20×20) to keep it cheap, and let the view scale it (search summary of BlurHash community guidance) — [BlurHash (woltapp)](https://docsearch.algolia.com/mcp/docs/repo/woltapp/blurhash)

### Inferences
- **For pins:** Pinterest's JSON already carries a `dominant_color` per pin, which the app uses as the flat colour. It also carries image width and height, which give aspect ratio first, so layout never waits for an image. ThumbHash or BlurHash would need a server to compute hashes, and pins has no server. So dominant colour is the right, already-optimal placeholder. The bigger placeholder win is showing any already-decoded smaller size (fix 6 of the earlier report).
- **If a hash is ever used:** decode it at 32×32 off the main thread. At that size, even a naive Swift decoder costs microseconds to a millisecond (extrapolated from the cost scaling with output pixels, not measured).

### Gaps
- No Swift or A9 measurement of ThumbHash or BlurHash decode was found. The comparison above mixes Rust and M1 numbers, so it shows the order of magnitude only.
