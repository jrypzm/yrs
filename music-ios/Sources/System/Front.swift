// Pearl on the home screen, the app's half: draws the pictures for the widgets there are, and tells them when something changed.
// Without a widget on the phone this costs one tiny file for a song.
import UIKit

enum Front {
    private static let work = DispatchQueue(label: "pearl.front", qos: .utility)
    private static var last: Show?, turn = 0, job: Progress?      // main thread only; a Progress may be stopped from any thread

    /// Called with every change of the song, and quick to see that nothing did change.
    static func tell(_ t: Track?, at: Double, secs: Double, playing: Bool, anyway: Bool = false) {
        guard !Shelf.folders.isEmpty else { return }
        guard let t = t else {
            if last != nil || anyway { last = nil; turn += 1; job?.cancel(); Shelf.write(nil); reload() }
            return
        }
        _ = screen
        let now = Date(), key = mark(t.artKey + "|" + t.name + "|" + t.who)
        if !anyway, let l = last, l.key == key, l.playing == playing, abs(l.moment(now) - at) < 1.2 { return }
        var s = Show(name: t.name, who: t.who, key: key, red: 1, green: 1, blue: 1, secs: secs, at: at, stamp: now, playing: playing, calm: Settings.saver)
        last = s
        turn += 1
        let mine = turn
        job?.cancel()                                          // songs that were skipped are not drawn
        Art.accent(t) { c in
            var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
            c.getRed(&r, green: &g, blue: &b, alpha: &a)
            s.red = Double(r); s.green = Double(g); s.blue = Double(b)
            guard mine == turn else { return }
            let show = s
            let mark = Progress(totalUnitCount: 1)
            job = mark
            work.async {
                draw(t, key, Shelf.Size.allCases.filter(Shelf.wanted)) { mark.isCancelled }
                // the name and its picture always change together, and only the newest song counts
                DispatchQueue.main.async {
                    guard mine == turn else { return }
                    Shelf.write(show)
                    reload()
                    work.async { tidy(key) }
                }
            }
        }
    }

    /// The app is in front: look where the widgets live now, and tell them that Pearl is here.
    static func wake(_ then: @escaping () -> Void) {
        work.async { Shelf.again(); Shelf.here(); DispatchQueue.main.async(execute: then) }
    }

    /// The app goes to the back: maybe someone adds a widget now, so this song's pictures are made ready, once.
    static func rest(_ t: Track?) {
        guard !Shelf.folders.isEmpty, let t = t else { return }
        _ = screen
        let key = mark(t.artKey + "|" + t.name + "|" + t.who)
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(task); task = .invalid }
        work.async {
            draw(t, key, Shelf.Size.allCases)
            DispatchQueue.main.async { if task != .invalid { UIApplication.shared.endBackgroundTask(task) } }
        }
    }

    /// Pearl is closed while it plays: the widgets must not go on without it.
    static func quit(at: Double) {
        guard var s = last, s.playing else { return }
        s.playing = false; s.at = at; s.stamp = Date()
        Shelf.write(s)
        reload()
    }

    private static func mark(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 36)
    }

    // ---------- the pictures ----------

    /// Asked for once, on the main thread, before any drawing starts.
    private static let screen = (size: UIScreen.main.bounds.size, scale: UIScreen.main.scale)
    /// How large widgets are on this phone, in points: Apple's own list, by the screen.
    static func room(_ s: Shelf.Size) -> CGSize {
        let tall = Int(max(screen.size.width, screen.size.height))
        let (small, wide, high): (CGFloat, CGFloat, CGFloat) = [568: (141, 292, 311), 667: (148, 321, 324), 736: (157, 348, 357), 812: (155, 329, 345), 844: (158, 338, 354), 852: (158, 338, 354), 896: (169, 360, 379), 926: (170, 364, 382), 932: (170, 364, 382)][tall] ?? (158, 338, 354)
        switch s { case .small: return CGSize(width: small, height: small); case .medium: return CGSize(width: wide, height: small); case .large: return CGSize(width: wide, height: high) }
    }

    private static func draw(_ t: Track, _ key: String, _ sizes: [Shelf.Size], _ stop: () -> Bool = { false }) {
        let need = sizes.filter { !Shelf.has(key, $0) }
        guard !need.isEmpty, !stop() else { return }
        let k = min(screen.scale, 2)                     // three dots a point would only cost memory
        guard let c = Art.square(t, px: need.map { room($0).width }.max()! * k).image.cgImage else { return }
        for s in need where !stop() {
            autoreleasepool {
                guard let i = picture(c, s, k), let d = UIImage(cgImage: i).jpegData(compressionQuality: 0.94) else { return }
                Shelf.put(d, key, s)
            }
        }
    }

    static func picture(_ c: CGImage, _ size: Shelf.Size, _ k: CGFloat) -> CGImage? {
        let r = room(size), w = Int((r.width * k).rounded()), h = Int((r.height * k).rounded()), s = min(c.width, c.height, w), space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard s > 1 else { return nil }
        var p = [UInt8](repeating: 0, count: s * s * 4)
        p.withUnsafeMutableBytes { b in
            let x = CGContext(data: b.baseAddress, width: s, height: s, bitsPerComponent: 8, bytesPerRow: s * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            x?.interpolationQuality = .high
            x?.draw(c, in: CGRect(x: 0, y: 0, width: s, height: s))
        }
        let out = Glow.card(p, s, w: w, h: h, wide: size == .medium)
        return CGDataProvider(data: Data(out) as CFData).flatMap { CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent) }
    }

    /// Old songs' pictures go; the one before this stays a while, in case someone goes back.
    private static func tidy(_ key: String) {
        for f in Shelf.folders { tidy(key, f) }
    }
    private static func tidy(_ key: String, _ f: URL) {
        guard let all = try? FileManager.default.contentsOfDirectory(at: f, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let old = all.filter { $0.pathExtension == "jpg" && !$0.lastPathComponent.contains(key) }
            .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }
        for u in old.dropFirst(6) { try? FileManager.default.removeItem(at: u) }
    }

    // ---------- the knock on the door ----------

    private static var call: (@convention(c) () -> Void)?
    /// Apple's widget code is opened only when there is a widget: it would cost every phone memory otherwise.
    private static func reload() {
        guard knocked || Shelf.Size.allCases.contains(where: Shelf.wanted) else { return }
        if call == nil, let p = Bundle.main.privateFrameworksPath, let h = dlopen(p + "/Reach.dylib", RTLD_NOW), let f = dlsym(h, "pearl_reload") {
            call = unsafeBitCast(f, to: (@convention(c) () -> Void).self)
        }
        call?()
    }
    /// Asks for the widget even if it was never heard of.
    static func knockUp() { knocked = true; reload() }
    #if DEMO
    static var reaches: Bool { reload(); return call != nil }
    #endif

    /// A widget that was just put on the home screen has no picture yet, and says so.
    static func listen(_ go: @escaping () -> Void) {
        heard = {
            let now = Date()
            guard now.timeIntervalSince(answered) > 5 else { return }       // two that call each other must not go on for ever
            answered = now
            knocked = true
            Shelf.again()
            go()
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in DispatchQueue.main.async { Front.heard?() } }, Shelf.knock, nil, .deliverImmediately)
    }
    private static var heard: (() -> Void)?, knocked = false, answered = Date.distantPast
}
