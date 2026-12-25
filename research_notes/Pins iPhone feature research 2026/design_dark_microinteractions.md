# Making a minimal, dark, image-first iPhone app feel beautiful: visual rules and micro-interactions (researched 25 Dec 2026)

Scope: polish for the black-background Pinterest client in `pins-ios` (UIKit, iOS 15, iPhone 6s 375×667 pt, A9). Current look: pure black, white/grey text, red accent ~#E61F38, 16 pt rounded tiles, 10 pt gaps, two columns.

Method note: Apple HIG pages were read in full from Apple's own JSON feed (`developer.apple.com/tutorials/data/design/human-interface-guidelines/<page>.json`), so HIG values are first-hand as of 25 Dec 2026. WWDC talks were read from Apple's transcript pages. Contrast ratios marked "computed" were calculated here with the WCAG 2 relative-luminance formula; they are arithmetic, not quotes from a source. Medium (Nathan Gitter's fluid-interfaces article) returned 403 and could not be read directly.

## Dark mode best practice: pure black vs near-black, elevation, text contrast, halation, accent use

### Takeaway
For an immersive media app Apple explicitly allows a permanently dark interface, and iOS's own dark base background is black, so keeping pure black for the feed is defensible. Show depth with *lighter* greys for raised surfaces (sheets, menus, toasts), not shadows. Keep text at 4.5:1 minimum and aim for 7:1 for small custom-coloured text. On black, #E61F38 only just passes 4.5:1, and it drops below that on any grey surface, so use it for fills and icons, not for small text on raised surfaces.

### Cited Findings
- Apple says an app that is mainly for immersive media viewing can reasonably use a permanently dark appearance, because it lets the UI recede and keeps attention on the media. — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- In iOS dark mode the system uses two sets of background colours, *base* (dimmer, so background UI recedes) and *elevated* (brighter, so foreground UI such as popovers and modal sheets advances). It switches from base to elevated automatically when an interface comes to the foreground. — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- Apple's contrast rule is a hard minimum of 4.5:1, and 7:1 for custom foreground/background colours, "especially in small text". — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- HIG Accessibility table: text up to 17 pt needs 4.5:1, text of 18 pt and up needs 3:1, and bold text of any size needs 3:1. Apple names both WCAG and APCA as acceptable ways to measure. — [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- Apple: in dark mode, slightly darken content images that have white backgrounds so they don't "glow" against the dark surroundings. This is the halation and glare issue, and it matters for Pinterest pins, many of which are white-background product shots and infographics. — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- Apple: use the semantic label levels (label, secondaryLabel, tertiaryLabel, quaternaryLabel) for text hierarchy rather than hand-picked greys. Avoid quaternary on thin or ultra-thin materials because its contrast is too low. — [Apple HIG: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode); [Apple HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- Apple: background variants mark hierarchy. Primary is the overall view, secondary groups content inside it, and tertiary groups content inside secondary elements. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Apple on accents: where content is visually rich and colourful, prefer monochrome toolbars and tab bars, or choose an accent that is clearly differentiated. In apps whose chrome is otherwise monochrome, a brand colour works well as the accent. Apply colour sparingly, mainly to primary actions and status indicators. Colour the *background* of a primary button rather than its glyph, and don't colour the backgrounds of several controls at once. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Apple: in dark environments colours look brighter and more saturated, and in bright surroundings they look darker and more muted, so test under different lighting. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Material Design (M2) takes the opposite base: it recommends #121212 rather than pure black as the dark surface, with elevation shown by a white overlay whose opacity rises with elevation. Flutter's implementation of the spec uses opacity = (4.5·ln(dp+1)+2)/100, which works out to about 5% at 1 dp and about 16% at 24 dp. Material 3 replaced this overlay with a "surface tint". — [M2 Dark theme](https://m2.material.io/design/color/dark-theme); [Flutter ElevationOverlay](https://api.flutter.dev/flutter/material/ElevationOverlay-class.html); [Flutter overlay commit](https://flutter.googlesource.com/mirrors/flutter/+/e17f8d367d1f1f01b99fd858881c70729fb27318%5E%21)
- APCA, the contrast method proposed for WCAG 3: the Bronze levels are Lc 15/30/45/60/75/90. Lc 75 is the floor for body-text columns (≥18 px/400) and Lc 90 is preferred for fluent text. Light-on-dark gives a negative Lc (compare absolute values), and polarity matters, unlike WCAG 2. Sources disagree on what Lc 60 and Lc 45 are for: one says medium and large fluent text, another says large text and non-text UI. — [W3C APCA model wiki](https://www.w3.org/WAI/GL/task-forces/silver/wiki/Visual_Contrast_of_Text_Subgroup/APCA_model); [Myndex APCA discussion #30](https://www.github.com/Myndex/SAPC-APCA/discussions/30); [sass-apca README](https://app.unpkg.com/sass-apca@1.1.1/files/README.md)
- Computed WCAG 2 ratios for this app's palette (arithmetic done here):
  - White on #000000 = 21:1. White on #1C1C1E = 17.0:1. White on #2C2C2E = 13.9:1.
  - #E61F38 on #000000 = 4.62:1, which passes AA for small text but not Apple's 7:1 target.
  - #E61F38 on #121212 = 4.12:1, on #1C1C1E = 3.74:1, and on #2C2C2E = 3.06:1. All three fail for small text.
  - #FF453A on black = 6.16:1, and on #1C1C1E = 4.99:1.
  - White text on an #E61F38 fill = 4.55:1, which just passes.
  - Grey #8E8E93 on black = 6.44:1. #98989F on black = 7.33:1. #636366 on black = 3.51:1, so use it only for ≥18 pt or bold text, or for non-text.
  - (The hex greys are colours commonly used for iOS dark system greys. Their values are not verified against Apple; see Gaps.)

### Inferences
- Keep the feed at #000000. Apple endorses permanent-dark for media apps, black hides the screen edge (the 6s has an LCD, so there is no OLED pixels-off benefit, but black still looks most "content-first"), and it is iOS's own base. Use lifted greys only for surfaces that float: sheets, the pin-actions menu, toasts, the search field. A three-step ladder in the spirit of base/elevated would be black (base), roughly #1C1C1E (raised), and roughly #2C2C2E (raised-on-raised).
- Keep the red as a *fill* colour: the Save button background, selected-state tick, badge dot, and the progress tint on black. Don't use it for small text on grey surfaces. If red text or glyphs must sit on a grey sheet, use a lighter red. #FF453A-like gives 5:1 on #1C1C1E (computed).
- Halation fix: apply a very light dimming to tile images in dark mode (for example a 4–8% black overlay baked into the decoded tile bitmap, so the cost is zero at render time), or dim only when the image's dominant colour is near-white. This follows Apple's "soften white backgrounds" advice. The exact percentage is a design judgement; no source gives a number.
- Secondary text (pinner names, counts) should use a single grey at about 60% white or #98989F-like, which stays at or above 7:1 on black. Avoid the dim fourth-tier grey for anything a user must read.

### Gaps
- The HIG colour specification table renders its RGB values as swatches, so I could not read Apple's exact dark-mode hex values (commonly cited: systemBackground #000000, secondarySystemBackground #1C1C1E, tertiary #2C2C2E, elevated base #1C1C1E, systemRed dark #FF453A). They are unverified here. In code, use `UIColor.secondarySystemBackground` etc. instead of hex.
- M2's text-opacity levels (87/60/38%, high/medium/disabled) are widely repeated, but the M2 page did not render for me, so they are not confirmed first-hand.
- I found no authoritative source giving a numeric "dim white images by X%" value.

## Image-first layouts: gutters, corner radius, letting content lead, chrome that hides, typography hierarchy

### Takeaway
On iOS 15, use the HIG's Dynamic Type ramp (Body 17/22, Footnote 13/18, Caption 1 12/16, Caption 2 11/13), with 11 pt as the absolute floor. Avoid light weights and prefer Regular, Semibold and Bold. Use `cornerCurve = .continuous` on every rounded layer: Apple says it is the cheap path, not a mask. Keep chrome minimal and out of the content layer; Apple's 2025 guidance formalises "controls float above content, content scrolls under them".

### Cited Findings
- iOS default text size is 17 pt and the minimum is 11 pt. — [Apple HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- iOS Dynamic Type, Large (default) size, as style: weight size/leading:
  - Large Title: Regular 34/41
  - Title 1: Regular 28/34
  - Title 2: Regular 22/28
  - Title 3: Regular 20/25
  - Headline: Semibold 17/22
  - Body: Regular 17/22
  - Callout: Regular 16/21
  - Subhead: Regular 15/20
  - Footnote: Regular 13/18
  - Caption 1: Regular 12/16
  - Caption 2: Regular 11/13
  - Emphasised weights are Bold for Large Title through Title 2, and Semibold for the rest.
  - Source: [Apple HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- Apple: prefer Regular, Medium, Semibold or Bold, and avoid Ultralight, Thin and Light, which are hard to see at small sizes. For hierarchy, change weight, size and colour, and keep that hierarchy intact when the user changes text size. Avoid tight leading for three or more lines. — [Apple HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- SF tracking is size-specific; the system applies it automatically. iOS tracking table excerpt: 11 pt +6/1000 em (+0.06 pt), 12 pt 0, 13 pt −6 (−0.08 pt), 15 pt −16 (−0.23 pt), 17 pt −26 (−0.43 pt), 20 pt −23 (−0.45 pt). SF Text and Display optical sizes are merged into dynamic optical sizing in the variable system font. — [Apple HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
- Apple: minimum hit target is 44×44 pt by default and 28×28 pt at the absolute minimum. — [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- Apple engineers: rounding with a `CAShapeLayer` squircle or a mask forces offscreen passes. Replace it with `layer.cornerRadius` plus `layer.cornerCurve = .continuous` (iOS 13+), which removed two offscreen passes in their demo. — [Apple Tech Talk 10857, "Demystify and eliminate hitches in the render phase"](https://developer.apple.com/videos/play/tech-talks/10857)
- Liquid Glass (2025): controls and navigation were reshaped to be *concentric* with the rounded corners of the hardware and windows, meaning inner radius = outer radius − padding, plus capsule shapes for pill controls. — [Apple Newsroom, June 2025](https://www.apple.com/gr/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/); [Yaacoub WWDC25 summary](https://yaacoub.github.io/articles/swift-tip/apple-s-new-design-language-wwdc25)
- Apple 2025: Liquid Glass is a functional layer for controls and navigation that floats above the content layer, letting content scroll and "peek through" underneath. Don't put it in the content layer, and use it sparingly. — [Apple HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- Apple: the resting state at the top of a scrolling screen must keep controls legible, even though colourful content will pass under them while scrolling. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Rauno Freiberg: icons morph into apps by stretching their bottom edge. Spatial consistency means things should animate from where they come from, for example a pin opening out of its tile. — [rauno.me, Invisible Details of Interaction Design](https://rauno.me/craft/interaction-design)
- Pinterest's well-known pattern is to show each image's dominant colour as its placeholder background and reveal the image once it has loaded. This only works if the placeholder has explicit width and height. — [Embedly docs](https://docs.embed.ly/docs/color-background-placeholders-for-loading-images); [CodeMyUI](https://codemyui.com/prominent-colour-skeleton-screens-images-seen-pinterest/)

### Inferences
- Current 16 pt tiles with 10 pt gaps on a 375 pt screen give tiles about 172 pt wide (375 − 3×10 = 345, /2), assuming 10 pt outer margins. A 16 pt radius on a 172 pt tile (about 9%) is in line with Pinterest's own look. Concentric rule for anything inside a tile: inner radius = 16 − inset. A badge inset 8 pt would get a radius of 8; a 6 pt inset gives a 10 pt pill.
- `Grid.swift` sets `contentView.layer.cornerRadius = 16` and `shade.layer.cornerRadius = 16` without `cornerCurve = .continuous`. `Screens.swift:462` and `Toast.swift` already use continuous corners. Adding `.continuous` to the tile and shade layers is free (no clipping is involved) and makes tile corners match iOS's squircle language. If tile bitmaps are pre-rounded when decoded, draw their rounding with a continuous path as well so the colour layer and the image corner match exactly.
- Typography for an image-first grid: pin titles at Footnote 13/18 Semibold in white, pinner or meta text at Caption 1 12/16 Regular in a ≥7:1 grey, and screen titles at Title 2 22/28 Bold or Large Title 34/41 Bold. Use `UIFont.preferredFont(forTextStyle:)` with `adjustsFontForContentSizeCategory = true` so Dynamic Type works. Use no weights below Regular.
- Chrome that hides on scroll: hide the top/bottom bars on downward scroll and show them on any upward scroll. Track the scroll offset one-to-one rather than toggling on a timer, so the change is interruptible, following WWDC18's "track one-to-one" principle (next section). On black, use a plain black-to-transparent gradient as a cheap "scroll edge effect" stand-in instead of a blur (see the Liquid Glass and performance sections).
- Dominant colour placeholders: the model already parses `dominant_color` (`pins-ios/Sources/Core/Models.swift:160`). The cheap, crafted move is to cross-fade from that colour to the image over about 150–200 ms when a decode finishes off-screen, and to skip the fade entirely if the image arrives from the memory cache. Fading already-cached tiles makes scrolling feel slow.

### Gaps
- No source gave an authoritative "ideal gutter" for masonry photo grids on 375 pt screens. 8–12 pt is common practice, but I found no primary citation, so 10 pt is not contradicted by anything found.
- Apple publishes no numeric corner-radius scale for iOS apps. Concentricity is the rule, not fixed values.

## Motion: fluid interfaces, springs, interruptibility, transitions, durations, Reduce Motion

### Takeaway
Model motion as springs described by damping and response, not durations. Start at 100% damping (no overshoot) and add bounce (about 80%) only when a gesture carries momentum. Make everything interruptible and redirectable, track the finger one-to-one, use a 10 pt hysteresis before committing to a swipe, and project momentum to choose a gesture's end state. Keep non-gesture UI animations under about 300 ms with ease-out, and leave very frequent actions unanimated. Under Reduce Motion, tighten springs, swap slides and zooms for fades, and avoid animating blurs.

### Cited Findings
- WWDC18 "Designing Fluid Interfaces" (Apple, June 2018):
  - Expose springs as two design-friendly parameters: damping (overshoot) and response (speed). Keep mass and stiffness internal, and don't think in durations, because springs can always be redirected.
  - Start at 100% damping.
  - Music's swipe-to-dismiss uses 80% damping because it has momentum. Tap-to-open Now Playing uses 100% because it doesn't.
  - A momentum gesture that ends with no overshoot can feel broken.
  - Source: [WWDC18 session 803](https://developer.apple.com/videos/play/wwdc2018/803/)
- WWDC18 gesture rules:
  - Wait for about 10 pt of movement (hysteresis) before starting a swipe.
  - Keep the finger's relative offset (don't snap the object's centre to the finger).
  - Detect competing gestures in parallel and cancel the losers.
  - Detect a "pause" from the acceleration spike, not a timer.
  - Use rubber-banding at edges so the UI is clearly still responding.
  - Fast motion strobes at 30 fps, so aim for 60 fps.
  - Source: [WWDC18 session 803](https://developer.apple.com/videos/play/wwdc2018/803/)
- WWDC18 momentum projection (the FaceTime PiP example): pick the end state nearest to the *projected* resting point, calculated from velocity and the scroll-view deceleration rate, not nearest to the current position. The commonly cited projection is (v/1000)·r/(1−r), with r = 0.998 for `UIScrollView.DecelerationRate.normal`. The transcript fetch did not include the code, so this formula comes from a secondary reconstruction. — [WWDC18 session 803](https://developer.apple.com/videos/play/wwdc2018/803/); [Nathan Gitter fluid-interfaces repo](https://github.com/nathangitter/fluid-interfaces)
- WWDC18 button behaviour (the Calculator example): highlight on touch-down, fire on touch-up inside, cancel when the finger drags out, re-highlight when it drags back in, and add an invisible hit margin. The flashlight button bounces on a light tap to hint that a firmer press is needed. — [WWDC18 session 803](https://developer.apple.com/videos/play/wwdc2018/803/)
- Third-party skill pages attribute these values to Apple's shipped interactions: reposition/PiP damping 1.0 with response 0.4, rotation 0.8/0.4, drawer/sheet 0.8/0.3. The two pages appear to copy each other, and I could not confirm the values in Apple material, so treat them as unverified starting points. — [mcpservers.org apple-design skill](https://mcpservers.org/th/agent-skills/emilkowalski/apple-design); [tessl apple-design](https://tessl.io/registry/skills/github/englishstreetventures/osn/apple-design)
- UIKit's `UISpringTimingParameters(dampingRatio:initialVelocity:)` doesn't accept a response value. To get Apple's "response" you convert with mass = 1: stiffness = (2π/response)², damping = 4π·dampingRatio/response. — [Christian Schnorr, Demystifying UIKit Spring Animations](https://medium.com/ios-os-x-development/demystifying-uikit-spring-animations-2bb868446773); [Nathan Gitter, Building Fluid Interfaces](https://medium.com/@nathangitter/building-fluid-interfaces-ios-swift-9732bb934bf5) (Medium returned 403 to my fetch; the formula is from search snippets and my existing knowledge, so verify it in code.)
- Apple HIG Motion (updated 9 Sep 2025):
  - Add motion purposefully.
  - Don't make motion the only carrier of information; pair it with haptics or audio.
  - Keep feedback animations brief and precise.
  - Generally avoid custom motion on very frequent interactions.
  - Let people cancel motion, and don't make them wait for an animation to finish.
  - Source: [Apple HIG: Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- Apple HIG Reduce Motion: reduce automatic and repeating animations, including zoom, scale and peripheral motion. Specifically:
  - Tighten springs to reduce bounce.
  - Track animations directly with gestures.
  - Avoid animating z-depth.
  - Replace x/y/z transitions with fades.
  - Avoid animating into and out of blurs.
  - Source: [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
- Emil Kowalski (Sonner and Vaul author, 2024–25 essays):
  - Keep UI animations under 300 ms; a 180 ms select feels more responsive than a 400 ms one.
  - Use ease-out for enter and exit. At the same 300 ms it feels faster than ease-in.
  - Scale pressed buttons to 0.97.
  - Never animate from scale(0); start at ≥0.9 (his example uses 0.93).
  - Make popovers origin-aware, scaling from the trigger's position.
  - Once one tooltip is open, open neighbouring ones instantly (0.125 s ease-out otherwise).
  - A 2 px blur can hide a rough crossfade.
  - Never animate keyboard-initiated or other very high-frequency actions.
  - Make animations interruptible.
  - Respect reduced motion by turning movement into opacity changes.
  - Sources: [emilkowal.ski, 7 practical animation tips](https://emilkowal.ski/ui/7-practical-animation-tips); [emilkowal.ski, Great animations](https://emilkowal.ski/ui/great-animations)
- Rauno Freiberg:
  - Animations must stop and reverse mid-gesture.
  - Lightweight effects (showing an overlay) can fire during a swipe, but destructive ones should wait for the gesture to end.
  - Apply scale directly under the finger, then animate once a threshold is crossed.
  - Objects keep the velocity and angle they were thrown with.
  - Lighter objects bounce less.
  - Frequently used menus are better unanimated.
  - Source: [rauno.me, Invisible Details of Interaction Design](https://rauno.me/craft/interaction-design)
- Liquid Glass (WWDC25): menus pop open *from the button that triggered them* while the content stays in place. Elements "materialise" by changing lensing rather than plainly fading. Reduce Motion turns off the elastic properties. — [WWDC25 session 219, Meet Liquid Glass](https://developer.apple.com/videos/play/wwdc2025/219/)

### Inferences
- Spring palette for UIKit iOS 15, using `UIViewPropertyAnimator(duration:timingParameters:)` with `UISpringTimingParameters(mass:1, stiffness:(2π/response)², damping:4π·ζ/response, initialVelocity:)`:
  - Taps and non-gesture state changes: ζ = 1.0, response 0.3–0.35.
  - Gesture-released motion (dismissing a pin by drag, throwing a sheet): ζ = 0.8–0.85, response 0.35–0.4, with initial velocity taken from the pan.
  - Reduce Motion: ζ = 1.0 and opacity crossfades of about 0.2 s instead of zoom.
  - These values are inferred from the WWDC18 rules plus the unverified third-party values above.
- Pin open/close: zoom the tile into the detail view (spatial consistency), make it interruptible by drag-to-dismiss, and when released project the velocity to decide between dismiss and snap back. Under Reduce Motion, use a crossfade.
- Press feedback on tiles: scale to about 0.97 on touch-down with a fast (~0.1 s) ease-out, and spring back on touch-up. Cancel if the finger moves more than about 10 pt, which also stops it conflicting with scrolling. Don't animate the tap that opens a frequently used menu beyond a quick fade.
- The paging thumbnails inside a pin (the user's "swipe multi-image pin without opening it" request) should follow the same rules. Commit to horizontal paging only after about 10 pt of mostly horizontal movement, so vertical feed scrolling wins otherwise. Track the finger one-to-one, project the velocity to pick the page, and settle with a ζ ≈ 1 spring. Use small page dots in white at 100% and 40% opacity over a subtle bottom gradient, not a blur.

### Gaps
- I could not confirm Apple's own response values for specific system interactions; the WWDC18 transcript gives damping percentages only.
- No source gave exact timing for the iOS 26 tab-bar minimise-on-scroll behaviour; session 219 doesn't cover it.

## Micro-interactions catalogue: save confirmation, haptic + visual pairs, empty states, skeletons, pull-to-refresh, toasts, undo, celebrations, "crafted" feel

### Takeaway
"Crafted" in 2023–2026 design writing means instant response on touch-down, motion that is interruptible and origin-aware, consistent haptics that always mean the same thing, no animation on things done hundreds of times a day, and a little delight saved for rare moments. Pair each meaningful state change with one consistent haptic, and use the system feedback generators according to their documented meanings.

### Cited Findings
- Apple Haptics:
  - Use system patterns according to their documented meaning, and use haptics consistently so each has a clear cause and effect.
  - Impact haptics match a visual "snap into place" or collision.
  - Selection haptics are for values that are changing.
  - Notification haptics (success, warning, error) are for outcomes.
  - Custom haptics vary in sharpness and intensity.
  - Don't let haptics disturb camera or mic use.
  - Source: [Apple HIG: Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)
- Apple Motion: supplement visual feedback with haptics or audio so motion isn't the only signal. — [Apple HIG: Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- Loading timing (NN/g and Nielsen):
  - Under about 1 s, show no indicator; anything faster is distracting.
  - From about 2 to 10 s, use looped or indeterminate indicators (spinners or skeletons).
  - Over 10 s, show percent-done or an estimate.
  - Sources: [NN/g Progress Indicators](https://nngroup.com/articles/progress-indicators); [UX Tigers, Progress indicators](https://www.uxtigers.com/post/progress-indicators)
- Dominant-colour placeholders (Pinterest pattern): reveal the image over its own colour block. Remove the background after load if images can be transparent. — [Embedly docs](https://docs.embed.ly/docs/color-background-placeholders-for-loading-images); [Defacto: Color placeholders](https://www.defacto.nl/blog/color-placeholders-for-loading-images/)
- Emil Kowalski: a spinner that looks like it is "working harder" makes loading feel faster at an identical load time. Sonner toasts deliberately use slightly slower `ease` timing to match the library's calm feel. — [emilkowal.ski, Great animations](https://emilkowal.ski/ui/great-animations)
- Rauno: "fidgetability" (playful, repeatable interactions like the AirPods case lid) adds satisfaction, though he notes this isn't scientifically proven. Context can act as input, as when Wallet raises brightness for scanning. Fitts's law: screen corners and edges are effectively infinite targets. — [rauno.me](https://rauno.me/craft/interaction-design)
- Liquid Glass interaction feedback: the material lights up from inside, starting under the fingertip and spreading to nearby elements. — [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/)
- WWDC18: highlight on touch-down immediately and confirm on touch-up. Lag anywhere, timers included, breaks the feeling of fluidity. — [WWDC18 session 803](https://developer.apple.com/videos/play/wwdc2018/803/)

### Inferences
These are proposed pairings for the pins app, derived from the rules above and not quoted from any source.
- **Save pin:**
  - On touch-down, the button scales to 0.97 and the bookmark fills red at once (optimistic).
  - On commit, play `UIImpactFeedbackGenerator(style: .light)` and a ζ≈0.7 spring "pop" of the icon (1.0→1.15→1.0, about 0.35 s response). Show a black/raised toast "Saved to ‹Board›" with a "Change" action.
  - On failure, play `UINotificationFeedbackGenerator.error`, revert the fill, and show the toast "Couldn't save — Retry".
  - Call `prepare()` on the generator at touch-down to cut haptic latency.
- **Long-press for pin actions:** play a medium impact when the menu appears. The menu scales in from the pressed tile (origin-aware), starting at scale 0.93 rather than 0, over 0.2–0.25 s ease-out or ζ=1.
- **Double-tap to save** (Instagram-style delight): show a red heart or bookmark burst centred at the tap point, playing once and lasting under 600 ms, plus a light impact. It is rare enough to deserve motion. Under Reduce Motion, use a simple fade.
- **Multi-image pin paging in the grid:** play `UISelectionFeedbackGenerator.selectionChanged()` on each page change, and update dots immediately.
- **Pull-to-refresh:** use the system refresh control tinted white (not red, to keep red for "saved"). Play a light impact once at the trigger threshold, which iOS's control does natively from iOS 17 but not on 15, so add it manually. New pins fade in, and are not re-animated if already visible.
- **Toasts:** follow Sonner's calm feel. Slide up 8–12 pt and fade in over about 0.25 s with ease-out, hold 2.5–4 s, and swipe down to dismiss with velocity projection. Give every destructive toast an Undo (delete from board, unsave) instead of a confirm dialog.
- **Multi-select:** play a selection haptic on each tick. The tick circle should spring in (ζ 0.7) and the tile scale to 0.94 with the 35% shade, as the existing `shade` layer already supports.
- **Empty states:** a short, warm line plus one action ("No saved pins yet — tap ♡ on anything you love"), using a dim grey SF Symbol at about 48–64 pt. Use no illustrations, to keep it minimal.
- **Loading:** dominant-colour blocks (already on hand) instead of grey skeletons. No spinner for the first second. After about 2 s, show a subtle indeterminate indicator at the bottom of the feed.
- **Celebratory moment:** reserve one, for example the first save into a new board, or reaching 100 saves, with a single brief particle or confetti burst and a `.success` notification haptic. Never repeat it.
- **Frequency discipline:** no animation on tab switches or on opening a menu used many times a day. Tile tap feedback only, plus a fast zoom into the pin.

### Gaps
- I could not open Dan Saffer's *Microinteractions* (2013) framework text (trigger → rules → feedback → loops and modes) within budget, so the trigger/rules/feedback/loops summary is from general knowledge and not cited.
- I found no first-hand Linear or Things 3 write-ups with numeric values in this pass.
- I did not find NN/g's dedicated skeleton-screen article in the results.

## iOS 26 "Liquid Glass" (2025): what changed, and what can be echoed on iOS 15 without hurting an A9

### Takeaway
Liquid Glass (WWDC25, June 2025) did several things:
- It made a translucent, lensing material the *navigation layer* floating over full-bleed content.
- It reshaped controls into capsules and concentric radii.
- It added scroll-edge effects that dissolve content under bars.
- It tinted only the primary action.
- It had menus morph out of their buttons.

On iOS 15 and an A9, echo the *structure* (floating capsule controls, concentric corners, content running under the chrome, edge fades, one tinted primary action, origin-aware popovers) using solid or semi-opaque fills and gradients. Avoid live blur in scrolling paths.

### Cited Findings
- Liquid Glass is a functional layer for controls and navigation (tab bars, sidebars) that floats above the content layer and lets content scroll and peek through. Don't use it in the content layer, use it sparingly on custom controls, and limit it to the most important functional elements. — [Apple HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- There are two variants. *Regular* blurs and adjusts the luminosity of what's behind it, and is the default. *Clear* is highly translucent and meant for floating over photos and video. Clear needs a dimming layer: Apple suggests 35% dark dimming when the content underneath is bright. Never mix the two variants. — [Apple HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials); [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/)
- The material's behaviours:
  - Lensing (bending light instead of scattering it).
  - Materialising by changing lensing rather than fading.
  - Fluid morphing between controls on a single floating plane.
  - Highlights that respond to geometry and sometimes to device motion.
  - Adaptive shadows that grow over text and shrink over light backgrounds.
  - Small elements flip between light and dark depending on the content beneath.
  - Larger glass reads as thicker.
  - Source: [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/)
- Scroll edge effects: content gently dissolves under glass. Over dark content the effect is a subtle dimming. A "hard" style is used for pinned accessory views. — [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/)
- Avoid glass on glass. Elements on top of glass should use fills, transparency and vibrancy. Tint only primary elements, and don't use opaque solid fills on glass. — [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/); [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- Accessibility: Reduce Transparency makes the glass frostier, Increase Contrast makes it mostly black or white with a border, and Reduce Motion turns off the elastic effects. — [WWDC25 session 219](https://developer.apple.com/videos/play/wwdc2025/219/)
- Apple's colour guidance now says to supply light and dark colours even for single-appearance apps, to support Liquid Glass adaptivity. — [Apple HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
- iOS keeps four standard materials (ultra-thin, thin, regular, thick) through `UIBlurEffect` and `UIVibrancyEffect` for the content layer, with vibrant label and fill levels per material. — [Apple HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- Concentric corners and capsules are part of the redesign. — [Apple Newsroom, June 2025](https://www.apple.com/gr/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/)

### Inferences
Echo these on iOS 15 and the A9 cheaply:
- **Floating capsule tab or action bar:** a capsule (`cornerRadius = height/2`, `.continuous`) filled with near-black at about 85–92% opacity, with a 0.5 pt hairline border of white at 8–12%. It floats 8–12 pt above the bottom safe area with the grid scrolling beneath it. That gives the "glass" separation without a live blur.
- **Optional real blur:** one `UIVisualEffectView` with `.systemThinMaterialDark` or `.systemChromeMaterialDark` behind a *small* static control (the bottom bar only) is acceptable, but test it on a 6s. Never put blurs in cells, and never mask a blur view (see the next section).
- **Scroll-edge effect stand-in:** a static `CAGradientLayer` from black at about 70% to clear, about 24–44 pt tall, under the status bar and above the bottom bar. It is GPU-cheap and has no offscreen pass.
- **Overlays on pins:** for overlays on top of pin images (page dots, video badge, count chip), follow the "clear glass + dimming" rule. Use black at 35–50% under white glyphs, which matches Apple's 35% dimming advice.
- **Morphing and origin-aware menus:** the long-press menu grows out of the pressed tile, and the Save button morphs into a "Saved" pill.
- **One tinted primary action per screen:** the red Save button. All other controls stay monochrome white or grey, matching "tint only primary actions".
- **Concentric corners everywhere:** sheet top radius about 20–24 pt (current code uses 20 continuous). Inner cards follow outer − padding. Pill buttons are capsules.

### Gaps
- I found no Apple-published performance numbers for Liquid Glass or for `UIBlurEffect` on A9-class hardware.
- How tab-bar minimise-on-scroll is triggered and timed in iOS 26 was not confirmed from primary sources.

## Performance-aware design: what's expensive on old iPhones and cheaper alternatives

### Takeaway
On an A9 the expensive things are offscreen passes caused by un-pathed shadows, mask layers, mask-based rounding and visual-effect (blur and vibrancy) views, plus rasterisation of changing layers. Cheap equivalents are `shadowPath`, `cornerRadius` with `cornerCurve` and `masksToBounds` only where truly needed (or pre-rounded bitmaps), gradients instead of blur, and animating only transform and opacity.

### Cited Findings
- Apple lists four kinds of offscreen pass:
  1. **Shadows without `shadowPath`.** Fix by setting `shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: …)`.
  2. **Masks.** Fix by using `cornerRadius` with `masksToBounds` instead of a mask layer, and dropping `masksToBounds` entirely if the subtree can't overflow. A demo went from 7 offscreens to 0.
  3. **Rounded rectangles drawn with masks or shape layers.** Fix by using `cornerRadius` with `cornerCurve = .continuous`.
  4. **Visual effect views (blur and vibrancy).** These copy what's underneath, apply the effect and copy it back. Nav and tab bars do this too. Apple offers no cheaper equivalent; be aware of the cost and profile it.
  - Detect offscreen passes with Instruments' Animation Hitches template (Render count), or with Xcode's Show Layers offscreen count and Optimization Opportunities (purple runtime warnings).
  - Source: [Apple Tech Talk 10857](https://developer.apple.com/videos/play/tech-talks/10857)
- Masking a `UIVisualEffectView` through `CALayer.mask` puts the whole effect view into an offscreen pass. — [Apple Developer Forums 50854](https://developer.apple.com/forums/thread/50854)
- Texture (AsyncDisplayKit): clipping with `cornerRadius` triggers offscreen rendering every frame. It hurt iPhone 4 to 5C noticeably and on 5S-and-newer it reduces frame-drop headroom. The guide recommends pre-baked rounded images or overlay corners for scrolling content. — [Texture: Corner rounding](https://texturegroup.org/docs/corner-rounding.html)
- `shouldRasterize = YES` is itself an offscreen source, and only helps for static content. Avoid it on animating layers or dynamic cells. — [thoughtbot, Designing for iOS: Graphics & Performance](https://thoughtbot.com/blog/designing-for-ios-graphics-performance); [juejin offscreen-rendering guide (Chinese)](https://juejin.cn/post/7637045892450680859)
- Animate transform and opacity; animating layout properties triggers layout and paint. — [emilkowal.ski, Great animations](https://emilkowal.ski/ui/great-animations)
- Apple: avoid animating into and out of blurs under Reduce Motion. — [Apple HIG: Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)

### Inferences
- The app's tile setup already follows the cheap path. Per the comment in `Grid.swift`, tiles show a rounded layer *background colour* with no clipping, and the bitmap is pre-sized; the rounding is presumably baked in at decode. Keep it that way. Add `cornerCurve = .continuous` to those layers, which is still a non-clipping property.
- Rules for new polish on the 6s:
  - No shadows on grid tiles; on black they are invisible anyway, so use lighter-grey elevation instead.
  - For any shadow on a floating sheet or toast, always set `shadowPath`.
  - No `UIVisualEffectView` in cells or over the scrolling grid. At most one small static blur, or use gradients and semi-opaque fills.
  - No mask layers. Draw gradient fades as plain `CAGradientLayer` sublayers, not as masks on content.
  - Animate only transform and opacity, so the press scale of 0.97 and the cross-fades stay cheap.
  - Don't animate `cornerRadius` or blur radius during scroll.
  - Check with Xcode "Show Layers" offscreen count, or Simulator "Color Off-screen Rendered", before shipping.
- An A9 at 60 Hz has about 16.7 ms per frame. Decoding and rounding images off the main thread before display (already done) is the single biggest contributor to a polished feed.

### Gaps
- I found no current, verified benchmark quantifying blur or shadow cost on an A9 or iPhone 6s specifically. The device-specific claims in Texture's guide are older and anecdotal.
