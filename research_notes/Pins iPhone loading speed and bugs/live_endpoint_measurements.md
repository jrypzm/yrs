# Live measurements: Pinterest web API and image CDN as used by "yrs. pins" (iOS), signed out, 25 Dec 2026

How this was measured. Every number below comes from `curl` 8.5.0 run on 2026-12-25 (UTC 12:03–12:20) from a cloud server. All requests were signed out (no cookies sent, no credentials). Requests were built exactly as `Core/Client.swift` builds them: `GET https://www.pinterest.com/resource/<Name>Resource/get/?source_url=…&data={"context":{},"options":{…}}` (keys sorted), with `X-Pinterest-PWS-Handler: www/<handler>.js`, `X-Pinterest-Source-Url`, `Accept: application/json`. The options are the ones in `Engine/API.swift`. Unless noted, the user agent is the app's `apiUA` (Mac Safari 26) and `Accept-Encoding: br, gzip, deflate`. About 27 requests went to www.pinterest.com and about 45 to i.pinimg.com/v1.pinimg.com, with 1–2 s pauses between them. Raw downloads, headers and the analysis scripts (`mk.py`, `req.sh`, `an.py`, `jpg.py`) are in `/tmp/claude-0/s/853630620445/scratchpad/net/`. That is scratch space, so treat it as possibly gone.

**Caveats to keep in mind for every number:**
1. **This is a datacenter link, not a phone.** Treat latencies as a lower bound for an iPhone on weak Wi‑Fi. Bandwidth here is effectively unlimited, so transfer times are close to zero.
2. **All traffic went through the session's TLS-re-terminating egress proxy** ([proxy README](file:///root/.ccr/README.md)). So `time_connect`, `time_appconnect` (TLS) and `http_version` describe the hop to the proxy, not to Pinterest. Pinterest's own headers (`content-encoding`, `x-envoy-upstream-service-time`, `server-timing`, `alt-svc`, `cache-control`) passed through unchanged.
3. **`x-envoy-upstream-service-time` is Pinterest's own server-side processing time.** It is the cleanest number here because the proxy does not affect it.
4. Pinterest runs `www` behind Akamai (`x-cdn: akamai`). `i.pinimg.com` is served by both Fastly and Akamai: `server-timing: cdn;desc="fastly"|"akamai"` alternated between requests.

---

## 1. What do the main guest calls cost (bytes, timing, pins per page, which fields dominate)?

### Takeaway
A first search page costs about **63 KB on the wire** (Brotli), which unpacks to **about 358 KB of JSON**. The app reads only **about 45 KB of that (12.8 %)**, so only 12.8 % of the transfer is useful. Even so, the biggest delay is not bytes but **Pinterest's server think-time: 0.7–3.2 s per search page** (median about 1.0 s at `page_size` 25). Image tiles from the CDN come back in **about 40 ms** on a warm connection. The JSON request is the slow link in the chain. Board feeds are cheap: 25 KB per 25 pins, about 0.5 s on the server.

### Cited Findings

**Search: `BaseSearchResource`, guest, Mac UA, `page_size` 25, query "living room", first page**
- Status 200. **63,429 B on the wire** with `content-encoding: br`. **357,852 B raw JSON.** TTFB 1.63 s, total 1.71 s. `x-envoy-upstream-service-time: 1296` ms — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- Repeat runs of the same request (identical bytes ±1 %) had server times of 975, 955, 925, 988, 930 and 1055 ms, with TTFB 1.05–1.26 s. **A repeat is not faster**, so there is no server- or edge-side cache for this JSON — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- Other queries at `page_size` 25:

  | query | wire | raw JSON | server time | TTFB |
  |---|---|---|---|---|
  | "cat" | 46.5 KB | 246 KB | 815 ms | 0.98 s |
  | "outfit ideas" | 42.2 KB | 264 KB | **3162 ms** | **3.30 s** |
  | "easy recipes" (`scope` videos) | 52.6 KB | 301 KB | 1043 ms | 1.25 s |

  — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **Page 2** ("living room" with the returned bookmark): 42.0 KB wire, 216 KB raw, 23 pins, server 714 ms, TTFB 0.85 s. The bookmark string is **2,064 characters** and goes back inside the `data` query parameter, so the page-2 request URL is about **2.3 KB** — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **What is on page 1:** 24 result items = 21 pins + 3 "story" modules:
  - `shop_tab_upsell`: 6 product pins
  - `search_story_separator`: 0 objects
  - `featured_boards`: 4 **boards**

  "cat" had the same layout (2 boards). The page-1 overhead also includes `client_context` (2.8 KB), `resource` (2.3 KB, which echoes the request) and the bookmark (2 KB) — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **Bytes per pin, summed over the 27 pin objects on "living room" page 1 (205 KB):**

  | field | share | what it is |
  |---|---|---|
  | `board` | **47.3 %** (97 KB) | mostly `board.images` 53 KB, `board.owner` 14 KB, `board.pin_thumbnail_urls` 9 KB, cover URLs 6.7 KB |
  | `images` | 7.6 % | |
  | `story_pin_data` | 7.5 % | |
  | `pinner` | 6.8 % | three avatar URLs |
  | `description` | 4.3 % | |
  | `rich_summary` | 3.9 % | |
  | `collection_pin` | 3.5 % | |
  | `aggregated_pin_data` | 2.6 % | |
  | `tracking_params` | 2.0 % | |
  | `grid_attribution` | 1.8 % | |
  | `seo_alt_text` | 1.6 % | |

  Of `board`, the app reads only `board.name` and `board.id` — [live curl + an.py](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **What the app actually reads.** Projecting each pin onto exactly what `Pin.init(_:)` reads gives **44,911 B raw / 9,527 B Brotli‑11**, against 350 KB raw / 63 KB served. The projection keeps `id`, `grid_title`, `title`, `description`, `link`, `dominant_color`, `images`, `carousel_data`, `videos`, `pinner{username,full_name}`, `board{name,id}`, `story_pin_data{pages,page_count}`. Without `story_pin_data` it is 37 KB raw / 8.7 KB Brotli — [an.py over live response](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **Board feed: `BoardFeedResource`, `react_grid_pin`, `page_size` 25, guest, Mac UA.** Board 254383147641972241. **25,138 B wire / 206,611 B raw, 25 pins**, server 531 ms, TTFB 0.72 s. Bytes per pin on the wire are about 1.0 KB, against about 3 KB per usable pin for search. The JSON repeats itself and compresses roughly 8:1 — [live curl, BoardFeedResource](https://www.pinterest.com/resource/BoardFeedResource/get/)
- **"More like this", signed out: `RelatedPinFeedResource`.**
  - With a numeric pin id (942026449140764085): **57,217 B wire / 348 KB raw, 25 pins**, server **1311 ms**, TTFB 1.50 s.
  - With an `e1_…` id (the kind signed-out search now returns): **HTTP 404 "Pin not found." (code 6432)** after 0.39 s.

  Every pin in search, board-feed and related-feed results came back with an `e1_…` id, with zero numeric ids. So a related feed opened from a related pin also cannot use this endpoint — [live curl, RelatedPinFeedResource](https://www.pinterest.com/resource/RelatedPinFeedResource/get/)
- **Pin detail: `PinResource`, `field_set_key` "detailed".**
  - Numeric id: 4,491 B wire / 13.8 KB raw, server 213 ms, TTFB 0.47 s.
  - `e1_` id: 404 "Pin not found." — [live curl, PinResource](https://www.pinterest.com/resource/PinResource/get/)
- **Pinterest's own HTML board page** (guest GET of `/nextpage44987/cozy-living-room-ideas/`): **128 KB wire / 1.56 MB raw HTML**, TTFB 0.22 s (server 69 ms, streamed). It contains about 100 `e1_` ids and about 1,073 i.pinimg.com URLs, but no numeric pin ids. **It is not a cheaper alternative**: about 5× the bytes of the JSON resource — [live curl, board page](https://www.pinterest.com/nextpage44987/cozy-living-room-ideas/)
- **Response headers.**
  - The JSON reply carries **about 6.8 KB of headers**: a single CSP header of about 5 KB, plus 5 `set-cookie` headers on every guest reply (`csrftoken`, `_pinterest_sess`, `_auth=0`, `_routing_id`, `tst`).
  - There is **no `cache-control`**, and `vary: User-Agent, Accept-Encoding`.
  - An image reply's headers are 422 B.

  HTTP/2 HPACK compresses repeated headers after the first request on a connection; that is a general HTTP/2 property, not measured here — [live curl headers](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **No rate limiting seen.** Every request returned 200 except the deliberate 404s (`e1_` ids), 403s (non-existent image variants) and 302s (aliased image sizes). No 429s — [live curl log](https://www.pinterest.com/resource/BaseSearchResource/get/)

### Inferences
- **The first search page sits on the critical path for about 1 s of server time** (up to about 3 s on some queries) before any tile URL is known. No change to bytes removes that. To feel "instant", the app has to avoid waiting on this call:
  - show the last cached page for the same query or feed right away (stale-while-revalidate),
  - request the next page (bookmark) well before the user reaches the end. Page 2 alone needs about 0.7 s of server time plus transfer,
  - start searches early, for example while the user is still typing or on suggestion tap.
- **About 87 % of each JSON byte is unused.** The client cannot ask the server to drop the `board` block, `rich_summary` and the rest: see section 2, where `field_set_key` is ignored by search. So bytes can only be cut by picking cheaper endpoints and page sizes, not by projection.
- **Board feeds are about 3× cheaper per pin than search**, and both server time and bytes are lower. Surfaces that can be served from a board feed load faster.
- **Signed-out "More like this" only works one level deep.** It needs a numeric id, and its results come back with `e1_` ids. The app's word-search fallback is therefore the common path, not the edge case. Calling `PinResource` or `RelatedPinFeedResource` with an `e1_` id is a guaranteed wasted round trip of about 0.3–0.4 s. The code guards both with `hasNumericID`, which matches what was measured.
- **Bug found while measuring (static check against live data):**
  - `Feed.pins` (`Core/Models.swift`) walks into every non-shop "story" module.
  - The `featured_boards` story is not caught by `Ads.isShopStory`, and its objects are `type:"board"` with an `images` key.
  - In the `default:` branch, `x["images"] != nil` turns each **board into a `Pin`** (board id as pin id, board cover as tile).
  - Replaying `Feed.pins` in Python against the live JSON: "living room" page 1 would show **4 boards as pins** ("Seventies interiors with sculptural flair", …), and "cat" would show 2 ("Cat memes", "Funny animal memes").
  - Tapping one would send a board id to pin endpoints.
  - Fix direction: in `default:`, accept only `type == "pin"` or a missing type. This was simulated in Python from the Swift logic, not run on a device.

### Gaps
- The guest home feed was not measured. `API.home` uses `UserHomefeedResource` with `auth: true`, and no signed-out variant exists in the app.
- Board sections and other signed-in-only calls were not measured (that would need sign-in, which was not allowed).
- On-device JSON parse time for about 350 KB of JSON (JSONSerialization on an iPhone 6s-class device) was not measured.

---

## 2. Do `field_set_key` and `page_size` change bytes or latency?

### Takeaway
**`BaseSearchResource` ignores `field_set_key`**: "grid_item", "react_grid_pin" and "unauth_react" all returned the same about 63 KB and 358 KB raw. `page_size` is the only real lever. Wire size grows by about 1.5 KB per result on top of about **24 KB fixed page-1 overhead**, and server time grows with page size, from 0.65 s at 5 to 1.5 s at 50. On board feeds, "react_grid_pin" is about 9 % smaller raw than "grid_item", but the same on the wire.

### Cited Findings

**Search, "living room", Mac UA, page 1**

| options | wire (br) | raw JSON | items (pins + stories) | server ms | TTFB s |
|---|---|---|---|---|---|
| default (app), `page_size` 25 | 63,429 | 357,852 | 21 + 3 | 1296 (repeats 925–1055) | 1.05–1.63 |
| + `field_set_key` `grid_item` | 62,900 | 352,085 | 21 + 3 | 975 | 1.17 |
| + `field_set_key` `react_grid_pin` | 63,276 | 357,220 | 21 + 3 | 955 | 1.22 |
| + `field_set_key` `unauth_react` | 63,526 | 358,279 | 21 + 3 | 925 | 1.05 |
| `page_size` 5 | 31,603 | 184,326 | **3** + 2 | 652 | 0.78 |
| `page_size` 10 | 41,233 | 236,617 | 8 + 2 | 712 | 0.83 |
| `page_size` 50 | 95,919 | 552,543 | 44 + 3 | 1502 | 1.62 |

All needed fields were present in every variant:
- `images`: `170x` (an alias of the 236x URL), `236x`, `474x`, `736x`, `orig`
- `dominant_color`: 26 of 27 pins
- `story_pin_data`: on 13 of 27
- `videos`: on video results

— [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)

- **The page-1 stories (shop upsell plus featured boards) arrive whatever the page size.** That is why `page_size` 5 still costs 31.6 KB for only 3 real pins (about 10.5 KB per pin), against 63 KB for 21 pins (about 3 KB per pin) — [live curl](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **Page 2 carries no stories:** 23 pins in 42 KB, about 1.8 KB per pin — [live curl](https://www.pinterest.com/resource/BaseSearchResource/get/)

**Board feed, board 254383147641972241**

| `field_set_key` | wire | raw | pins | server ms |
|---|---|---|---|---|
| `react_grid_pin` | 25,138 B | 206,611 | 25 | 531 |
| `grid_item` | 25,558 B | 225,482 | 25 | 513 |

Both carry `images` 170x/136x136/236x/474x/736x/orig and `dominant_color` on 25 of 25 pins — [live curl, BoardFeedResource](https://www.pinterest.com/resource/BoardFeedResource/get/)

- **Open-source references for other `field_set_key` names:** two web searches found nothing that documents `field_set_key` values. Results were official v5 API clients and marketing connectors only — [search result: py3-pinterest listing](https://awesome.ecosyste.ms/projects/github.com%2Fbstoilov%2Fpy3-pinterest)

### Inferences
- Do not spend effort on `field_set_key` for search. The server ignores it.
- **A smaller *first* page (for example 10) shortens time to first content.**
  - Estimated at 50 KB/s and 150 ms RTT: about 0.7 s server + 0.8 s transfer, against about 1.0–1.3 s + 1.3 s at 25.
  - It still returns 8 pins, enough to fill one screen.
  - The bookmark from a small page is valid for fetching the next page at 25 (both are the same resource). Mixing page sizes across bookmarks was **not tested**.
- `page_size` 50 doubles server time and gives worse time-to-first-tile. Avoid it for the first page.

### Gaps
- Whether a bookmark from a `page_size` 10 page can be followed with `page_size` 25 was not tested.
- No lighter search resource was found, either from Pinterest or in the open-source clients searched.

---

## 3. Mac UA vs iPhone UA

### Takeaway
The iPhone UA returns a **smaller reply (33 KB) but only 4 real pins on page 1**. With the shop story and the server time added, that is about 8 KB and 0.29 s of server time per usable pin, against about 3 KB and 0.05 s with the Mac UA. **The app's switch to the Mac UA is the right choice for speed per pin.** Board feeds are almost the same for both UAs.

### Cited Findings
- Search "living room", iPhone Safari 18 UA, otherwise identical:
  - **33,225 B wire / 194,759 B raw**
  - **6 items = 4 pins + 2 stories** (shop upsell with 6 products, separator)
  - `images` without `orig`
  - server 739 ms, TTFB 1.15 s

  Mac UA, same request: 63.4 KB, 21 pins + 3 stories, `orig` present — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- Board feed, iPhone UA: 24,436 B, 25 pins, server 607 ms. Mac UA: 25,138 B, 25 pins, server 531 ms — [live curl, BoardFeedResource](https://www.pinterest.com/resource/BoardFeedResource/get/)
- **Carousels.** `carousel_data` appeared on **0 pins** in all 6 Mac-UA searches ("living room" ×2 pages, "cat", "outfit ideas", "easy recipes" videos, plus the variants above) and in the board feed. Multi-image pins arrived as `story_pin_data` instead (13 of 27 on "living room" page 1). This **differs from the app's code comment** in `Engine/Net.swift` ("23 pins and 6 carousels as Safari on a Mac") — [live curl](https://www.pinterest.com/resource/BaseSearchResource/get/)

### Inferences
- Keep the Mac UA for resource calls.
- Carousel presence depends on the query or day. Code that depends on `carousel_data` must also handle `story_pin_data` pages, which it already does.

### Gaps
- Only one query was compared across UAs.

---

## 4. Image CDN (i.pinimg.com): sizes, formats, caching, protocol, connection reuse

### Takeaway
Sized tiles are **always progressive baseline-JPEG files at quality about 84 with 4:2:0 chroma subsampling**. Asking for WebP or AVIF (by Accept header or file extension) does nothing: the server gives the same JPEG or 403. Tiles are cached for a year (`immutable`) and hit the edge cache. On a warm HTTP/2 connection a tile arrives in **about 42 ms**, against 170–350 ms for the first request on a new connection. 474x tiles are **about 2.6× the bytes of 236x** (30 KB vs 11.4 KB on average). An unused **345x tier** sits in between (about 0.56× the bytes of 474x).

### Cited Findings

**One pin (`086f6ebe…`, original 1000×1500), iPhone UA**

| URL folder | result | bytes | pixels | notes |
|---|---|---|---|---|
| `/75x75/` | 200 | 2,540 | 75×75 (square crop) | |
| `/150x150/` | 200 | 6,982 | 150×150 (square crop) | |
| `/60x60/` | 302 → /75x75/ | 0 | | |
| `/136x136/` | 302 → /150x150/ | 0 | | |
| `/170x/`, `/200x/` | 302 → /236x/ | 0 | | extra round trip |
| `/140x/` | 403 | | | |
| **`/236x/`** | 200 | **19,968** | 236×354 | |
| `/345x/` | 200 | 39,641 | 345×517 | |
| **`/474x/`** | 200 | **71,134** | 474×711 | |
| `/564x/` | 200 | 97,163 | 564×846 | |
| **`/736x/`** | 200 | **191,699** | 736×1104 | |
| `/1200x/` | 200 | 246,654 | 1000×1500 | capped at original |
| `/originals/….jpg` | **403** AccessDenied | | | |
| `/originals/….webp` | 200 `image/webp` | 204,134 | | the URL the JSON's `orig` lists |

Every JPEG is SOF2 (progressive), 2×2/1×1/1×1 sampling, quality about 84 estimated from the quantisation table — [live curl, i.pinimg.com](https://i.pinimg.com/236x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg); [jpg.py]

- **No format negotiation.**
  - `Accept: image/avif,image/webp,*/*` on 236x and 474x returned the same `image/jpeg`, byte for byte.
  - `.webp`, `.avif` and `.png` extensions on sized folders returned **403**.
  - The only header in `vary` is `Origin` — [live curl, i.pinimg.com](https://i.pinimg.com/474x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg)
- **Cache headers on tiles:**
  - `cache-control: max-age=31536000, immutable`, with an `etag`
  - `server-timing … cdn-cache;desc="HIT"` on almost every tile (edge time 1–18 ms)
  - a few `Miss` results on rarely used folders (150x150, edge time 80 ms)
  - redirects (`/60x60/`) carry `max-age=300` — [live curl, i.pinimg.com](https://i.pinimg.com/236x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg)
- **Protocol.** `alt-svc: h3=":443";ma=604800` on i.pinimg.com and v1.pinimg.com. On www.pinterest.com: `alt-svc: h3=":443"; ma=604800,h3-29=":443"; ma=604800`. So **HTTP/3 is advertised by all three hosts**. HTTP/2 was used to the proxy; HTTP/3 could not be tested here — [live curl headers](https://i.pinimg.com/236x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg)
- **Connection reuse.** 9 tiles from "cat" page 1 were fetched in one curl process (one connection, sequential):

  | | first tile (new connection) | next 8 tiles (reused) |
  |---|---|---|
  | 236x | 0.35 s total | 0.042–0.056 s each |
  | 474x | 0.17 s total | 0.042–0.083 s each |

  — [live curl, i.pinimg.com](https://i.pinimg.com/)
- **Average tile weights** for those 9 "cat" pins: **236x 11.4 KB** (8.6–16.0 KB), **474x 30.1 KB** (18.9–48.6 KB), a 2.6× ratio. For the 10 tiles including the last one: 236x 111 KB in total, 474x 296 KB — [live curl](https://i.pinimg.com/)
- **Video.** A guest video search returns only HLS (`V_HLSV4`, `V_HLSV3_MOBILE`). The master playlist is 687 B and is cached about 1 year at Akamai. It lists variants in this order: 240×480 at 195 kbps, 360×720 at 316 kbps, 540×1080 at 490 kbps, 600×1200 at 590 kbps. **The lowest variant is first.** The search JSON had no MP4 entries — [live curl, v1.pinimg.com](https://v1.pinimg.com/videos/iht/hls/a9/5b/dc/a95bdce1c2faabcbc2cb64d4a7fc691f.m3u8)

### Inferences
- **Format cannot be changed from the client.** The only image levers are which size folder to request and when to request it.
- **The app loads two sizes per tile.** Today it loads 236x while flinging, then swaps to 474x once scrolling settles (`Pin.gridPicture(sharp:)`, `Grid.swift`). That is about 41.5 KB per tile in total.
  - A single **345x** request (estimated about 17 KB average, 0.56 × 474x) is enough for a 2× phone (about 185 pt tile ≈ 370 px).
  - 474x is needed only on 3× phones (≈ 555 px).
  - Choosing the tier by `UIScreen.scale` × tile width, and skipping the 474x swap on 2× devices or on a slow network, would roughly halve tile bytes.
  - The 345x tier is not listed in the JSON, but the URL pattern works: change the folder segment.
- **Progressive JPEG means about the first 15–25 % of a tile's bytes already decode to a full-size blurry preview** (general property of progressive JPEG, not measured here). An incremental decoder (`CGImageSourceCreateIncremental`) could draw tiles on a weak link before they finish downloading. Not measured on device.
- **Instant placeholders are available for free in the JSON:**
  - `dominant_color` (hex) on 26/27 search pins and 25/25 board pins,
  - exact `width`/`height` for every size, so tile layout needs no image,
  - `image_signature` (32-hex MD5-style key, also the file name).

  No base64 or BlurHash-style thumbnail is included in any response measured. The smallest real image is `/75x75/` (2.5 KB, cropped square). Next is 236x (about 11 KB).
- **Avoid aliased sizes, which cost an extra round trip:** `/170x/`, `/200x/`, `/60x60/`, `/136x136/` all redirect. `Board.init` (`Core/Models.swift`) falls back to the `"200x"` and `"216x"` cover keys. When those are used they cost a redirect, or 403 if the folder does not exist.
- **Bug found while measuring:** `Pin.originalize` (`Core/Models.swift`) rewrites `/736x/…jpg` to `/originals/…jpg`. For this pin the original exists only as **`.webp`**, so the rewritten URL **returns 403**. `saveCandidates` tries the listed `orig` URL first, so the bug shows only when `orig` is missing; `Archive.swift` relies on the same upgrade. The extension must be kept from the `orig` entry or tried as both `.jpg` and `.webp`.
- **Opening the connection early (`Pictures.warm()`) matters.** The first tile on a cold connection cost 4–8× a warm one even on this datacenter link.
- AVPlayer starting from the 240×480 / 195 kbps variant suits weak Wi‑Fi. That AVPlayer starts with the first listed variant comes from Apple's HLS behaviour and is not verified here.

### Gaps
- HTTP/3 vs HTTP/2 latency to Pinterest could not be measured through the proxy. curl here has no HTTP/3 support.
- The real TLS handshake time to Pinterest or Fastly is hidden by the proxy.
- The 345x average size is estimated from one pin's ratio, not measured over many pins.

---

## 5. Estimated load time on weak Wi‑Fi

### Takeaway
At **50 KB/s with 150 ms RTT** (very weak Wi‑Fi), today's first search screen needs about **2.7 s before any tile URL is known** and **about 4.5 s until 6 small tiles show**. With the 474x swap it needs about 6.8 s. On real weak Wi‑Fi, packet loss and higher RTT stretch this toward the 10 s the user reports. Most of the gap can be closed by: cached first paint, a smaller first page, one right-sized image tier, and prefetching the next page early.

### Cited Findings
- **`curl --limit-rate` could not simulate this credibly.** 111 KB of 236x tiles at `--limit-rate 50k` finished in 0.86 s, and 296 KB of 474x in 1.68 s, faster than 50 KB/s allows. curl's limiter averages over bursts on small transfers and adds no RTT. The estimates below are therefore computed from the measured bytes and server times, not simulated — [live curl](https://i.pinimg.com/)
- **Measured inputs:**

  | input | value |
  |---|---|
  | search page 1, `page_size` 25 | 63.4 KB, server about 1.0 s (0.8–3.2 s) |
  | `page_size` 10 | 41.2 KB, 0.71 s |
  | board page | 25 KB, 0.53 s |
  | tiles | 236x 11.4 KB, 474x 30.1 KB, 345x ≈ 17 KB (est.) |

  — sections 1–4 above
- **Does iOS URLSession request and decode Brotli by itself?** Not confirmed by any Apple document found. One Apple forums thread could not find documentation of URLSession's default Accept-Encoding. Another reports Brotli in the Compression framework being header-marked iOS 15+ — [Apple forums: URLRequest and gzip](https://developer.apple.com/forums/thread/84036); [Apple forums: Brotli on iOS 15](https://developer.apple.com/forums/thread/732868)
- **What it costs if the reply falls back to gzip:** for the same search page, Pinterest served **95,032 B gzip vs 63,429 B Brotli (+50 %)**. `Accept-Encoding: zstd` was **not honoured**: it came back uncompressed, 358,159 B, and that run also had a 3.2 s server time — [live curl, BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)
- **Pinterest compresses at a low Brotli level.** The served 63.4 KB vs 48.1 KB when the same JSON is recompressed at Brotli‑11. On the board feed, gzip‑9 (24.2 KB) even beat the served Brotli (25.1 KB) — [an.py over live responses](https://www.pinterest.com/resource/BoardFeedResource/get/)

**Computed timeline** (TCP+TLS1.3 = 2 RTT, request = 1 RTT, transfer = bytes ÷ bandwidth, slow-start ignored):

| scenario, 50 KB/s, RTT 150 ms | JSON ready | +6 tiles visible | notes |
|---|---|---|---|
| Today: search `page_size` 25, then 236x, then swap to 474x | 0.45 + 1.0 + 1.27 ≈ **2.7 s** | +0.45 + 68 KB/50 ≈ **4.5 s** small; 474x for those 6 adds 181 KB ≈ **+3.6 s → 8.1 s sharp** | sharp tiles compete with the next page and the rest of the screen |
| `page_size` 10 first page, 345x only | 0.45 + 0.71 + 0.82 ≈ **2.0 s** | +0.45 + 101 KB/50 ≈ **4.5 s, already sharp** | no second download per tile |
| Cached last page shown at once, then revalidate | **0 s** (from disk) | tiles from the disk cache: **≈ 0 s** | network work happens behind visible content |
| Board feed (`page_size` 25), 236x | 0.45 + 0.53 + 0.50 ≈ **1.5 s** | ≈ **3.3 s** | |

At 150 KB/s, transfers drop to a third, so the server time (about 1 s) plus RTTs becomes the main cost. For example, a search page at 25 is about 0.45 + 1.0 + 0.42 ≈ 1.9 s.

### Inferences
- **On weak Wi‑Fi, bytes and server time weigh about equally for the JSON.** For images, bytes dominate. Ranked by expected gain:
  1. Cached first paint for repeated queries and feeds (removes about 2–3 s).
  2. Right-sized single image tier: 345x on 2× phones, no 236x→474x double download (removes about 40–50 % of image bytes).
  3. Prefetch page *n+1* as soon as page *n* arrives, or at least one screen ahead (hides about 1–2 s per page, since the server alone takes about 0.7 s).
  4. A smaller first page (saves about 0.7 s).
  5. Warm connections to both hosts at launch (saves 1–2 RTT per host).
  6. Make sure Brotli is actually used: log `Content-Encoding` in Diagnostics, because gzip would add 50 %.
  7. Never call `e1_`-id endpoints. Use `dominant_color` plus `width`/`height` placeholders so the grid lays out instantly.
- The ~2 KB bookmark makes every next-page request URL about 2.3 KB. That is negligible on the request side.

### Gaps
- No real phone, cellular or Wi‑Fi trace, and no packet-loss simulation (`tc netem` is not available through the proxy). The timelines above are computed, not observed.
- TCP slow start (initial window about 14 KB) would add about 2 RTT to a 63 KB reply on a fresh connection; HTTP/3 behaves similarly. This is not included in the table.
