# Pinterest official iOS/Android features 2024 – Dec 2026, and what users love and hate about them

Research date: 2026-12-25. Scope: Pinterest's own apps, to get ideas for a light third-party iPhone client (iOS 15+, iPhone 6s) that uses only pinterest.com's web resource API (BaseSearchResource, BoardFeedResource, RelatedModulesResource, etc.) plus on-device processing, with no server of its own.
How to read this: every fact has an inline source. "Single source" marks claims I could not check against a second source. The **3P feasibility** notes are my own judgement (not sourced), and they are grouped under each section's Inferences.

## Q1. Which features launched 2024–2026, and how does each work for the user?

### Takeaway
From 2024 to 2026 Pinterest spent most of its effort on AI and shopping: collage remix (2024); visual search with a refinement bar, AI labels and "see fewer AI" controls (2025); redesigned boards with tabs such as More Ideas, Make It Yours and All Saves (Oct 2025); Pinterest Assistant (pilot Nov 2025, most US users by Jul 2026, Compare in Nov 2026); and Restyle, AI room redesign on iPhone in the US/CA (Sep 2026). Most of these depend on Pinterest's server-side AI. The parts a third-party client can realistically copy are the presentation patterns: board tabs, refinement chips, swipeable carousels, AI hiding and colour/attribute filters.

### Cited Findings — dated feature list

**2024**
- **Collages: remix + video export (24 Sep 2024).** You can start your own collage from someone else's. Creators decide whether remixing is allowed and can change that at any time. Collages can be downloaded as video to share on other platforms, and the collage URL can go into an Instagram Story link sticker. Available globally on iOS and Android. Collages are an interactive Pin format built from cut-outs, introduced in 2023; Pinterest said the number created grew 418% in 2024. — [Pinterest Newsroom](https://newsroom.pinterest.com/news/introducing-new-ways-to-create-and-share-collages); consistent with [TechCrunch](https://techcrunch.com/2024/09/24/pinterest-launches-a-feature-to-let-users-remix-collages-created-by-others) and [Social Media Today](https://www.socialmediatoday.com/news/pinterest-adds-collage-remix-sharing-options/727961/)
- **Shuffles (standalone collage app, from 2022).** It was still receiving App Store updates in August 2024. I found no source saying it has been shut down. — [App Store listing](https://apps.apple.com/us/app/shuffles-by-pinterest/id1573869498); original launch: [TechCrunch 2022](https://techcrunch.com/2022/08/01/pinterest-debuts-a-new-app-shuffles-for-collage-making-and-moodboards/)
- **Pinterest Predicts 2025 (5 Dec 2024).** A list of 20 trends across home, fashion, beauty, food and travel, based on year-over-year growth in searches. Pinterest claims 80% accuracy over five years and says 65% of the trends are driven by Gen Z. It came with limited product "drops" on 9–13 Dec. — [Pinterest Newsroom](https://newsroom.pinterest.com/en-gb/news/pinterest-predicts-20-bold-trends-for-2025/); [Pinterest Business blog](https://business.pinterest.com/en-au/blog/pinterest-predicts-2025-is-here/)

**2025**
- **GenAI labels (30 Apr 2025).** An "AI modified" label appears at the bottom left of an image Pin in close-up. Pinterest detects AI content from image metadata and its own classifiers, and creators can appeal a wrong label. — [TechCrunch](https://techcrunch.com/2025/04/30/pinterest-launches-new-tools-to-fight-ai-slop/); [Pinterest Newsroom](https://newsroom.pinterest.com/en-ca/news/introducing-gen-ai-labels/). Wrong labels do happen ([SimplePin Media](https://www.simplepinmedia.com/2025-pinterest-features/)), and WIRED reported that ads are not labelled (via [Techbeat](https://www.techbeat.co/pinterests-takeover-slop/), single secondary source).
- **Visual search upgrade (5 May 2025).**
  - A **refinement bar** narrows results by attributes such as colour, style, fabric or occasion. For example, "style → Y2K" on an outfit, or "occasion → formal" for a blue blazer.
  - Queries can combine an image and text, using multimodal embeddings; visual language models (VLMs) generate the descriptive words.
  - An **animated glow** highlights objects you can shop.
  - **Long-press any Pin in the home feed** to start a visual search.
  - At launch it covered women's fashion only, in the US, CA and UK.
  — [Pinterest Newsroom](https://newsroom.pinterest.com/news/introducing-new-visual-search-features/); also [TechCrunch](https://techcrunch.com/?p=3002723) and [PYMNTS](https://www.pymnts.com/news/ecommerce/2025/pinterest-bets-on-new-visual-search-features-to-fuel-personalization/)
- **Auto-collages (Jun 2025, Cannes; advertisers).** Turns an advertiser's catalogue into swipe-through shoppable collages. In early tests these were saved at twice the rate of product Pins. Also announced: a Trends tool with Shopping Trends, Trends in the Spotlight and Editor Picks. — [Pinterest Newsroom](https://newsroom.pinterest.com/news/introducing-auto-collages-shopping-and-trend-forecasting-cannes-2025/); [TechCrunch](https://techcrunch.com/2025/06/11/pinterest-tests-an-ai-feature-that-lets-advertisers-turn-their-catalogs-into-shoppable-collages/)
- **Swipe navigation removed (around June 2025).** Users could no longer swipe left/right between pins or swipe down to close a pin, and had to tap a small back arrow instead. Users complained about losing one-handed browsing. Pinterest made no statement. — [TechIssuesToday](https://techissuestoday.com/pinterests-latest-update-has-users-losing-their-minds/); [PupuWeb](https://pupuweb.com/why-did-pinterest-remove-swipe-discover-the-surprising-user-reactions/). Both are low-authority blogs, and the exact platform is not stated. A separate 2026 complaint asks for swipe-based short videos back ([Sikayetvar](https://www.sikayetvar.com/en/pinterest-us/pinterest-removed-swipe-based-videos-and-ruined-content-discovery)).
- **Sep 2025:** "Where to Buy" retailer links on product pins, and a test of Top-of-Search ads, which place ads within the first 10 search results. — [SimplePin Media](https://www.simplepinmedia.com/2025-pinterest-features/) (single source)
- **GenAI content controls (16 Oct 2025; food & drink added 12 Dec 2025).**
  - Where: Settings → "Refine your recommendations", or a Pin's ⋯ menu → "see fewer AI Pins" for that category.
  - Categories at launch: architecture, art, beauty, entertainment, men's/women's/children's fashion, health, home decor, sport. Food & drink was added in December.
  - It applies to eligible **image** Pins only; AI video cannot be reduced.
  - Rollout: Android and web first, iOS over the following weeks.
  — [Pinterest Newsroom](https://newsroom.pinterest.com/en-ca/news/pinterest-rolls-out-new-tools-to-give-users-more-control-over-gen-ai-content/); [9to5Mac](https://9to5mac.com/2025/10/16/pinterest-adds-a-less-ai-slop-toggle-but-all-apps-need-an-off-button-poll/) (source of the AI-video limit); [TechCrunch](https://techcrunch.com/2025/10/16/pinterest-adds-controls-to-let-you-limit-the-amount-of-ai-slop-in-your-feed/?sidebar=a)
- **Board redesign with tabs (27 Oct 2025, global over several months).**
  - **More Ideas:** recommended related Pins. Shown on beauty, recipe, art and most other boards.
  - **Make It Yours:** product and content recommendations. Shown on fashion and some home-decor boards.
  - **All Saves:** every Pin you have ever saved.
  - **"Styled for you"** (test, US/CA): AI collages built from the fashion Pins on a board, so you can mix and match an outfit.
  - **"Boards made for you"** (test, US/CA): boards made by editors plus AI, delivered to the home feed and inbox.
  — [Pinterest Newsroom](https://newsroom.pinterest.com/news/pinterest-boards-get-ai-powered-upgrade-for-personalized-experience/); [eMarketer](https://www.emarketer.com/content/pinterest-s-new-ai-powered-boards-promise-higher-user-engagement-advertising-potential); [The AI Insider](https://theaiinsider.tech/2025/10/30/pinterest-introduces-new-ai-powered-personalization-features-to-transform-user-boards/)
- **Pinterest Assistant (pilot Oct/Nov 2025).** A conversational, visual-first helper for search and shopping. You can pair a Pin image with a spoken question. — [Social Media Today](https://www.socialmediatoday.com/news/pinterest-adds-ai-search-assistant-visual-spoken-queries/804304/); [SimplePin Media](https://www.simplepinmedia.com/2025-pinterest-features/) dates it to October and other coverage to November (small conflict).
- **Long-standing board tools, still current.**
  - Board sections: tap + to create one, then use **Organize** to select pins and move them.
  - Pinterest suggests section groupings based on a board's Pins.
  - Pins and sections can be reordered by drag-and-drop, with automatic saving.
  — [Pinterest Help: create a section](https://help.pinterest.com/en/article/create-a-board-section); [Pinterest Help: organize pins and sections](https://help.pinterest.com/en/article/organize-pins-and-sections); [Pinterest Creators blog](https://medium.com/pinterest-creators-blog-uk/step-up-your-pinterest-projects-with-new-board-organisation-tools-ebd769b0e733)
- **Carousel Pins (long-standing).** Organic carousels have 2–5 images and can be **swiped right in the feed without opening the pin**; tapping opens the pin. Guides note that many pinners don't realise they can swipe, so creators add "swipe" calls to action. Only business accounts can create carousels, on desktop. — [SimplePin Media: carousel pins](https://www.simplepinmedia.com/pinterest-carousel-pins/); [Pinterest Help: create a carousel](https://help.pinterest.com/en/business/article/create-a-carousel); [MarTech](https://martech.org/pinterests-new-promoted-carousel-ads-will-display-up-to-5-swipable-images-in-a-single-ad) (promoted carousels)

**2026**
- **Promote a Pin (24 Mar 2026, US first).** Any user can pay to boost a Pin's reach in a few steps. — [TechCrunch](https://techcrunch.com/2026/03/24/pinterest-launches-a-new-feature-to-promote-a-pin/)
- **Cannes, Jun 2026.** "**Ask Pinterest**", a separate experimental app in the US for conversational, visual, agentic shopping. Also Business Assistant (closed beta for advertisers), an MCP integration and a Performance+ creative model. — [Pinterest Newsroom](https://newsroom.pinterest.com/news/cannes-2026/); [Social Media Today](https://www.socialmediatoday.com/news/pinterest-launches-ai-powered-ad-and-shopping-tools/823218/)
- **Pinterest Assistant at scale (end of Jul 2026).** Available to most US users; Pinterest is starting to add memory and conversation history. — [Pinterest Q2 2026 earnings transcript](https://s204.q4cdn.com/369458543/files/doc_earnings/2026/q2/transcript/Q2-2026-Transcript.pdf), via search summary; I did not open the PDF myself.
- **Restyle (17 Sep 2026, beta).**
  - What it does: AI room redesign for home decor.
  - How you reach it: Search → Lens icon → Restyle, then take or upload a photo of a room.
  - What you can ask for: add art or furniture (including items from your saved Pins), change paint, lighting or plants, tap an object to swap, erase or refine it, or apply a whole-room style such as boho or industrial.
  - Availability: iPhone only, in the US/CA, for selected accounts.
  — [TechCrunch](https://techcrunch.com/2026/09/17/pinterest-teases-a-new-restyle-feature-that-lets-you-redesign-your-room-with-ai/); [Pinterest Help](https://help.pinterest.com/en/node/4354); [WeRSM](https://wersm.com/pinterest-restyle-ai-room-makeovers/). Also at the same event: Visual Search Ads in beta ([wpnews](https://wpnews.pro/news/pinterest-launches-visual-search-ads-and-ai-restyle-feature)).
- **Assistant update (13 Nov 2026).** A full-screen mode for follow-up questions and refining plans, and **Compare**, which puts similar products side by side with price, availability and reviews. Live on iOS in the US. **Wishlists** is in a limited iOS test. — [MediaPost](https://www.mediapost.com/publications/article/419420/pinterest-ai-assistant-offers-product-conversation.html) (via search summary; the page returned 403); [Chain Store Age](https://chainstoreage.com/pinterest-unveils-ai-shopping-tools-holidays). The Wishlists claim comes only from secondary summaries.

### Inferences (3P feasibility, my own judgement)
Each item is rated **Yes** (the client can do it), **Partial** or **No**.

- **Board tabs (More Ideas / All Saves): Yes.**
  - All Saves = BoardFeedResource for every board, or the user's pins feed, merged and sorted by date.
  - "More Ideas" for a board = RelatedModulesResource seeded with a few of the board's pins, de-duplicated against pins already saved, or a BaseSearchResource query on the board name.
  - "Make It Yours" shopping can be skipped, which suits users who dislike ads and shopping.
- **Refinement bar: Partial.**
  - The web search response usually includes guide/refinement tokens that can be shown as chips; this needs checking against a live response.
  - A local alternative is chips built from on-device image features: dominant colour via Core Image area average, and Vision `VNClassifyImageRequest` labels (iOS 13+, so it runs on iOS 15 on a 6s). These can filter the pins already loaded.
- **Long-press → visual search / "search part of an image": Partial.**
  - pinterest.com runs visual search on a cropped region through its own resource. Its exact name and parameters were not verified here and need sniffing.
  - Fallback: RelatedModulesResource on the whole pin.
  - A crop-box UI is cheap to build. Vision saliency (`VNGenerateAttentionBasedSaliencyImageRequest`, iOS 13) can suggest a starting crop.
- **Swipe a multi-image pin in the feed: Yes, and it matches the user's request.**
  - Carousel/multi-image pins carry several image entries in the pin JSON (the carousel data / multiple images). A paging view inside the grid cell, with small dots, reproduces what Pinterest itself does for carousels.
  - Pinterest's own users often miss that this is possible, so the cells need clear dots or a peek of the next image.
- **AI-slop hiding: Yes, and possibly better than official.**
  - The client can hide pins the web JSON marks as AI-generated, if a flag is present (needs checking).
  - Pinterest's own control doesn't cover video, so the client can let users hide video too, or add a "photos only" mode.
- **Swipe between pins / swipe down to close: Yes.** Pure UI. Pinterest removed it in 2025, so this is a clear opportunity.
- **Collages, Restyle, Assistant, Compare, "Styled for you": No as faithful copies.** These need server-side generative AI. A light local version is feasible: a moodboard/collage composer that places saved pin images on a canvas and exports a PNG. Subject cut-out (`VNGenerateForegroundInstanceMaskRequest`) is iOS 17+ only, so it is not available on an iPhone 6s.
- **Pinterest Predicts / Trends: Partial.** The client can show Pinterest's published trend keywords as search shortcuts (static list or scraped page). Real trend data needs Pinterest's Trends tool.
- **Board sections and Organize (move/select/reorder): Likely Yes.** The web app has board-section and move-pin endpoints (e.g. BoardSectionResource, PinResource update). They need to be confirmed with a signed-in session.
- **Auto-suggested sections: Partial, on device.** Cluster a board's pins with Vision `VNGenerateImageFeaturePrintRequest` distances (iOS 13+), together with title keywords, then propose section names.

### Gaps
- I could not reach the Pinterest Q2 2026 transcript PDF, the MediaPost Nov 2026 article or the Chain Store Age article directly, so the Assistant details rely on search summaries.
- Body-type ranges (2023), hair-pattern search (2021) and skin-tone ranges are older features; my searches this session returned nothing on them, so I could not confirm their 2024–2026 status.
- I found no source for a feature called "board auto-organize" or "AI board sections" in 2024–2026. The closest are suggested section groupings and the Oct 2025 board tabs.
- I found no 2024–2026 source on board notes (whether they still exist or were removed), group-board changes or a "save to profile without a board" feature.
- I did not check whether "Pinterest Predicts 2026" (expected Dec 2025) and "Predicts 2027" (expected Dec 2026) were published, or what they contain.
- The exact web resource names for visual or cropped search and AI flags in the pin JSON were not checked here; another track or a live capture should confirm them.

## Q2. What do users complain about most, and what do they praise?

### Takeaway
The main complaint from 2025 to 2026 is **AI slop**: AI images flooding feeds, searches and board suggestions, and AI video that the official toggle can't filter. After that come **more ads** (including scam "ghost store" ads), **shopping pushed into everything**, **broken or low-quality links**, **autoplay video with sound**, the **sign-up wall**, **login/account-recovery problems** and **lost gestures** (swipe navigation removed). Positive comments mostly look back to "the old Pinterest" of human-made inspiration; I found no fresh 2026 sources praising new features.

### Cited Findings
- CNN (22 Nov 2025): users report more ads, less wanted content and a constant flow of AI material, and say they no longer recognise the app. The headline frames Pinterest's AI strategy as backfiring. — [CNN](https://www.cnn.com/2025/11/22/business/pinterest-ai-social-media) (via search summary; the page returned 451). Similar points in [European Business Review](https://www.europeanbusinessreview.com/pinterest-users-push-back-as-ai-images-flood-the-popular-platform/).
- r/Pinterest users say most posts are now AI, which makes them consider leaving. AI images look convincing small but fall apart when enlarged. Recipe searches return AI dishes that can't be cooked. — [9to5Mac quoting Reddit](https://9to5mac.com/2025/10/16/pinterest-adds-a-less-ai-slop-toggle-but-all-apps-need-an-off-button-poll/); also [Futurism, Feb 2025](https://futurism.com/pinterest-ai-slop)
- Reddit users protested for months about more AI content in browsing, search and **board suggestions**, and some declared the site "dead". — [TechCrunch](https://techcrunch.com/2025/04/30/pinterest-launches-new-tools-to-fight-ai-slop/)
- The official toggle reduces AI content but doesn't remove it, and doesn't cover AI video, which rose after Sora. 9to5Mac's author argues apps need a full off switch. — [9to5Mac](https://9to5mac.com/2025/10/16/pinterest-adds-a-less-ai-slop-toggle-but-all-apps-need-an-off-button-poll/); [Tom's Guide](https://www.tomsguide.com/au/ai/tired-of-ai-slop-pinterest-lets-you-take-back-control-of-your-feed)
- WIRED (via Techbeat) found many ads leading to fake "ghost stores" with AI personas, and AI Pins without labels. — [Techbeat](https://www.techbeat.co/pinterests-takeover-slop/) (single secondary source)
- Top-of-Search ads were tested in Sep 2025, putting ads within the first 10 results. — [SimplePin Media](https://www.simplepinmedia.com/2025-pinterest-features/) (single source)
- An aggregator ranking lists Pinterest's top complaints as **video pins autoplaying with sound**, a **sign-up wall for browsing** and **too many search ads**. In a sample of 256 reviews from 19–21 Oct 2026, people reported the app stuck loading or showing "offline", refused logins, and 39 said deleting and reinstalling the app locked them out. — [unstar.app](https://unstar.app/blog/best-social-media-apps-compared-by-negative-reviews) and [unstar tag page](https://unstar.app/tr/blog/tag/negative-reviews) (via search summary; aggregator, single source)
- Account recovery after Facebook login was phased out: one Trustpilot reviewer spent over a month trying to get back in and found support unhelpful. — [Trustpilot](https://ca.trustpilot.com/review/pinterest.com) (anecdotal)
- Many posts redirect to low-quality or broken websites. — [G2 reviews](https://g2.com/products/pinterest/reviews?page=22) (via summary)
- Mobile video ads crowd out the still-image grid and break slow browsing. — [UX Collective essay](https://uxdesign.cc/how-werewolves-killed-my-pinterest-7c90319b92cd) (opinion)
- Removal of swipe navigation drew X/Reddit backlash (one-handed use). Users also reported missing usernames/titles under pins, NSFW ads, and an iPhone layout bug that squished posts. — [TechIssuesToday](https://techissuestoday.com/pinterests-latest-update-has-users-losing-their-minds/) (low-authority)
- "Download image" moved into the Android Share menu, drawing complaints. — via search summary of [unstar.app](https://unstar.app/blog/best-social-media-apps-compared-by-negative-reviews) (single source)
- Long-running web complaint: Pinterest's login wall pollutes Google Image results. The "Unpinterested!" extension (28k+ users) and the `-pinterest` search operator are workarounds. — [Input/Inverse 2021](https://www.inverse.com/input/culture/pinterest-sucks-google-image-photo-search-ruining-internet); [Gigazine](https://gigazine.net/gsc_news/en/20211109-how-pinterest-ruined-photo-search)
- Pinterest's own framing: the company says it aims to show high-quality, inspiring posts "whether it's AI generated or not". CEO Bill Ready reportedly said about 80% of Assistant searches are commercial. — via [CNN summary](https://www.cnn.com/2025/11/22/business/pinterest-ai-social-media); [MediaPost](https://www.mediapost.com/publications/article/419420/pinterest-ai-assistant-offers-product-conversation.html) (both via search summaries)
- Wider context: Meltwater found mentions of "AI slop" rose ninefold in 2025 compared with 2024. — [Euronews](https://euronews.com/next/2025/12/28/2025-was-the-year-ai-slop-went-mainstream-is-the-internet-ready-to-grow-up-now)

### Inferences
These are positioning ideas for a lightweight client, drawn from the complaints above.
- **Clean feed by default.** Strip promoted pins and shopping modules, never autoplay video with sound (or offer "videos muted / tap to play"), hide AI-labelled pins, and offer "hide all video".
- **Restore gestures.** Bring back swipe between pins, swipe down to close, and one-handed reach.
- **Dead-link guard.** Show the destination domain on the pin, and optionally mark known spam or "ghost store" domains with a local blocklist.
- **Link-free mode.** Many users only want the image. Make "save image to Photos" one tap (Pinterest moved its download option out of easy reach).
- **Optional sign-in.** Allow browsing without logging in via web resources wherever pinterest.com allows it (a direct answer to the sign-up wall). Sign-in stays optional, for saving.
- **Lightness as a selling point.** Complaints about stuck loading, "offline" errors and lockouts suggest messaging around reliability: offline cache, fast cold start.

### Gaps
- I found no first-hand App Store or Google Play review dataset for 2026 (counts, star distribution). Complaint rankings come from one aggregator.
- I couldn't read Reddit directly; quotes are from press excerpts.
- I found no reliable recent praise data. What users like (still-image grid, boards as moodboards, visual search quality) is inferred from what they say was lost, not from cited praise.
- I found no Hacker News thread from 2024–2026 specifically about the Pinterest app.

## Q3. Which small conveniences do power users ask for?

### Takeaway
I found few direct sources for 2024–2026 power-user requests. The ones I could confirm are: bring back swipe navigation and swipe-based video, easier image download, a real "AI off" switch including video, and fewer ads in search. Pinterest's own help pages show which bulk tools already exist (Organize lets you select many pins, then move or reorder them; drag-and-drop sections), which sets the minimum a client must match.

### Cited Findings
- Users want swipe left/right between pins and swipe down to close back. — [TechIssuesToday](https://techissuestoday.com/pinterests-latest-update-has-users-losing-their-minds/); [PupuWeb](https://pupuweb.com/why-did-pinterest-remove-swipe-discover-the-surprising-user-reactions/)
- Users want swipe-based short video back (said to have been removed about two years earlier). — [Sikayetvar complaint](https://www.sikayetvar.com/en/pinterest-us/pinterest-removed-swipe-based-videos-and-ruined-content-discovery) (single source)
- Users want a full off switch for AI, including video, rather than per-category "see fewer". — [9to5Mac](https://9to5mac.com/2025/10/16/pinterest-adds-a-less-ai-slop-toggle-but-all-apps-need-an-off-button-poll/)
- Existing bulk tools: Organize lets you multi-select pins, then move them to a section or another board; pins and sections can be reordered by drag-and-drop; mobile steps differ by device. — [Pinterest Help: organize](https://help.pinterest.com/en/article/organize-pins-and-sections); [pingenerator guide](https://pingenerator.com/nl/blog/how-to-organize-pinterest-boards-into-sections)
- You can hide a Pin from your home feed (official help article exists). — [Pinterest Help: hide a pin](https://help.pinterest.com/en/article/hide-a-pin-on-your-home-feed)
- Users who arrive from the web want to browse without the sign-up wall. — [Inverse](https://www.inverse.com/input/culture/pinterest-sucks-google-image-photo-search-ruining-internet); [unstar.app summary](https://unstar.app/blog/best-social-media-apps-compared-by-negative-reviews)
- Users want an easy image download (Android moved it into the Share sheet). — via [unstar.app summary](https://unstar.app/blog/best-social-media-apps-compared-by-negative-reviews) (single source)

### Inferences
Each item: the convenience, then whether a client using only web endpoints plus on-device processing can do it.
- **Sort boards** by name, last saved, pin count or custom order, kept locally: **Yes.**
- **Multi-select in any grid** (drag-select like iOS Photos): **Yes**, if the web write endpoints work with a session cookie.
  - Actions: save to board, move, delete, download to Photos, share.
- **Local pin notes / tags / colour labels**, stored on device and searchable: **Yes.** Officially, board notes' status is unknown (see Gaps).
- **Offline boards**: cache a board's images and metadata for flights: **Yes.** It just needs a storage cap, given the 6s's limited storage.
- **Duplicate finder** across boards (Vision feature prints or perceptual hash): **Yes.**
- **"Already saved" badge** on pins in feeds, using a local set of saved pin IDs: **Yes.**
- **Hide / mute rules**: by keyword, domain, creator, video, AI label or promoted status: **Yes.** This goes beyond Pinterest's single-pin hide.
- **Search history, saved searches, keyword chips**, and "search within my saves" (local full-text index of saved titles and descriptions): **Yes.**
- **Colour search inside a board**, using dominant colour from Core Image: **Yes.** It is a lightweight stand-in for the refinement bar.
- **Carousel swipe in the grid**, plus long-press peek (context-menu preview) to inspect a pin without opening it: **Yes.** It answers the user's explicit request.
- **Moodboard export**: arrange several saved pins on a grid or canvas and export an image. A light stand-in for collages; no subject cut-outs on iOS 15.

### Gaps
- I found no 2024–2026 sources on requests for board sorting, bulk delete, offline mode, notes on pins, archive boards or group-board fixes specifically. The Inferences above are design proposals, not documented user demand.
- I found no source on whether Pinterest still offers board notes or "unorganised ideas / quick save to profile" in 2026.
- Without signed-in testing I could not confirm which web write endpoints still accept requests from a non-browser client (CSRF and app-version headers).
