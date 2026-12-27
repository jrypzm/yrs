// Pearl. Only the song. Focus: the phone upright, the cover from edge to edge, its last line of light falling on
// down the glass until it is dark. Landscape: the phone on its side, on a stand.
import UIKit

final class Alone: UIView, UIGestureRecognizerDelegate {
    enum Mode { case focus, stand }
    let mode: Mode
    unowned let root: Root
    let stage = UIView()                  // turned on its side for the stand
    private let whole = UIView(), words = UIView()
    private let name: Word, who: Word, caps = Word(.caps), foot = Word(.caps)
    private let play: PlayPause, time: Timeline, heart = Heart()
    private let cover = UIImageView()
    private let light = CALayer(), edge = CALayer(), dusk = CAGradientLayer()
    private var track: Track?
    private var fall: CGFloat = 0, slip: CGFloat = 0, down: CGFloat = 0, minute = 0, turned = false
    private var hour: Timer?
    private lazy var swipe = Spring(0) { [weak self] v in self?.slip = v; self?.pose() }
    private lazy var pull = Spring(0) { [weak self] v in self?.down = v; self?.pose() }
    private var pan: UIPanGestureRecognizer!
    private var w: CGFloat { stage.bounds.width }
    private var h: CGFloat { stage.bounds.height }
    private var u: CGFloat = 1             // the stand's own measure

    init(_ root: Root, _ mode: Mode) {
        self.root = root; self.mode = mode
        let s = root.view.bounds.size, tall = min(s.width, (s.height - 48) / 1.72)
        u = tall / 412
        if mode == .focus {
            name = Word(.big, lines: 2); who = Word(.artist.with(Ink.soft)); time = Timeline(.time.with(Ink.soft))
            play = PlayPause(76, inset: 38 - Glyph.mark / 2)
        } else {
            name = Word(.big, lines: 3); who = Word(.inter("Medium", 20 * u, -0.01, Ink.mute)); time = Timeline(.inter("Medium", 15 * u, 0, Ink.dim, even: true))
            caps.style = .inter("SemiBold", 11.5 * u, 0.14, Ink.dim, even: true)
            play = PlayPause(76, inset: 24, scale: 1.45 * tall / 412, left: true)
        }
        super.init(frame: root.view.bounds)
        backgroundColor = .black
        addSubview(stage); stage.addSubview(whole)
        whole.layer.allowsGroupOpacity = false; words.layer.allowsGroupOpacity = false
        if mode == .focus {
            edge.contentsGravity = .resize; edge.magnificationFilter = .linear
            light.anchorPoint = CGPoint(x: 0.5, y: 0)
            // it falls the way light does: slow to leave, then gone
            let steps = (0...20).map { CGFloat($0) / 20 }
            dusk.colors = steps.map { UIColor(white: 0, alpha: 1 - (1 - $0) * (1 - $0) * (1 + 0.35 * $0)).cgColor }
            dusk.locations = steps.map { NSNumber(value: Double($0)) }
            light.addSublayer(edge); light.addSublayer(dusk)
            whole.layer.addSublayer(light)
        }
        cover.backgroundColor = Ink.tile; cover.clipsToBounds = true; cover.contentMode = .scaleToFill
        whole.addSubview(cover); whole.addSubview(words)
        for v in [name, who, play, time] as [UIView] { words.addSubview(v) }
        if mode == .stand { for v in [caps, foot, heart] as [UIView] { words.addSubview(v) }; cover.layer.cornerRadius = 12 }
        heart.go = { [weak self] in self?.love(false) }

        pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:))); pan.delegate = self; addGestureRecognizer(pan)
        let two = UITapGestureRecognizer(target: self, action: #selector(twice(_:))); two.numberOfTapsRequired = 2; two.delegate = self; addGestureRecognizer(two)
        if mode == .focus { let l = UILongPressGestureRecognizer(target: self, action: #selector(long(_:))); l.delegate = self; addGestureRecognizer(l) }
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(changed), name: Player.changed, object: nil)
        n.addObserver(self, selector: #selector(tick), name: Player.moved, object: nil)
        n.addObserver(self, selector: #selector(hearted), name: Library.lovedChanged, object: nil)
        if mode == .stand {
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
            n.addObserver(self, selector: #selector(flipped), name: UIDevice.orientationDidChangeNotification, object: nil)
        }
        // the same words for hours wear a screen: every minute they move by a hair
        hour = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.minute += 1; self?.pose() }
        hour?.tolerance = 10
        changed()
    }
    required init?(coder: NSCoder) { fatalError() }
    func end() {
        hour?.invalidate()
        if mode == .stand { UIDevice.current.endGeneratingDeviceOrientationNotifications() }
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // ---------- on its side ----------

    override func layoutSubviews() {
        super.layoutSubviews()
        guard stage.bounds.size == .zero else { return }
        if mode == .stand {
            stage.bounds = CGRect(x: 0, y: 0, width: bounds.height, height: bounds.width)
            turned = UIDevice.current.orientation == .landscapeRight
            stage.transform = CGAffineTransform(rotationAngle: turned ? -.pi / 2 : .pi / 2)
        } else { stage.bounds = bounds }
        stage.center = CGPoint(x: bounds.midX, y: bounds.midY)
        whole.frame = stage.bounds; words.frame = stage.bounds
        place()
    }
    @objc private func flipped() {
        let o = UIDevice.current.orientation
        guard o.isLandscape, (o == .landscapeRight) != turned else { return }
        turned.toggle()
        UIView.animate(withDuration: 0.4) { self.stage.transform = CGAffineTransform(rotationAngle: self.turned ? -.pi / 2 : .pi / 2) }
    }

    // ---------- places ----------

    private var high: CGFloat { min(w, (h * 0.52).rounded()) }
    private func place() {
        guard w > 0, let t = track else { return }
        if mode == .focus {
            cover.frame = CGRect(x: 0, y: 0, width: w, height: high)
            // a screen that is not tall takes the lower part, where the light begins
            cover.layer.contentsRect = CGRect(x: 0, y: 1 - high / w, width: 1, height: high / w)
            let long = h - high + 1
            CATransaction.begin(); CATransaction.setDisableActions(true)
            light.bounds = CGRect(x: 0, y: 0, width: w, height: long); light.position = CGPoint(x: w / 2, y: high - 1)
            // it stops just short, inside the black, so its own edge can never show as a line
            edge.frame = CGRect(x: 0, y: 0, width: w, height: long * 0.98); dusk.frame = light.bounds
            CATransaction.commit()
            let left: CGFloat = 24, right = w - 24, times = h - 80, line = times - 28.4, artist = line - 50, title = artist - 30, room = right - left - 48
            var large = Style.display(34, -0.028, 38)
            if Word(large, t.name).size().width > room { large = .big }
            name.style = large
            name.spot(left - large.air(t.name).0, title, room: room)
            who.spot(left - who.style.air(t.who).0, artist, room: room)
            play.center = CGPoint(x: right - Glyph.mark / 2, y: (title + artist) / 2 - 11)
            time.place(left, right, line: line, times: times)
            return
        }
        let tall = 412 * u, side = px(tall * 0.72), gap = tall * 0.1, wide = min(tall * 1.12, w - 48 - side - gap)
        let x = px((w - side - gap - wide) / 2), y = px((h - side) / 2), left = x + side + gap, right = left + wide, low = y + side, line = low - 27 * u, mark = line - 50 * u
        cover.frame = CGRect(x: x, y: y, width: side, height: side)
        caps.say(t.album.uppercased())
        let c = caps.size(wide); caps.frame = CGRect(x: px(left - caps.style.air(caps.said).0), y: y, width: c.width, height: c.height)
        // the name is as large as it can be and still be said whole
        let sizes = [44, 38, 32, 27].map { Style.display($0 * u, -0.032, $0 * u * 1.04) }
        let best = sizes.first { s in
            let words = t.name.split(separator: " ").map { Word(s, String($0)).size().width }.max() ?? 0
            return words <= wide && Word(s, t.name, lines: 0).size(wide).height <= s.line * 2.2
        } ?? sizes[3]
        name.style = best
        let n = name.size(wide), a = who.size(wide), space = mark - 26 * u - y, both = n.height + 8 * u + a.height
        let from = y + (space - both) / 2 + 8 * u
        name.frame = CGRect(x: px(left - best.air(t.name).0), y: px(from), width: n.width, height: n.height)
        who.frame = CGRect(x: px(left - who.style.air(t.who).0), y: px(from + n.height + 8 * u), width: a.width, height: a.height)
        play.center = CGPoint(x: left + 14, y: mark)
        heart.center = CGPoint(x: right - Glyph.mark / 2, y: mark)
        time.place(left, right, line: line, times: low)
        foot.spot(w / 2, h - 20 * u, 0.5)
    }
    private func pose() {
        let d: [(CGFloat, CGFloat)] = [(0, 0), (1, 1), (2, 0), (1, -1), (0, -2), (-1, -1), (-2, 0), (-1, 1)], m = d[minute % 8]
        whole.alpha = clamp(1 - down / 320)
        whole.transform = CGAffineTransform(translationX: mode == .stand ? m.0 : 0, y: down * 0.5 + (mode == .stand ? m.1 : 0))
        if mode == .focus { words.transform = CGAffineTransform(translationX: slip + m.0, y: m.1) } else { cover.transform = CGAffineTransform(translationX: slip, y: 0) }
    }

    // ---------- the song ----------

    @objc private func changed() {
        let p = Player.shared
        guard let t = p.current else { root.alone(nil); return }
        UIApplication.shared.isIdleTimerDisabled = p.isPlaying
        play.set(p.isPlaying)
        if track != t {
            let first = track == nil
            track = t
            first ? name.say(t.name) : name.turn(t.name)
            first ? who.say(t.who) : who.turn(t.who)
            heart.set(Library.shared.isLoved(t), jump: false)
            place()
            picture(t, first)
            if mode == .stand {
                foot.say("")
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    let q = Library.quality(t)
                    DispatchQueue.main.async { if let s = self, s.track == t { s.foot.turn(q); s.foot.spot(s.w / 2, s.h - 20 * s.u, 0.5) } }
                }
            }
        } else { shine(p.isPlaying ? 1.1 : 0.7) }
        tick()
    }

    private func picture(_ t: Track, _ first: Bool) {
        Art.big(t, px: (mode == .focus ? root.view.bounds.width : 412 * u * 0.72) * 2) { [weak self] i, real in
            guard let s = self, s.track == t else { return }
            if !first { for l in [s.cover.layer, s.light] { let c = CATransition(); c.type = .fade; c.duration = s.mode == .focus ? 0.52 : 0.28; l.add(c, forKey: "turn") } }
            s.cover.image = i
            guard s.mode == .focus else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            s.edge.contents = real ? i.cgImage.flatMap(Alone.lastLine) : nil
            s.light.isHidden = !real
            CATransaction.commit()
            s.shine(1.1)
        }
    }
    /// The last line of a cover, softened by a hair, as a picture one dot high.
    private static func lastLine(_ c: CGImage) -> CGImage? {
        let w = c.width
        guard let two = c.cropping(to: CGRect(x: 0, y: c.height - 2, width: w, height: 2)) else { return nil }
        var a = [UInt8](repeating: 0, count: w * 8)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, info = CGImageAlphaInfo.noneSkipLast.rawValue
        a.withUnsafeMutableBytes { b in CGContext(data: b.baseAddress, width: w, height: 2, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info)?.draw(two, in: CGRect(x: 0, y: 0, width: w, height: 2)) }
        var out = [UInt8](repeating: 255, count: w * 4)
        for x in 0..<w { for k in 0..<3 {
            var s = 0
            for j in 0..<2 { for d in -1...1 { s += Int(a[j * w * 4 + min(max(x + d, 0), w - 1) * 4 + k]) } }
            out[x * 4 + k] = UInt8(s / 6)
        } }
        return CGDataProvider(data: Data(out) as CFData).flatMap { CGImage(width: w, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }
    }

    /// The light gets shorter as the song goes by. Paused, it draws back and waits.
    private func shine(_ secs: Double) {
        guard mode == .focus else { return }
        let p = Player.shared, k = clamp(CGFloat(p.position / max(p.duration, 0.1)))
        let to = max(0.001, (p.isPlaying ? 1 : 0.42) * (1 - 0.6 * k))
        if secs == 0, abs(to - fall) * light.bounds.height < 0.5 { return }
        fall = to
        CATransaction.begin()
        if secs == 0 { CATransaction.setAnimationDuration(1); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear)) }
        else { CATransaction.setAnimationDuration(secs); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1)) }
        light.transform = CATransform3DMakeScale(1, to, 1)
        CATransaction.commit()
        settledAt = CACurrentMediaTime() + secs
    }
    private var settledAt = 0.0
    @objc func tick() { time.tick(); if CACurrentMediaTime() > settledAt { shine(0) } }
    var pace: TimeInterval { time.step }

    // ---------- fingers ----------

    @objc private func hearted() { if let t = track { heart.set(Library.shared.isLoved(t), jump: true) } }
    private func love(_ say: Bool) {
        guard let t = track else { return }
        Tick.hold()
        let was = Library.shared.isLoved(t)
        Library.shared.toggleLoved(t)
        if say { root.say(was ? "Removed from Loved" : "Added to Loved") }
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool { g === pan || !(t.view is UIControl) }
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === pan else { return true }
        let v = pan.velocity(in: stage), p = pan.location(in: words)
        if abs(v.x) > abs(v.y) { if time.frame.insetBy(dx: -12, dy: 0).contains(p) { return false }; side = true } else { if v.y < 0 { return false }; side = false }
        return true
    }
    private var side = false
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: stage), v = g.velocity(in: stage)
        switch g.state {
        case .began: (side ? swipe : pull).stop()
        case .changed: side ? swipe.snap(t.x * 0.3) : pull.snap(max(0, t.y))
        default:
            if side {
                if g.state == .ended, abs(t.x) > 72 { Tick.click(); t.x < 0 ? Player.shared.next() : Player.shared.previous() }
                swipe.go(0, 0.75, 420)
            } else if g.state == .ended, t.y > 80 || v.y > 900 { root.alone(nil) } else { pull.go(0, 0.85, 420) }
        }
    }
    @objc private func twice(_ g: UITapGestureRecognizer) {
        let v: UIView = mode == .stand ? cover : self, p = g.location(in: v)
        guard v.bounds.contains(p) else { return }
        Tick.tick()
        Player.shared.seek(Player.shared.position + (p.x < v.bounds.width / 2 ? -2 : 2))
    }
    @objc private func long(_ g: UILongPressGestureRecognizer) { if g.state == .began { love(true) } }
    override func accessibilityPerformEscape() -> Bool { root.alone(nil); return true }
}
