# What big feed apps (not Pinterest) did to load fast on slow networks, with measured results

Scope note: this goes beyond `reports/Pins iPhone loading speed and bugs.md`. That report already covers the app's own scheduler, retry, timeout, 345x sizing, cache-first and progressive-JPEG fixes, and it notes Pinterest's own move to HTTP/3. Here the question is what *other* large apps published, what it measured, and whether a small UIKit app (iOS 15+, iPhone 6s, no third-party libraries, someone else's API and CDN) can copy it.

Copyability key used throughout:
- **YES**: client-only, doable with URLSession/ImageIO/UIKit.
- **PARTIAL**: the idea can be copied on the client, but the original relied on server or CDN control.
- **NO**: needs a server, CDN or protocol the app does not control.

Source dates are given in brackets. Most of the strongest measured posts are from 2014–2021 ("older but still valid"). 2022–2026 posts mostly report qualitative results or Android-only numbers.

## Instagram: prefetching, data saver, cache-first, Lite

### Takeaway
Instagram's published wins come from three things: prefetching media in the background when the network is good, *not* prefetching video on cellular, and drawing the cached feed first. The cache-first gain on the web was modest for the feed (2.5 %) and larger for the stories tray (11 %). No iOS-specific "making it faster" post with numbers was found.

### Cited Findings
- **Background prefetching framework [2017]:** a centralized framework prefetches media for Explore, Stories and the main feed, so the app depends less on network availability and data plans. The team adapts to regional network patterns: Indonesia mainly cellular, Brazil mostly Wi‑Fi. The original post's examples (Wi‑Fi prefetch scheduler, Android job scheduler) are Android-specific — [Instagram Engineering, "Improving performance with background data prefetching"](https://instagram-engineering.com/improving-performance-with-background-data-prefetching-b191acb39898) (seen only through a search snippet; the page returned 503/403 when fetched).
- **Prefetch on strong connections so content is there when offline or capped [2017]:** prefetching runs while the device has a strong connection, so users still see fresh images offline or on bandwidth-capped networks — [VentureBeat](https://venturebeat.com/business/instagram-is-using-code-optimization-to-reach-users-with-poor-connections).
- **Data Saver A/B tests [c. 2019]:** the best variants **disabled video prefetching**, fetching a video only once the user pauses scrolling on it, and offered a "high-resolution media" option (Never / Wi‑Fi only / Wi‑Fi + cellular). The global launch defaulted high-res media to "only on Wi‑Fi". The post reported a "sizable decrease in data usage while on cellular" with small video-loading regressions. Only about 10 % of the test group opted in, so the results were diluted — [Instagram Engineering post via enggist mirror](https://enggist.vercel.app/post/1b251978-720d-4df4-8824-2d6365e5e8b1) (mirror, not the original page).
- **Current product behaviour:** "by default, Instagram preloads videos so they start faster whenever possible". Users can turn off preloading on cellular, and Instagram warns that videos may then load more slowly — [Instagram Help Center](https://help.instagram.com/iphone-app/379494505495970).
- **Cache-first feed on instagram.com [Oct 2019]:** cache and network load concurrently, and the cached feed is drawn first. This improved "display done" time by **2.5 % for feed posts and 11 % for the stories tray**. The series reports almost **50 % cumulative** feed page-load improvement. A separate inline-requires change gave **Feed TTI −12 % and Display Done −9.8 %** — [Instagram Engineering, Making instagram.com faster part 3 (search snippet)](https://instagram-engineering.com/making-instagram-com-faster-part-3-cache-first-6f3f130b9669); [secondary notes](https://akshayranganath.github.io/notes-from-instagram-engineering-performance-effort).
- **Instagram/Facebook video preloading on Android, Media3 PreloadManager [Mar 2026]:** Facebook Newsfeed preloads **only the video in view**, while Instagram Reels keeps the next few videos ready in memory. Both report faster starts, fewer stalls (Facebook) and more watch time (Instagram), but no numbers were published. Early aggressive preloading **hurt memory and scroll smoothness on low-end phones**, so Meta added "Device Stress Detection" to pause preloading under load — [Android Developers Blog](https://android-developers.googleblog.com/2026/03/instagram-and-facebook-deliver-instant.html).
- Instagram on QUIC: iOS and Android metrics were "comparable to or better than" the Facebook app's QUIC gains (see the Facebook section) — [Engineering at Meta, 2020](https://engineering.fb.com/2020/10/21/networking-traffic/how-facebook-is-bringing-quic-to-billions/).

### Inferences
- Copyable, **YES**: prefetch harder on Wi‑Fi and lighter on cellular or Low Data Mode (`NWPathMonitor` `isExpensive`/`isConstrained`); never prefetch video on cellular; start video only once scrolling pauses; show the cached feed first. Each maps to a URLSession/`NWPathMonitor` decision.
- Meta's own finding that aggressive preloading hurts low-end phones fits an iPhone 6s (2 GB RAM). Preloading should be capped and pause during scrolling or memory pressure.
- The cache-first gain for the feed (2.5 %) is smaller than the report's "0 s first paint" framing suggests. On instagram.com the network was usually fast too. On a slow link the gain should be much larger, but that is inference.

### Gaps
- No primary source was found for an iOS talk titled "Instagram on iOS: making it faster", for IGListKit performance numbers, or for Instagram Lite network results. IGListKit is a diffing/list framework, not a network technique, so it is low relevance here.
- The original Instagram prefetching and Data Saver posts could not be fetched (503/403), so no specific % numbers from them are quoted beyond the snippets.

## Facebook / Meta: connection class, 2G work, progressive JPEG, preview photos, QUIC, Lightspeed

### Takeaway
Facebook published the most measured image-on-slow-network results:
- loading images at the size the viewport needs, together with queue prioritisation and fast retries, cut **slow/failed image-load reports by about 90 %**;
- progressive JPEG on iOS cut data about **10 %** and showed a "good" image **15 % faster**;
- 200-byte previews inside the API response sped up slow-connection profile loads about **30 %**;
- QUIC cut tail latency **20 %**.

Their QUIC write-up also says one thing outright: app logic that fires too many image requests at once made News Feed *slower*.

### Cited Findings
- **"Improving Facebook on Android" [Jun 2014]:**
  - WebP saves **25–35 % vs JPEG** and **80 % vs PNG** with no perceived quality loss.
  - Images are loaded at the resolution of their display viewport, with higher resolution only on zoom.
  - Cache sizes were tuned to minimise evictions of images likely to be reopened.
  - OkHttp gives "fast retries for intermittent network situations".
  - Download queuing was changed so the next-expected images go first and "no images are stuck in the queue for too long".
  - Result: "reports of slow or failed image loads dropped by almost **90 percent**".
  - Overall data use fell **50 %**, and start time fell **>50 %**, partly by fetching stories earlier so cached content shows sooner on poor networks.
  - Source: [Engineering at Meta](https://engineering.fb.com/2014/06/19/android/improving-facebook-on-android/).
- **Progressive JPEG in Facebook for iOS [Jan 2015]:**
  - Before: the app fetched a small and a full-size image in parallel and cached several sizes per photo.
  - After: one PJPEG per photo (one URL, one connection, fewer disk files), rendered in three passes: pixelated, "almost perfect to the naked eye", then full.
  - iOS had no built-in progressive rendering, so Facebook built its own. WebP was rejected because it lacks progressive rendering. The trade-off is more CPU from repeated decodes.
  - A/B result: **about 10 % less data** and a **good image 15 % faster**.
  - Source: [Engineering at Meta](https://engineering.fb.com/2015/01/28/ios/faster-photos-in-facebook-for-ios/).
- **Preview photos, about 200 bytes in the GraphQL response [Aug 2015]:**
  - Cover photos were often about 100 KB, on 2G links as slow as **32 KB/s**, and needed two sequential requests (GraphQL for the URL, then the CDN).
  - Fix: a ≤42×42 JPEG at a fixed Q20 with fixed Huffman tables, stored on the client. The server sends only a version byte, width, height and about 200 bytes of payload inside the GraphQL reply. The client adds the JPEG header, decodes, applies a Gaussian blur and scales it up.
  - Result: profile and page loads on slow connections about **30 % faster**, with a preview immediately on fast connections.
  - Source: [Engineering at Meta](https://engineering.fb.com/2015/08/06/android/the-technology-behind-preview-photos/).
- **"Building for All Connectivity", News Feed [Oct 2015]:**
  - open-sourced **Network Connection Class** to estimate connection speed;
  - fewer videos and more text/photos on slow connections;
  - more stories and photos prefetched while reading on slow connections;
  - "we will first download the story you're currently looking at";
  - progressive JPEG;
  - previously downloaded stories shown when connectivity is near zero, instead of a blank screen;
  - already-seen stories never re-downloaded, but likes/comments/deletions refreshed.
  - No numbers were given.
  - Source: [Meta Newsroom](https://about.fb.com/news/2015/10/news-feed-fyi-building-for-all-connectivity/).
- **Facebook Lite [Mar 2016]:**
  - APK under 1 MB;
  - one persistent custom-protocol TLS-over-TCP connection per session, because 2G connection setup "can take multiple seconds";
  - the server knows the exact screen size and density and sends images at exactly that size and a chosen JPEG quality, rather than the few CDN sizes;
  - large images are chunked;
  - shared-dictionary compression (LZMA2 down, DEFLATE up), with diffs so only changed parts of a screen are sent;
  - 100 M MAU within 9 months.
  - Source: [Engineering at Meta](https://engineering.fb.com/2016/03/09/android/how-we-built-facebook-lite-for-every-android-phone-and-network/).
- **QUIC/mvfst in the Facebook app [Oct 2020]:**
  - Dynamic GraphQL over QUIC vs HTTP/2: **−6 % request errors, −20 % tail latency, −5 % response header size**.
  - Video: **up to 22 % better mean time between rebuffering, −8 % video request errors, −20 % stalls**, with larger gains on poorer networks in emerging markets.
  - Lessons: the app decided **how many image/video requests to issue** from how long a text request took. Those thresholds were tuned for TCP, so the app "requested too much at once" and **News Feed loaded more slowly**.
  - Bandwidth estimators overestimated bandwidth on QUIC, which caused video stalls. A fixed HTTP/2 flow-control limit tuned for TCP also performed poorly.
  - Source: [Engineering at Meta](https://engineering.fb.com/2020/10/21/networking-traffic/how-facebook-is-bringing-quic-to-billions/).
- **Zero protocol [2017]**, QUIC-style 0-RTT over TCP: **−41 % connection latency, −2 % total request time** — [Engineering at Meta (search snippet)](https://engineering.fb.com/networking-traffic/building-zero-protocol-for-fast-secure-mobile-connections/).
- Meta reported (search snippet) that more than 75 % of its internet traffic uses QUIC/HTTP/3, and a 2026 post on QUIC for Instagram Live ingest exists — [Engineering at Meta, Oct 2026](https://engineering.fb.com/2026/10/12/video-engineering/shipping-media-over-quic-at-meta-scale-for-instagram-live-ingest/) (not fetched; ingest is upload, so low relevance).
- **Messenger "Lightspeed" for iOS [Mar 2020]:**
  - Startup was **2× faster** and the app **one-fourth the size** (about 130 MB at peak to about 30 MB).
  - Core code went from 1.7 M to 360 k lines.
  - Rendering, threading and similar work was handed to the OS (system frameworks), with internal tests on production data.
  - Sources: [Meta Newsroom](https://about.fb.com/news/2020/03/faster-smaller-simpler-messenger/), [VentureBeat](https://venturebeat.com/business/facebook-debuts-lighter-more-responsive-messenger-app-for-ios/).

### Inferences
- **Viewport-sized image + queue prioritisation + fast retries:** **YES**. This is the closest published analogue to the report's fixes 2, 3 and 1, and it is the only one with a big measured number (about 90 % fewer slow/failed image-load reports). It is strong evidence for prioritising the scheduler and retry work.
- **Too many requests at once:** **YES**, as a lesson. Facebook found that firing too many media requests at once made the feed slower, which is the same failure mode diagnosed in the report (32 downloads sharing one weak link).
- **Progressive JPEG on iOS:** **YES**. Pinterest already serves progressive JPEGs (per the earlier report), and `CGImageSourceCreateIncremental` exists in ImageIO. The trade-off Facebook reports is extra CPU from repeated decodes, which matters on an A9 iPhone 6s, so render at most 2–3 passes, as Facebook did.
- **200-byte preview in the API response:** **NO** as designed, because it needs server cooperation. A client analogue is to show the smallest already-cached variant, or Pinterest's dominant colour, while the right size loads. That is inference, not a measured result.
- **Connection-class-based quality:** **PARTIAL**. The app can measure its own throughput or use `NWPath.isConstrained`/`isExpensive` and pick 236x vs 345x, but it cannot change the CDN's JPEG quality.
- **QUIC:** **PARTIAL**. URLSession on iOS 15 already speaks HTTP/3 to hosts that advertise it. The app cannot tune congestion control, 0-RTT or flow control.
- **Lightspeed:** **mostly N/A**. The lesson "use the OS frameworks, ship less code" is already the app's approach (no third-party libraries).

### Gaps
- No Facebook source with numbers for Network Connection Class's effect on image quality was found. The 2015 post gives none.
- "2G Tuesdays" (Facebook's practice of throttling employees to 2G) was not verified with a primary source in this session.
- Spectrum (Facebook's image *upload* pipeline) was not researched in depth. It is about producing images on upload, so it is low relevance for download speed.
- Fresco's ideas (memory/disk cache tiers, progressive rendering) were not fetched. The 2014 and 2015 posts cover the overlapping parts.

## Twitter/X: Twitter Lite, image fidelity cap, data saver

### Takeaway
Twitter's measurable wins:
- smaller images by default, which saved up to 40–70 % of timeline data;
- capping image resolution at 2× on 3× screens;
- caching views for instant repeat visits: returning users booted in under 3 s, and p99 time-to-interactive fell 50 %.

### Cited Findings
- **Twitter Lite PWA [2017]:**
  - **+65 % pages per session, +75 % Tweets sent, −20 % bounce rate**;
  - first load under 5 s on 3G for most devices; returning users under 3 s;
  - **−50 % p99 time-to-interactive** and −30 % average load time for logged-in users;
  - images optimised to cut data "by as much as 70 %" while scrolling;
  - smaller media by default, cached data wherever possible, and a data-saver mode letting users choose when media downloads;
  - current views, feed updates, notifications and messages cached for near-instant repeat visits.
  - Source: [web.dev case study](https://web.dev/case-studies/twitter).
- **Conflicting saving figure:** Twitter's own engineering post reportedly says images were optimised to cut data "by as much as **40 %**" while scrolling, and that Data Saver replaces images with a small blurred preview until tapped. Launch coverage quoted a PM saying data use drops "some **70 percent** on average" with the saver on — [Twitter blog (search snippet; the page returned 403)](https://blog.x.com/engineering/en_us/topics/open-source/2017/how-we-built-twitter-lite), [Fortune](https://dc.fortune.com/2017/04/06/twitter-lite-launch/). The 40 % appears to refer to default image optimisation and the 70 % to Data Saver; no source reconciles them.
- **Capping image fidelity at 2× [May 2019]:** from January 2019, iOS, Android and web clients choose image variants as if the screen were 2×, even on 3× screens, because a 3× image looks the same but costs much more data — [Twitter Engineering (search snippet; 403 on fetch)](https://blog.x.com/engineering/en_us/topics/infrastructure/2019/capping-image-fidelity-on-ultra-high-resolution-devices). A secondary analysis claims about 33 % faster and about 1/3 less data on ultra-high-resolution devices — [Andrea Verlicchi](https://www.andreaverlicchi.eu/capping-image-fidelity-2x-minimize-loading-time/) (secondary, not Twitter's own number).
- In 2021 Twitter added *opt-in* 4K image viewing under "Data usage" settings, keeping high fidelity behind a user preference — [MacRumors](https://www.macrumors.com/2021/04/21/twitter-4k-image-support-ios/).

### Inferences
- **2× cap:** **YES**. It is not needed on the iPhone 6s (a 2× screen), but it supports the report's choice of 345x over 474x, which on a 2× screen is effectively a 3×-sized request.
- **Data Saver with blurred previews until tap:** **PARTIAL**. The app could show 236x, blurred or not, under Low Data Mode and load sharp images on tap or settle. It cannot get a server-made tiny preview.
- **Cache current views for instant repeat visits:** **YES**. This is the same lesson as the report's fix 7, cache-first.

### Gaps
- No published Twitter/X material on native-iOS timeline prefetch logic or network-aware image quality with numbers was found. No X engineering posts from 2023–2026 on feed loading were found.

## Uber, Snap, TikTok, Reddit, LinkedIn, Airbnb, Telegram: QUIC, preloading, cold start, ML prediction

### Takeaway
On lossy cellular links the published consensus is:
- QUIC/HTTP3 cuts tail latency 10–30 % (Uber), 20 % (Facebook) and 6–20 % (Snap), with the biggest gains on the worst networks;
- preloading or pre-rendering the next video's first part is what makes video start "instantly": TikTok's first frame came 41 % faster;
- trimming payloads and rewriting the feed gave Reddit only about 10–12 % TTI.

### Cited Findings
- **Uber QUIC [May 2019]:**
  - India TCP baseline: RTT p50/p75/p95/p99 = **350/425/725/2300 ms**; 3.5 % of packets retransmitted (up to **7 %** in congested places such as stations and airports); 45 % of connections saw at least one loss; retransmission delay p95/p99 = 15 s / 28 s.
  - Moving TCP termination closer to users (PoPs) "did not provide a significant performance improvement", because the loss is on the last-mile cellular hop.
  - QUIC via Cronet (on iOS through NSURLProtocol) cut latencies **~50 % across p50–p99** against an in-house proxy, and **10–30 % at the tail** against Google Cloud LB-terminated TCP (p99: −15 % / −20 %).
  - Production: about 80 % of sessions used QUIC for all requests.
  - Source: [Uber Engineering](https://www.uber.com/blog/employing-quic-protocol/).
- **Snap QUIC [Jun 2021]:**
  - **p90/p99 network latency −6–20 %, network errors −3–8 %**, with bigger gains in regions with worse networks and farther from servers;
  - p90 connection setup was "up to 300 ms" before;
  - connection migration on Android raised request success during a Wi‑Fi loss by **20 %** (iOS migration listed as future work);
  - faster loss detection allows faster retries and a better loading UI;
  - also: smaller requests and responses, less unnecessary sync, and media CDNs closer to users.
  - Source: [Snap Engineering](https://eng.snap.com/quic-at-snap).
- **Snap "performance as a feature":** focuses on p90 tail latency with production tracing and p90 guardrails on critical flows — [Snap Engineering](https://eng.snap.com/performance_as_a_feature) (search snippet).
- **TikTok on Android [Aug 2022]:** a pool of media-player instances, plus **preloading** (loading the next video ahead) and **pre-rendering** (rendering its first frame ahead). Result: **first frame 41 % faster, lag chance −27 %**, from combined changes — [Android Developers Blog](https://android-developers.googleblog.com/2022/08/precise-improvements-how-tiktok-enhanced-its-social-experience-on-android.html).
- **TikTok Mini Drama Player docs [updated Nov 2026]:** prefetch media info when a card appears or is approached. Preload the *first part* of upcoming episodes into an in-memory cache, so a preloaded play skips the network and the first frame comes sooner. Add preconnect/DNS prefetch, and measure startup on target devices — [TikTok for Developers](https://developers.tiktok.com/doc/mini-drama-player-optimize-startup).
- **Research on preloading [2026 preprint, not ByteDance]:** a generative-model preloader claims **>31 % fewer stalls and less wasted bandwidth** than existing strategies. It is an unverified research prototype — [arXiv 2602.09484](https://arxiv.org/pdf/2602.09484v1).
- **Reddit feed rewrite [2023–2024]:** server-driven feed UI, legacy Obj‑C replaced with Swift, and unneeded data removed from responses. Home feed loaded **12 % faster** — [InfoQ, Sep 2023](https://www.infoq.com/news/2023/09/reddit-feed-server-driven-ui). Reddit's own post gives iOS Time-to-Interact **1800 ms → 1590 ms (≈10–12 %)** and names large response payloads as a problem — [r/RedditEng mirror, Apr 2024](https://reddit.birdcat.cafe/r/RedditEng/comments/1btowiw/rewriting_home_feed_on_android_ios) (mirror; fetch returned 403, so the figures come from the search snippet).
- **LinkedIn [2019; 2022]:**
  - Members were classified as fast/average/slow networks from real-user data, with a deep-learning model predicting each connection's quality.
  - Slow-network members gained the most from speed work, and sessions and unique members rose with speed. The "average" class did not show proportional session growth, which the authors attributed to members not preferring the lighter experience.
  - Source: [LinkedIn Engineering, Jun 2019](https://www.linkedin.com/blog/engineering/feed/understanding-network-quality-the-rise-of-customized-content-de).
  - In 2022 a TensorFlow.js model predicted performance quality and **set the resolution of all feed images server-side** for that user, instead of always sending low-res images — [TensorFlow Blog, Mar 2022](https://blog.tensorflow.org/2022/03/how-linkedin-personalized-performance.html).
- **Airbnb:**
  - Web: a *delayed, staggered, cancelable* image preloader for listing carousels. It waits until a listing is about half visible, then preloads the next image after a short delay if the user is still looking — [Airbnb Engineering](https://medium.com/airbnb-engineering/building-a-faster-web-experience-with-the-posttask-scheduler-276b83454e91).
  - Android: the "Page Performance Score" includes **RCLT**, how long a user sees a placeholder before rich media appears. Its levers are smaller images, better caching, formats, and scheduling off-screen loads — [Airbnb Engineering](https://medium.com/airbnb-engineering/airbnbs-page-performance-score-on-android-f9fd5e733e).
  - No numbers were captured from either.
- **Telegram:** the MTProto API defines `photoStrippedSize`, a "low-resolution compressed JPG payload" shipped inline with photo metadata. Clients rebuild a full JPEG from the stripped bytes; gotd's `Expand` is "based on tdesktop implementation". This is the same idea as Facebook's 200-byte previews — [Telegram API docs](https://core.telegram.org/constructor/photoStrippedSize), [gotd/td thumbnail](https://pkg.go.dev/github.com/gotd/td@v0.70.1/telegram/thumbnail).

### Inferences
- **QUIC/HTTP3:** **PARTIAL**. Every published result above came from apps that control both client stack (Cronet) and edge. The pins app can only let URLSession use HTTP/3 where Pinterest's CDN advertises it. The earlier report found that it does, and that Pinterest itself moved image traffic to HTTP/3. Expected benefit: tail latency (p90/p99) on lossy links, not median. That is exactly the "wait 10 s" tail, but measure it, because Facebook found TCP-tuned app heuristics misbehave on QUIC.
- **Video: preload only the first chunk of the next or visible video, keep one player and pre-render the first frame:** **YES**. AVFoundation offers `AVPlayerItem.preferredForwardBufferDuration`, a preroll and a single reused `AVPlayer`/`AVQueuePlayer`. Preload only on Wi‑Fi or when not `isConstrained`, following Instagram's data-saver result.
- **Airbnb's delayed, staggered, cancelable preload of carousel images:** **YES**. It directly fixes the report's finding that carousel tiles load both neighbouring photos immediately ([Carousel.swift:193-212] in the earlier report).
- **ML/RUM-predicted network quality (LinkedIn):** **PARTIAL**. A tiny client version is feasible: an exponential moving average of measured tile throughput, as Facebook's Network Connection Class did, choosing 236x vs 345x. It stays on-device and needs no ML.
- **Payload trimming / server-driven UI (Reddit, Facebook Lite):** **NO**, since the app cannot change Pinterest's JSON. Reddit's gain was only about 10–12 % even with full control, which supports the earlier report's view that JSON slimming is not the main lever.

### Gaps
- **Lyft, Spotify, Tumblr, Flickr:** no feed or network-speed posts with measured results were found within this session's search budget. Not covered.
- **Uber's per-region production QUIC numbers** are only in a figure image that could not be read.
- **TikTok/ByteDance main-feed first-frame internals and iOS-specific figures:** no ByteDance engineering post was found.
- The exact header bytes of Telegram's stripped-thumbnail format were not confirmed.
- Snap's iOS networking stack (Cronet vs URLSession) is not stated in the post.

## Common patterns: what consistently produced the biggest perceived-speed gains on weak networks, and what did not

### Takeaway
Across Facebook, Instagram, Twitter, TikTok, Uber and Snap, the biggest measured gains on weak networks came from:
1. fetching the right-sized image, once, with the visible item first and fast retries (Facebook: about 90 % fewer slow/failed image loads);
2. showing *something* immediately: cached feed, tiny preview or progressive scan (Facebook previews 30 % faster on slow links; PJPEG 15 % faster to a good image; Twitter returning users under 3 s);
3. preloading only what is next, not everything (TikTok first frame 41 % faster; Instagram disabled video prefetch on cellular);
4. QUIC for tail latency (10–30 %).

Payload trimming and big rewrites gave smaller gains (Reddit about 10–12 %). Over-aggressive prefetch and "request everything at once" made things worse (Facebook QUIC lesson; Meta low-end preload regressions).

### Cited Findings
- Visible item first and no stuck queues, with fast retries and viewport-sized images: about 90 % fewer slow/failed image-load reports — [Meta 2014](https://engineering.fb.com/2014/06/19/android/improving-facebook-on-android/); "first download the story you're currently looking at" — [Meta 2015](https://about.fb.com/news/2015/10/news-feed-fyi-building-for-all-connectivity/).
- Too many concurrent media requests made News Feed slower — [Meta 2020](https://engineering.fb.com/2020/10/21/networking-traffic/how-facebook-is-bringing-quic-to-billions/).
- Aggressive preloading hurt memory and scroll smoothness on low-end phones, so preloading was paused under device stress — [Android Developers Blog 2026](https://android-developers.googleblog.com/2026/03/instagram-and-facebook-deliver-instant.html).
- Instant placeholder from the API response: about 30 % faster slow-link loads — [Meta 2015](https://engineering.fb.com/2015/08/06/android/the-technology-behind-preview-photos/); Telegram's `photoStrippedSize` is the same pattern — [Telegram](https://core.telegram.org/constructor/photoStrippedSize).
- Progressive JPEG: −10 % data, good image 15 % faster — [Meta 2015](https://engineering.fb.com/2015/01/28/ios/faster-photos-in-facebook-for-ios/).
- Cache-first: Instagram web feed +2.5 % and stories +11 % display-done — [Instagram 2019](https://instagram-engineering.com/making-instagram-com-faster-part-3-cache-first-6f3f130b9669); Twitter Lite returning users under 3 s — [web.dev](https://web.dev/case-studies/twitter); Facebook shows cached stories at near-zero connectivity — [Meta 2015](https://about.fb.com/news/2015/10/news-feed-fyi-building-for-all-connectivity/).
- Smaller images by default, with full quality as an opt-in setting: Twitter up to 40–70 % data saved — [web.dev](https://web.dev/case-studies/twitter); 2× cap — [Twitter 2019](https://blog.x.com/engineering/en_us/topics/infrastructure/2019/capping-image-fidelity-on-ultra-high-resolution-devices); Instagram high-res media "only on Wi‑Fi" default — [Instagram via mirror](https://enggist.vercel.app/post/1b251978-720d-4df4-8824-2d6365e5e8b1).
- Preload the next video's first part and pre-render its first frame: TikTok first frame 41 % faster — [Android Developers Blog 2022](https://android-developers.googleblog.com/2022/08/precise-improvements-how-tiktok-enhanced-its-social-experience-on-android.html).
- QUIC tail-latency gains: Uber 10–30 %, Facebook 20 %, Snap 6–20 % — [Uber](https://www.uber.com/blog/employing-quic-protocol/), [Meta](https://engineering.fb.com/2020/10/21/networking-traffic/how-facebook-is-bringing-quic-to-billions/), [Snap](https://eng.snap.com/quic-at-snap).
- What did not matter much:
  - Edge PoPs closer to users barely helped TCP on cellular — [Uber](https://www.uber.com/blog/employing-quic-protocol/).
  - Payload trimming plus a feed rewrite gave about 10–12 % TTI — [InfoQ/Reddit](https://www.infoq.com/news/2023/09/reddit-feed-server-driven-ui).
  - LinkedIn's daily variance in one experiment ranged from +5 % to −2 %, and the lighter experience did not lift sessions for "average" networks — [LinkedIn 2019](https://www.linkedin.com/blog/engineering/feed/understanding-network-quality-the-rise-of-customized-content-de).

### Inferences
The ranked catalogue below is for a small UIKit iOS 15 app on an iPhone 6s, which cannot change the API or CDN. All rankings and expectations here are inference, built from the measured results above.

1. **Visible-first image queue with limited concurrency, fast retry and cancel-far-away.** **YES**, via URLSession plus an OperationQueue/actor. Best evidence: Facebook's about 90 % fewer slow/failed loads, and Facebook's lesson that too many requests at once slowed the feed. This matches the earlier report's fixes 1 and 2.
2. **One right-sized image per tile, never re-fetched at another size.** **YES**. Evidence: Facebook viewport sizing; Facebook PJPEG replacing a "small + big" pair with one image (−10 % data); Twitter's 2× cap. This matches fix 3.
3. **Show cached or old content first and merge new content without blanking.** **YES**. Evidence: Instagram (+2.5 % / +11 %), Twitter Lite (returning users under 3 s), Facebook (cached stories at near-zero connectivity). This matches fix 7.
4. **Progressive rendering of JPEG scans, at most about 3 passes.** **YES**, via ImageIO incremental decode. Evidence: Facebook iOS showed a good image 15 % faster, with a CPU cost on old phones. This matches fix 8.
5. **Network-aware choices.** **YES**, with `NWPathMonitor` `isExpensive`/`isConstrained` plus a measured throughput moving average:
   - smaller tiles and no video prefetch on cellular or Low Data Mode;
   - deeper prefetch on Wi‑Fi;
   - high-res only on Wi‑Fi or on tap.
   - Evidence: Instagram Data Saver, Facebook connection class, Twitter data saver.
6. **Video: one reused player; preload only the first seconds of the visible or next video, on Wi‑Fi; start after scrolling pauses.** **YES**. Evidence: TikTok (−41 % first frame), Instagram (video prefetch disabled on cellular), Meta (Newsfeed preloads only the in-view video).
7. **Delayed, staggered, cancelable carousel preloading.** **YES**. Evidence: Airbnb.
8. **HTTP/3.** **PARTIAL**: client opt-in only. Evidence: 10–30 % tail improvements elsewhere, but all with server and stack control. Measure before relying on it.
9. **Placeholder from the API itself.** **NO**, as Facebook and Telegram did it. The fallback is the dominant colour already in Pinterest's JSON, or any smaller cached copy.
10. **Custom protocol, server-sized images, shared-dictionary compression (Facebook Lite), server-driven UI (Reddit), ML server-side resolution (LinkedIn).** **NO**, since the app owns no server.

### Gaps
- No source measured these techniques on an iPhone 6s-class device or on iOS 15 specifically. All copyability judgements are inferences from API availability, not tests.
- Few 2023–2026 posts publish hard numbers. Most recent material (Meta Media3 2026, LinkedIn 2022, Reddit 2024) is qualitative or modest, so the strongest measured evidence is 2014–2021.
- No source was found quantifying how much "request prioritisation" alone (separate from sizing and retries) contributes. Facebook's 90 % figure bundles several changes.
