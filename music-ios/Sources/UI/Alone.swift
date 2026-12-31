// Pearl. Only the song. Focus: the phone upright, the cover from edge to edge, going out of focus on its way down until it is a glow of
// its own colours that sinks into black. Landscape: the phone on its side, the cover dissolving sideways into its colour, and the
// song standing in it; after a few seconds the small things leave, and a touch brings them back.
import UIKit

final class Alone: UIView, UIGestureRecognizerDelegate {
    enum Mode { case focus, stand }
    let mode: Mode
    unowned let root: Root
    let stage = UIView()                  // turned on its side for landscape
    private let whole = UIView(), words = UIView(), small = Clear()
    private let name = Glide(), who = Word(.artist.with(Ink.soft)), foot = Word(.caps)
    private let play: PlayPause, time: Timeline, heart = Heart()
    private let glow: Melting, box = UIImageView()
    private var loop: Toggle!, down_: MarkTap!
    private var track: Track?
    private var slip: CGFloat = 0, down: CGFloat = 0, minute = 0, turned = false
    private var hour: Timer?, still: Timer?
    private lazy var swipe = Spring(0) { [weak self] v in self?.slip = v; self?.pose() }
    private lazy var pull = Spring(0) { [weak self] v in self?.down = v; self?.pose() }
    private var pan: UIPanGestureRecognizer!
    private var w: CGFloat { stage.bounds.width }
    private var h: CGFloat { stage.bounds.height }
    private let u: CGFloat, s: CGFloat     // landscape's own measure, and how large its letters are

    init(_ root: Root, _ mode: Mode) {
        self.root = root; self.mode = mode
        u = root.view.bounds.width / 412; s = clamp(u, 0.84, 1.5)
        glow = Melting(mode == .focus ? .focus : .side)
        if mode == .focus { time = Timeline(.time); play = PlayPause(76, inset: 38 - Glyph.mark / 2) }
        else {
            time = Timeline(.sans("Medium", 12.5 * s, 0, Ink.dim, even: true))
            play = PlayPause(84, inset: 42 - Glyph.mark / 2, scale: min(1.15 * s, 1.5))
            who.style = .sans("Medium", 17.5 * s, -0.015, Ink.soft); foot.style = .sans("SemiBold", 10.5, 0.14, UIColor(white: 1, alpha: 0.45), even: true)
        }
        super.init(frame: root.view.bounds)
        backgroundColor = .black
        addSubview(stage); stage.addSubview(whole)
        whole.layer.allowsGroupOpacity = false; words.layer.allowsGroupOpacity = false
        box.contentMode = .scaleAspectFill; box.clipsToBounds = true; box.layer.cornerRadius = 12; box.backgroundColor = Ink.tile
        for v in [glow, box, words] as [UIView] { whole.addSubview(v) }
        for v in [name, who, play, time] as [UIView] { words.addSubview(v) }
        if mode == .stand {
            loop = Toggle("Repeat") { [weak self] in Player.shared.cycleMode(); Tick.flip(Player.shared.mode != .off); self?.stay() }
            down_ = MarkTap(.down, "Close landscape") { [unowned root] in root.alone(nil) }
            for v in [down_, loop, foot, heart] as [UIView] { small.addSubview(v) }
            words.addSubview(small)
        }
        heart.go = { [weak self] in self?.love(false); self?.stay() }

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
        hour?.invalidate(); still?.invalidate()
        name.moves = false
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
        for v in [whole, glow, words, small] as [UIView] { v.frame = stage.bounds }
        glow.fit(stage.bounds.size)
        place(false)
        if let t = track { picture(t) }
        light(); stay()
    }
    @objc private func flipped() {
        let o = UIDevice.current.orientation
        guard o.isLandscape, (o == .landscapeRight) != turned else { return }
        turned.toggle()
        UIView.animate(withDuration: 0.4) { self.stage.transform = CGAffineTransform(rotationAngle: self.turned ? -.pi / 2 : .pi / 2) }
    }

    // ---------- places ----------

    private func place(_ turn: Bool) {
        guard w > 0, let t = track else { return }
        let saver = Settings.saver
        glow.isHidden = saver; box.isHidden = !saver
        time.dress(Ink.soft, UIColor(white: 1, alpha: 0.24))
        if mode == .focus {
            let left: CGFloat = 24, right = w - 24, times = h - 80, line = times - 28.4, artist = line - 50, title = artist - 30, room = right - left - 48
            let side = max(min(w - 48, h - 330), 96)
            box.frame = CGRect(x: px((w - side) / 2), y: px(max((h - 270 - side) / 2, 30)), width: px(side), height: px(side))
            name.put(t.name, left: left, base: title, room: room, scale: 1.1, turn: turn)
            who.spot(left - who.style.air(t.who).0, artist, room: room)
            play.center = CGPoint(x: right - Glyph.mark / 2, y: (title + artist) / 2 - 11)
            time.place(left, right, line: line, times: times)
            return
        }
        let high = reach(stage.bounds.size, .side), half = Glyph.mark / 2
        let left = px(high * 1.165), right = px(w - max(48 * u, 20)), title = 206 * u, artist = title + 23 * s, line = max(268 * u, artist + 34), times = line + 24 * s
        let row = min(max(346 * u, times + 44), h - 58), low = h - 26 * u, room = right - left - 46
        let side = px(h * 0.76)
        box.frame = CGRect(x: px((high * 1.08 - side) / 2), y: px((h - side) / 2), width: side, height: side)
        name.put(t.name, left: left, base: title, room: room, scale: s, turn: turn)
        who.spot(left - who.style.air(t.who).0, artist, room: room)
        play.center = CGPoint(x: right - half, y: (title + artist) / 2 - 12 * u)
        time.place(left, right, line: line, times: times)
        down_.center = CGPoint(x: left + half, y: 30 * u + 4)
        loop.at(left, baseline: row)
        heart.center = CGPoint(x: right - half, y: row - 5 * s)
        foot.spot((left + right) / 2, low, 0.5)
    }
    private func pose() {
        let d: [(CGFloat, CGFloat)] = [(0, 0), (1, 1), (2, 0), (1, -1), (0, -2), (-1, -1), (-2, 0), (-1, 1)], m = d[minute % 8]
        whole.alpha = clamp(1 - down / 320)
        whole.transform = CGAffineTransform(translationX: 0, y: down * 0.5)
        words.transform = CGAffineTransform(translationX: (mode == .focus ? slip : 0) + m.0, y: m.1)
        if mode == .stand {
            // pulled sideways it is that much larger, so no edge ever shows
            let more = 1 + 2 * abs(slip) / max(w, 1)
            glow.transform = CGAffineTransform(translationX: slip, y: 0).scaledBy(x: more, y: more)
            box.transform = CGAffineTransform(translationX: slip, y: 0)
        }
    }

    // ---------- the small things ----------

    /// There after a touch and while it is paused, gone a few seconds later. Someone who hears the screen could not find what is gone.
    private func stay() {
        guard mode == .stand else { return }
        still?.invalidate(); still = nil
        if small.alpha < 1 { UIView.animate(withDuration: 0.26, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) { self.small.alpha = 1 } }
        guard Player.shared.isPlaying, !UIAccessibility.isVoiceOverRunning else { return }
        still = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            UIView.animate(withDuration: 0.9, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseInOut]) { self?.small.alpha = 0 }
        }
    }
    /// iOS asks twice about every touch. The first answer counts: a touch that only brings the small things back must not press one of them.
    private var asked = (at: -1.0, p: CGPoint.zero)
    private weak var answer: UIView?
    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
        if let e = e, e.timestamp == asked.at, p == asked.p { return answer }
        let v = super.hitTest(p, with: e), to = v === words || v === whole || v === stage ? self : v
        if let e = e { asked = (e.timestamp, p); answer = to; if e.type == .touches { stay() } }
        return to
    }

    // ---------- the song ----------

    @objc private func changed() {
        let p = Player.shared
        guard let t = p.current else { root.alone(nil); return }
        // with the battery saver on, the screen may go off by itself here too: its light costs more than all the rest together
        UIApplication.shared.isIdleTimerDisabled = p.isPlaying && !Settings.saver
        play.set(p.isPlaying)
        loop?.set(p.mode == .one ? "Repeat one" : "Repeat", p.mode != .off)
        if track != t {
            let first = track == nil
            track = t
            first ? who.say(t.who) : who.turn(t.who)
            heart.set(Library.shared.isLoved(t), jump: false)
            place(!first)
            picture(t)
            if mode == .stand {
                foot.say("")
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    let q = Library.quality(t)
                    DispatchQueue.main.async { if let s = self, s.track == t { s.foot.turn(q); s.place(false) } }
                }
            }
        } else if mode == .stand { place(false) }
        light(); stay()
        tick()
    }
    private func picture(_ t: Track) {
        guard w > 0 else { return }
        guard Settings.saver else { glow.show(t); return }
        Art.big(t, px: box.bounds.width * UIScreen.main.scale) { [weak self] i, _ in if let s = self, s.track == t { s.box.image = i } }
    }

    /// Paused it is a little darker, and a long name rests.
    @objc func light() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.light() }; return }
        let playing = Player.shared.isPlaying, seen = root.only === self && UIApplication.shared.applicationState != .background
        glow.dim(!playing)
        name.open = seen; name.moves = playing
        root.beat()
    }
    func woke() { if let t = track { picture(t) }; light(); stay() }
    func shed() { glow.forget(); box.image = nil }
    @objc func tick() { time.tick() }
    var pace: TimeInterval { time.step }

    // ---------- fingers ----------

    @objc private func hearted() { if let t = track { heart.set(Library.shared.isLoved(t), jump: true) } }
    private func love(_ say: Bool) {
        guard let t = track else { return }
        let was = Library.shared.isLoved(t)
        Tick.love(!was)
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
    private var side = false, caught = false
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: stage), v = g.velocity(in: stage)
        switch g.state {
        case .began: (side ? swipe : pull).stop(); caught = false
        case .changed:
            side ? swipe.snap(t.x * 0.3) : pull.snap(max(0, t.y))
            if side, (abs(t.x) > 72) != caught { caught.toggle(); Tick.caught(caught) }
        default:
            if side {
                if g.state == .ended, abs(t.x) > 72 { Tick.skip(); t.x < 0 ? Player.shared.next() : Player.shared.previous() }
                swipe.go(0, 0.86, 320)
            } else if g.state == .ended, t.y > 80 || v.y > 900 { root.alone(nil) } else { pull.go(0, 0.85, 420) }
        }
    }
    @objc private func twice(_ g: UITapGestureRecognizer) {
        let p = g.location(in: stage), wide = mode == .stand ? reach(stage.bounds.size, .side) : w
        guard p.x < wide else { return }
        Tick.jump()
        Player.shared.seek(Player.shared.position + (p.x < wide / 2 ? -2 : 2))
    }
    @objc private func long(_ g: UILongPressGestureRecognizer) { if g.state == .began { love(true) } }
    override func accessibilityPerformEscape() -> Bool { root.alone(nil); return true }
}
