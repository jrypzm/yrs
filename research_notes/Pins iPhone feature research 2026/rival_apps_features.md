# Rival visual-discovery, moodboard and gallery apps: features a lightweight Pinterest client for iPhone could borrow

Research date: 25 Dec 2026. Scope: Cosmos, Are.na, Same Energy, Savee, mymind, Eagle, Raindrop.io, VSCO, Instagram, Apple Photos (iOS 26), Google Photos, Pinterest Shuffles, Arc/Dia. Target: UIKit, iOS 15+, runs smoothly on an iPhone 6s (A9, 2 GB RAM), no own server, on-device processing plus Pinterest's web API.
Source quality: most sources are vendor pages, help docs, App Store listings and tech or design press. Searches turned up no Hacker News or Reddit threads about Cosmos. Single-source claims are marked.

## 1. Cosmos (cosmos.so): which features do people praise?

### Takeaway
Cosmos is praised mainly for what it leaves out (no ads, no likes, no engagement metrics) and for search by colour or hex code. "Elements" (saved items) and "clusters" (boards) are simple to use, and a full-screen "infinity canvas" of images draws praise. Its 2025 changelog also adds a cover-image picker for multi-image (carousel) saves, which bears directly on the user's request to swipe a pin's photos without opening it.

### Cited Findings
- Saved items are called **Elements** and go into labelled **Clusters** (moodboard-style collections). You can explore similar Elements to add to a cluster or browse other people's collections. Search can be refined by **colour, phrase or subject**. There is **no like button and no ads**, and the interface is described as "sleek, meditative" (article dated 15 Nov 2024). — [Creative Bloq](https://www.creativebloq.com/design/social-media/how-to-use-cosmos-a-beginners-guide-to-the-social-media-platform-made-for-creatives)
- Cosmos's own llms.txt says it has no ads, no likes and no engagement metrics. Free tier with full core features. Premium is $8/month. — [cosmos.so/llms.txt](https://www.cosmos.so/llms.txt) (vendor)
- App Store description lists: search by **colour, keyword or image**; save anything in one tap; import from anywhere; shared collaborative collections; follow tastemakers; a **"Hide AI content" toggle to keep the feed human**. — [App Store](https://apps.apple.com/kw/app/cosmos-search-discover/id1577975475)
- App Store Editors' Notes single out **hex-code search** and the **"infinity canvas"**, a full-screen cascade of images opened from the Home tab. — [App Store](https://apps.apple.com/kw/app/cosmos-search-discover/id1577975475)
- Version 2.48.0 (8 Aug 2025) added an updated save modal, **cover image selection for carousels** and improved note editing. 2.56.0 (10 Sep 2025) added a Shop tab with "Shop the Look". Releases through Dec 2026 (2.66–2.72) are mostly "bug fixes" and Shop personalisation. — [App Store version history](https://apps.apple.com/kw/app/cosmos-search-discover/id1577975475)
- A user review (May 2025) calls colour search "very accurate". Only one written review is visible, so the sample is tiny. — [App Store](https://apps.apple.com/kw/app/cosmos-search-discover/id1577975475)
- A designer review praises searching by **hex code** instead of colour names. The same informal test found lower memory use than Pinterest, but the reviewer felt the UI was heavy. — [Medium review](https://medium.com/@designwithvedant/better-pinterest-cosmos-so-review-as-a-graphic-designer-941039d60f0a) (single source)
- A Lemon8 user describes uploading a swatch or using a built-in **colour picker** to get visually similar results, and creating sub-clusters inside a main cluster. — [Lemon8 review](https://www.lemon8-app.com/@life.of.aye/7479872179065668142?region=us) (user content)
- Cosmos offers **Pinterest Import**, a big draw for designers moving from Pinterest. — [Cosmos support](https://landing.cosmos.so/support); [TechRadar](https://www.techradar.com/computing/websites-apps/this-app-is-like-pinterest-if-it-were-cooler-and-ad-free)
- Version 1.58.0 (19 Nov 2025 per one result) surfaced people you follow first in collaborator search. — [Search summary of App Store](https://apps.apple.com/kw/app/cosmos-search-discover/id1577975475). Note: this conflicts with the 2.x numbering on the current listing. It may be a different regional or older listing; unverified.

### Inferences
- Features worth copying in a Pinterest client: (a) a **"calm mode"** that hides like and save counts, promoted pins and AI-generated pins (the client already filters ads); (b) a **colour/hex search chip** that filters the visible feed or a board by dominant colour, computed on device; (c) a **full-screen "infinity canvas"** (edge-to-edge masonry with no chrome) for a board or the home feed; (d) **choosing a cover image** for multi-image pins.
- Cosmos's "Hide AI content" toggle matches a 2025–26 demand. A local heuristic (keywords such as "AI generated", "midjourney" or "stable diffusion" in the pin title or description) could approximate it without a server.

### Gaps
- No Hacker News or Reddit threads found; praise comes from press, App Store and blogs. No official Cosmos changelog beyond App Store notes.
- Not checked whether Cosmos's colour search runs server-side (it almost certainly does; the claim is unverified).

## 2. Are.na: channels, blocks, connections, calm design

### Takeaway
Are.na's model is minimal. A **block** (image, text, link or file) can sit in any number of **channels**, and selecting a block shows every channel it is connected to plus its source URL. A Feb 2026 design critique credits the calm design (no ads, no trending, no metrics) and faults the navigation.

### Cited Findings
- Two units only: blocks (text, image, URL, file) and channels (containers). A block can be in any number of channels, so a public block "accumulates context over time." — [Are.na editorial "Information Systems"](https://www.are.na/editorial/information-systems); [Are.na help: blocks](https://help.are.na/docs/getting-started/blocks)
- When a block is selected, the UI shows all channels it belongs to and the URL it came from. — [ArchDaily](https://www.archdaily.com/867900/arena-online-tool-for-contextualizing-the-internet-useful-to-architects-urbanists-designers/{{img}}) (older article, via search snippet)
- A Pratt Institute critique of the iOS app (Feb 2026) praises **no ads, no trending content, no engagement metrics**, and says the minimal UI supports focused, associative research. It faults the cryptic "0" notification badge and the initials avatar used as navigation. — [Pratt IXD critique](https://ixd.prattsi.org/2026/02/design-critique-are-na-ios-app-2/)

### Inferences
- Pinterest pins can already be saved to several boards. A **"Connections" panel** on the pin detail ("this pin is in your boards X, Y; source: domain.com") is cheap with the web API and gives the Are.na feel.
- Lesson from the critique: in a calm UI, every icon must still be legible. Avoid bare numbers or initials as navigation.

### Gaps
- Are.na's 2025–26 roadmap specifics (e.g. re-implementing block URLs) were seen only in a search snippet; not fetched.

## 3. Same Energy, Savee, mymind, Eagle, Raindrop.io, VSCO, Lummi, Muzli, Dribbble/Behance

### Takeaway
The best ideas: **"Combine" two images into one search** (Same Energy); **search by keyword, colour, image or tag with related items shown beside a save** (Savee); **no folders, auto-tags, plus a 2-minute swipe-to-keep/discard "Serendipity" session** and **Smart Spaces = saved searches** (mymind); **smart folders built from colour + tag + size + rating rules, ratings by number key, a shape (aspect) filter** (Eagle); **duplicate filter and dead-link detection** (Raindrop.io). Nothing was found on Lummi or Muzli, and Dribbble/Behance collections were not researched (gap).

### Cited Findings
**Same Energy**
- Fully visual search engine using deep learning, with no tags or metadata. Searching is free with no account; an account lets you save into **Collections**. **"Combine"** lets you pick a second image and returns results matching both. — [MakeUseOf](https://www.makeuseof.com/how-to-create-mood-boards-using-same-energy/); [same.energy/about](https://same.energy/about)

**Savee**
- Search by **keyword, colour, image or tag**. **Related**: visually similar items appear next to a save. Browser extensions for Chrome, Safari, Firefox and Edge, a Figma plugin, keyboard shortcuts. Pro $9/month (yearly). — [Savee features](https://savee.com/features) (vendor)
- Search redesign: paste a URL or upload a file, and Savee describes the image's visual language as a prompt-like text, then shows similar results. Colour search by name or HEX. — [Savee blog: new search](https://inspire.savee.com/new-search-on-savee/)

**mymind**
- No folders: one stream, items sorted by media type. AI auto-tags each item so you can search by keyword, **colour**, object or topic. "For your eyes only": no social feed, no ads. — [mymind help: How mymind works](https://mymind.helpscoutdocs.com/article/68-how-mymind-works)
- **Serendipity**: a "2-minute experience". Saved items resurface one at a time. **Swipe right to keep, left to forget** (desktop: arrow keys). You can expand a card to add notes or tags. Discards go to Trash and can be restored. Works best once you have many saves. — [mymind help: Serendipity](https://mymind.helpscoutdocs.com/article/44-rediscovering-things-with-serendipity)
- Serendipity launched Feb 2021; v2.0 in Feb 2024 added keep/discard per item. — [mymind blog (Feb 2024)](https://mymind.com/%CB%97%CB%8F%CB%8B-introducing-serendipity-v2-0-%CB%8E%CB%97); reviewers call it a favourite feature that improves as the library grows — [Saner.ai review](https://blog.saner.ai/mymind-reviews) (a competitor; treat with caution)
- **Smart Spaces** work like saved searches and update automatically when new items match. Spaces can be reordered by drag and drop (5 Sep 2025). — [mymind blog, 5 Sep 2025](https://mymind.com/new-updates-to-enhance-your-mind)
- **Stacks** (1 Jul 2025): clicking search shows grouped stacks; open one and keep typing to search inside it. AlternativeTo called the same feature "Clusters" (May 2025), so naming and dates differ. — [mymind blog, Jul 2025](https://mymind.com/%CB%97%CB%8F%CB%8B-introducing-stacks-%CB%8E%CB%97); [AlternativeTo, May 2025](https://alternativeto.net/news/2025/5/mymind-debuts-enhanced-clusters-for-better-content-organization-and-search)
- 30 Jul 2026 update: **screenshot recognition** (beta: screenshots become their own card type, searchable by text, objects and themes); keyboard search (Enter to focus, arrows to pick a type, Esc to reset); automatic dark/light following the OS; slash-command tables in notes. — [mymind blog, 30 Jul 2026](https://mymind.com/did-you-notice-these-mymind-updates)
- Oct 2025: automatic note summarisation and tagging, better PDF indexing. — [AlternativeTo](https://alternativeto.net/news/2025/10/mymind-introduces-automatic-note-summarization-and-tagging)
- Criticism: the auto-tagging is "not perfect" and the guest plan is capped at 100 items. — [abakcus review](https://abakcus.com/tools/mymind); [Saner.ai review](https://blog.saner.ai/mymind-reviews)

**Eagle (desktop asset manager)**
- **Smart folders** gather every item matching stacked conditions: colour ("almost the same" vs "similar" accuracy, any colour or hex code), several tags, file type, date imported, keyword, source URL, dimensions, rating. They can be nested and given their own icon or colour. — [Eagle docs: smart folders](https://docs-en.eagle.cool/article/559-smart-folders)
- Rate items 1–5 with number keys and filter by rating. Keyword search with **minus-sign exclusion**. "Go to Folder" with fuzzy matching (⌘J). Colour search. **Shape filter** (four default shapes). Type filter. Title defaults to the image's alt text. Notes field. Source URL kept. Batch save of all images on a page. — [Eagle: tricks you must know](https://en.eagle.cool/support/article/tricks-you-must-know)
- After a colour-algorithm update, old items must be re-analysed by hand ("Re-analyze Colors"). — [Eagle docs](https://docs-en.eagle.cool/article/559-smart-folders)

**Raindrop.io**
- **Duplicates filter** (Pro): flags only exact URL matches and lists only the extra copies. **Broken-link checker** (Pro): dead pages get a ghost icon and can be filtered; an undated changelog entry says re-checks run every 6 months. Highlights are free (100 per bookmark); Pro adds notes and reminders on highlights. — [Raindrop help: duplicates](https://help.raindrop.io/duplicates); [Raindrop help: broken links](https://help.raindrop.io/broken-links)

**VSCO**
- **Canvas** (May 2025): an AI-powered collaborative moodboard. You can search VSCO and import photos into a board; includes text-to-image generation and "region prompt" regeneration. — [TechCrunch, 7 May 2025](https://techcrunch.com/2025/05/07/vsco-is-launching-an-ai-powered-collaborative-moodboard)

**Palette-extraction apps (category check)**
- Many 2025–26 iPhone apps extract palettes from photos: up to 10 colours per palette, export as images, JSON, CSS or Figma, or pick colours in real time from anywhere on the image. — e.g. [Palettes Lab](https://apps.apple.com/ca/app/palettes-lab/id6739775678), [Collex](https://apps.apple.com/us/app/id6761065934), [AlternativeTo palette-extractor list](https://alternativeto.net/feature/color-palette-extractor)

**Pinterest Shuffles (Pinterest's own collage app, context)**
- Cut objects out of photos, then rotate, resize and layer them into static or animated collages, with automatic object identification. Popular with Gen Z, later declined. Pinterest moved the idea into the main app as shoppable "Collages". — [TechCrunch 2022](https://techcrunch.com/2022/08/01/pinterest-debuts-a-new-app-shuffles-for-collage-making-and-moodboards/); [TechCrunch 2024](https://techcrunch.com/2024/05/01/pinterest-says-its-ai-powered-collages-are-now-more-engaging-than-pins)

### Inferences
- **Serendipity → "Rediscover" deck**: a swipe deck drawn at random from the user's saved pins (right = keep, left = remove from board, up = open). On-device and fits a 2-minute daily ritual. Highest fun-to-effort ratio in this survey.
- **Smart Spaces / Eagle smart folders → "Smart boards"**: local saved filters over cached pins (colour + keyword + aspect ratio + video/image + date saved), no server needed.
- **Same Energy "Combine" → "More like these two"**: Pinterest's web API offers related pins per pin. Fetching related pins for two pins and showing the overlap first (or interleaving them) gives a cheap "combine" feel. The API capability is inferred, not verified here.
- **Eagle shape filter → aspect chips** (portrait / square / landscape / tall): trivial because pin width and height come with the API.
- **Eagle minus-sign exclusion → "-word" in search** to hide pins with that word, filtered locally on returned results.
- **Raindrop duplicates → "Duplicate pins" cleaner** within the user's boards, using an image perceptual hash (dHash on a 9×8 thumbnail, cheap on an A9) or the same image URL.
- **Eagle 1–5 rating and notes → private local ratings and notes on pins**, stored on device (Pinterest has no private per-pin note). Ratings could be a long-press quick action.

### Gaps
- **Lummi** and **Muzli**: no relevant results in my searches; features not verified.
- **Dribbble/Behance collections**: not researched within the tool budget.
- Same Energy's current state in 2025–26 (whether saving still works) not confirmed; a 2023 Gigazine piece said saving and uploads were unavailable at that time.

## 4. Instagram, Apple Photos (iOS 18/26), Google Photos, Tumblr, Arc/Dia: gallery interactions worth copying

### Takeaway
iOS 26 Photos went back to a simple **two-tab Library/Collections** layout, with a reorderable **Pinned** section, **collapsible collections** and uniform small/large view options. Reviewers say this fixed the confusing iOS 18 single-page design and removed its swipe-between-views carousel. Instagram's **collaborative collections** (2023) let friends add to one saved collection inside a DM. Google Photos' 2025 changes are AI or cloud based and out of reach on a 6s. Arc's **Boosts gallery** (restyle sites, share themes) shows the appeal of user-made themes.

### Cited Findings
- iOS 26 Photos: separate **Library** (reverse chronological) and **Collections** tabs; search moved to the bottom right and is "much improved"; Collections holds Memories, Pinned, Albums and utilities. **Spatial scenes** (3D parallax from a photo) need an iPhone 12 or newer. — [9to5Mac, 28 Aug 2025](https://9to5mac.com/2025/08/28/ios-26-fixed-the-photos-app-its-more-powerful-than-ever/)
- Pinned appears at the top of Collections. Sections can be reordered. View options make all collections uniformly small or large, and each collection can be **collapsed or expanded**. Apple removed the iOS 18 carousel that let users swipe between views by accident. — [MacRumors iOS 26 Photos guide](https://macrumors.com/guide/ios-26-photos-app); [9to5Mac](https://9to5mac.com/2025/07/01/heres-everything-new-for-apple-photos-in-ios-26/); [TechCrunch, Jun 2025](https://techcrunch.com/2025/06/09/apple-brings-back-tabs-to-the-photos-app-in-ios-26) (several of these date from the beta period)
- A reader comment claims iOS 26 removed the ability to hide Collections categories. — [9to5Mac comments](https://9to5mac.com/2025/08/28/ios-26-fixed-the-photos-app-its-more-powerful-than-ever/) (anecdotal)
- Instagram **collaborative collections** (Mar 2023): save posts together in a group chat or one-to-one DM; any member can add or remove posts; a shared collection can't later be made private. — [TechCrunch, Mar 2023](https://techcrunch.com/2023/03/29/instagram-now-lets-you-bookmark-posts-with-friends-and-store-them-in-a-dedicated-space); [Instagram Help](https://help.instagram.com/iphone-app/3129045784070725). No 2025–26 change to Saved found.
- Google Photos 2025: redesigned editor with AI suggestions (May 2025, 10th anniversary), **album sharing by QR code**, photo-to-video and Remix (Jul 2025), "Ask" and Nano Banana restyling. All cloud or Gemini based. — [TechCrunch, 28 May 2025](https://techcrunch.com/2025/05/28/google-photos-debuts-redesigned-editor-with-new-ai-tools); [gHacks, 29 May 2025](https://www.ghacks.net/2025/05/29/google-photos-gets-a-redesigned-editor-and-an-option-to-share-albums-via-qr-code/); [9to5Google, Jul 2025](https://9to5google.com/2025/07/23/google-photos-photo-to-video/)
- Arc **Boosts**: change a site's colours and fonts and "zap" elements away. A **Boosts gallery** lets people apply others' designs with "Get Boost". Arc went into maintenance mode in 2025 with a reported sunset of 22 Dec 2026. Dia began adding "Arc's greatest hits" in Nov 2025. — [gHacks](https://www.ghacks.net/?p=195846); [TechCrunch, 3 Nov 2025](https://techcrunch.com/2025/11/03/dias-ai-browser-starts-adding-arcs-greatest-hits-to-its-feature-set); [Wikipedia: Arc](https://en.wikipedia.org/wiki/Arc_(web_browser)) (sunset date single-sourced; whether it happened is not confirmed)

### Inferences
- **The user's requested feature (swipe a multi-image pin's photos right in the grid)** matches the familiar Instagram feed carousel, and Cosmos added carousel covers in 2025. Implementation notes for UIKit:
  - Put a horizontal paging `UIScrollView` (or a nested `UICollectionView` with paging) inside each masonry cell that has more than one image. Show a small page-dot or "1/4" badge so people know they can swipe.
  - Resolve gesture conflicts: the outer feed scrolls vertically and the inner pager horizontally. Lock to the axis of the initial pan direction. On the first or last page, let the gesture fall through (the iOS 26 Photos lesson: accidental swipes between views frustrate people).
  - Performance on a 6s: decode only the visible page plus the next one at thumbnail size, keep only the cover image in the cell's memory cache, and cancel loads when the cell is reused.
- **"Pinned" boards row + collapsible sections** (Photos iOS 26) for the boards screen; **uniform small/large grid toggle**; pinch to change column count.
- **Share a board by QR code** (Google Photos) is simple with Core Image's QR generator on iOS 15, no server: encode the board's pinterest.com URL.
- **Themes gallery** (Arc Boosts): local accent colour, font and density presets, with themes shareable as small JSON or QR codes.
- **Collaborative boards** already exist on Pinterest. Surfacing "added by X" badges if the web API exposes it would mirror Instagram's shared collections (unverified that the API exposes this).

### Gaps
- Tumblr dashboard and Instagram 2025–26 Saved changes, Google Photos "Recap" and collage tool, and Apple Photos iOS 18 "Memories" behaviour on older devices: not found or not researched within budget.
- Dia: no evidence that it has a Boosts-like feature.

## 5. Cross-cutting feature ideas and which could run on-device on an A9 (iPhone 6s, 2 GB RAM, iOS 15)

### Takeaway
Most of the loved features (colour search, palette extraction, smart boards, rediscover deck, duplicate detection, notes and ratings, offline cache, poster export, QR sharing, slideshow, focus mode) can run on device with iOS 13–15 frameworks or simple pixel maths. The heavy pieces are visual similarity search via Vision feature prints (iOS 13+), which must run lazily in the background on small thumbnails, and AI-style auto-tagging, which is weaker on device. Anything generative, or features like Spatial Scenes (iPhone 12+), is out.

### Cited Findings
- Vision's image **feature print** request for image similarity arrived at WWDC 2019 (iOS 13), alongside **saliency**, **image classification** and face quality. — [WWDC19 session 222](https://developer.apple.com/videos/play/wwdc2019/222); [Apple sample: Analyzing image similarity with feature print](https://developer.apple.com/tutorials/data/documentation/vision/analyzing-image-similarity-with-feature-print.md) (minimum iOS 13)
- The newer Swift `GenerateImageFeaturePrintRequest` needs iOS 18, so on iOS 15 you must use the older `VNGenerateImageFeaturePrintRequest` class. — [Apple docs](https://developer.apple.com/documentation/vision/generateimagefeatureprintrequest.md)
- Pitfalls: pin the request revision when comparing prints across runs or OS versions (distances broke after WWDC23 for one developer). The simulator returned constant distances, while a real device worked. — [Apple forums 732876](https://developer.apple.com/forums/thread/732876); [Apple forums 721760](https://developer.apple.com/forums/thread/721760)
- An indie on-device duplicate-photo finder uses Vision embeddings and says on-device matching is fast on modern iPhones. No numbers given, and it is about recent hardware. — [DEV Community](https://dev.to/heocoi/i-built-an-on-device-duplicate-photo-finder-for-iphone-and-why-i-avoided-the-cloud-1ndn)
- Spatial scenes in Photos require an iPhone 12 or newer. — [9to5Mac](https://9to5mac.com/2025/08/28/ios-26-fixed-the-photos-app-its-more-powerful-than-ever/)
- Eagle shows that colour indexes need re-analysis when the algorithm changes, so version the stored colour data. — [Eagle docs](https://docs-en.eagle.cool/article/559-smart-folders)

### Inferences (feasibility on an A9, my own engineering judgment, not benchmarked)
| Feature (borrowed from) | On-device approach on iOS 15 / A9 | Feasibility |
|---|---|---|
| Swipe multi-image pin in grid (Instagram/Cosmos) | Nested paging scroll view, lazy thumbnail decode | Easy, mainly a gesture and memory concern |
| Colour / hex search, colour chips (Cosmos, Savee, Eagle, mymind) | Downscale each thumbnail to ~32×32, k-means or histogram into 5 colours, store in Lab space, ΔE match with "exact/similar" tolerance (Eagle) | Easy; a few ms per image |
| Palette extraction + copy hex / export swatch image (palette apps) | Same as above; render a swatch strip with UIGraphicsImageRenderer | Easy |
| Rediscover / Serendipity swipe deck (mymind) | Random sample of saved pins; keep/remove/open gestures | Easy |
| Smart boards / saved filters (mymind Smart Spaces, Eagle) | Local predicates over the cached pin index | Easy |
| Aspect-ratio, video-only, "-word" exclusion filters (Eagle) | Filter API results locally | Easy |
| Private notes and 1–5 ratings on pins (Eagle, Cosmos notes) | Local store (SQLite/Core Data) keyed by pin ID | Easy |
| Duplicate pins finder (Raindrop) | URL equality + 64-bit dHash on thumbnails | Easy |
| "More like this" visual similarity among own saves (Same Energy, Savee "related") | VNGenerateImageFeaturePrintRequest on ~300 px thumbnails, background queue, cache vectors; brute-force distance over a few thousand items | Medium: A9 has no Neural Engine (first in A11), so it runs on GPU/CPU. Index in idle time and while charging |
| Combine two pins (Same Energy) | Related-pins API for both pins, show intersection first | Easy (if the API returns related pins) |
| Auto-tags (mymind) | VNClassifyImageRequest (iOS 13) labels + pin title/description keywords | Medium; label quality is limited, so present as suggestions |
| Text in image search (mymind screenshot recognition) | VNRecognizeTextRequest (iOS 13), "fast" mode | Medium; run lazily |
| Offline boards (Raindrop/Eagle local library) | Disk cache of thumbnails + JSON for chosen boards | Easy; watch storage |
| Board → poster/collage export (Shuffles, VSCO Canvas) | Draw N pins into a grid or masonry image with UIGraphicsImageRenderer; share sheet | Easy; cap the size at ~2048 px for RAM |
| Share board as QR (Google Photos) | CIQRCodeGenerator | Easy |
| Slideshow / focus mode / infinity canvas (Cosmos) | Full-screen pager with Ken Burns pan; hide all chrome; auto-advance timer | Easy |
| Calm mode: hide counts, hide AI pins (Cosmos, Are.na) | UI toggles + keyword heuristic | Easy |
| Pinned boards + collapsible sections (Photos iOS 26) | Local ordering metadata | Easy |
| Subject cut-out stickers (Shuffles) | Needs VNGenerateForegroundInstanceMaskRequest (iOS 17) | Not feasible on iOS 15 / 6s |
| Generative restyle / AI search descriptions (Google Photos, VSCO, Savee) | Needs large models or a server | Not feasible |

### Gaps
- No published latency or memory figures for Vision feature prints or image classification on an A9 / iOS 15. Benchmark on a real 6s before committing to similarity search.
- The claim that the A9 has no Neural Engine (introduced with A11) is from general knowledge and was not re-checked in this session.
- Core Image's `CIKMeans` filter availability (believed iOS 14+) was not verified; a manual k-means on a 32×32 bitmap avoids depending on it.
- Context7 was not used: this was product research, not code. API availability above should be confirmed with Context7 or Apple docs before implementation.
