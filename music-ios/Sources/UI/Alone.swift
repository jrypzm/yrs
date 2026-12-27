// Pearl. Only the song. Focus: the phone upright, the cover from edge to edge, whole, melting into a
// glow of its own colours that sinks into black. Landscape: the phone on its side, on a stand.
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
    private let glow = CALayer(), dim = CAGradientLayer()
    private var track: Track?
    private var slip: CGFloat = 0, down: CGFloat = 0, minute = 0, turned = false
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
        cover.backgroundColor = Ink.tile; cover.clipsToBounds = true; cover.contentMode = .scaleToFill
        whole.addSubview(cover); whole.addSubview(words)
        if mode == .focus {
            glow.contentsGravity = .resize
            dim.colors = (0...20).map { k in let t = CGFloat(k) / 20; return UIColor(white: 0, alpha: t * t * (3 - 2 * t)).cgColor }
            dim.opacity = Player.shared.isPlaying ? 0 : 0.35
            whole.layer.insertSublayer(glow, above: cover.layer); whole.layer.insertSublayer(dim, above: glow)
        }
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

    /// Only a very wide screen cuts into the cover.
    private var high: CGFloat { min(w, (h * 0.62).rounded()) }
    private func place() {
        guard w > 0, let t = track else { return }
        if mode == .focus {
            cover.frame = CGRect(x: 0, y: 0, width: w, height: high)
            cover.layer.contentsRect = CGRect(x: 0, y: (1 - high / w) / 2, width: 1, height: high / w)
            let from = px(high * CGFloat(Glow.top))
            CATransaction.begin(); CATransaction.setDisableActions(true)
            glow.frame = CGRect(x: 0, y: from, width: w, height: h - from)
            dim.frame = glow.frame
            dim.startPoint = CGPoint(x: 0.5, y: 0); dim.endPoint = CGPoint(x: 0.5, y: (high - from) / (h - from))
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
        }
        rest(!p.isPlaying)
        tick()
    }

    private func picture(_ t: Track, _ first: Bool) {
        // asked for before the first layout, so measured on the window
        let b = root.view.bounds.size, size = (w: b.width, high: min(b.width, (b.height * 0.62).rounded()), h: b.height)
        Art.big(t, px: (mode == .focus ? size.w : 412 * u * 0.72) * 2) { [weak self] i, real in
            guard let s = self, s.track == t else { return }
            guard s.mode == .focus else { s.put(i, nil, first); return }
            DispatchQueue.global(qos: .userInitiated).async {
                let g = i.cgImage.flatMap { Alone.glow($0, size.w, size.high, size.h) }
                DispatchQueue.main.async { if let s = self, s.track == t { s.put(i, g, first) } }
            }
        }
    }
    private func put(_ i: UIImage, _ g: CGImage?, _ first: Bool) {
        if !first { for l in [cover.layer, glow] { let c = CATransition(); c.type = .fade; c.duration = mode == .focus ? 0.52 : 0.28; l.add(c, forKey: "turn") } }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        cover.image = i; glow.contents = g
        CATransaction.commit()
    }
    /// One dot of glow for each point of screen: plenty for something this soft.
    private static func glow(_ c: CGImage, _ w: CGFloat, _ high: CGFloat, _ h: CGFloat) -> CGImage? {
        let n = Glow.from, space = CGColorSpace(name: CGColorSpace.sRGB)!
        var small = [UInt8](repeating: 0, count: n * n * 4)
        small.withUnsafeMutableBytes { b in
            let x = CGContext(data: b.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            x?.interpolationQuality = .high
            x?.draw(c, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        let gw = Int(w), gh = Int(h - px(high * CGFloat(Glow.top)))
        guard gw > 1, gh > 1 else { return nil }
        let out = Glow.make(small, w: Float(w), high: Float(high), h: Float(h), outW: gw, outH: gh)
        return CGDataProvider(data: Data(out) as CFData).flatMap { CGImage(width: gw, height: gh, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: gw * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }
    }

    /// Paused, the glow dims and waits.
    private func rest(_ on: Bool) {
        let to: Float = on ? 0.35 : 0
        guard mode == .focus, dim.opacity != to else { return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(on ? 0.7 : 1.1); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1))
        dim.opacity = to
        CATransaction.commit()
    }
    @objc func tick() { time.tick() }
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
