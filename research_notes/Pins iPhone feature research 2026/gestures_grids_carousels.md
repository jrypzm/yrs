# Gesture and interaction design for a Pinterest-style two-column grid on iPhone (UIKit, iOS 15, iPhone 6s)

Research date: 2026-12-25. Scope: interaction patterns for the `pins-ios` app (UIKit, built with `swiftc -target arm64-apple-ios15.0`, see `/home/user/Nrw/pins-ios/build.sh`).
What the app already does (read from source, not researched): pull-to-refresh (`UIRefreshControl`) in `Grid.swift`, `Screens.swift`, `Sections.swift`; long-press context menus with `previewProvider: nil` (`Grid.swift:432`, `Screens.swift:710`); a full-screen detail pager with `isPagingEnabled` and double-tap zoom (`Screens.swift:1072`, `Screens.swift:1140`, zoom range 1–4×).
Source quality: Apple's HIG haptics page and two Apple forum threads would not load (they returned only the page title, HTTP 403 or HTTP 429). Some points below therefore rest on search snippets of forum and Stack Overflow posts; these are marked.

## 1. Swiping a multi-image pin directly inside a grid tile (in-cell carousel)

### Takeaway
Pinterest itself lets people swipe a carousel Pin's cards right in the home feed. Swiping is the main way people move through a mobile carousel. Dots are a weak cue, so the tile needs a stronger one (a count badge, a peek, or a one-time nudge). In a custom waterfall grid, the practical UIKit build is a horizontal paging `UIScrollView` inside each multi-image cell. Each slide image should be decoded at tile size, and the next slide prefetched lazily.

### Cited Findings
- On Pinterest, users can swipe through a carousel Pin's images ("cards") directly from the feed. Saving a carousel saves the whole Pin, all cards included. — [Simple Pin Media](https://www.simplepinmedia.com/pinterest-carousel-pins/)
- A Pinterest carousel holds 2–5 images, images only (no video). — [Tailwind help](https://support.tailwindapp.com/en/articles/14809461-how-to-create-carousel-pins-for-pinterest) (third-party guide with an inconsistent date; treat as provisional)
- Discoverability is a known problem: creators are told to say "swipe" in their copy because pinners may not realise a carousel can be swiped. — [Simple Pin Media](https://www.simplepinmedia.com/pinterest-carousel-pins/)
- NN/g ("Carousels on Mobile Devices", Raluca Budiu, 19 Aug 2018):
  - The strongest cue is the "illusion of continuity": a half-visible next image or cut-off content at the edge.
  - Dots or lines are weak: small, often unnoticed, and usually drawn on top of the image.
  - Arrows can blend into busy images.
  - A gutter around the carousel reduces accidental edge swipes that trigger iOS back navigation.
  - It should take 3–4 swipes at most to reach the last item.
  - Auto-advance is easy to miss.
  - [NN/g](https://www.nngroup.com/articles/mobile-carousels/)
- NN/g also says dots are a particularly poor cue on mobile, and that most users don't know the dots can control the carousel. — [NN/g, designing effective carousels](https://www.nngroup.com/articles/designing-effective-carousels/) (search snippet)
- Baymard's mobile testing:
  - Swiping is users' preferred way to move through image galleries.
  - Users rarely managed to tap indicator dots without missed or accidental taps.
  - Its suggested baseline dot size is 8–10px.
  - [Baymard, page control UI](https://baymard.com/blog/page-control-ui) (search snippet)
- UXmatters: on mobile, dots are too small to tap, so they are only indicators. — [UXmatters 2019](https://uxmatters.com/mt/archives/2019/07/creating-effective-carousels.php) (search snippet)
- Nested scroll views (forum and Stack Overflow, anecdotal, mostly older iOS):
  - The outer view takes over when the inner one hits its content edge.
  - One suggested control is a dynamic failure requirement (`gestureRecognizer(_:shouldBeRequiredToFailBy:)`) plus `gestureRecognizerShouldBegin` to gate the outer pan.
  - Recognising both gestures at once makes both move together, which is usually wrong.
  - In one setup, the child view captured the first horizontal swipe.
  - [Apple forums 756754](https://developer.apple.com/forums/thread/756754); [SO 42517351 mirror](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/42517351/nested-uicollectionviews-scroll-issue-ios)
- On iOS 14+, a collection view nested in a cell only received touches when added to `contentView` with Auto Layout (reported working on iOS 15). — [Apple forums 661753](https://developer.apple.com/forums/thread/661753)
- Compositional layout supports per-section orthogonal scrolling: `.paging`, `.groupPaging`, `.groupPagingCentered`, `.continuous`, `.continuousGroupLeadingBoundary` (iOS 13+). `visibleItemsInvalidationHandler` lets you animate visible items as the section scrolls. — [Apple docs via Context7](https://developer.apple.com/documentation/uikit/uicollectionlayoutsectionorthogonalscrollingbehavior); [visibleItemsInvalidationHandler](https://developer.apple.com/documentation/uikit/nscollectionlayoutsectionvisibleitemsinvalidationhandler)

### Inferences
- **Architecture.** Orthogonal sections page whole sections, not single tiles inside a masonry column. The app's waterfall layout (`Grid.swift` computes its own column math) cannot use them for per-tile carousels. Use a horizontal `UIScrollView` per multi-image cell:
  - `isPagingEnabled = true`, `alwaysBounceVertical = false`, `isDirectionalLockEnabled = true`, `showsHorizontalScrollIndicator = false`, `scrollsToTop = false`.
  - Set `scrollsToTop = false` on every nested scroll view; otherwise status-bar tap-to-top can stop working, because iOS only scrolls to top when exactly one scroll view has it on (general UIKit behaviour, not re-verified here).
- **Gesture conflict.**
  - Horizontal-in-vertical nesting usually works without extra code: the inner scroll view can only move horizontally, so a vertical drag goes to the feed.
  - If testing shows the feed being stolen, subclass the inner scroll view. In `gestureRecognizerShouldBegin` for its `panGestureRecognizer`, return `abs(v.x) > abs(v.y) * 1.2` (velocity from `translation`/`velocity(in:)`). This makes it begin only on clearly horizontal drags.
  - At the first and last slide, set `bounces = true` but keep the rubber band short, so an over-swipe feels physical without stealing.
  - Keep about 8pt of grid gutter so swipes near the screen edge don't fire the system back gesture (NN/g gutter point).
- **Tap vs. swipe.** A scroll view inside a cell may swallow the tap that should open the pin. Add a `UITapGestureRecognizer` on the scroll view that calls the same open action as `didSelectItemAt`.
  - Alternatively, use the common trick: inner scroll view `isUserInteractionEnabled = false`, then `contentView.addGestureRecognizer(scroll.panGestureRecognizer)`. The cell keeps selection and still pages.
  - Both are unverified engineering options; test on device.
- **Indicators for a ~170pt-wide tile.** A real peek (showing 10–15% of the next image) shrinks every image and breaks the masonry look. Recommended instead:
  - (a) A small top-right pill like "1/4" (white text on black at 55–60% alpha; the app already has such a count badge styled in its tile code).
  - (b) Up to 5 tiny dots near the bottom edge (about 6pt, current dot white, others 50% white, on a subtle gradient scrim). Pinterest's cap of 5 cards keeps the dots short.
  - (c) A one-time "nudge" to fix discoverability: the first time a multi-image tile settles on screen, slide it about 24pt left and spring back (damping 0.8, response 0.35), at most once per app install or session.
  - (d) A live peek during the drag: the neighbouring slide is naturally visible while dragging.
- **Remember the page per pin.** Keep `[pinID: pageIndex]` in a dictionary so cell reuse doesn't jump back to slide 1. In `prepareForReuse`, cancel image loads and set `contentOffset` without animation.
- **Performance on iPhone 6s (A9, 2GB RAM).**
  - Create at most 3 image views per cell (previous, current, next), recycled as the page changes. Or create only `count` views when count ≤ 5.
  - Load slide 0 at once. Request slide 1 only when the cell is displayed (`willDisplay`) or when the user starts dragging (`scrollViewWillBeginDragging`).
  - Decode at tile pixel size, using the existing `PictureRequest.fit(... maxPoints:, scale:)` approach.
  - Never decode full-resolution detail images in the grid.
  - Offscreen cells should drop slides other than the current one.
- **Feedback on page change.** Call `UISelectionFeedbackGenerator.selectionChanged()` when the page index changes. It silently does nothing on iPhone 6s (see section 6), which is fine.
- **Accessibility.** Expose the carousel as one element with the `.adjustable` trait: swipe up or down with VoiceOver changes the slide (see section 8).

### Gaps
- I found no first-party description of how Instagram, Airbnb, Etsy, Zillow or the App Store build in-feed carousels, or their exact dot and counter specs. Statements about those apps would be from memory and are deliberately left out.
- Pinterest's own current in-feed indicator design (dots vs. counter) could not be confirmed. The search found only third-party marketing guides.
- No authoritative source found for the exact angle or velocity threshold UIKit uses to pick horizontal vs. vertical scrolling in nested scroll views. The 1.2 ratio above is a starting value to tune.

## 2. Double-tap to save or like with a heart burst, and undo toasts

### Takeaway
I found no UIKit-specific source for Instagram's effect. The common build is a double-tap recogniser, a heart image placed at the tap point, and a bouncy spring scale that pops past 1.0 and settles, then fades. In a grid where a single tap already opens the pin, double-tap adds a delay to every open, so it suits the detail view better (or needs a short custom double-tap window).

### Cited Findings
- Web and Flutter recreations of Instagram's like:
  - Scale the heart from 0 to 1 with a bouncy (overshooting) spring, with opacity and a small random rotation. — [Motion.dev example](https://motion.dev/examples/js-tap-double)
  - Pop the heart at the tap position, rotate it, and optionally fly it to a target such as the like button. — [pub.dev instagram_like_animation_button](https://pub.dev/documentation/instagram_like_animation_button/latest/)
  - Use CSS keyframes that overshoot then settle back for the bounce. — [DEV Community](https://dev.to/dailydevtips1/double-click-to-like-instagram-effect-in-javascript-hij)
- Apple WWDC23 "Animate with springs": springs model a physical spring and can start from any initial velocity, which suits gesture-driven motion. — [WWDC23 10158](https://developer.apple.com/wwdc23/10158)
- A spring can be specified as damping ratio plus response, which converts to stiffness = (2π/response)² and damping = 4π·dampingRatio/response at mass 1. — [nathangitter/fluid-interfaces Spring.swift](https://github.com/nathangitter/fluid-interfaces) (2018 sample)

### Inferences
- **Recipe (UIKit, iOS 15).**
  - Recogniser: `UITapGestureRecognizer(numberOfTapsRequired: 2)`.
  - Add a heart `UIImageView` (SF Symbol `heart.fill` or `pin.fill`, about 90pt, white with a soft shadow) at `location(in:)`. Start at scale 0.2, alpha 0, random rotation of ±15°.
  - Animate with `UIViewPropertyAnimator(duration: 0.35, dampingRatio: 0.5)` to scale 1.0 and alpha 1.
  - Then, after about 0.25s, animate to scale 1.15, alpha 0, translate y −40pt over 0.3s, and remove.
  - If Reduce Motion is on, use a plain 0.2s cross-fade at a fixed scale.
- **Save state and feedback.** Do the save itself optimistically and fire `UINotificationFeedbackGenerator.notificationOccurred(.success)`.
- **Undo toast.**
  - Slides up from the bottom safe area: "Saved to ‹Board› · Change · Undo".
  - Stays about 4s. Swipe down or tap to dismiss. Resets its timer while touched.
  - Announce it with `UIAccessibility.post(notification: .announcement, ...)` so VoiceOver users hear it.
- **Grid conflict.** Making single-tap-open wait for double-tap to fail (`require(toFail:)`) delays every open by the system double-tap timeout.
  - Options: (a) double-tap only on the detail screen. There the current double-tap means zoom, so either keep zoom (the Photos convention) or move save to a long-press or button there.
  - (b) A custom double-tap recogniser with a short window (about 0.2–0.25s), accepting that some double-taps open the pin.
  - (c) No double-tap in the grid; a quick-save button that appears on long-press.
  - Recommendation: (a) or (c). Keep the grid's single tap instant.

### Gaps
- No primary source (Instagram engineering post or Apple doc) for Instagram's exact heart timings, sizes or haptic. The numbers above are starting values, not measured from Instagram.
- No source found on the system double-tap time window on iOS.

## 3. Pinch to change the number of grid columns (Apple Photos style)

### Takeaway
UIKit supports this through `UICollectionViewTransitionLayout`, an interactive layout transition. Start it when the pinch begins, drive `transitionProgress` from the pinch scale, and finish or cancel on release past a threshold. The naive "recompute columns on each pinch step" approach works but does not animate smoothly.

### Cited Findings
- Apple's CollectionViewTransition sample shows a pinch-driven transition between layouts whose speed you control and can reverse mid-gesture. — [Apple sample](https://developer.apple.com/library/prerelease/ios/samplecode/CollectionViewTransition/Introduction/Intro.html)
- `UICollectionViewTransitionLayout` can be used as-is or subclassed. Its `transitionProgress` exposes completion. — [Apple docs](https://developer.apple.com/documentation/uikit/uicollectionviewtransitionlayout.md)
- A reported pattern: begin the interactive transition on pinch begin, update progress on change, then finish or cancel depending on a progress threshold at the end. — [gist barabashd](https://gist.github.com/barabashd/4eb05455951eae008d0a57221d13612e); [SO 77020408](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/77020408/how-to-make-like-apple-photos-collectionview-pinch-zoom)
- Known pitfall: in Apple's sample, the grid could become empty after pinching. Recomputing the column count on every pinch event works but jumps without animation. — same SO/sample sources above
- Third-party references: ResizableCollectionView (column change by pinch); TLLayoutTransitioning (pinch example that keeps the initially visible cells centred). — [ResizableCollectionView](https://www.github.com/chidori-app/ResizableCollectionView); [TLLayoutTransitioning](https://cocoapods.org/pods/TLLayoutTransitioning)

### Inferences
- **Column range.** Choose among 2, 3 and 4 columns (1 column = "big view" is optional).
  - Pinch in (scale < 1) adds a column; pinch out removes one.
  - Map progress = `clamp((1 − scale) / 0.4, 0, 1)` for zoom-out, mirrored for zoom-in.
  - Commit if progress > 0.5 or |velocity| > 0.5/s; otherwise cancel.
  - Fire `UIImpactFeedbackGenerator(style: .light)` at the moment of commit. Never fire per frame.
- **Masonry layouts.** Interpolating between two layouts interpolates each item's frame. That works when both layouts are precomputed for the same items. The app's custom column math must be able to produce a second layout for N±1 columns without re-querying data.
- **Keep the user's place.** Keep the item under the pinch centroid anchored: after `finishInteractiveTransition`, set `contentOffset` so that item's y stays under the fingers (the TLLayoutTransitioning idea).
- **Persistence and images.** Save the chosen column count in `UserDefaults`. Re-request images at the new tile pixel size only after the transition ends, to avoid decode spikes mid-gesture on the A9.
- **Simpler fallback** (cheaper on a 6s):
  - On commit, call `setCollectionViewLayout(_:animated: true)` with the new column count.
  - While pinching, apply a live `transform` scale to the collection view, then spring back as the new layout animates in.

### Gaps
- No source describing how Apple Photos itself builds its zoom. Photos also cross-fades between zoom levels, which goes beyond a simple layout interpolation.
- No measured performance data for interactive layout transitions on A9-class devices.

## 4. Long-press context menu with preview, drag and drop to boards, drag to reorder

### Takeaway
On iOS 13–15, use `collectionView(_:contextMenuConfigurationForItemAt:point:)` with a real `previewProvider` (a view controller showing the pin larger, with title and source). Use `previewForHighlightingContextMenuWithConfiguration` for a rounded-corner lift preview. The per-item "highlight preview" APIs are iOS 16+. Drag and drop (`UICollectionViewDragDelegate`/`DropDelegate`) has been available since iOS 11, with some reported leaks when combined with context menus.

### Cited Findings
- `collectionView(_:previewForHighlightingContextMenuWithConfiguration:) -> UITargetedPreview?` is an optional delegate method. Apple now lists it as deprecated in favour of the iOS 16 `highlightPreviewForItemAt` family. — [Apple docs](https://developer.apple.com/documentation/uikit/uicollectionviewdelegate/collectionview(_:previewforhighlightingcontextmenuwithconfiguration:).md); [deprecated symbols](https://developer.apple.com/documentation/uikit/uicollectionviewdelegate-deprecated-symbols.md); [forum 763232](https://developer.apple.com/forums/thread/763232)
- A developer reported the highlight-preview methods not being called when the configuration had `previewProvider: nil`. The thread had no confirmed answer. — [forum 763232](https://developer.apple.com/forums/thread/763232)
- Reported memory leak: returning `[UIDragItem]` from `itemsForBeginning` on a collection view that also has a context menu. — [forum 675457](https://developer.apple.com/forums/thread/675457)
- `UIContextMenuConfiguration` can cause a retain cycle if its closures capture `self` strongly. — [forum 675081](https://developer.apple.com/forums/thread/675081)
- Diffable data source `reorderingHandlers` not firing was reported. — [forum 661495](https://developer.apple.com/forums/thread/661495)

### Inferences
- **Upgrade the existing menus** (`Grid.swift:432`, `Screens.swift:710` pass `previewProvider: nil`) to supply a preview VC:
  - The pin image at aspect fit, max about 70% of screen height.
  - Title and domain below.
  - `preferredContentSize` set from the image ratio, so the preview opens at the right shape.
  - Commit on preview tap with `willPerformPreviewActionForMenuWith` → `animator.addCompletion { open detail }`. Tapping the preview then flows into the pin.
- **Menu content.**
  - Order: Save (submenu of recent boards), Download, Share, Copy link, "More like this", Hide (destructive, last).
  - Use `UIMenu(options: .displayInline)` groups for visual separation.
  - Keep the most used action first, because it sits nearest the finger.
- **Highlight shape.** Return a `UITargetedPreview` whose `UIPreviewParameters.visiblePath` is a rounded rect matching the tile's corner radius, so the lift shape matches the tile.
- **Drag to boards.**
  - `UICollectionViewDragDelegate.itemsForBeginning` returns a `UIDragItem` with `localObject = pin`. Provide `NSItemProvider` with the image URL for cross-app drops (iPad and Files).
  - In-app, show a bottom "board shelf" that slides up when a drag starts (`dragSessionWillBegin`) and accepts drops on board chips.
  - Fire `.medium` impact on lift and `.success` on drop.
  - On iPhone, drag and drop inside one app is enabled by default since iOS 15? Needs checking; `dragInteractionEnabled` must be set to true on iPhone on older versions.
- **Reorder inside a board** (own boards only): use `UICollectionView` interactive movement via drag and drop with `.move` proposals and `.insertAtDestinationIndexPath`. A masonry layout needs a custom placeholder.
- **Retain cycles.** Capture `[weak self]` in all `UIContextMenuConfiguration` closures. The existing code already does this.

### Gaps
- Whether `dragInteractionEnabled` defaults to true on iPhone in iOS 15 was not verified in this pass. Check the docs before building.
- No first-party Pinterest description of its long-press "quick save" radial or menu behaviour was found.

## 5. Swipe between items on a detail page, swipe down to dismiss, hero or zoom transitions

### Takeaway
Since iOS 18, UIKit has a built-in zoom transition (`preferredTransition = .zoom(sourceViewProvider:)`) with interactive swipe-down dismissal. It is not available on iOS 15, and iOS 18–26 forum reports describe glitches. On iOS 15, a custom `UIViewControllerAnimatedTransitioning` and `UIPercentDrivenInteractiveTransition` (or a pan-driven property animator) is needed. Apple's Fluid Interfaces principles (WWDC18) supply the physics: projection, velocity handoff to springs, rubber-banding, and interruptibility.

### Cited Findings
- WWDC24 session 10145 introduces UIKit and SwiftUI zoom transitions. `UIViewController.Transition.zoom(options:sourceViewProvider:)` has an options closure that decides whether an interactive dismissal may begin. **iOS 18+ only.** — [WWDC24 10145](https://developer.apple.com/videos/play/wwdc2024/10145/); [Apple docs zoom(options:sourceViewProvider:)](https://developer.apple.com/documentation/uikit/uiviewcontroller/transition/zoom(options:sourceviewprovider:).md)
- Reported problems:
  - The zoom dismissal misbehaves if the source grid is still scrolling (a quick fling, then lift) — iOS 18.
  - Swipe-to-dismiss stops working when the stack is built with `setViewControllers` — [forum 792753](https://developer.apple.com/forums/thread/792753).
  - Still present on iOS 26.3; the workaround rebuilds the grid after dismissal but makes the source flash.
  - [forum 794923](https://developer.apple.com/forums/thread/794923); [forum 796805](https://developer.apple.com/forums/thread/796805?page=2)
- Fluid interfaces (WWDC18 session 803): interfaces should be responsive, interruptible and redirectable. — [WWDC18 803](https://developer.apple.com/wwdc18/803); [nilotic notes](https://nilotic.github.io/2018/09/20/Designing-Fluid-Interfaces.html)
- **Projection** (where a flung object would come to rest): `distance = (velocity/1000) * decelerationRate / (1 − decelerationRate)`, using `UIScrollView.DecelerationRate.normal.rawValue` (≈0.998). Use it to pick the snap target on release. — [fluid-interfaces Pip.swift](https://github.com/nathangitter/fluid-interfaces); [Schnorr, "On Intent and Projection"](https://medium.com/ios-os-x-development/gestures-in-fluid-interfaces-on-intent-and-projection-36d158db7395)
- Velocity handoff: pass the finger's release velocity into the spring as `initialVelocity`, relative to the remaining distance. The sample uses damping 0.8, response 0.3 for a drawer; damping 1, response 0.4 for a PiP snap. — [fluid-interfaces Momentum.swift / Pip.swift](https://github.com/nathangitter/fluid-interfaces)
- Rubber-banding in that sample: `offset = sign · |offset|^0.7` while dragging past a limit; spring back with damping 0.6, response 0.3. — [fluid-interfaces Rubberbanding.swift](https://github.com/nathangitter/fluid-interfaces)
- Building a pager with a paging `UICollectionView` (rather than a nested `UIPageViewController`) avoided the first pan being ignored. — [forum 785907](https://developer.apple.com/forums/thread/785907)

### Inferences
- **Detail pager (swipe between pins).** The current detail uses a paging `UIScrollView` with one `ZoomPage` per URL (`Screens.swift:1072`).
  - For swiping between *different pins* (not only the slides of one pin), use a horizontal paging `UICollectionView` whose data is the feed array, starting at the tapped index. This recycles pages; creating all pages up front would not.
  - Prefetch ±1 pins at detail resolution and ±2 at thumbnail resolution.
  - With pins nested inside pins (slides), route inner swipes to the slide scroller first. Hand off to the outer pager only when at the first or last slide (the forum's "outer begins when inner is at an edge" approach).
- **Swipe down to dismiss (iOS 15).**
  - Use a `UIPanGestureRecognizer` on the detail that begins only when the drag is mostly vertical, downward, and the zoom page is at `zoomScale == 1`.
  - While dragging: translate the image with the finger, scale it to `1 − min(dy/screenH, 0.4)·0.5`, and fade the background alpha to `1 − dy/400`.
  - On release: dismiss if `dy + project(vy) > 120pt` or `vy > 800pt/s`; otherwise spring back with damping 0.8, response 0.3 and the hand-off velocity.
  - Run it as the interactive part of a custom transition, so the grid is visible underneath.
- **Hero transition (iOS 15).**
  - Present the detail with `modalPresentationStyle = .custom` or `.overFullScreen` and a transitioning delegate.
  - Snapshot the grid tile's image view, convert its frame to window coordinates, then animate frame and corner radius (12→0) to the detail's aspect-fit frame. Use a spring of damping 0.9, response 0.35, and cross-fade the chrome.
  - On dismiss, animate back to the *current* tile's frame, scrolling the grid so the item is visible first (`scrollToItem(at:, at: .centeredVertically, animated: false)`). Hide the real tile during the animation.
  - If the tile is off-screen or missing, fall back to a fade plus scale to 0.9.
  - On iOS 18+, `preferredTransition = .zoom` can be adopted behind `if #available(iOS 18, *)`, but test the reported glitches. Keeping one custom transition for all versions is simpler.
- **Reduce Motion.** Replace the zoom and hero transitions with a cross-fade (Apple's own Reduce Motion behaviour), and turn off the rubber-band scale effect.

### Gaps
- Apple's exact constants for Photos' swipe-to-dismiss (distance and velocity thresholds) are not published. The 120pt and 800pt/s values are starting values to tune on device.
- Instagram's and Pinterest's detail-transition implementations are not described in any primary source found.

## 6. Haptics: which generator for which moment, and what works on iPhone 6s

### Takeaway
Use selection feedback for discrete value changes (carousel page, column count steps), light or medium impact for physical "snaps" (pinch commit, drag lift), and notification success, warning or error for outcomes (saved, failed). The iPhone 6s has a first-generation Taptic Engine, but developer reports consistently say `UIFeedbackGenerator` subclasses do nothing on it (they need the iPhone 7's second-generation engine). Core Haptics needs iPhone 8 or later. So on a 6s, haptics are effectively off unless you use undocumented system sound IDs.

### Cited Findings
- Feedback types: notification (`.success`/`.warning`/`.error`) for outcomes; impact (`.light`/`.medium`/`.heavy`/`.soft`/`.rigid`) for collisions or snaps; selection for moving through discrete choices. Call `prepare()` beforehand to cut latency. Tie each haptic to a meaningful event, be consistent, don't overuse, and always pair with visuals. — [Apple HIG Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics) (page body did not load; these points come from the fetch tool's general summary and Apple's API docs, so re-check the live HIG); [UIFeedbackGenerator docs](https://developer.apple.com/documentation/uikit/uifeedbackgenerator.md)
- `UIFeedbackGenerator` is iOS 10+. Its subclasses are Impact, Selection, Notification and (newer) Canvas. — [Apple docs](https://developer.apple.com/documentation/uikit/uifeedbackgenerator.md)
- iPhone 6s:
  - Developers report that none of the three feedback types work on a 6s. The 6s is "feedback support level 1", while level 2 (iPhone 7+) is needed.
  - A Stack Overflow answer says the API works on iPhone 7 and later and not on the 6s or 6s Plus, despite their Taptic Engine.
  - Sources: [Apple forums 62222](https://developer.apple.com/forums/thread/62222) (search snippet); [SO answer mirror](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/a/41298303); [SO 52450038](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/52450038/ios-haptic-feedback-not-firing)
- Core Haptics is supported on iPhone 8, iPhone X and later. — [Apple forums 103511](https://developer.apple.com/forums/thread/103511) (search snippet)
- The 6s and 6s Plus have a first-generation Taptic Engine. Undocumented `AudioServicesPlaySystemSound` IDs are 1519 (peek), 1520 (pop) and 1521 (triple "nope"). Because they are undocumented, they could disappear without notice. — [SO 33425586](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/questions/33425586/vibrate-iphone-6s-manually-like-peek-and-pop); [Apple forums 95221](https://developer.apple.com/forums/thread/95221)
- An iOS 18.3 beta report describes haptics stopping until restart, a software bug unrelated to the 6s. — [Apple forums 773026](https://developer.apple.com/forums/thread/773026)

### Inferences
- **Mapping for this app:**

  | Moment | Generator |
  |---|---|
  | Carousel page change | selection |
  | Pinch commits a new column count | impact `.light` |
  | Drag lift | impact `.medium` |
  | Drop onto board | notification `.success` |
  | Saved / downloaded | notification `.success` |
  | Save failed | notification `.error` |
  | Pull-to-refresh crosses its trigger point | impact `.light` (the system refresh control may already do this; avoid doubling) |
  | Long-press menu | none (the system provides it) |

- **Implementation.**
  - Keep one shared generator per type in a small `Haptics` helper.
  - Call `prepare()` on gesture `.began` (e.g. pinch began, drag began), not at app start.
  - Calls on unsupported hardware are harmless no-ops, so no device check is needed for the public API.
- **6s fallback.** Optionally use 1519 (peek) for "saved" on devices without level-2 feedback.
  - Recommendation: **don't**. It is undocumented, carries App Store risk, and is not needed. The app should rely on visual confirmation (heart pop, toast, checkmark morph) so it feels complete on a 6s.
- **Testing.** Haptic behaviour can only be tested on iPhone 7 or later hardware, not on the simulator or a 6s.

### Gaps
- Apple's official statement about which devices support `UIFeedbackGenerator` could not be loaded. The iPhone 7+ requirement rests on consistent developer reports, not Apple text seen in this session.
- The live HIG haptics page text was not retrieved, so the HIG's exact per-pattern wording is unverified.

## 7. Pull-to-refresh, scroll-to-top, rubber-banding, "new pins" pill, skeletons and placeholder colours

### Takeaway
Little primary research exists on these micro-patterns. The physics building blocks are sourced: the rubber-band exponent and spring values from Apple's WWDC18 fluid interfaces samples. Everything else here is engineering recommendation, tuned to keep the 6s smooth.

### Cited Findings
- Rubber-band formula `sign·|x|^0.7`, spring back with damping 0.6, response 0.3; projection formula for flicks. — [fluid-interfaces](https://github.com/nathangitter/fluid-interfaces) (2018 WWDC18-companion sample code)
- Fluid interfaces should be interruptible and redirectable: a new touch should catch an in-flight animation rather than wait for it. — [WWDC18 803](https://developer.apple.com/wwdc18/803); [Gitter repo, "Acceleration Pausing" at 10:40](https://github.com/nathangitter/fluid-interfaces)
- NN/g warns that auto-advancing content is easy to miss. The same applies to content that changes under the user without notice. — [NN/g](https://www.nngroup.com/articles/mobile-carousels/)

### Inferences
- **Pull-to-refresh.** Keep the system `UIRefreshControl` (already used): it gives native rubber-banding and haptics on supported devices.
  - When a refresh brings new content, insert it above and keep the current scroll position. Then show a "↑ New pins" pill (capsule, 36pt high, blurred `UIVisualEffectView` with `.systemThinMaterial`, 12pt below the safe-area top). Tapping it scrolls to top with animation and dismisses it.
  - Auto-hide the pill after about 6s or when the user scrolls up past the new items.
  - Don't jump the feed under the user's finger (the "content changes unnoticed" problem).
- **Scroll-to-top.**
  - Status-bar tap works only if exactly one visible scroll view has `scrollsToTop = true`, so set it false on all in-cell carousels and the detail pager.
  - Also re-tap the active tab bar item to scroll to top (and, if already at the top, refresh). This is common across feed apps; implement it in `tabBarController(_:didSelect:)` by checking whether the selection was a re-selection.
- **Skeletons and placeholders.**
  - Fill each tile with its pin's dominant colour if the API provides one; otherwise use `secondarySystemBackground`. The tile already reserves its height from `pin.ratio`, so nothing shifts.
  - Fade the image in over 0.15–0.2s only if it arrives after the cell is visible. Show cached images instantly with no fade.
  - Avoid animated shimmer gradients on the 6s: many simultaneously animating gradient layers cost GPU time. A static tint, or a single slow (1.2s) opacity pulse on the whole grid, is cheaper.
  - Respect Reduce Motion by not pulsing.
- **Rubber-banding.** For custom draggable surfaces (dismiss pan, sheets, the toast), apply `|x|^0.7` resistance beyond limits and spring back with the WWDC18 values.

### Gaps
- No primary sources found on Pinterest's "new pins" pill or its dominant-colour placeholder implementation. Pinterest engineering posts on these were not located in this pass.
- No measured data on shimmer animation cost on A9 devices. The advice is based on general Core Animation cost reasoning.

## 8. Accessibility of these gestures (VoiceOver custom actions, Reduce Motion)

### Takeaway
Every gesture-only action (swipe the carousel, double-tap to save, long-press menu, pinch for columns, swipe to dismiss) needs a VoiceOver-reachable equivalent. Use the adjustable trait for slide position, custom actions for save, share and hide, and visible buttons for column count and close. Check `UIAccessibility.isReduceMotionEnabled` (iOS 8+) to swap zooms, bounces and nudges for fades.

### Cited Findings
- `UIAccessibility.isReduceMotionEnabled` (iOS 8+) reports the Reduce Motion setting. — [Apple docs](https://developer.apple.com/documentation/uikit/uiaccessibility/isreducemotionenabled)
- `UIAccessibilityTraits.adjustable` is for elements adjusted through a range (sliders, pickers). Using it requires implementing `accessibilityIncrement()`/`accessibilityDecrement()`. — [Apple docs](https://developer.apple.com/documentation/uikit/uiaccessibilitytraits/adjustable)
- `UIAccessibilityCustomAction(name:actionHandler:)` creates named actions that VoiceOver exposes in the Actions rotor. Add them to the element's `accessibilityCustomActions`. — [Apple docs](https://developer.apple.com/documentation/uikit/uiaccessibilitycustomaction)
- Small dots are hard to hit and unknown to many users, so they should never be the only control. — [Baymard](https://baymard.com/blog/page-control-ui); [NN/g](https://www.nngroup.com/articles/designing-effective-carousels/)

### Inferences
- **Grid tile.**
  - One accessibility element per tile. Label: pin title, or "Image" plus domain. Add "photo 2 of 4" to the value for carousels.
  - Traits `.button` (opens) plus `.adjustable` for carousels: increment or decrement pages the in-cell scroller and posts `.layoutChanged` or an announcement.
  - Custom actions: "Save", "Save to board…", "Share", "Download", "Hide pin", "More like this". These mirror the context menu, so long-press isn't required.
- **Detail.**
  - Add the close button to the accessibility tree even if hidden visually while immersive.
  - Implement `accessibilityPerformEscape()` (two-finger Z scrub) to dismiss.
  - Expose next and previous pin via `accessibilityScroll(_:)` (three-finger swipe) or adjustable.
- **Pinch columns.** Offer the same choice in a menu, e.g. a toolbar "Grid size" with 2/3/4 options. Pinch is not discoverable and is hard for some motor abilities.
- **Reduce Motion behaviour.**
  - Zoom and hero transitions become a cross-fade.
  - The heart pop becomes a static fade-in.
  - No first-run carousel nudge.
  - No skeleton pulse.
  - Springs become critically damped (damping 1.0).
  - Listen for `UIAccessibility.reduceMotionStatusDidChangeNotification` to update live.
- **Visual confirmations for haptic-only signals** (important on 6s and for deaf-blind users relying on other cues): pair every haptic with a visual state change and, for saves, an announcement.

### Gaps
- No usability study found on VoiceOver users and in-feed carousels specifically.
- Apple HIG "Gestures" and "Page controls" pages were not fetched in this pass. Their exact wording on providing alternatives to custom gestures is not quoted here.
