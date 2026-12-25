# What Pinterest itself (and unofficial Pinterest clients) did to make feeds and pictures load fast

Research notes, 25 Dec 2026. Scope: Pinterest Engineering publications, Pinterest talks, and open-source unofficial clients and frontends. The earlier report (`reports/Pins iPhone loading speed and bugs.md`) already covers: about 70 % of iOS image traffic on HTTP/3 (2023), progressive-JPEG-only tiles on i.pinimg.com, the unlisted 345x size, `dominant_color` in the JSON, `field_set_key` ignored on search, and page size as the only server-time lever. These notes do not repeat those points.

**How the sources were reached:**
- **Medium was blocked.** Direct fetches of medium.com/pinterest-engineering returned HTTP 403. Mirror sites and a Firecrawl scrape of the same Medium URLs were both refused by this session's permission policy, so I did not try again.
- **Search summaries stand in for most Pinterest posts.** Most Pinterest-authored facts below therefore come from search-engine summaries that quote those posts, not from a full read. Each one is marked **(via search summary)**.
- **Pages read in full:** gallery-dl's Pinterest extractor source, Binternet's `search.php`, the PINRemoteImage README, Tim Kadlec's notes on Pinterest's Perfmatters 2018 talk, and Pinterest's April 2026 community repost on perceived latency.
- **One host was unreachable.** blog.quastor.org is outside this session's allowed network, so the Quastor video summary is also known only through search snippets.

---

## Q1. Which techniques has Pinterest Engineering published, with what measured results and in which year?

### Takeaway
Pinterest's published wins come from a few repeated moves:
- **Measure what the user waits for, not what the server does.** This is the "Pinner Wait Time" metric, later "Visually Complete".
- **Remove round trips.** Reuse feed data on the pin page (60 % faster closeup on Android), embed video manifests in the API response (about 37 % lower p90 video start on iOS), and open the video connection early.
- **Fetch only the images needed, at the right size.** This cut page bytes by 60 % on web.
- **Use a faster transport.** Cronet + HTTP/3 improved image round-trip time and reliability.
- **Cut JavaScript and cache aggressively on the PWA.** Time to interactive went from 23 s to 5.6 s, with large engagement gains.

I found no Pinterest publication on WebP, AVIF or JPEG XL experiments, on dominant-color placeholders, on iOS cold start, or on multi-CDN routing.

### Cited Findings

**Measurement: Pinner Wait Time (PWT) and Visually Complete (2016–2026)**
- **PWT (2018 talk).** Pinterest defines Pinner Wait Time as the load time of the slowest piece of critical content on a page, because it tracked engagement better than generic metrics. They track the 90th percentile of PWT. — [Tim Kadlec, notes on Pinterest's Perfmatters 2018 talk](https://timkadlec.com/remembers/2018-03-27-notes-on-making-pinterest-fast-at-perfmatters/)
- **Regression tooling (2018 talk).**
  - "Perf Watch" runs several hundred tests per critical page (home feed, pin closeup, search) and flags builds whose PWT moves more than a threshold.
  - "Perf Detective" bisects commits to find which one caused a regression.
  - Each optimization was A/B tested for both speed and engagement, broken down by user type and country.
  — [Tim Kadlec 2018](https://timkadlec.com/remembers/2018-03-27-notes-on-making-pinterest-fast-at-perfmatters/)
- **Backbone → React (about 2016).**
  - Performance up about 20 % and engagement up 10–20 %.
  - On logged-out pages: performance up 30 %, signups up 15 %, SEO traffic up 10 %, logins up 5–7 %.
  — [Tim Kadlec 2018](https://timkadlec.com/remembers/2018-03-27-notes-on-making-pinterest-fast-at-perfmatters/)
- **Android PWT.** Pinterest defined a PWT for every main action (loading the home feed, opening a pin closeup, searching) and found Android consistently slower than other platforms. A regression alert threshold of 100 ms was used. Unchecked regressions could have added at least 3 s of wait time in aggregate. (via search summary) — [Four lessons in making Pinterest faster on Android (Pinterest Eng., c. 2018; date not confirmed because the page was blocked)](https://medium.com/pinterest-engineering/four-lessons-in-making-pinterest-faster-on-android-5a3c69c045af)
- **"Visually Complete" (2025/2026).** This is user-perceived latency: the time from a user action until all visible content, explicitly including **images**, videos and text, is rendered.
  - It is built into a shared base screen class (`BaseSurface`). Components implement `PerfImageView`, `PerfTextView` and `PerfVideoView`, and the base class walks the visible view tree to see when every component has finished rendering.
  - It covers 60+ Android surfaces, including Home Feed and Search, and is being extended to iOS and web.
  - No before/after latency or engagement numbers are given.
  — [Pinterest community repost, 27 Apr 2026](https://community.pinterest.biz/t/developers-corner-measuring-speed-at-scale-across-pinterest/44916.md); original post: [Performance for Everyone (Pinterest Eng.)](https://medium.com/pinterest-engineering/performance-for-everyone-21a560260d08). Implementing one such metric takes about two engineer-weeks on Android (via search summary).
- **Web metric (2017).** The 2017 web definition of "user perceived wait time" is the time from typing or clicking a URL until the visible part of the page is rendered. (via search summary) — [Driving user growth with performance improvements (Pinterest Eng., 2017)](https://medium.com/pinterest-engineering/driving-user-growth-with-performance-improvements-cfc50dafadd7)

**Removing round trips in the native apps**
- **Pin closeup 60 % faster on Android.** Pinterest stopped making a separate network call when a pin is opened and reused the pin data already returned in the feed response. (via search summary) — [Four lessons… Android (Pinterest Eng., c. 2018)](https://medium.com/pinterest-engineering/four-lessons-in-making-pinterest-faster-on-android-5a3c69c045af)
- **About 30 ms off Android cold start.** Reflective Gson type adapters were replaced with compile-time-generated ones. (via search summary) — [Four lessons… Android](https://medium.com/pinterest-engineering/four-lessons-in-making-pinterest-faster-on-android-5a3c69c045af)

**Images**
- **60 % fewer bytes per web page (2017, web).** Pinterest audited every requested image with two questions: is it needed at all, and is it fetched at the optimal size? Those two changes together cut the bytes needed to display a page by 60 %. (via search summary) — [Driving user growth with performance improvements (Pinterest Eng., 2017)](https://medium.com/pinterest-engineering/driving-user-growth-with-performance-improvements-cfc50dafadd7)
- **Progressive pin images on the PWA (2017).** The PWA case study says pin images are served as progressive JPEGs, which sharpen with each scan. (via search summary) — [A Pinterest PWA Performance Case Study (Addy Osmani, 2017)](https://medium.com/dev-channel/a-pinterest-progressive-web-app-performance-case-study-3bd6ed2e6154)
- **Pinterest's own iOS image library (PINRemoteImage, still maintained, iOS 12+).** README read in full. It provides:
  - Progressive JPEG rendering that blurs each partial scan before showing it (`pin_updateWithProgress = true`).
  - Images decoded off the main thread.
  - Merged duplicate requests: the same URL downloads and decodes once.
  - An answer on the calling thread, with no extra hop, when the image is already in the memory cache.
  - A memory cache limited by pixel count (example: `600*scale * 600*scale * 100`, about one hundred 600×600 images), plus example disk limits of 50 MB and 30 days.
  
  The README describes no bandwidth-based quality switching and no prefetch API. — [PINRemoteImage README](https://raw.githubusercontent.com/pinterest/PINRemoteImage/master/README.md)
- **ImageCon 2018 (Ryan Cooke, Pinterest).** He recommends proven image libraries (PINRemoteImage on iOS; Glide, Picasso or Fresco on Android). He says good prefetching and caching has a big impact, and that with clever prefetching users see placeholders less and less. No numbers are given. (via search summary) — [Cloudinary ImageCon 2018 speaker post](https://cloudinary.com/blog/imagecon_2018_speaker_ryan_cooke_pinterest_on_delivering_a_better_mobile_experience)

**Network transport**
- **HTTP/3 with Cronet (2023).**
  - Pinterest's iOS images and API traffic go through Cronet + HTTP/3, with about 70 % of iOS image traffic on HTTP/3 at the time.
  - Pinterest reports that HTTP/3 with Cronet improved round-trip latency and reliability. The numbers are only in a chart ("Figure 4") that the search text does not include.
  - The Android evidence in the post is a video-startup metric.
  - The work began in 2021 and was finished in early 2023.
  
  (via search summary) — [Pinterest is now on HTTP/3 (Pinterest Eng., 2023)](https://medium.com/pinterest-engineering/pinterest-is-now-on-http-3-608fb5581094); [secondary summary of the journey](https://medium.com/@roopa.kushtagi/pinterests-transition-to-http-3-a-boost-in-performance-and-reliability-b6496384d0b7)

**Video start-up**
- **Manifests embedded in the API response (about 2024).** On iOS, an HLS video needs several playlist requests before playback can start. Pinterest removed those round trips by putting the manifests directly in the API response. Android and iOS both shipped this. To keep API latency down, a memcache layer caches the most popular manifests. (via search summary) — [Improving ABR Video Performance at Pinterest (Pinterest Eng.)](https://medium.com/pinterest-engineering/improving-abr-video-performance-at-pinterest-f0ea47a6d4fc)
  - **Result:** p90 video start time on iOS fell by **36.7 %**, and the share of users waiting more than 1 s for a video to start fell by **12.3 %**. These figures come from a secondary summary and are not confirmed in Pinterest's own text, which says only "significant improvement… particularly in startup latency". — [Quastor summary (unreachable here; seen via search)](https://blog.quastor.org/p/how-pinterest-optimized-video-playback); [ScaleEngineer summary](https://scaleengineer.com/blog/how-pinterest-improved-abr-video-performance)
- **Android player:**
  - At app launch, the app sends an early HTTP HEAD request to open (warm) the video connection before any video URL is known, so the first playback reuses that connection.
  - Much shorter initial buffer durations cut start time, at the cost of a slightly higher rebuffer rate.
  
  (via search summary) — [Improving the Player on Android (Pinterest Eng.)](https://medium.com/pinterest-engineering/improving-the-player-on-android-8b7faf9009cf)
- **iOS native video.** On cellular, Pinterest sets a lower `preferredPeakBitRate` so the first segments load faster and use less data. (via search summary) — [Building native video Pins (Pinterest Eng.)](https://medium.com/pinterest-engineering/building-native-video-pins-7ff89ad3ec33)
- **Other video posts found but not read:** [Optimizing video playback performance](https://medium.com/pinterest-engineering/optimizing-video-playback-performance-caf55ce310d1) and [Improving GIF performance on Pinterest](https://medium.com/pinterest-engineering/improving-gif-performance-on-pinterest-8dad74bf92f1).

**Progressive Web App (2017–2018)**
- **Speed (2017).** Measured on average Android hardware over slow 3G:
  - Time to interactive: 23 s → 5.6 s.
  - First meaningful paint: 4.2 s → 1.8 s.
  - Repeat visits with the service worker caching core assets: time to interactive 3.9 s.
  
  The case study also covers route-based code splitting and service-worker precaching of the vendor bundle, entry bundle and top routes. (via search summary) — [Osmani, A Pinterest PWA Performance Case Study (2017)](https://medium.com/dev-channel/a-pinterest-progressive-web-app-performance-case-study-3bd6ed2e6154)
- **Engagement (2017).** Time spent up 40 %, user-generated ad revenue up 44 %, core engagements up 60 %. (via search summary) — [Osmani 2017](https://medium.com/dev-channel/a-pinterest-progressive-web-app-performance-case-study-3bd6ed2e6154)
- **One-year retrospective (2018).** Session length up 296 %, pins seen up 401 %, likelihood to save a pin up 295 %. This measures something different from the 2017 numbers, so the two sets are not comparable. (via search summary) — [A one year PWA retrospective (Pinterest Eng., 2018)](https://medium.com/pinterest-engineering/a-one-year-pwa-retrospective-f4a2f4129e05)
- **JavaScript size (unconfirmed).** The 650 KB → 150 KB figure for core JavaScript appears only in secondary blogs such as Tigren, not in a primary source I could read. — [Tigren](https://old.tigren.com/blog/?p=53791)

**iOS feed loading (third party, not verified)**
- A Product Science page claims it analysed Pinterest's iOS feed loading and found a visual-performance improvement. The page now returns 404, so neither the details nor any numbers could be checked. — [productscience.ai (404)](https://www.productscience.ai/case-studies/pinterest-ios)

### Inferences
These are suggestions for the unofficial client, drawn from the findings above.
- **Pin page from feed data.** The 60 % Android closeup win carries over directly. Open the pin page instantly from the pin object already in the grid (image URL, size, title, `dominant_color`, `videos.video_list`). Load the extra pin details in the background instead of blocking on them. This is the closest copy of a measured Pinterest win.
- **Video start.** Manifest embedding is Pinterest's server-side fix. The client equivalent:
  - Use the HLS/MP4 URLs already present in the feed JSON (`video_list`).
  - Prefetch the `.m3u8` playlist, and possibly the first segment, when a video cell becomes visible.
  - Send a HEAD request (or a tiny GET) at launch to warm the `v1.pinimg.com` and `i.pinimg.com` connections, as the Android player does.
  - Use a short initial buffer, and set `preferredPeakBitRate` low on cellular, as Pinterest's iOS work suggests.
- **Measurement.** Copy Pinterest's measurement model. Log "visually complete" per screen: the time from the user action until every visible tile's image has rendered. Track p90, not the average. That is the number the user feels as "waiting 10 seconds".
- **Image behaviour.** PINRemoteImage shows what Pinterest itself chose to ship on iOS: blurred progressive rendering, off-main-thread decoding, merged duplicate requests and a memory cache limited by pixel count. Nothing found suggests Pinterest switches to a lower JPEG quality on slow links. Its levers are image size and prefetching.
- **Fewer, right-sized images.** The 60 % byte cut (2017) supports the earlier report's 345x right-sizing recommendation, and also supports not loading images that will never be seen, such as carousel neighbours shown before any swipe.

### Gaps
- **Image formats.** No Pinterest Engineering post on WebP, AVIF or JPEG XL experiments was found. A search for "Pinterest WebP AVIF experiment" returned only generic format comparisons.
- **Dominant-color placeholders.** No Pinterest publication explaining the decision or measuring its effect was found.
- **iOS cold start.** No Pinterest post on iOS cold start, or measured iOS launch numbers, was found. Only the Android Gson figure of about 30 ms exists.
- **Feed precompute and CDN.** Nothing was found on home-feed precompute or caching for perceived speed, multi-vendor CDN routing, or the design of the image server (pinimg). These topics were not covered by any result in this pass.
- **Exact HTTP/3 numbers.** The round-trip times, reliability figures and Android video-startup numbers are only in charts in the blocked Medium post.
- **2017 headline numbers unconfirmed.** I recall that the 2017 "Driving user growth" post also reported a roughly 40 % drop in perceived wait time with about 15 % gains in SEO traffic and signups. This could not be confirmed from any page or summary seen in this session, so it is **not** a cited finding.
- **Android post date.** The exact year of "Four lessons… Android" could not be confirmed (believed to be about 2018).

---

## Q2. What did open-source unofficial Pinterest clients learn about fast endpoints, page sizes, image sizes and slow calls?

### Takeaway
Mature unofficial clients use Pinterest's internal `…/resource/<Name>Resource/get/` endpoints with a small set of headers. They paginate with `bookmarks` until a known end marker appears. They do not log in, and they send a **random csrftoken** cookie (gallery-dl). None of them implements retries, caching or size tuning.
- gallery-dl and Binternet both fetch `orig` images. They are built for downloading or privacy, not speed.
- Binternet asks for `page_size: 50` on search, and scraper guides use 25.

So for speed, the earlier report's own measurements (345x tiles, smaller first page) go beyond anything these projects do. Their useful lessons are protocol details: end markers, a fallback chain of file extensions, a video preference order, and which `field_set_key` each endpoint takes.

### Cited Findings

**gallery-dl Pinterest extractor (source read in full)** — [gallery-dl/extractor/pinterest.py](https://raw.githubusercontent.com/mikf/gallery-dl/master/gallery_dl/extractor/pinterest.py)
- **Endpoints.** All are called as `{root}/resource/{Name}Resource/get/`: `Pin`, `RelatedPinFeed`, `Board`, `Boards`, `BoardFeed`, `BoardSection`, `BoardSections`, `BoardSectionPins`, `BoardContentRecommendation`, `UserPins`, `UserActivityPins`, `BaseSearch`.
- **`field_set_key` per endpoint:**
  - `detailed` for Pin and Board.
  - `react_grid_pin` for BoardFeed.
  - `grid_item` for UserPins and UserActivityPins.
  - `profile_grid_item` for Boards.
- **Page size.** Only `Boards` sets `page_size` (25). Every other feed uses the server default.
- **Pagination.** The extractor reads `resource.options.bookmarks`. It stops when the bookmark is empty, equals `"-end-"`, starts with `"Y2JOb25lO"` (base64 for "cbNone"), or is missing. BoardFeed starts with `bookmarks: None`.
- **Images.** It uses `images.orig`. If that is missing, it builds `i.pinimg.com/originals/{h[0:2]}/{h[2:4]}/{h[4:6]}/{hash}.` and tries **jpg, then png, then webp**. For carousels it swaps `/{size}/` for `/originals/`. No smaller size is ever chosen.
- **Video.** Preference order is `V_HLSV4` → `V_HLSV3_WEB` → `V_HLSV3_MOBILE`, otherwise the widest video. `V_720P` (MP4) is kept as a fallback.
- **Headers.** `X-APP-VERSION`, `X-Pinterest-AppState: active`, `X-Requested-With: XMLHttpRequest`, `X-Pinterest-PWS-Handler: www/[username].js`, and `Sec-Fetch-*` set to `empty`, `cors`, `same-origin`. **The `csrftoken` cookie is a randomly generated token**, not one taken from a Pinterest page.
- **Redirects.** If a response was redirected, for example to a country domain, the API root switches to the final URL's root.
- **Errors.** There is no retry or rate-limit logic in the extractor. A 404 raises "not found", and any other status of 400 or above aborts.

**Binternet (privacy frontend in PHP; previously named "pinternet") — `search.php` read in full** — [Binternet search.php](https://raw.githubusercontent.com/Ahwxorg/Binternet/main/search.php); [repo](https://github.com/Ahwxorg/Binternet)
- **Request.** It calls `BaseSearchResource/get/` with `scope: "pins"`, `filter_genai: true`, `page_size: 50` and `source_url: /search/pins/?q=…&rs=typed`. No `field_set_key` is sent.
- **Method.** The first page is a GET with `?data=<json>`. Later pages are POSTs with `data=` in the body and `bookmarks: [bookmark]`.
- **Headers.** `x-pinterest-pws-handler: www/search/[scope].js`, `x-requested-with`, `x-pinterest-appstate: active`, a Referer, and a desktop Firefox User-Agent. `x-csrftoken` and the cookie are sent only once a token arrives in a `set-cookie` header.
- **Images and caching.** It shows `images.orig` only, with no thumbnails, and has no server-side caching.
- **Image proxy.** `image_proxy.php` serves only allow-listed `pinimg.com` and `pinterest.com` domains, using code borrowed from LibreX. The project was renamed to Binternet to comply with Pinterest's legal guidelines. — [image_proxy.php](https://github.com/Ahwxorg/Binternet/blob/main/image_proxy.php); [Codeberg repo](https://codeberg.org/ahwx/binternet)
- **Video proxying.** One fork says it also proxies video manifests and segments. — [dan1165/Binternet](https://github.com/dan1165/Binternet)

**Other frontends and scraper guides**
- **Pinless and Painterest.** Pinless and Painterest (NoJS) are other privacy frontends, and Painterest lists an image proxy. Their source was not read. — [pinless](https://github.com/bunk-im/pinless); [painterest](https://codeberg.org/thirtysix/painterest)
- **Scraper guides (2026).** They describe warming a session on the homepage, then calling `BaseSearchResource/get/` with `page_size` 25 and `bookmarks`, looping until the bookmark is `-end-`, and spacing out requests to avoid rate limits. (via search summary) — [Scrapfly: How to scrape Pinterest in 2026](https://scrapfly.io/blog/posts/how-to-scrape-pinterest); [SparkProxy guide](https://www.sparkproxy.io/blog/how-to-scrape-pinterest-data)

### Inferences
These are suggestions for the unofficial client.
- **End markers.** Treat a bookmark of `"-end-"` or one starting with `"Y2JOb25lO"` as the end of the feed. Do not count it as an error or keep retrying it. This avoids wasted calls at the end of a feed.
- **Random csrftoken.** A self-generated `csrftoken` cookie is accepted by gallery-dl's flow. That means the client may not need to download the 1.15 MB pinterest.com home page just to obtain a token (an expensive habit noted in the earlier report). This should be checked live before relying on it.
- **Saving originals.** gallery-dl's jpg → png → webp fallback for `originals/` matches the earlier report's "save original gives 403" bug. Copying that fallback chain is a proven fix.
- **Video choice.** Preferring HLSV4 with an MP4 (`V_720P`) fallback matches the established unofficial practice for video.
- **Page sizes.** Neither project tunes page size for speed: Binternet's 50 is the slow end (about 1.5 s of server time in the earlier report's measurements). A small first page and a larger later page remain this project's own idea, supported by its own measurements rather than by prior art.

### Gaps
- **pinterest-dl and py3-pinterest.** Their source was not read within the tool budget. Whether they use `field_set_key`, smaller page sizes or a mobile (`/v3/`) API is unknown.
- **Speed benchmarks.** No unofficial client publishes speed measurements. All their choices aim at correctness or privacy, not latency.
- **Pinterest's mobile API.** Nothing was found on whether Pinterest's mobile-app API (as opposed to the web `resource` API) is reachable without the app's signing, or faster.

---

## Q3. Which Pinterest talks (QCon, @Scale, Perfmatters, ImageCon) cover app performance?

### Takeaway
The talks that could be checked are about process: measure perceived wait, guard against regressions, and A/B test speed against engagement. Image advice amounts to "use a proven loader, prefetch, cache". None gives iOS image-pipeline numbers.

### Cited Findings
- **Perfmatters 2018** (Pinterest performance team). Topics: the PWT metric, Perf Watch and Perf Detective, A/B tests measuring both speed and engagement, and the Backbone → React numbers listed in Q1. — [Tim Kadlec notes](https://timkadlec.com/remembers/2018-03-27-notes-on-making-pinterest-fast-at-perfmatters/)
- **ImageCon 2018** (Ryan Cooke, Pinterest). Use PINRemoteImage on iOS and Glide, Picasso or Fresco on Android; prefetching and caching matter a lot. (via search summary) — [Cloudinary](https://cloudinary.com/blog/imagecon_2018_speaker_ryan_cooke_pinterest_on_delivering_a_better_mobile_experience)
- **QCon SF 2014**, "Building Pinterest's Mobile Apps": slides found but not read. — [slides PDF](https://qconsf.com/sf2014/system/files/presentation-slides/QConSF%20-%20Building%20Pinterest's%20Mobile%20Apps.pdf)
- **HeadSpin case study on Pinterest** (PDF): found but not read. — [HeadSpin PDF](https://info.headspin.io/hubfs/Customer%20Logos/Pinterest/HS-CaseStudy-Pinterest-v4.pdf)
- **iOS re-architecture post:** found but not read. — [Re-architecting Pinterest's iOS app (Pinterest Eng.)](https://medium.com/pinterest-engineering/re-architecting-pinterest-039-s-ios-app-e0a2d34a6ac2)

### Inferences
- For a one-person client, the transferable process is one number per screen ("visually complete" at p90), logged in the Diagnostics screen and compared before and after each change. This is a lightweight version of Perf Watch.

### Gaps
- **Unread talks.** The QCon 2014 slides, the HeadSpin PDF and the iOS re-architecture post were not read within the tool budget.
- **No other talks found.** No @Scale, Droidcon or iOS-conference Pinterest talk on image or feed performance turned up in searches.
- **Nothing for 2024–2026.** No talk from 2024–2026 with mobile image-loading numbers was found.
