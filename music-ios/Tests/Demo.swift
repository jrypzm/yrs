// Only in the simulator copy used for testing: plays through the app, checks it and photographs every screen.
#if DEMO
import AVFAudio
import SwiftUI
import UIKit

enum Demo {
    static var quick = false
    private static var root: Root!, steps: [(Double, () -> Void)] = [], bad = 0, good = 0, log = ""
    private static let out = Places.url(Places.own)!.deletingLastPathComponent().appendingPathComponent("tmp/shots")

    static func start(_ r: Root) -> Bool {
        let a = ProcessInfo.processInfo.arguments
        root = r
        guard a.contains("-shots") || a.contains("-checks") || a.contains("-wide") || a.contains("-widgets") || a.contains("-battery") || a.contains("-play") || a.contains("-player") || a.contains("-focus") || a.contains("-stand") else { return false }
        quick = true
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        r.view.subviews.filter { $0 is Lily }.forEach { $0.removeFromSuperview() }
        Library.shared.scan {
            if a.contains("-battery") { NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: nil) { _ in Battery.opened() }; Task { await Battery.run(r, out) }; return }
            if a.contains("-shots") { shots() } else if a.contains("-wide") { wide() } else if a.contains("-widgets") { widgets() } else if a.contains("-checks") { checks() } else {
                let l = Library.shared.tracks
                Player.shared.play(l.first { $0.title == "Lantern Hours" } ?? l[0], from: l)
                if a.contains("-player") { r.deck.go(1) }
                if a.contains("-focus") { r.alone(.focus) }
                if a.contains("-stand") { r.alone(.stand) }
            }
            if !steps.isEmpty { next() }
        }
        return true
    }
    /// The screen of a simulator never goes dark; the tests say so instead.
    static func dark(_ on: Bool) {}
    private static func next() {
        if steps.isEmpty { finish(); return }
        let s = steps.removeFirst()
        s.1()
        try? (log + "\(good) right so far, \(steps.count) steps left\n").write(to: out.appendingPathComponent("so-far.txt"), atomically: true, encoding: .utf8)
        DispatchQueue.main.asyncAfter(deadline: .now() + s.0) { next() }
    }
    private static func finish() {
        try? "\(log)\(good) right, \(bad) wrong\n".write(to: out.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }
    private static func do_(_ wait: Double = 0.9, _ s: @escaping () -> Void) { steps.append((wait, s)) }
    /// Waits for something to happen, but not for ever.
    private static func until(_ what: String, _ ok: @escaping () -> Bool, secs: Double = 8, then: @escaping () -> Void) {
        let end = secs / 0.05
        func look(_ n: Double) -> (Double, () -> Void) { (0.05, { if ok() { eq(true, true, what); then() } else if n >= end { eq(true, false, what); then() } else { steps.insert(look(n + 1), at: 0) } }) }
        steps.append(look(0))
    }
    private static func shot(_ n: String) {
        steps.append((0.05, {
            let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.preferredRange = .standard
            let i = UIGraphicsImageRenderer(bounds: root.view.bounds, format: f).image { _ in root.view.window!.drawHierarchy(in: root.view.bounds, afterScreenUpdates: false) }
            try? i.pngData()?.write(to: out.appendingPathComponent(n + ".png"))
        }))
    }
    private static func eq<T: Equatable>(_ want: T, _ got: T, _ what: String) { if want == got { good += 1 } else { bad += 1; log += "\(what): wanted \(want), got \(got)\n" } }
    /// Everything in `v` that can be pressed and is there to be seen: a finger in its middle has to reach it and nothing else.
    private static func reach(_ v: UIView, _ on: String, low: CGFloat = 0) {
        let w = root.view.window!
        var n = 0
        func look(_ x: UIView) {
            guard !x.isHidden, x.alpha > 0.01, x.isUserInteractionEnabled else { return }
            if let c = x as? UIControl {
                let p = c.convert(CGPoint(x: c.bounds.midX, y: c.bounds.midY), to: w)
                if w.bounds.contains(p), p.y > 20, p.y < w.bounds.height - low {
                    n += 1
                    let hit = w.hitTest(p, with: nil), ok = hit === c || hit?.isDescendant(of: c) == true
                    eq(true, ok, "\(on): a finger on \(c.accessibilityLabel ?? "\(type(of: c))") meets \(hit.map { "\(type(of: $0))" } ?? "nothing")")
                }
                return
            }
            x.subviews.forEach(look)
        }
        look(v)
        log += "\(on): \(n) things to press\n"
        if n == 0 { eq(true, false, "\(on): something to press") }
    }
    private static func press(_ v: UIView, _ name: String) {
        var done = false
        func look(_ x: UIView) { if done { return }; if let c = x as? UIControl, c.accessibilityLabel == name, !c.isHidden { c.sendActions(for: .touchUpInside); done = true; return }; x.subviews.forEach(look) }
        look(v); eq(true, done, "there is a \(name)")
    }
    private static func song(_ t: String) -> Track { Library.shared.tracks.first { $0.name == t }! }

    private static func shots() {
        let p = Player.shared, l = Library.shared, d = root.deck!
        do_(1.2) {}
        shot("01-songs")
        do_(0.1) { reach(root.pages[0], "songs") }
        do_ { p.play(song("Lantern Hours"), from: l.tracks) }
        do_(0.6) { p.pause(); p.seek(0) }
        shot("02-songs-playing")
        do_(0.12) { d.go(1) }
        shot("05a-opening")
        do_(0.1) { reach(d, "player, still on its way", low: 60) }
        do_(1.2) { l.toggleLoved(p.current!) }
        shot("05-player")
        do_(0.1) { reach(d, "player") }
        do_ { d.openQueue() }
        shot("06-up-next-empty")
        do_(1.0) { d.openAdd() }
        do_ { for s in ["Bloom", "Caravan", "Moonrise"] { p.pick(song(s)) } }
        shot("06b-add")
        do_ { d.back() }
        shot("06d-up-next")
        do_(0.1) { reach(d.subviews.last!, "up next") }
        do_ { p.loopUpNext(true); p.next(); p.pause(); p.seek(0) }
        shot("06e-went-round")
        do_ { p.clearUpNext(); d.back() }
        do_ { root.panels.show(.info(p.current!)) }
        shot("08-details")
        do_(0.1) { reach(root.panels, "details") }
        do_ { root.panels.hide() }
        do_(2.5) { p.toggle() }
        shot("05c-playing")
        do_(1.2) { p.play(song("Petals"), from: l.tracks) }
        shot("05d-next")
        // the battery saver: another player at once, and back
        do_(1.6) { Settings.saver = true }
        shot("P1-saver")
        do_(0.1) { reach(d, "player, battery saver") }
        do_(1.4) { root.alone(.stand) }
        shot("P2-saver-side")
        do_(0.1) { reach(root.only!, "landscape, battery saver") }
        do_(0.6) { root.alone(nil) }
        do_(1.4) { root.alone(.focus) }
        shot("P3-saver-focus")
        do_(0.6) { root.alone(nil) }
        do_(1.8) { Settings.saver = false }
        shot("P4-back")
        do_(1.6) { p.play(song("Salt"), from: l.tracks); p.seek(12); root.alone(.focus) }
        shot("F1-focus")
        do_(0.1) { reach(root.only!, "focus") }
        do_(1.2) { p.pause() }
        shot("F2-focus-paused")
        do_ { root.alone(nil) }
        do_(1.6) { p.play(song("Lantern Hours"), from: l.tracks); root.alone(.stand) }
        shot("S1-stand")
        do_(0.4) { reach(root.only!, "landscape"); press(root.only!, "Pause") }
        do_(0.2) { eq(false, p.isPlaying, "landscape: pause pauses") }
        shot("S1b-stand-paused")
        do_(0.4) { press(root.only!, "Play") }
        do_(0.2) { eq(true, p.isPlaying, "landscape: play plays") }
        do_(4.5) {}
        shot("S2-stand-later")
        // after a while only the song, its line and its button are left, and they still work
        do_(0.2) { reach(root.only!, "landscape, later") }
        do_ { root.alone(nil); d.go(0) }
        do_ { root.pages[0].table.setContentOffset(CGPoint(x: 0, y: 900), animated: false) }
        shot("08b-scrolled")
        do_ { root.panels.show(.menu) }
        shot("09-menu")
        do_(0.1) { reach(root.panels, "menu") }
        do_ { root.panels.show(.sort) }
        shot("10-sort")
        do_(0.1) { reach(root.panels, "sort") }
        do_ { root.panels.hide(); l.toggleLoved(song("Bloom")); l.toggleLoved(song("Haze")); root.go(LovedPage(root)) }
        shot("11-loved")
        do_(0.1) { reach(root.pages.last!, "loved", low: 90) }
        do_ { root.back(); root.go(SettingsPage(root)) }
        shot("13-settings")
        do_(0.1) { reach(root.pages.last!, "settings", low: 90); let t = root.pages.last!.table; t.contentOffset.y = max(t.contentSize.height + t.contentInset.bottom - t.bounds.height, -t.contentInset.top) }
        shot("13b-settings-end")
        do_(0.1) {
            var y: CGFloat = 9999
            func look(_ x: UIView) { if let c = x as? SetRow, c.accessibilityLabel == "About" { y = c.convert(c.bounds, to: root.view).maxY }; x.subviews.forEach(look) }
            look(root.pages.last!); eq(true, y < root.view.bounds.height - 72, "the last row comes out from under the strip: \(y)")
        }
        do_(0.9) { press(root.pages.last!, "About") }
        shot("13c-about")
        do_(0.1) { reach(root.pages.last!, "about", low: 90) }
        do_ { press(root.pages.last!, "Back") }
        do_(0.1) { eq(true, root.pages.last is SettingsPage, "and back") }
        do_ { root.go(FoldersPage(root)) }
        shot("14-folders")
        do_(0.1) { reach(root.pages.last!, "folders", low: 90) }
        do_ { root.back() }
        do_ { root.back() }
        do_ { let s = SearchPage(root); root.go(s); (s.bar as! SearchBar).field.text = "mara"; s.ask("mara") }
        shot("15-search")
        do_(0.1) { reach(root.pages.last!, "search", low: 340) }
        do_ { (root.pages.last as! SearchPage).ask("zzz") }
        shot("15c-nothing")
        do_ { root.back() }
        do_ { root.panels.show(.song(song("Afterglow"))) }
        shot("16-song")
        do_(0.1) { reach(root.panels, "a song") }
        do_ { root.panels.hide(); quick = false; root.hide(); root.bloom() }
        shot("00-lily")
        do_(1.2) { quick = true }
        shot("00-after")
        do_ { eq(0, root.view.subviews.filter { $0 is Lily }.count, "the lily leaves") }
    }

    /// Songs in other apps: found, named, played from where they are, and found again after iOS moves the app's folder.
    private static func wide() {
        let p = Player.shared, l = Library.shared, there = "app:com.yrs.empty/Documents", files = "group:group.com.apple.FileProvider.LocalStorage/File Provider Storage/Tunes"
        var box: URL!
        do_(6) { eq(true, Places.wide, "can look around"); root.go(FoldersPage(root)) }
        do_(1) {
            eq(false, l.look?.running ?? true, "the search ends")
            eq(2, l.folders[there + "/LocalSend"] ?? 0, "songs in another app"); eq(1, l.folders[files] ?? 0, "songs in Files"); eq(3, l.folders["disk:/Media/iTunes_Control/Music"] ?? 0, "songs from Apple Music, as one place")
            eq(1, l.unplayable, "songs it can't play"); eq("iPhone / empty / LocalSend", Places.words(there + "/LocalSend"), "its name"); eq("iPhone / Tunes", Places.words(files), "Files"); eq("iPhone / Apple Music", Places.words("disk:/Media/iTunes_Control/Music"), "Apple Music")
        }
        shot("14b-folders-wide")
        do_(1.6) { Settings.folders.insert(there + "/LocalSend"); Settings.folders.insert("disk:/Media/iTunes_Control/Music") }
        shot("14c-folders-on")
        do_(1) {
            eq(2, l.tracks.filter { $0.id.hasPrefix(there) }.count, "they join the list"); eq(3, l.tracks.filter { $0.id.hasPrefix("disk:") }.count, "Apple Music joins too")
            let t = l.tracks.first { $0.id.hasPrefix(there) }!
            eq(true, FileManager.default.fileExists(atPath: Places.url(t.id)!.path), "played from where it is"); p.play(t, from: l.tracks)
            root.panels.show(.info(t))
        }
        shot("08c-details-wide")
        do_(1) {
            eq(true, p.isPlaying, "and plays"); root.panels.hide()
            box = Places.url("app:com.yrs.empty")!
            let to = box.deletingLastPathComponent().appendingPathComponent("0DD0DD0D-1111-2222-3333-444444444444")
            try? FileManager.default.moveItem(at: box, to: to)
            eq("0DD0DD0D-1111-2222-3333-444444444444", Places.url("app:com.yrs.empty")?.lastPathComponent, "found again after a move")
            try? FileManager.default.moveItem(at: to, to: box); _ = Places.url("app:com.yrs.empty")
        }
        do_(1.5) { Settings.folders.remove(there + "/LocalSend") }
        do_(0.5) { eq(0, l.tracks.filter { $0.id.hasPrefix(there) }.count, "off means gone"); eq(false, p.current?.id.hasPrefix(there) ?? false, "and the music moves on") }
        do_ { Settings.folders = [Places.own] }
    }

    /// The app's half of the widgets, and what they look like. The widgets on a real home screen are photographed from outside.
    private static func widgets() {
        let p = Player.shared, l = Library.shared, fm = FileManager.default
        func pictures() -> [String] { (Shelf.folders.first.flatMap { try? fm.contentsOfDirectory(atPath: $0.path) } ?? []).filter { $0.hasSuffix(".jpg") }.sorted() }
        func photo(_ n: String, _ s: Shelf.Size, _ w: Show?, _ i: UIImage?) {
            let r = Front.room(s), h = UIHostingController(rootView: Front_(show: w, size: s, picture: i, now: Date()).frame(width: r.width, height: r.height).clipShape(RoundedRectangle(cornerRadius: 20)))
            h.view.frame = CGRect(origin: CGPoint(x: 0, y: 100), size: r); h.view.backgroundColor = .darkGray
            root.view.window!.addSubview(h.view); h.view.layoutIfNeeded()
            let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.preferredRange = .standard
            let d = UIGraphicsImageRenderer(size: r, format: f).image { _ in _ = h.view.drawHierarchy(in: h.view.bounds, afterScreenUpdates: true) }.pngData()
            try? d?.write(to: out.appendingPathComponent(n + "-" + s.rawValue + ".png")); h.view.removeFromSuperview()
        }
        do_(0.2) {
            eq(true, Shelf.folders.first != nil, "the shared folder"); for f in Shelf.folders { try? fm.removeItem(at: f); try? fm.createDirectory(at: f, withIntermediateDirectories: true) }
        }
        do_(1.5) { p.play(song("Lantern Hours"), from: l.tracks) }
        do_(0.2) { eq("Lantern Hours", Shelf.read()?.name, "the note"); eq([], pictures(), "nothing is drawn for widgets nobody has"); for s in Shelf.Size.allCases { Shelf.want(s) }; eq(true, Front.reaches, "the door opens")
            // what iOS itself has for asking a widget to look again
            var s = ""
            for n in ["CHSTimelineController", "CHSWidgetExtensionProvider", "CHSChronoServicesConnection", "CHSWidgetCenterConnection"] {
                for (k, sign) in [(NSClassFromString(n), "-"), (NSClassFromString(n).flatMap { object_getClass($0) }, "+")] {
                    var c: UInt32 = 0
                    guard let k = k, let m = class_copyMethodList(k, &c) else { continue }
                    for i in 0..<Int(c) { s += "\(sign)[\(n) \(NSStringFromSelector(method_getName(m[i])))] \(method_getTypeEncoding(m[i]).map { String(cString: $0) } ?? "")\n" }
                    free(m)
                }
            }
            try? s.write(to: out.appendingPathComponent("chrono.txt"), atomically: true, encoding: .utf8)
        }
        do_(2.5) { p.play(song("Salt"), from: l.tracks) }
        do_(0.5) {
            let s = Shelf.read()!
            eq("Salt", s.name, "the next song"); eq("Oceanic", s.who, "its artist"); eq(true, s.playing, "it plays"); eq(3, pictures().count, "three pictures"); eq(true, abs(s.moment(Date()) - p.position) < 0.5, "the same moment")
            eq(true, s.blue > s.red, "its colour")
            for z in Shelf.Size.allCases {
                let i = Shelf.picture(s.key, z).flatMap { UIImage(contentsOfFile: $0.path) }, r = Front.room(z)
                eq(CGSize(width: r.width * 2, height: r.height * 2), i.map { CGSize(width: $0.cgImage!.width, height: $0.cgImage!.height) } ?? .zero, "\(z), as large as the widget")
                photo("salt", z, s, i)
            }
        }
        do_(0.8) { p.seek(100) }
        do_(0.2) { eq(100, Int(Shelf.read()!.moment(Date()).rounded(.down)), "a jump"); p.pause() }
        do_(0.8) {}
        do_(0.1) { eq(false, Shelf.read()!.playing, "a pause") }
        // one after another, faster than they can be drawn: the last one counts
        do_(6) { for n in ["Bloom", "Haze", "Afterglow", "Breath"] { p.play(song(n), from: l.tracks) } }
        do_(0.5) {
            let s = Shelf.read()!
            eq("Breath", s.name, "the last of a quick run"); eq(true, pictures().filter { $0.contains(s.key) }.count == 3, "with its own pictures"); eq(true, pictures().count <= 9, "and the old ones tidied: \(pictures().count)")
            for z in Shelf.Size.allCases { photo("breath", z, s, Shelf.picture(s.key, z).flatMap { UIImage(contentsOfFile: $0.path) }) }
            var t = s; t.name = "Everything In Its Right Place And All The Rooms Between"; photo("long", .medium, t, Shelf.picture(s.key, .medium).flatMap { UIImage(contentsOfFile: $0.path) })
            let x = Bundle.main.builtInPlugInsURL!.appendingPathComponent("PearlWidget.appex")
            for z in Shelf.Size.allCases { let i = UIImage(contentsOfFile: x.appendingPathComponent("none-\(z.rawValue).jpg").path); eq(true, i != nil, "a picture before the first song"); photo("none", z, nil, i) }
        }
        // the line that glides, looked at while it goes: its edge has to be where the song is
        var lines: [(UIHostingController<AnyView>, Show)] = []
        do_(1) {
            guard Hand.there else { log += "no clock hand here: the line goes in steps\n"; return }
            for (n, (secs, at)) in [(20.0, 1.0), (60, 30), (187, 4), (240, 200), (3600, 1200)].enumerated() {
                let w = Show(name: "a", who: "b", key: "k", red: 1, green: 0, blue: 0, secs: secs, at: at, stamp: Date(), playing: true)
                let h = UIHostingController(rootView: Hand.line(w, Date(), 281, .red).map { AnyView($0.frame(width: 281, height: 20).clipped()) } ?? AnyView(Color.blue))
                h.view.backgroundColor = .black; h.view.frame = CGRect(x: 47, y: 150 + n * 30, width: 281, height: 20); root.view.window!.addSubview(h.view); lines.append((h, w))
            }
        }
        for _ in 0..<4 { do_(3.1) {
            for (h, w) in lines {
                let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.preferredRange = .standard; let now = Date()
                let i = UIGraphicsImageRenderer(size: CGSize(width: 281, height: 20), format: f).image { _ in _ = h.view.drawHierarchy(in: h.view.bounds, afterScreenUpdates: false) }.cgImage!
                var p = [UInt8](repeating: 0, count: 562 * 40 * 4); CGContext(data: &p, width: 562, height: 40, bitsPerComponent: 8, bytesPerRow: 562 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(i, in: CGRect(x: 0, y: 0, width: 562, height: 40))
                let red = (0..<562).filter { p[(20 * 562 + $0) * 4] > 127 }, is_ = Double(red.count) / 2, want = 281 * w.part(now)
                eq(true, abs(is_ - want) < 1.6 && (red.last ?? -1) == red.count - 1, "the line of \(Int(w.secs)) seconds: \(is_) of \(want)")
            }
        } }
        do_(0.2) { lines.forEach { $0.0.view.removeFromSuperview() }; lines = [] }
        // a widget put on the home screen now: it knocks, and is answered
        do_(2.5) {
            for f in Shelf.folders { for n in pictures() { try? fm.removeItem(at: f.appendingPathComponent(n)) } }
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(Shelf.knock), nil, nil, true)
        }
        do_(0.2) { eq(3, pictures().count, "a knock is answered"); Front.quit(at: 7); eq(false, Shelf.read()!.playing, "closed means paused"); eq(7, Int(Shelf.read()!.at), "where it was") }
        do_ { for f in Shelf.folders { try? fm.removeItem(at: f); try? fm.createDirectory(at: f, withIntermediateDirectories: true) } }
    }

    private static func checks() {
        let p = Player.shared, l = Library.shared
        var q: [Track] = []
        do_(1.5) {
            eq(35, l.tracks.count, "songs under 30 seconds stay out"); Settings.skipShort = false
        }
        do_ {
            q = ["one", "two", "three"].map(song)
            eq(38, l.tracks.count, "short songs come in, the broken file does not")
            eq("Mara Vell", song("Lantern Hours").artist, "artist"); eq(187, Int(song("Lantern Hours").secs.rounded()), "length")
            p.play(q[0], from: q)
        }
        do_(0.5) { eq(true, p.isPlaying, "plays"); eq(true, p.position > 0.1, "moves"); p.cycleMode(); while p.mode != .all { p.cycleMode() } }
        until("goes on by itself", { p.current?.name == "two" }) { eq(true, p.isPlaying, "still playing"); eq(true, p.position < 1.6, "from the start: \(p.position)"); p.pause() }
        do_(2.4) { eq(false, p.isPlaying, "pauses") }
        do_(0.3) { eq("two", p.current!.name, "a paused song does not run on into the next"); p.toggle(); p.seek(1.2) }
        until("after a jump the next still comes in time", { p.current?.name == "three" }) { while p.mode != .one { p.cycleMode() }; p.seek(1.4) }
        do_(1.6) {}
        do_(0.3) { eq("three", p.current!.name, "repeat one"); eq(true, p.isPlaying, "repeat one plays on"); while p.mode != .off { p.cycleMode() }; p.seek(1.4) }
        until("off stops at the end", { !p.isPlaying }) { eq(0, Int(p.position * 10), "and rests at the start"); p.toggle(); eq(true, p.isPlaying, "plays again from there"); while p.mode != .all { p.cycleMode() }
            p.next(); eq("one", p.current!.name, "next goes round"); p.previous(); eq("three", p.current!.name, "previous goes back") }
        do_(0.4) { p.play(q[0], from: q); p.pick(song("Bloom")); p.next(); eq("Bloom", p.current!.name, "up next comes first"); p.next(); eq("two", p.current!.name, "then the list") }
        do_(1.5) {
            // the playing song's file goes away
            try? FileManager.default.removeItem(at: Places.url(q[1].id)!); l.scan()
        }
        do_(0.5) { eq("three", p.current?.name, "a deleted song hands over"); eq(true, p.isPlaying, "without stopping"); eq(37, l.tracks.count, "and leaves the list") }
        do_(0.8) {
            for s in ["Haze", "Silver"] { p.pick(song(s)) }
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        }
        do_(0.6) {
            eq(false, p.isPlaying, "a call stops the music")
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue, AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue])
        }
        do_(0.8) { eq(true, p.isPlaying, "and it comes back after"); p.pause() }
        do_(0.8) {
            let n = (try? String(contentsOf: Library.home.appendingPathComponent("queue"), encoding: .utf8)) ?? ""
            eq(true, Queue(note: n, l.byId) == p.queue, "the queue is remembered"); eq(p.current!.id, UserDefaults.standard.string(forKey: "now"), "and the song")
        }
        do_ { Settings.skipShort = true }
    }
}
#endif
