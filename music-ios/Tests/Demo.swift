// Only in the simulator copy used for testing: plays through the app, checks it and photographs every screen.
#if DEMO
import AVFAudio
import UIKit

enum Demo {
    static var quick = false
    private static var root: Root!, steps: [(Double, () -> Void)] = [], bad = 0, good = 0, log = ""
    private static let out = Places.url(Places.own)!.deletingLastPathComponent().appendingPathComponent("tmp/shots")

    static func start(_ r: Root) -> Bool {
        let a = ProcessInfo.processInfo.arguments
        root = r
        guard a.contains("-shots") || a.contains("-checks") || a.contains("-wide") || a.contains("-play") || a.contains("-player") || a.contains("-focus") else { return false }
        quick = true
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        r.view.subviews.filter { $0 is Lily }.forEach { $0.removeFromSuperview() }
        Library.shared.scan {
            if a.contains("-shots") { shots() } else if a.contains("-wide") { wide() } else if a.contains("-checks") { checks() } else {
                let l = Library.shared.tracks
                Player.shared.play(l.first { $0.title == "Lantern Hours" } ?? l[0], from: l)
                if a.contains("-player") { r.deck.go(1) }
                if a.contains("-focus") { r.alone(.focus) }
            }
            if !steps.isEmpty { next() }
        }
        return true
    }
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
    private static func shot(_ n: String) {
        steps.append((0.05, {
            let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.preferredRange = .standard
            let i = UIGraphicsImageRenderer(bounds: root.view.bounds, format: f).image { _ in root.view.window!.drawHierarchy(in: root.view.bounds, afterScreenUpdates: false) }
            try? i.pngData()?.write(to: out.appendingPathComponent(n + ".png"))
        }))
    }
    private static func eq<T: Equatable>(_ want: T, _ got: T, _ what: String) { if want == got { good += 1 } else { bad += 1; log += "\(what): wanted \(want), got \(got)\n" } }
    private static func song(_ t: String) -> Track { Library.shared.tracks.first { $0.name == t }! }

    private static func shots() {
        let p = Player.shared, l = Library.shared, d = root.deck!
        do_(1.2) {}
        shot("01-songs")
        do_ { p.play(song("Lantern Hours"), from: l.tracks) }
        do_(0.6) { p.pause(); p.seek(0) }
        shot("02-songs-playing")
        do_(0.12) { d.go(1) }
        shot("05a-opening")
        do_(1.2) { l.toggleLoved(p.current!) }
        shot("05-player")
        do_ { d.openQueue() }
        shot("06-up-next-empty")
        do_(1.0) { d.openAdd() }
        do_ { for s in ["Bloom", "Caravan", "Moonrise"] { p.pick(song(s)) } }
        shot("06b-add")
        do_ { d.back() }
        shot("06d-up-next")
        do_ { p.loopUpNext(true); p.next(); p.pause(); p.seek(0) }
        shot("06e-went-round")
        do_ { p.clearUpNext(); d.back() }
        do_ { root.panels.show(.info(p.current!)) }
        shot("08-details")
        do_ { root.panels.hide() }
        do_ { p.toggle() }
        shot("05c-playing")
        do_(1.6) { p.play(song("Salt"), from: l.tracks); p.seek(12); root.alone(.focus) }
        shot("F1-focus")
        do_(1.2) { p.pause() }
        shot("F2-focus-paused")
        do_ { root.alone(nil) }
        do_(1.2) { root.alone(.stand) }
        shot("S1-stand")
        do_ { root.alone(nil); d.go(0) }
        do_ { root.pages[0].table.setContentOffset(CGPoint(x: 0, y: 900), animated: false) }
        shot("08b-scrolled")
        do_ { root.panels.show(.menu) }
        shot("09-menu")
        do_ { root.panels.show(.sort) }
        shot("10-sort")
        do_ { root.panels.hide(); l.toggleLoved(song("Bloom")); l.toggleLoved(song("Haze")); root.go(LovedPage(root)) }
        shot("11-loved")
        do_ { root.back(); root.go(SettingsPage(root)) }
        shot("13-settings")
        do_ { root.go(FoldersPage(root)) }
        shot("14-folders")
        do_ { root.back() }
        do_ { root.back() }
        do_ { let s = SearchPage(root); root.go(s); (s.bar as! SearchBar).field.text = "mara"; s.ask("mara") }
        shot("15-search")
        do_ { (root.pages.last as! SearchPage).ask("zzz") }
        shot("15c-nothing")
        do_ { root.back() }
        do_ { root.panels.show(.song(song("Afterglow"))) }
        shot("16-song")
        do_ { root.panels.hide(); quick = false; root.lily(fresh: true) }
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
        do_(1.9) {}
        do_(0.2) { eq("two", p.current!.name, "goes on by itself"); eq(true, p.isPlaying, "still playing"); eq(true, p.position < 1.6, "from the start: \(p.position)") }
        do_(0.6) { p.pause() }
        do_(2.4) { eq(false, p.isPlaying, "pauses") }
        do_(0.3) { eq("two", p.current!.name, "a paused song does not run on into the next") }
        do_(0.5) { p.toggle(); p.seek(1.2) }
        do_(1.6) {}
        do_(0.3) { eq("three", p.current!.name, "after a jump the next still comes in time") }
        do_(0.4) { while p.mode != .one { p.cycleMode() }; p.seek(1.4) }
        do_(1.6) {}
        do_(0.3) { eq("three", p.current!.name, "repeat one"); eq(true, p.isPlaying, "repeat one plays on"); while p.mode != .off { p.cycleMode() }; p.seek(1.4) }
        do_(1.6) {}
        do_(0.3) { eq(false, p.isPlaying, "off stops at the end"); eq(0, Int(p.position * 10), "and rests at the start"); p.toggle() }
        do_(0.4) { eq(true, p.isPlaying, "plays again from there"); while p.mode != .all { p.cycleMode() } }
        do_(0.4) { p.next(); eq("one", p.current!.name, "next goes round"); p.previous(); eq("three", p.current!.name, "previous goes back") }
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
