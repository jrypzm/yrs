# Unjam the picture queue, tiles load instantly

**Short answer:** yrs. pins is slow on weak Wi‑Fi mainly because of how the app schedules its downloads. Pinterest's servers are not the main problem. When you scroll, the app starts every download at once: the tiles you are looking at, up to 24 tiles further down, and the neighbouring carousel photos. They all run at the same priority over one shared connection. On a link that moves about 1 Mbit/s, the eight tiles on screen finish together after about **9 seconds**. On their own they would need about **2 seconds** ([Pictures.swift:54,103](../pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:1311-1323](../pins-ios/Sources/Grid.swift), [Apple: httpMaximumConnectionsPerHost](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/httpmaximumconnectionsperhost)). Four other habits make this worse:

| habit | what it costs |
|---|---|
| Tiles are bigger than the screen needs | The app downloads 474‑px pictures where 344 px is enough |
| Downloads are thrown away | Small pictures that are already half downloaded get cancelled when you stop flinging |
| One error stops the feed | A single failed page load switches infinite scroll off for good, with no message, until you pull to refresh |
| Nothing is retried | There is no retry anywhere: not for pages, not for tiles |

That last pair is why "it still won't load properly" after you wait. The app talks to Pinterest's web API directly and has no server of its own, so "fixing the backend" means fixing the app's networking layer. Pinterest's side can't be changed:

- it ignores requests for slimmer JSON;
- it serves only JPEG, never WebP or AVIF, for tiles;
- each search page costs about 1 second of its own server time.

Those limits are why the biggest wins are scheduling, right‑sized tiles, retries and showing cached content first. The new features also carry real bugs:

- opening a video can freeze the screen;
- the video fallback never runs;
- the private section can leave the whole app stuck in private mode;
- private "More like this" is fetched while signed in;
- progress alerts can get stuck when offline;
- the double‑tap "pin pop" icon does not exist on any iPhone.

No crash was proven, but three crash risks are worth guarding.

How to read the evidence. **Measured** means live `curl` calls against Pinterest on 25 Dec 2026, from a cloud server, not a phone. Byte sizes carry over to a phone; timings do not. **Code** means read directly from `pins-ios/Sources` at commit `82e7cb0`. **Inferred** means arithmetic or reasoning that still needs checking on a real iPhone 6s over weak Wi‑Fi. **No timing in this report was observed on a phone.**

## Twelve changes, ranked by how much faster they make it feel

Effort is an estimate: **S** is under half a day, **M** is 1–2 days, **L** is 3 or more days.

| # | What to change | Expected effect | Effort | Evidence |
|---|---|---|---|---|
| 1 | **Never switch off infinite scroll after an error.** Retry a failed page automatically 3 times (waiting about 1 s, then 3 s, then 8 s). After that, show a "Couldn't load more, tap to retry" footer. Retry again when the network comes back. | Ends the case where you reach the bottom and nothing ever loads | S | Code |
| 2 | **Build one picture scheduler.** Load on‑screen tiles first at high priority, allow at most about 4 downloads at once on weak links (about 8 on good ones), allow at most 2 prefetches at a time at low priority, cancel anything more than about 2 screens away, and prefetch exactly the size the cell will show. | On‑screen tiles go from about 9 s to about 2 s in the 1 Mbit/s example | M–L | Code + Inferred |
| 3 | **Fetch one right‑sized tile, once.** Use 345x for 2 columns on a 2× screen (the tile is exactly 344 px wide). Use 236x for 3–4 columns, Low Data Mode or a slow link. Use 474x only on 3× phones. Fall back to 474x if 345x fails. Stop the 236x→474x swap that cancels half‑finished downloads. | About 37 % fewer bytes than 474x, and about half today's bytes per tile after a fling | S–M | Measured + Code |
| 4 | **Fix the timeouts.** Cap each whole transfer at 15–30 s (today there is no cap). Shorten the wait for silence from 20 s to about 8–10 s and add one quick retry. | A slow, trickling page can no longer block every page after it | S | Code + Apple docs |
| 5 | **Ask for the next page earlier.** Request page n+1 as soon as page n arrives, and keep it ready. Use a smaller first search page (10 instead of 25). | Hides about 0.7–1 s of Pinterest server time per page; the first screen arrives about 0.7 s sooner | S | Measured + Inferred |
| 6 | **Show whatever is already in memory.** Show any decoded copy of a picture before falling back to a flat colour. Fix the pin page's quick‑picture lookup, which never finds the grid's tile. Stop wiping the picture memory every time the app goes to the background or the private tab locks. | Tiles and pin pages appear instantly instead of re‑fading in | S | Code |
| 7 | **Start up without re‑blanking.** Add fresh home pins below the cached ones instead of replacing them. Let the background refresh also download the first ~12 tile pictures. Cache the last search and board pages too. | Opening the app shows real pictures at 0 s, not coloured boxes | M | Code + Measured |
| 8 | **Draw pictures while they download.** Pinterest's JPEGs are progressive, so a blurry full‑size preview can appear early and sharpen as the rest arrives. | A rough picture appears well before the file finishes; not measured on a phone | M | Measured + Inferred |
| 9 | **Load the pin page in the right order.** Fetch the main picture before the related grid's pictures. Use 736x for multi‑photo headers instead of the original files. Load a video's duration before starting the looper. | The main picture is no longer starved, and the video‑open freeze goes away | S–M | Code + Apple docs |
| 10 | **Trim network overhead.** Keep cookies in memory instead of reading WebKit on the main thread for every call. Store the username once instead of downloading the 1.15 MB Pinterest home page. Try HTTP/3 (`assumesHTTP3Capable`). Log which protocol and compression each reply uses. | A few hundred ms per call on weak links; confirms whether Brotli compression is used (without it, replies are 50 % bigger) | S–M | Code + Measured |
| 11 | **Split picture decoding into two lanes.** Decode on‑screen tiles in one lane and prefetches in another, and round the corners in a single drawing pass. | An on‑screen tile never waits behind 24 prefetch decodes | S–M | Code |
| 12 | **Delay the extra multi‑photo lookups until scrolling stops.** | The page request no longer competes with them while you scroll | S | Code |

## Ten seconds comes from 32 downloads sharing one weak link

The app does cap its picture connections (6 on a 2 GB phone, otherwise 8), but the cap does nothing. Apple's documentation says HTTP/2 "run[s] multiple requests over a single connection and thus ignore[s] this property" ([Apple](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/httpmaximumconnectionsperhost)). Both i.pinimg.com and www.pinterest.com answered over **HTTP/2** and offer HTTP/3 (Measured). No download is ever given a network priority ([Pictures.swift:126,157](../pins-ios/Sources/Engine/Pictures.swift), Code). Every download also runs at the same Swift priority, whether it is for a tile you are looking at or for one three screens down ([Pictures.swift:103](../pins-ios/Sources/Engine/Pictures.swift), Code).

Prefetching makes it worse. The app takes up to 24 items from *every* batch UIKit hands it, with no overall limit ([Grid.swift:1311-1313](../pins-ios/Sources/Grid.swift), [Diag.swift:106](../pins-ios/Sources/Engine/Diag.swift), Code). Carousel tiles also load the photos on either side of the one showing, straight away ([Carousel.swift:193-212](../pins-ios/Sources/Carousel.swift), Code).

Here is the arithmetic (Inferred). With 8 tiles on screen plus 24 prefetches, all at 474x (about 34.7 KB each, Measured), that is about **1.1 MB**. At about 125 KB/s, it all finishes together at about **9 s**. The 8 on‑screen tiles alone would take 2.2 s at 474x, 1.4 s at 345x and 0.8 s at 236x. This matches the "wait 10 seconds" report, but it assumes the CDN shares bandwidth evenly between downloads. Whether Pinterest's CDN honours stream priorities is unknown, which is why a limit inside the app is the dependable fix.

The scroll cycle throws work away (Code). During a fast fling (above 2600 pt/s), tiles ask for 236x. When scrolling settles, every on‑screen tile upgrades to 474x, and that upgrade **cancels the 236x download already on its way** ([Grid.swift:255-265,798-813](../pins-ios/Sources/Grid.swift), [Pictures.swift:139-145](../pins-ios/Sources/Engine/Pictures.swift)). A tile only checks memory for the sharp size. If that is missing, it blanks itself even when a 236x copy is already decoded ([Grid.swift:214-220](../pins-ios/Sources/Grid.swift)). Prefetches choose their size from the fling state when the prefetch starts, but the cell chooses again when it appears, so a mismatch means a second download ([Grid.swift:1317,879](../pins-ios/Sources/Grid.swift)). On a weak link, the fling‑then‑settle cycle therefore makes tiles appear *later* than doing nothing.

The tiles are also simply too big (Code + Measured). A 2‑column tile on a 375‑pt iPhone 6s screen is floor((375 − 30) / 2) = **172 pt, or 344 px at 2×** ([Layout.swift:25](../pins-ios/Sources/Core/Layout.swift)). The app asks for 474x when sharp ([Models.swift:130](../pins-ios/Sources/Core/Models.swift)). Pinterest also serves a **345x** size that the JSON never lists. It worked for every pin tested and averages **about 21.7 KB against 34.7 KB for 474x (37 % less)** ([i.pinimg.com sample](https://i.pinimg.com/236x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg), Measured).

The format can't be improved from the app. Every sized tile is a progressive JPEG at about quality 84. Asking for WebP or AVIF returns either the same JPEG or a 403, and the files are cached for a year at the CDN edge (Measured). The iPhone 6s stops at iOS 15, so AVIF, which needs iOS 16, would never decode on it anyway ([AOMedia](https://aomedia.org/blog%20posts/avif-meet-the-next-level-image-file-format/)). **The only image levers are which size to request and when.**

### One hiccup kills the feed, and nothing retries

This is the most likely reason the feed "won't load properly" even after you wait (Code). Only one page request is allowed at a time ([Grid.swift:559](../pins-ios/Sources/Grid.swift)). **On any failure the grid sets `more = false`**. After that, the code that loads the next page never runs again until you pull to refresh, and a failure on page 2 or later shows no message at all ([Grid.swift:591-595,682-686](../pins-ios/Sources/Grid.swift)). Pull to refresh then throws away your scroll position ([Grid.swift:545-556](../pins-ios/Sources/Grid.swift)).

The networking setup makes those failures easy to trigger. A network error becomes "offline" at once, with no retry ([Client.swift:126-135](../pins-ios/Sources/Core/Client.swift)). The app does not wait out short connection drops (`waitsForConnectivity = false`) and never watches for the network coming back ([Net.swift:35](../pins-ios/Sources/Engine/Net.swift)). A tile that fails keeps its flat colour until you scroll away and back ([Pictures.swift:155-158](../pins-ios/Sources/Engine/Pictures.swift), [Grid.swift:267](../pins-ios/Sources/Grid.swift)).

The timeouts are backwards for weak Wi‑Fi. The 20‑second limit only measures silence: Apple says its timer "is reset whenever new data arrives". The cap on a whole transfer is left at its default of **7 days** ([Apple: timeoutIntervalForRequest](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/timeoutintervalforrequest), [Apple: timeoutIntervalForResource](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/timeoutintervalforresource)). So a page that trickles in slowly can block all paging for minutes, while a page that goes completely silent leaves the screen looking frozen for 20 s.

### Pinterest's own server takes about a second, which only caching can hide

The cleanest measured number is Pinterest's own processing time, which the cloud proxy cannot affect (Measured, [BaseSearchResource](https://www.pinterest.com/resource/BaseSearchResource/get/)):

| Request | Pinterest server time |
|---|---|
| First search page (25 pins) | **0.7–3.2 s, typically about 1.0 s**; asking again is no faster, so nothing caches it |
| Second search page | about 0.7 s |
| Board feed | about 0.5 s |
| A tile from the CDN, on a connection already open | about **42 ms** |

So the JSON request, not the pictures, sets the floor for when the first tile URL is known. Two settings in the request do not help. Pinterest **ignores `field_set_key` on search**: three variants all returned about 63 KB. Page size is the only setting that changes anything, from 0.65 s of server time at 5 pins to 1.5 s at 50 (Measured).

A computed timeline, assuming 50 KB/s and a 150 ms round trip (Inferred from measured bytes):

| Scenario | First tile URL known | 6 sharp tiles on screen |
|---|---|---|
| Today | about 2.7 s | about **8.1 s** |
| First page of 10, 345x tiles | about 2.0 s | about **4.5 s** |
| Last page shown from cache, then refreshed | 0 s | **about 0 s** |

That last row is why showing cached content first (fix 7) is the only route to "instant". At startup the app already shows last time's home page, but there are three problems (Code). It replaces those pins with the fresh page if you haven't scrolled, so every tile blanks again ([Grid.swift:572-581](../pins-ios/Sources/Grid.swift)). The background refresh saves the JSON but never downloads its pictures ([App.swift:117-126](../pins-ios/Sources/App.swift)). Search, boards and profiles start from "Loading…" with nothing cached.

## The dumbest methods and what replaces them

None of these needs a new server or a third‑party library. Each one is a change to the app's own networking code.

| Current method | Why it hurts | Replace with | Evidence |
|---|---|---|---|
| A connection cap of 6/8 as the only limit on concurrency | HTTP/2 ignores it, so there is no real limit | The app's own queue with reserved slots for on‑screen tiles, as Nuke does: 6 downloads at most, 2 for prefetch ([Nuke performance guide](https://raw.githubusercontent.com/kean/nuke/main/Documentation/Nuke.docc/Performance/performance-guide.md)) | Code + docs |
| Every download at the default priority | Prefetches compete equally with the tiles you're looking at | High priority for on‑screen tiles, low for prefetch, raised when the cell appears. Apple calls priority "only a hint" ([Apple](https://developer.apple.com/documentation/foundation/urlsessiontask/priority)), so the app's own queue is still needed | Code |
| A 236x picture during a fling, then 474x on settle, cancelling the 236x | Double bytes and thrown‑away downloads | One 345x request, never cancelled because a sharper copy is wanted | Code + Measured |
| `more = false` on any page error | Kills the feed silently | Retries with growing waits, a footer button, and a retry when the network returns | Code |
| A 20 s silence timeout and a 7‑day transfer cap | Trickling pages block everything | A transfer cap of 15–30 s, a silence timeout of 8–10 s, and one retry | Code + Apple docs |
| Reading WebKit's cookies on the main thread before every signed‑in call | A main‑thread hop and a call into WebKit before every page; not timed on a phone | Read once, keep in memory, update from Set‑Cookie ([Net.swift:48-67](../pins-ios/Sources/Engine/Net.swift)) | Code + Inferred |
| Downloading the full pinterest.com page (**1.15 MB raw, about 100 KB compressed**) to refresh cookies after a 403, and again to find your username ([Net.swift:120-146](../pins-ios/Sources/Engine/Net.swift)) | A refused request can cost 3 round trips plus that page before one feed page shows | Store the username once; reuse rotated cookies from earlier replies | Code + Measured |
| Wiping the picture memory on every trip to the background and every private lock | Every tile re‑decodes and fades in again | Clear it only on memory warnings ([App.swift:195](../pins-ios/Sources/App.swift), [Private.swift:37](../pins-ios/Sources/Private.swift)) | Code |
| One serial decode queue shared by on‑screen tiles, prefetches, pin pages and text recognition, with two drawing passes per tile | On‑screen tiles wait behind prefetch work | Two lanes, and one drawing pass ([Pictures.swift:60,163-219](../pins-ios/Sources/Engine/Pictures.swift)) | Code |
| The pin page's quick picture looks under the wrong memory key | Pins you swipe to stay a flat colour until the 736x file (about 79 KB) arrives | Look up the grid's tile key ([PinPage.swift:596-600](../pins-ios/Sources/PinPage.swift)) | Code |

Some things are *not* worth doing. Slimming the JSON is minor: a page of 25 tiles at 474x is about 870 KB of pictures, against about 45–63 KB of compressed JSON (Measured). The app actually reads only **12.8 %** of each JSON reply, but Pinterest won't trim it. A server of your own that trims the JSON (a relay) would mainly remove kilobytes that aren't the bottleneck, while adding an extra hop. That is an inference, not something tested. Main‑thread work per cell is small: the layout only adds new items and finds visible ones by binary search ([Grid.swift:29-62](../pins-ios/Sources/Grid.swift), Code). Scrolling smoothness is not the main problem; the order of downloads is. One thing **is** worth checking: whether iOS actually asks for Brotli compression, which no Apple document confirms ([Apple forums](https://developer.apple.com/forums/thread/84036)). If replies arrive as gzip, they are 50 % bigger (95 KB instead of 63 KB, Measured). Logging the `Content-Encoding` header in the Diagnostics screen would settle it. HTTP/3 is on by default in iOS 15, but only after a host advertises it ([WWDC21 10094](https://developer.apple.com/videos/play/wwdc2021/10094/)). Pinterest moved its own iOS image traffic to HTTP/3 ([Pinterest Engineering](https://medium.com/pinterest-engineering/pinterest-is-now-on-http-3-608fb5581094)). One developer forum thread reports HTTP/3 slowdowns in some network conditions ([Apple forums](https://developer.apple.com/forums/thread/802184)), so try `assumesHTTP3Capable` and measure before keeping it.

### Where the research notes disagree

| Disagreement | Resolution |
|---|---|
| **carousel_data vs story_pin_data.** The code comment says the Mac user agent got "23 pins and 6 carousels" on 25 Dec ([Net.swift:16-18](../pins-ios/Sources/Engine/Net.swift)). Live searches on the same day found `carousel_data` on **0 pins** in 6 searches and a board feed; multi‑photo pins arrived as `story_pin_data` (13 of 27). | Probably both happened, on different searches or at different times. The parser reads both ([Models.swift:190,201](../pins-ios/Sources/Core/Models.swift)), so no code change is needed, but the multi‑photo feature should be tested with story pins. The comment overstates. The switch to the Mac user agent is confirmed correct: the iPhone agent gave only 4 real pins on page 1. |
| **345x size: about 21.7 KB (−37 %) vs about 17 KB (0.56 × 474x).** | Use **21.7 KB**, averaged over 6 pins. The 17 KB figure was extrapolated from one pin. The other sizes also differ between the two samples (474x: 34.7 vs 30.1 KB; 236x: 12.8 vs 11.4 KB) because different searches were sampled, but the 474x‑to‑236x ratio (about 2.6–2.7×) agrees. |
| **Tile width needed: 345 px vs about 360–370 px.** | The code settles it: 172 pt × 2 = **344 px** ([Layout.swift:25](../pins-ios/Sources/Core/Layout.swift)). 345x fits exactly. |
| **Two different "slow" estimates: 9 s vs 8.1 s.** | Different scenarios (1 Mbit/s with 24 prefetches, against 50 KB/s for the first screen). Both are arithmetic, not phone measurements. |
| **Video fallback.** One note says the MP4→HLS fallback never runs; the live data shows signed‑out video search returns **only HLS** ([v1.pinimg.com](https://v1.pinimg.com/videos/iht/hls/a9/5b/dc/a95bdce1c2faabcbc2cb64d4a7fc691f.m3u8)). | For signed‑out results the fallback is never needed anyway. The bug still matters for signed‑in pins that do list an MP4. |
| **Signed‑out multi‑photo pins.** | Signed‑out results all carry `e1_` ids, which Pin and Related lookups reject with 404 (Measured). The app guards those calls with `hasNumericID` ([Models.swift:103,123](../pins-ios/Sources/Core/Models.swift)). So it never wastes the round trip, but signed‑out multi‑photo pins also never get their missing photos filled in. Signed‑out "More like this" always uses the word‑search fallback (Inferred from code plus measurement). |

## Every recent feature has bugs; none is a proven crash

All of these come from reading the code, and none was reproduced on a device. **Confirmed** means the code (or Apple's documentation) shows the bug. **Suspected** means it needs a phone test. The "collapsing" you describe is more likely stuck alerts, frozen screens and dead feeds than true crashes. A crash log from the iPhone would tell them apart.

### Crash risks (all suspected)

| Risk | Where | Fix |
|---|---|---|
| **Two pin pages pushed at once.** A double tap on tiles, or a tap during the 0.38 s zoom, pushes two pagers. The result is a corrupted navigation bar or a "nested push" warning. | [Grid.swift:931-938,1047-1052](../pins-ios/Sources/Grid.swift) | Don't push while a transition is running or when another screen is already on top |
| **Adding a page right after a full reload.** Page 2 can be requested immediately after a full reload of the grid; if it arrives before the grid has caught up, the item count no longer matches, a known crash pattern. | [Grid.swift:572-590,620-645](../pins-ios/Sources/Grid.swift) | Call `layoutIfNeeded()` after `reloadData()`, or delay `keepAhead` to the next run loop |
| **Deleting a smart board by a stale row number.** | [Extras.swift:423-429](../pins-ios/Sources/Extras.swift) | Remove by the rule's identity, not its row |

### Loading, video and pin page

| Bug | Status | Fix |
|---|---|---|
| One failed page ends infinite scroll ([Grid.swift:591-594](../pins-ios/Sources/Grid.swift)) | Confirmed | Fix 1 above |
| **Opening a video freezes the screen** until the video's length is known. Apple says to load the duration first "to prevent blocking the calling thread" ([Video.swift:308-313](../pins-ios/Sources/Engine/Video.swift), [Apple: AVPlayerLooper](https://developer.apple.com/documentation/avfoundation/avplayerlooper/init(player:templateitem:timerange:existingitemsordering:))) | Confirmed by Apple's documentation | Load `duration` and `playable` asynchronously, then create the looper |
| **The MP4→HLS fallback never runs.** The code watches the template item, which the looper never plays. A video that won't play shows only its poster, with no message ([Video.swift:313-325](../pins-ios/Sources/Engine/Video.swift)) | Confirmed by Apple's documentation | Watch `looper.status` and `looper.error` instead |
| **Multi‑photo pin headers download original files**, often several MB each ([Models.swift:202-206](../pins-ios/Sources/Core/Models.swift), [PinPage.swift:581](../pins-ios/Sources/PinPage.swift)) | Confirmed | 736x in the header; originals only for full screen and saving |
| **Search shows boards as pins.** The "featured boards" block in search results becomes pin tiles (4 on "living room", 2 on "cat"). Tapping one sends a board id to pin lookups ([Models.swift:344](../pins-ios/Sources/Core/Models.swift), [live search](https://www.pinterest.com/resource/BaseSearchResource/get/)) | Confirmed by replaying the parser against live data | Accept only `type == "pin"` or a missing type |
| **Saving the original can fail (403)** because the app guesses `.jpg` where Pinterest stores `.webp`. This happens only when the pin lists no `orig` ([Models.swift](../pins-ios/Sources/Core/Models.swift) `originalize`, [i.pinimg.com](https://i.pinimg.com/474x/08/6f/6e/086f6ebe31689dc6c93e3289d93b4eb3.jpg)) | Confirmed | Keep the extension from `orig`, or try both |
| Board covers that fall back to the 200x/216x sizes cost a redirect or a 403 ([Models.swift](../pins-ios/Sources/Core/Models.swift) `Board.init`) | Confirmed | Prefer 236x |
| **Muted videos still stop your music**, because the audio category is set without mixing ([Video.swift:295,327-328](../pins-ios/Sources/Engine/Video.swift), [Apple](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playback)) | Confirmed by Apple's documentation | Allow mixing while muted; switch to plain playback on unmute |
| Swiping to another video takes over a running picture‑in‑picture window ([Video.swift:288-299](../pins-ios/Sources/Engine/Video.swift)) | Suspected | Don't autoplay inline while PiP is active |
| Double‑tapping a video button also saves the pin ([PinPage.swift:401-446](../pins-ios/Sources/PinPage.swift)) | Suspected | Ignore double‑taps that start on buttons |
| PiP's "return" button can't reopen the pin, because a restore handler is missing ([PinPage.swift:713-737](../pins-ios/Sources/PinPage.swift)) | Confirmed | Add the restore method |
| Saved‑pin data (up to 4,000 pins) can be read on the main thread at startup, and the whole file is rewritten on every page from the "You" tab and board feeds ([Store.swift:23-29,255-277](../pins-ios/Sources/Engine/Store.swift)) | Suspected (jank) | Wait for the background read; store saves in an append‑only log |
| A double‑tap save is invisible: the `pin.circle.fill` icon exists in no SF Symbols version, so the image is empty ([Toast.swift:192](../pins-ios/Sources/Toast.swift), [SFSafeSymbols](https://github.com/SFSafeSymbols/SFSafeSymbols/tree/stable/Sources/SFSafeSymbols/Symbols)) | Confirmed | Use `pin.fill` |

### Private section (18+)

| Bug | Status | Fix |
|---|---|---|
| **Leaving the private tab from a deeper screen pops up Touch ID or a passcode prompt.** If you then unlock, the *whole app* runs in private mode on Home: nothing is saved normally, and double‑tap keeps pins privately ([Screens.swift:98-100](../pins-ios/Sources/Screens.swift), [Private.swift:124-127,172-178](../pins-ios/Sources/Private.swift)) | Suspected, high likelihood | Prompt automatically only when the app is active and the private screen is actually showing; ignore an unlock that finishes after you have left |
| **Private "More like this", the user feed, "More like these" and the missing‑photo lookup are fetched while signed in**, although the section promises signed‑out searches ([PinPage.swift:202-216,301](../pins-ios/Sources/PinPage.swift), [Actions.swift:198-199](../pins-ios/Sources/Actions.swift)) | Confirmed | Pass a guest flag whenever private mode is on |
| Signing in again doesn't lock the private section ([App.swift:134-138](../pins-ios/Sources/App.swift)) | Confirmed | Lock it in `accountChanged` |
| A private video can keep a picture‑in‑picture window after the lock ([PinPage.swift:650](../pins-ios/Sources/PinPage.swift)) | Suspected | No PiP while private; stop PiP when locking |
| Private activity leaks into normal storage: picture text, notes and stars, "Not for me", and downloads that finish after the lock ([Actions.swift:156](../pins-ios/Sources/Actions.swift), [Pictures.swift:156-171](../pins-ios/Sources/Engine/Pictures.swift)) | Confirmed | Keep private activity in memory only |
| The Unlock button always shows the Touch ID icon ([Private.swift:75](../pins-ios/Sources/Private.swift)); Spotlight results open on top of the locked tab ([App.swift:105-110](../pins-ios/Sources/App.swift)) | Confirmed | Choose the icon from `biometryType`; send Spotlight results to a normal tab |

### Progress alerts, Rediscover, smart boards, Focus mode, accounts

| Bug | Status | Fix |
|---|---|---|
| **Progress alerts stay stuck when offline.** The work fails before the alert has finished appearing, and UIKit ignores the dismiss. This affects look‑alikes, groups, keep offline, the poster and "Similar in my saves" ([Extras.swift:628-716](../pins-ios/Sources/Extras.swift), [Actions.swift:165-188](../pins-ios/Sources/Actions.swift)) | Suspected, likely | Start the work in the alert's appearance callback |
| After Stop, "Read text in pictures" shows nothing ([Extras.swift:594-607](../pins-ios/Sources/Extras.swift)) | Confirmed | Keep a strong reference to the alert, as `runBulk` already does |
| Making a poster (about 37 MB of pixels) freezes the screen ([Extras.swift:739-753](../pins-ios/Sources/Extras.swift)) | Confirmed | Draw the poster in a background task |
| **Saved‑pin data carries over between accounts.** After switching accounts, Rediscover deletes and double‑tap saves go to the old account's ids. Moving a pin leaves the old board listed ([Net.swift:106-116](../pins-ios/Sources/Engine/Net.swift), [Actions.swift:19,46](../pins-ios/Sources/Actions.swift), [Grid.swift:1070](../pins-ios/Sources/Grid.swift)) | Confirmed | Clear on sign‑out; update on move |
| "Rediscover this board" fails silently ([Screens.swift:557-561](../pins-ios/Sources/Screens.swift)) | Confirmed | Show an error message |
| The smart boards list filters all 4,000 saves for every row, on the main thread ([Extras.swift:382,401,551-559](../pins-ios/Sources/Extras.swift)) | Confirmed | Compute once, in the background |
| Focus mode can leave the phone at full brightness. Apple says brightness changes last until the phone is locked ([Extras.swift:95-100](../pins-ios/Sources/Extras.swift), [Apple](https://developer.apple.com/documentation/uikit/uiscreen/brightness)) | Confirmed | Restore brightness when the app becomes inactive (`willResignActive`) |
| Focus mode jumps slightly at each slide change; Spotlight keeps dead results; the welcome screen leaks one observer each time you sign out and back in ([Extras.swift:105-132](../pins-ios/Sources/Extras.swift), [Store.swift:271-273](../pins-ios/Sources/Engine/Store.swift), [Screens.swift:256-258](../pins-ios/Sources/Screens.swift)) | Confirmed, minor | Small, local fixes |

Checked and found fine:

- index and empty‑list guards in the pager, carousel, Focus mode and Rediscover;
- background‑refresh registration;
- PiP availability checks;
- the Face ID / Touch ID reply moving to the main thread;
- the race between the saved‑data warm‑up and writes;
- iOS 15 compatibility: the compiler enforces the iOS 15 target, and every other SF Symbol exists in SF Symbols 3 or earlier ([build.sh:17,32](../pins-ios/build.sh)).

The private unlock flow has **never run in CI**, because the simulator has no passcode. Its bugs are exactly the kind only a real phone shows.

## Conclusion

The common idea that "slow app means slow server or heavy JSON" does not fit this case. Pinterest's JSON is wasteful (87 % unused), but it is small next to the pictures and can't be trimmed. Pinterest's CDN answers a tile in about 40 ms. What turns that into 10 seconds is the app: it treats every download as equally urgent, throws away work it has already started, and gives up permanently after one error. That is good news, because the fixes that matter most are small: retries (fix 1), timeouts (fix 4), the 345x size (fix 3) and stopping the memory wipe (fix 6). Each is under a day and needs no new dependency. The picture scheduler is the one piece of real engineering, and it is the piece that turns "eventually" into "instant". Cached first paint is what makes it truly instant.

Before building, one measurement session on the actual iPhone 6s would firm up this ranking. Use Network Link Conditioner's "3G" or "Very Bad Network" profile, and have the app log in Diagnostics which protocol each reply used, its compression, and when each tile became visible. That session would also tell you three things this research could not: whether Brotli is really used, whether HTTP/3 helps, and whether the suspected private‑tab and double‑push bugs happen on a real phone.
