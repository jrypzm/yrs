# iOS 15 system features and APIs usable on iPhone 6s (A9, 2 GB, iOS 15.8.x) for the Pins UIKit app

Research date: 2026-12-25. Availability numbers come from Apple's documentation JSON (`developer.apple.com/tutorials/data/documentation/<path>.json`, fetched that day); the human-readable page is at the same path under `developer.apple.com/documentation/`. Build context checked in the repo: `pins-ios/build.sh` compiles every Swift file with one `xcrun swiftc -target arm64-apple-ios15.0 -Osize -wmo -parse-as-library` command into a single executable, copies `Info.plist` and PNG icons by hand, has no asset catalog, storyboard or Xcode project, signs ad hoc (`codesign -s -`), and zips a `Payload/` IPA for sideloading or TrollStore. `Info.plist` has `MinimumOSVersion 15.0`.

Legend used in the table: **OK** = works on iOS 15 and iPhone 6s · **NEWER iOS** = needs iOS 16 or later (cannot run on 6s at all) · **NEWER HW** = iOS 15 API exists but the 6s hardware lacks it · **EXT** = needs an extra app-extension target (.appex) · **swiftc** = can be built by the existing single `swiftc` command with no new target.

## Overall feasibility table

### Takeaway
Nearly everything a "convenient" Pins client needs is available on iOS 15 + 6s and fits the single-binary `swiftc` build: quick actions, context menus, inter-app drag and drop, Vision OCR, similarity and saliency, Core Image colour palettes, Spotlight, sheets with detents, PiP, BGTaskScheduler. The real blockers are: Live Text/VisionKit, App Intents, custom sheet detents and UIPasteControl (iOS 16+); Core Haptics (iPhone 8+); public UIFeedbackGenerator haptics, which are reported to do nothing on the 6s; and widgets, share and action extensions, which need a separate .appex target.

### Cited Findings

| Feature / API | Min iOS | iPhone 6s / A9 | Cost on A9 | Build | Gotchas |
|---|---|---|---|---|---|
| Home-screen quick actions `UIApplicationShortcutItem` (static in Info.plist + dynamic at runtime) | 9.0 — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationshortcutitem) | OK (6s has 3D Touch; firm press) | negligible | swiftc (static: Info.plist `UIApplicationShortcutItems`; dynamic: code) | With a scene delegate, handle in `windowScene(_:performActionFor:completionHandler:)` (iOS 13) — [Apple](https://developer.apple.com/documentation/uikit/uiwindowscenedelegate/windowscene(_:performactionfor:completionhandler:)); on cold launch the item arrives in the scene connection options instead (inference). `UIApplicationShortcutIcon(systemImageName:)` exists — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationshortcuticon/init(systemimagename:)) |
| `UIContextMenuInteraction` + `UIMenu` previews | 13.0 — [Apple](https://developer.apple.com/documentation/uikit/uicontextmenuinteraction) | OK (3D Touch or long press) | low; preview VC is built only when the menu opens | swiftc | `UIDeferredMenuElement` (async menu items, iOS 14) — [Apple](https://developer.apple.com/documentation/uikit/uideferredmenuelement); `updateVisibleMenu` iOS 14 — [Apple](https://developer.apple.com/documentation/uikit/uicontextmenuinteraction/updatevisiblemenu(_:)); `.displayInline` iOS 13 — [Apple](https://developer.apple.com/documentation/uikit/uimenu/options-swift.struct/displayinline) |
| Drag and drop out of the app on iPhone (`UIDragInteraction`, collection view drag) | 11.0 API; **inter-app on iPhone from 15** — [Apple](https://developer.apple.com/documentation/uikit/drag-and-drop) | OK on 15 | low (item provider loads lazily) | swiftc; no entitlements or Info.plist keys — [Apple](https://developer.apple.com/documentation/uikit/drag-and-drop) | `UICollectionView.dragInteractionEnabled` now defaults to `true`; in iOS 14 and earlier it was `false` on iPhone — [Apple](https://developer.apple.com/documentation/uikit/uicollectionview/draginteractionenabled). The drag gesture is a long press, so it competes with the context menu (inference) |
| `VNRecognizeTextRequest` (OCR; `.fast` / `.accurate`) | 13.0 — [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) | OK, CPU/GPU only (A9 has no Neural Engine) | WWDC19 slides: fast ≈0.25 s, accurate ≈2.0 s, accurate uses more memory — [WWDC19 #234 slides](https://devstreaming-cdn.apple.com/videos/wwdc/2019/234rye7511ohnx5dmvl/234/234_text_recognition_in_vision_framework.pdf?dl=1) (device not stated) | swiftc | Revision 3 and `automaticallyDetectsLanguage` are iOS 16 — [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequestrevision3), [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequest/automaticallydetectslanguage); on iOS 15 you get revision 2 and must set languages yourself |
| `VNGenerateImageFeaturePrintRequest` + `computeDistance` (similar or duplicate pins) | 13.0 — [Apple](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest), [Apple](https://developer.apple.com/documentation/vision/vnfeatureprintobservation/computedistance(_:to:)) | OK (revision 1 only) | model inference per image on CPU/GPU — run in the background on thumbnails | swiftc | Revision 2 is iOS 17 — [Apple](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequestrevision2); prints are not comparable across revisions (inference). Store prints, don't recompute |
| `VNClassifyImageRequest` (auto tags) | 13.0 — [Apple](https://developer.apple.com/documentation/vision/vnclassifyimagerequest) | OK | same class of cost as the feature print | swiftc | — |
| `VNGenerateAttentionBasedSaliencyImageRequest` (smart crop / focal point) | 13.0 — [Apple](https://developer.apple.com/documentation/vision/vngenerateattentionbasedsaliencyimagerequest) | OK | moderate; run once per image and cache the crop rect | swiftc | Objectness-saliency page did not resolve in my fetch (gap) |
| `VNRequest.usesCPUOnly` | 11.0 — [Apple](https://developer.apple.com/documentation/vision/vnrequest/usescpuonly) | OK | lets you keep the GPU free for scrolling | swiftc | `setComputeDevice(_:for:)` is iOS 17 — [Apple](https://developer.apple.com/documentation/vision/vnrequest/setcomputedevice(_:for:)) |
| Live Text `ImageAnalysisInteraction`, `DataScannerViewController` | **16.0** — [Apple](https://developer.apple.com/documentation/visionkit/imageanalysisinteraction), [Apple](https://developer.apple.com/documentation/visionkit/datascannerviewcontroller) | **NEWER iOS** and system Live Text needs A12+ — [iMore](https://imore.com/apples-new-live-text-feature-ios-15-requires-a12-bionic-chip), [MacRumors](https://www.macrumors.com/2021/09/20/ios-15-features-not-on-iphone-x-or-older/) | — | — | Build your own "copy text from pin" with VNRecognizeTextRequest instead |
| Core Image `areaAverage()` / `kMeans()` (dominant colour, palette) | Swift typed builtins 14.0 — [Apple](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/kmeans()), [Apple](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/areaaverage()) | OK (GPU) | cheap on a downscaled thumbnail | swiftc | kMeans returns a count×1 image; alpha is the colour weight; set alpha to 1 before using it as a palette — [Apple](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/kmeans()) |
| `UIImpactFeedbackGenerator` / `UISelectionFeedbackGenerator` / `UINotificationFeedbackGenerator` | 10.0 — [Apple](https://developer.apple.com/documentation/uikit/uifeedbackgenerator) | **Reported to do nothing on 6s** (1st-gen Taptic Engine, support level 1) — [SO answer mirror](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/a/41298303), [Cordova plugin README](https://unpkg.com/cordova-plugin-taptic-engine@2.2.0/README.md) | none | swiftc | Calls are safe and silent. Unofficial fallback on 6s: AudioToolbox "peek/pop" system sounds (private IDs) — [Cordova plugin README](https://unpkg.com/cordova-plugin-taptic-engine@2.2.0/README.md) |
| Core Haptics `CHHapticEngine` | 13.0 — [Apple](https://developer.apple.com/documentation/corehaptics) | **NEWER HW**: iPhone 8 and later only, per Apple engineers on the forums — [Apple forums](https://developer.apple.com/forums/thread/701938), [Apple forums](https://developer.apple.com/forums/thread/683723) | — | swiftc | Check `capabilitiesForHardware().supportsHaptics` — [Apple](https://developer.apple.com/documentation/corehaptics/preparing-your-app-to-play-haptics) |
| Spotlight `CSSearchableItem` / `CSSearchableIndex` (find saved pins from system search) | 9.0 — [Apple](https://developer.apple.com/documentation/corespotlight/cssearchableitem), [Apple](https://developer.apple.com/documentation/corespotlight/cssearchableindex/indexsearchableitems(_:completionhandler:)) | OK | low; index in batches off the main thread | swiftc | Tapping a result opens the app with an `NSUserActivity` (`CSSearchableItemActionType`) to route (inference) |
| `NSUserActivity` search, prediction (Siri suggestions), Handoff | search 9.0, prediction 12.0 — [Apple](https://developer.apple.com/documentation/foundation/nsuseractivity/iseligibleforsearch), [Apple](https://developer.apple.com/documentation/foundation/nsuseractivity/iseligibleforprediction) | OK | negligible | swiftc (activity types listed in Info.plist `NSUserActivityTypes` — inference) | Apple docs now say "if you aren't yet using App Intents" — the pre-16 path for Siri suggestions |
| SiriKit custom intents (`INIntent`) handled in-app | 10.0; in-app handling `application(_:handlerFor:)` 14.0 — [Apple](https://developer.apple.com/documentation/intents/inintent), [Apple](https://developer.apple.com/documentation/uikit/uiapplicationdelegate/application(_:handlerfor:)) | OK | — | swiftc *in principle*, but custom intents come from an Intent Definition file that Xcode compiles into code (inference — hard without Xcode) | In-app handling is only invoked for apps that support multiple scenes — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationdelegate/application(_:handlerfor:)) |
| App Intents / App Shortcuts | **16.0** — [Apple](https://developer.apple.com/documentation/appintents) | **NEWER iOS** | — | — | — |
| WidgetKit home-screen widget | 14.0 — [Apple](https://developer.apple.com/documentation/widgetkit) | OK on device | widget process has a tight memory limit (gap: number not found) | **EXT** (widget extension; SwiftUI) — [Apple](https://developer.apple.com/documentation/widgetkit/creating-a-widget-extension) | Sharing saved pins with the widget needs an App Group entitlement (inference) |
| Share extension / Action extension | 8.0 era (gap: exact page not fetched) | OK | — | **EXT** | Appex = normal Mach-O with `_NSExtensionMain` entry, linked with `-e _NSExtensionMain` — [Qt list](https://lists.qt-project.org/pipermail/interest/2017-June/027394.html), [Apple forums](https://developer.apple.com/forums/thread/751522) |
| Custom share-sheet actions `UIActivity` + rich preview `LPLinkMetadata` | 6.0 / 13.0 — [Apple](https://developer.apple.com/documentation/uikit/uiactivity), [Apple](https://developer.apple.com/documentation/linkpresentation/lplinkmetadata) | OK | negligible | swiftc | `UIActivity` only appears inside *your* share sheet; to appear in other apps' share sheets you need an extension |
| `AVPictureInPictureController` with `AVPlayerLayer` | 9.0; auto-start from inline 14.2 — [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller), [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/canstartpictureinpictureautomaticallyfrominline) | OK — iPhone PiP since iOS 14 on all iOS 14 devices including 6s — [9to5Mac](https://9to5mac.com/2020/06/29/how-to-picture-in-picture-video-iphone-ios-14/) | video decode already paid | swiftc + Info.plist `UIBackgroundModes: audio` and `.playback` audio session (inference) | Check `isPictureInPictureSupported()`; init returns nil if unsupported — [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/ispictureinpicturesupported()); beta-era reports of PiP not auto-starting — [Apple forums](https://developer.apple.com/forums/thread/657186) |
| AirPlay picker `AVRoutePickerView` | 11.0 — [Apple](https://developer.apple.com/documentation/avkit/avroutepickerview) | OK | — | swiftc | `AVPlayer.preventsDisplaySleepDuringVideoPlayback` (12.0, default true) — [Apple](https://developer.apple.com/documentation/avfoundation/avplayer/preventsdisplaysleepduringvideoplayback) |
| Low Power Mode, thermal state | 9.0 / 11.0 — [Apple](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled), [Apple](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property) | OK | free | swiftc | At higher thermal states, cut resource use — [Apple](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property) |
| `BGTaskScheduler` / `BGAppRefreshTask` (refresh the cached feed) | 13.0 — [Apple](https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler), [Apple](https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask) | OK | system decides when; short | swiftc + Info.plist `UIBackgroundModes: fetch` — [Apple](https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask); also `BGTaskSchedulerPermittedIdentifiers` (inference) | Old `setMinimumBackgroundFetchInterval` deprecated in 13 — [Apple](https://developer.apple.com/documentation/uikit/uiapplication/setminimumbackgroundfetchinterval(_:)) |
| `UISheetPresentationController` (`.medium()` / `.large()`) | 15.0 — [Apple](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller), [Apple](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller/detent/medium()) | OK | — | swiftc | Custom-height detents are iOS 16 — [Apple](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller/detent/custom(identifier:resolver:)) |
| `UIButton.Configuration` (tinted, filled, gray; pop-up and pull-down buttons) | 15.0 — [Apple](https://developer.apple.com/documentation/uikit/uibutton/configuration-swift.struct), [WWDC21 10059](https://developer.apple.com/videos/play/wwdc2021/10059/) | OK | — | swiftc | — |
| Compositional layout, diffable data source, `reconfigureItems`, `applySnapshotUsingReloadData` | 13.0 / 13.0 / 15.0 / 15.0 — [Apple](https://developer.apple.com/documentation/uikit/uicollectionviewcompositionallayout), [Apple](https://developer.apple.com/documentation/uikit/uicollectionviewdiffabledatasource-9tqpa), [Apple](https://developer.apple.com/documentation/uikit/nsdiffabledatasourcesnapshot-swift.struct/reconfigureitems(_:)), [Apple](https://developer.apple.com/documentation/uikit/uicollectionviewdiffabledatasource-9tqpa/applysnapshotusingreloaddata(_:completion:)) | OK | `reconfigureItems` keeps existing cells, cheaper than reload — [Apple](https://developer.apple.com/documentation/uikit/nsdiffabledatasourcesnapshot-swift.struct/reconfigureitems(_:)) | swiftc | — |
| Image decode off main thread: `preparingForDisplay()`, `preparingThumbnail(of:)` (+ async `byPreparing…`) | 15.0 — [Apple](https://developer.apple.com/documentation/uikit/uiimage/preparingfordisplay()), [Apple](https://developer.apple.com/documentation/uikit/uiimage/preparingthumbnail(of:)) | OK | *saves* CPU and RAM on 2 GB devices | swiftc | Don't call the synchronous one on the main thread — [Apple](https://developer.apple.com/documentation/uikit/uiimage/preparingfordisplay()) |
| iOS 15 cell prefetching changes | 15.0 | OK | up to 2× the time to prepare cells — [WWDC21 10059](https://developer.apple.com/videos/play/wwdc2021/10059/) | automatic when built for 15 | `isPrefetchingEnabled` default true — [Apple](https://developer.apple.com/documentation/uikit/uicollectionview/isprefetchingenabled) |
| SF Symbols 3 colour modes (palette, hierarchical) | 15.0 — [Apple](https://developer.apple.com/documentation/uikit/uiimage/symbolconfiguration-swift.class/init(palettecolors:)), [WWDC21 10059](https://developer.apple.com/videos/play/wwdc2021/10059/) | OK | — | swiftc | Symbols added in SF Symbols 4+ (iOS 16+) return nil on 15 (inference) — check each name |
| Alternate app icons | 10.3 — [Apple](https://developer.apple.com/documentation/uikit/uiapplication/setalternateiconname(_:completionhandler:)) | OK | — | swiftc, icons declared in Info.plist `CFBundleIcons` — [Apple](https://developer.apple.com/documentation/uikit/uiapplication/supportsalternateicons) | Apple's docs describe the Xcode asset-catalog route; the Info.plist + loose PNG route fits this repo (inference; build.sh already copies PNGs) |
| Search tokens `UISearchToken` | 13.0 — [Apple](https://developer.apple.com/documentation/uikit/uisearchtoken) | OK | — | swiftc | `scopeBarActivation` is iOS 16 — [Apple](https://developer.apple.com/documentation/uikit/uisearchcontroller/scopebaractivation-swift.property) |
| `UIPasteControl` (paste without the permission banner) | **16.0** — [Apple](https://developer.apple.com/documentation/uikit/uipastecontrol) | **NEWER iOS** | — | — | On 15, reading the pasteboard shows the "pasted from" banner (inference) |
| `UIScreenshotService` (full-page PDF screenshot of a board) | 13.0 — [Apple](https://developer.apple.com/documentation/uikit/uiscreenshotservice) | OK | — | swiftc | — |
| `NLEmbedding` (on-device semantic search of pin titles) | 13.0 — [Apple](https://developer.apple.com/documentation/naturallanguage/nlembedding) | OK | small; built-in word embeddings | swiftc | — |
| `UIScreen.brightness` (bright mode for a full-screen pin) | 5.0 — [Apple](https://developer.apple.com/documentation/uikit/uiscreen/brightness) | OK | — | swiftc | Change lasts until the device locks — [Apple](https://developer.apple.com/documentation/uikit/uiscreen/brightness) |

- A9 hardware: dual-core 64-bit "Twister" CPU at 1.85 GHz in the iPhone 6s, 6-core PowerVR Series 7XT GPU at 650 MHz — [Wikipedia: Apple A9](https://en.wikipedia.org/wiki/Apple_A9).
- The Neural Engine first shipped in the A11 (iPhone 8 / X, 2017), so the A9 has none — [Wikipedia: Neural Engine](https://en.wikipedia.org/wiki/Neural_Engine).

### Inferences
- Every row marked swiftc can go straight into `Sources/` plus the existing `Info.plist`; the only Info.plist additions are `UIApplicationShortcutItems`, `UIBackgroundModes` (`audio`, `fetch`), `BGTaskSchedulerPermittedIdentifiers`, `NSUserActivityTypes` and `CFBundleIcons` alternates.
- Treat every Vision feature as a background batch job on downscaled thumbnails (for example ≤512 px), with results cached on disk. Pause it when Low Power Mode is on or the thermal state is `.serious` or worse, so the 6s never stutters while scrolling.

### Gaps
- No A9/iPhone 6s benchmark of any Vision request was found; the WWDC19 0.25 s / 2.0 s OCR figures don't name the device. Expect the 6s to be noticeably slower; measure on device.
- The widget-extension memory limit and the exact iOS version for share/action extensions were not fetched.

## Home-screen quick actions with 3D Touch on 6s; static vs dynamic

### Takeaway
Available since iOS 9 and works on the 6s (3D Touch firm press). Static items go in Info.plist and dynamic items are set at runtime. Both fit the swiftc build.

### Cited Findings
- `UIApplicationShortcutItem` is iOS 9.0+, described by Apple as a "Home Screen dynamic quick action" — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationshortcutitem).
- Scene-based apps handle the selection in `windowScene(_:performActionFor:completionHandler:)` (iOS 13+) and must call the completion handler — [Apple](https://developer.apple.com/documentation/uikit/uiwindowscenedelegate/windowscene(_:performactionfor:completionhandler:)).
- Icons can use system symbols through `UIApplicationShortcutIcon(systemImageName:)` (Apple's metadata lists it under iOS 9.0, which looks like a metadata quirk because SF Symbols arrived in iOS 13) — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationshortcuticon/init(systemimagename:)).

### Inferences
- Static items (Search, Saved, Downloads) need only Info.plist keys. Dynamic items ("Continue: last board", "Recent search: x") can be refreshed whenever the app goes to the background. The display limit is commonly cited as four items, but I could not get Apple's article text to confirm it.

### Gaps
- Apple's "Add Home Screen quick actions" article body could not be fetched (JS-rendered), so the 4-item limit and the static/dynamic ordering rules are from general knowledge, not a quote.

## Context menus, UIMenu, drag and drop on iPhone

### Takeaway
Context menus with previews (iOS 13) work on the 6s. Since iOS 15, drag and drop between apps works on iPhone with the unchanged API, and collection-view drag now defaults to on.

### Cited Findings
- "Prior to iOS 15, drag-and-drop activities on iPhone can take place in a single app but not between two apps." No entitlements or Info.plist keys are needed — [Apple: Drag and drop](https://developer.apple.com/documentation/uikit/drag-and-drop).
- WWDC21: "With iOS 15, UIKit has enabled inter-app drag and drop on iPhone… The Drag and Drop APIs have not changed" — [WWDC21 10059](https://developer.apple.com/videos/play/wwdc2021/10059/).
- `dragInteractionEnabled` default is `true`; "In iOS 14 and earlier, the default value is true for iPad and false for iPhone" — [Apple](https://developer.apple.com/documentation/uikit/uicollectionview/draginteractionenabled).
- Cross-app drag always copies rather than moves — [MacRumors](https://www.macrumors.com/2021/06/12/ios-15-drag-and-drop-across-apps/).

### Inferences
- "Drag a pin image straight into Messages, Notes or Photos" is a cheap, high-delight feature. Provide the full-resolution image through a lazy `NSItemProvider` so nothing downloads until it is dropped.

### Gaps
- None material.

## Vision framework on A9

### Takeaway
All the requested Vision requests (OCR, feature print, classify, attention saliency) exist since iOS 13 and run on the 6s through CPU/GPU, because there is no Neural Engine. Use the iOS 15 revisions (OCR rev 2, feature print rev 1). Live Text / VisionKit is iOS 16+ and A12+, so it is out.

### Cited Findings
- iOS 13.0 for VNRecognizeTextRequest, VNGenerateImageFeaturePrintRequest, VNClassifyImageRequest, VNGenerateAttentionBasedSaliencyImageRequest — [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequest), [Apple](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest), [Apple](https://developer.apple.com/documentation/vision/vnclassifyimagerequest), [Apple](https://developer.apple.com/documentation/vision/vngenerateattentionbasedsaliencyimagerequest).
- OCR revision 3 and automatic language detection need iOS 16; feature print revision 2 needs iOS 17 — [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequestrevision3), [Apple](https://developer.apple.com/documentation/vision/vnrecognizetextrequest/automaticallydetectslanguage), [Apple](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequestrevision2).
- Accurate OCR uses a neural network and then further analysis; fast ≈0.25 s vs accurate ≈2.0 s, with accurate using more memory — [Apple: Recognizing text in images](https://developer.apple.com/documentation/vision/recognizing-text-in-images), [WWDC19 #234 slides](https://devstreaming-cdn.apple.com/videos/wwdc/2019/234rye7511ohnx5dmvl/234/234_text_recognition_in_vision_framework.pdf?dl=1).
- Turning off language correction speeds OCR up at some cost in accuracy; throughput depends on hardware, so profile per device — [Apple forums](https://developer.apple.com/forums/thread/772505).
- A forum thread reports a regression in `.accurate` OCR on iOS 27 (not relevant to 15.8 but notable) — [Apple forums](https://developer.apple.com/forums/thread/851862).
- `ImageAnalysisInteraction` and `DataScannerViewController` are iOS 16.0 — [Apple](https://developer.apple.com/documentation/visionkit/imageanalysisinteraction), [Apple](https://developer.apple.com/documentation/visionkit/datascannerviewcontroller). Live Text in iOS 15 needs an A12 or later — [iMore](https://imore.com/apples-new-live-text-feature-ios-15-requires-a12-bionic-chip).

### Inferences
- On the 6s, use `.fast` for an instant "text in this pin" preview and `.accurate` only when the user explicitly asks to copy text, behind a spinner.
- "Find similar in my saves" and "duplicate saves" can be built on stored feature prints (one compare = vector distance, cheap). Compute the prints lazily, a few per second, while idle.

### Gaps
- No measured A9 timings for any request; no memory figures for feature-print or classify on 2 GB devices.

## Core Image / vImage dominant colours

### Takeaway
`CIFilter.areaAverage()` and `CIFilter.kMeans()` (typed Swift builtins) are iOS 14+, so they are fine on iOS 15. They run on the GPU and are cheap on thumbnails.

### Cited Findings
- `kMeans()` iOS 14.0: returns a count×1 image of cluster centres; the alpha channel is the weight; pair with `palettize()`; set alpha to 1 before use — [Apple](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/kmeans()).
- `areaAverage()` iOS 14.0: returns a 1×1 average colour for a region — [Apple](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/areaaverage()).

### Inferences
- Use the dominant colour as a placeholder tint while a pin loads, and use the kMeans palette for a "colours in this pin" row with copy-hex.

### Gaps
- vImage histogram alternatives were not researched. The iOS version of the string-named filters (`CIFilter(name: "CIKMeans")`) was not confirmed, but it doesn't matter because the typed API is 14+.

## Haptics on iPhone 6s

### Takeaway
Plan for **no haptics** on the 6s. Public UIFeedbackGenerator calls are reported to be silent on the 6s's first-gen Taptic Engine, and Core Haptics needs iPhone 8+. Only private AudioToolbox "peek/pop" sounds trigger it.

### Cited Findings
- UIFeedbackGenerator family is iOS 10+; `prepare()` reduces latency — [Apple](https://developer.apple.com/documentation/uikit/uifeedbackgenerator), [Apple](https://developer.apple.com/documentation/uikit/uifeedbackgenerator/prepare()).
- Developers testing on a 6s report that generators do nothing, and the private feedback-support level reads 1 (first generation), which doesn't support them — [SO answer mirror](https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/a/41298303), [MacRumors forum](https://forums.macrumors.com/threads/ios-10-haptic-feedback-on-6s.1998279).
- Cordova Taptic Engine plugin: "Official API: iPhone 7 / 7 Plus or newer; Unofficial API: iPhone 6s / 6s Plus or newer" — [README](https://unpkg.com/cordova-plugin-taptic-engine@2.2.0/README.md).
- Core Haptics: Apple engineers on the forums say it is supported only on iPhone 8 and later, and returns `CHHapticErrorCodeNotSupported` (-4809) on older devices — [Apple forums](https://developer.apple.com/forums/thread/701938), [Apple forums](https://developer.apple.com/forums/thread/683723).

### Inferences
- Keep the UIFeedbackGenerator calls; they are harmless on the 6s and work on newer phones running the same IPA. Optionally add the AudioToolbox peek/pop fallback, since this app is sideloaded rather than App-Store-reviewed. Back every haptic with a visual cue.

### Gaps
- No current Apple doc explicitly lists the devices; the evidence is 2016–2022 forum and developer reports.

## Spotlight, NSUserActivity, Siri on iOS 15

### Takeaway
CoreSpotlight and NSUserActivity (search, prediction) are the iOS 15 tools, and both fit the swiftc build. App Intents is iOS 16+. SiriKit custom intents are technically available but depend on Xcode-generated code.

### Cited Findings
- CSSearchableItem / indexSearchableItems iOS 9 — [Apple](https://developer.apple.com/documentation/corespotlight/cssearchableitem), [Apple](https://developer.apple.com/documentation/corespotlight/cssearchableindex/indexsearchableitems(_:completionhandler:)).
- `isEligibleForSearch` (iOS 9) and `isEligibleForPrediction` (iOS 12, "Siri can suggest the activity as a shortcut", shows in Spotlight and on the Lock Screen) — [Apple](https://developer.apple.com/documentation/foundation/nsuseractivity/iseligibleforsearch), [Apple](https://developer.apple.com/documentation/foundation/nsuseractivity/iseligibleforprediction).
- App Intents is iOS 16.0 — [Apple](https://developer.apple.com/documentation/appintents).
- In-app intent handling (`application(_:handlerFor:)`, iOS 14) is only invoked for apps that support multiple scenes — [Apple](https://developer.apple.com/documentation/uikit/uiapplicationdelegate/application(_:handlerfor:)).

### Inferences
- Index each saved pin (title, board, thumbnail data) so the user can find "that kitchen pin" from the Home-screen search. Donate a prediction-eligible activity for "Open board X" to get Siri Suggestions without App Intents.

### Gaps
- Whether a hand-written `INIntent` subclass works without an Intent Definition file was not verified.

## Widgets, share and action extensions without Xcode

### Takeaway
All three need a separate `.appex` bundle inside `PlugIns/`. It can be built with `swiftc` plus the `-e _NSExtensionMain` linker entry point, its own Info.plist (`NSExtension`) and codesign, so build.sh would get a second target. Free Apple-ID sideloading charges extra App IDs per extension. TrollStore covers iOS 15.8 and allows arbitrary entitlements, but its README says nothing about extensions.

### Cited Findings
- WidgetKit iOS 14.0; widgets are built as a widget extension — [Apple](https://developer.apple.com/documentation/widgetkit), [Apple](https://developer.apple.com/documentation/widgetkit/creating-a-widget-extension).
- App extensions are normal Mach-O executables with `_NSExtensionMain` (from Foundation) as their entry point; Xcode passes `-e _NSExtensionMain` — [Apple forums](https://developer.apple.com/forums/thread/751522), [Qt mailing list](https://lists.qt-project.org/pipermail/interest/2017-June/027394.html). An Apple forums reply says Xcode can be avoided with clang/swiftc/ld/codesign — [Apple forums](https://developer.apple.com/forums/thread/45008).
- AltStore: each sideloaded app uses App IDs according to its extension count; limit 10 App IDs at a time, each expiring after a week — [AltStore FAQ](https://faq.altstore.io/altstore-world/app-ids). Free accounts are limited to 3 sideloaded apps that expire every 7 days — [Sideloading guide](https://rentry.co/sideloadingguide).
- TrollStore supports iOS 14.0 beta 2 – 16.6.1, 16.7 RC and 17.0; binaries "can have arbitrary entitlements"; you "can also add your own binaries into your app bundle" — [TrollStore README](https://raw.githubusercontent.com/opa334/TrollStore/main/README.md).

### Inferences
- A widget also needs SwiftUI and an App Group to read the app's saved data; it is the most expensive item here (new target, new signing, App ID cost). A Share extension ("Save to Pins" from Safari) is the most useful extension but carries the same costs. Defer both until the single-binary features ship.

### Gaps
- TrollStore's handling of `.appex` and App Groups is undocumented in its README; it needs a device test.

## PiP, background audio, AirPlay, share-sheet actions

### Takeaway
All work on iOS 15 + 6s inside the single binary: PiP with AVPlayerLayer (iPhone since iOS 14), AirPlay route picker, custom UIActivity actions and LPLinkMetadata previews.

### Cited Findings
- AVPictureInPictureController iOS 9; `isPictureInPictureSupported()`; init returns nil when unsupported — [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/ispictureinpicturesupported()). Auto-start from inline iOS 14.2 ("only for content that's the user's primary focus") — [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/canstartpictureinpictureautomaticallyfrominline).
- iPhone PiP in iOS 14 supports all iOS 14 devices including the 6s — [9to5Mac](https://9to5mac.com/2020/06/29/how-to-picture-in-picture-video-iphone-ios-14/). Simulator and beta reports of `isPictureInPictureSupported() == false` on iPhone — [Apple forums](https://developer.apple.com/forums/thread/653443).
- AVRoutePickerView iOS 11 — [Apple](https://developer.apple.com/documentation/avkit/avroutepickerview). UIActivity iOS 6 — [Apple](https://developer.apple.com/documentation/uikit/uiactivity). LPLinkMetadata iOS 13; cache it locally — [Apple](https://developer.apple.com/documentation/linkpresentation/lplinkmetadata).

### Inferences
- PiP for video pins requires `UIBackgroundModes` → `audio` and an `AVAudioSession` `.playback` category. Test on device, since the simulator gives false negatives.

### Gaps
- No Apple page lists PiP device support explicitly; the 6s evidence is press coverage.

## Low Power / thermal / BGTaskScheduler

### Takeaway
`ProcessInfo.isLowPowerModeEnabled` (9), `thermalState` (11) and `BGTaskScheduler`/`BGAppRefreshTask` (13) all work and fit the swiftc build. Background refresh needs the `fetch` background mode in Info.plist.

### Cited Findings
- [Apple](https://developer.apple.com/documentation/foundation/processinfo/islowpowermodeenabled), [Apple](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property), [Apple](https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler), [Apple](https://developer.apple.com/documentation/backgroundtasks/bgapprefreshtask) (needs `fetch` UIBackgroundModes).

### Inferences
- Use a "data/battery saver" mode that switches on automatically with Low Power Mode: no autoplay video, smaller images, Vision jobs paused. Prefetch the home feed in BGAppRefreshTask so the app opens to fresh pins.

### Gaps
- How often iOS actually grants refresh time to a sideloaded app was not found.

## iOS 15 UIKit building blocks

### Takeaway
Sheets with `.medium()`/`.large()` detents, UIButton.Configuration, compositional layout, diffable data source (with iOS 15 `reconfigureItems`), async image preparation, improved prefetching and SF Symbols 3 colour modes are all available on iOS 15. Custom detents, `scopeBarActivation` and `UIPasteControl` are iOS 16.

### Cited Findings
- See table rows; primary sources: [UISheetPresentationController](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller), [medium()](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller/detent/medium()), [custom detent iOS 16](https://developer.apple.com/documentation/uikit/uisheetpresentationcontroller/detent/custom(identifier:resolver:)), [UIButton.Configuration](https://developer.apple.com/documentation/uikit/uibutton/configuration-swift.struct), [preparingForDisplay](https://developer.apple.com/documentation/uikit/uiimage/preparingfordisplay()), [reconfigureItems](https://developer.apple.com/documentation/uikit/nsdiffabledatasourcesnapshot-swift.struct/reconfigureitems(_:)), [paletteColors](https://developer.apple.com/documentation/uikit/uiimage/symbolconfiguration-swift.class/init(palettecolors:)), [WWDC21 What's new in UIKit](https://developer.apple.com/videos/play/wwdc2021/10059/).
- UIPageControl `preferredIndicatorImage` and `backgroundStyle` (iOS 14), useful for the requested "swipe through a multi-image pin right in the grid" page dots — [Apple](https://developer.apple.com/documentation/uikit/uipagecontrol/preferredindicatorimage), [Apple](https://developer.apple.com/documentation/uikit/uipagecontrol/backgroundstyle-swift.property).

### Inferences
- An in-grid carousel (horizontal paging scroll view or nested orthogonal compositional section inside a cell) is plain UIKit, iOS 13+, so the user's "slide multi-photo pins without opening them" request is fully feasible on the 6s. On 2 GB, decode only the visible page plus one neighbour, using `preparingThumbnail(of:)`.

### Gaps
- The exact list of SF Symbols available on iOS 15 was not checked against the symbols the app uses.
