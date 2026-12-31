// Pearl. The playing strip and the player are one surface. Drag it, tap it, fling it: the cover
// travels from the strip up the screen and back, on a spring. Open, it fills the top and melts into its own colour; with the
// battery saver it stands in a box on black.
import UIKit

/// Every place on the open player. In the box the gaps between the five blocks are always equal; melted, all hangs from the lower edge.
struct Spots {
    let cover, coverX, coverY, left, right, mark, title, artist, line, times, words, row, foot: CGFloat
    let melts: Bool
    init(_ w: CGFloat, _ h: CGFloat, top: CGFloat, nav: CGFloat, boxed: Bool) {
        let area = h - top - nav, titles: CGFloat = 46.7, clock: CGFloat = 29.3, rowH: CGFloat = 16.3, foot: CGFloat = 7.7, head: CGFloat = 34, end: CGFloat = 19.9
        melts = !boxed && h >= w * 1.5
        if melts {
            // a taller screen gives each step a little more
            let k = clamp((h - w) / 428, 0.72, 1.14), base = area - end, middle = base - 72 * k, times = middle - rowH / 2 - 60 * k, line = times - clock, artist = line - 40 * k
            cover = w; coverX = 0; coverY = 0; left = 24; right = w - 24
            mark = top + artist - titles / 2; title = top + artist - titles + 18.9; self.artist = top + artist; self.line = top + line; self.times = top + times
            words = top + middle + 4.9; row = top + middle; self.foot = top + base
            return
        }
        let rest = area - head - titles - clock - rowH - foot - end
        let c = max(min(w - 48, rest - 150), 120), gap = max(8, (rest - c) / 5)
        let from = head + 2 * gap + c, artist = from + titles, line = artist + gap + 1, times = line - 1 + clock, middle = times + gap + rowH / 2
        cover = px(c); coverX = px((w - c) / 2); coverY = px(top + head + gap); left = 24; right = w - 24
        mark = top + from + titles / 2; title = top + from + 18.9; self.artist = top + artist; self.line = top + line; self.times = top + times
        words = top + middle + 4.9; row = top + middle; self.foot = top + area - end
    }
}

/// A word that is on or off.
final class Toggle: Tap {
    private let word = Word(.act.with(Ink.mute))
    private var on: Bool?
    init(_ t: String, _ go: @escaping () -> Void) {
        super.init(go)
        addSubview(word)
        set(t, nil)
        NotificationCenter.default.addObserver(self, selector: #selector(tinted), name: Ink.accentChanged, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tinted() { if on == true { word.tint(Ink.accent, over: 0.7) } }
    func set(_ t: String, _ on: Bool?) {
        self.on = on
        word.say(t)
        word.tint(on == nil ? Ink.mute : on! ? Ink.accent : Ink.off, over: 0.18)
        accessibilityLabel = t; accessibilityValue = on.map { $0 ? "On" : "Off" }
        let s = word.size()
        word.frame = CGRect(x: 0, y: 15, width: s.width, height: s.height)
        bounds.size = CGSize(width: s.width, height: s.height + 30)
    }
    func at(_ x: CGFloat, baseline: CGFloat) {
        let up = 15 + (word.bounds.height - word.style.font.lineHeight) / 2 + word.style.font.ascender
        frame.origin = CGPoint(x: px(x - word.style.air(word.said).0), y: px(baseline - up))
    }
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { bounds.insetBy(dx: -12, dy: 0).contains(p) }
}

final class Deck: UIView, UIGestureRecognizerDelegate {
    unowned let root: Root
    private let veil = UIView(), sheet = UIView(), strip = UIView(), open = UIView(), crown = Clear()
    private let rail = CALayer(), run = CALayer()
    // the strip
    private let sName = Word(.sans("Medium", 15, -0.013)), sWho = Word(.sub13), sWords = UIView()
    private let sPlay = PlayPause(72, inset: 24, scale: 0.75)
    private let sTap: Tap
    // the player
    private let bar = Bar()
    private let name = Glide(), who = Word(.artist), foot = Word(.caps)
    private let play = PlayPause(76, inset: 38 - Glyph.mark / 2)
    let time = Timeline()
    private var nextWord: Toggle!, loopWord: Toggle!
    private let heart = Heart()
    // the cover
    private let cover = UIImageView(), hint = UIView(), hintWord = Word(.big), dusk = CAGradientLayer()
    private var spots = Spots(375, 667, top: 20, nav: 0, boxed: false)
    // what the cover becomes, and the place on it that can be touched like the cover it was
    private let glow = Melting(.player), pic = UIView(), halo = CAGradientLayer()

    private(set) var track: Track?
    private var f: CGFloat = 0, sink: CGFloat = 1, slip: CGFloat = 0
    private lazy var expand = Spring(0) { [weak self] v in self?.f = v; self?.pose() }
    private lazy var shown = Spring(0) { [weak self] v in self?.sink = 1 - v; self?.pose() }
    private lazy var swipe = Spring(0) { [weak self] v in self?.slip = v; self?.pose() }
    private var queuePage: QueuePage?, addPage: AddPage?
    private var single: UITapGestureRecognizer!, double: UITapGestureRecognizer!, twice: UITapGestureRecognizer!, pan: UIPanGestureRecognizer!

    var isOpen: Bool { expand.target > 0 }
    var layered: Bool { queuePage != nil }
    private var nav: CGFloat { root.view.safeAreaInsets.bottom }
    var stripRoom: CGFloat { (Player.shared.current == nil ? 8 : 72) + nav }

    init(_ root: Root) {
        self.root = root
        var tapStrip: () -> Void = {}
        sTap = Tap { tapStrip() }
        super.init(frame: root.view.bounds)
        tapStrip = { [weak self] in self?.go(1) }
        veil.backgroundColor = .black; veil.alpha = 0; veil.isUserInteractionEnabled = false
        sheet.backgroundColor = .black; sheet.clipsToBounds = true
        rail.backgroundColor = Ink.rail.cgColor; run.backgroundColor = Ink.accent.cgColor
        for l in [rail, run] { l.actions = ["bounds": NSNull(), "position": NSNull(), "opacity": NSNull()] }
        for v in [open, strip] { v.layer.allowsGroupOpacity = false }

        sWords.isUserInteractionEnabled = false
        sWords.addSubview(sName); sWords.addSubview(sWho)
        strip.addSubview(sTap); sTap.addSubview(sWords); strip.addSubview(sPlay)
        glow.layer.anchorPoint = CGPoint(x: 0.5, y: 0); glow.isHidden = true
        glow.came = { [weak self] in self?.pose() }
        sheet.addSubview(glow)
        sheet.layer.addSublayer(rail); sheet.layer.addSublayer(run)

        bar.backgroundColor = .clear
        bar.start = MarkTap(.down, "Close player") { [weak self] in self?.go(0) }
        bar.ends = [MarkTap(.more, "Song details") { [weak self] in if let t = self?.track { root.panels.show(.info(t)) } }]
        nextWord = Toggle("Up next") { [weak self] in self?.openQueue() }
        loopWord = Toggle("Repeat") { Player.shared.cycleMode(); Tick.flip(Player.shared.mode != .off) }
        heart.go = { [weak self] in if let t = self?.track { Tick.love(!Library.shared.isLoved(t)); Library.shared.toggleLoved(t) } }
        open.addSubview(pic)
        for v in [name, who, play, time, nextWord, loopWord, heart, foot] as [UIView] { open.addSubview(v) }
        crown.addSubview(bar)          // over the cover, which fills the top: these two can always be seen and pressed
        open.isHidden = true; crown.isHidden = true
        sheet.addSubview(open); sheet.addSubview(strip)

        cover.backgroundColor = Ink.tile; cover.clipsToBounds = true; cover.isUserInteractionEnabled = true
        cover.contentMode = .scaleAspectFill
        cover.layer.cornerCurve = .circular
        cover.isAccessibilityElement = false
        dusk.startPoint = CGPoint(x: 0, y: 0.5); dusk.endPoint = CGPoint(x: 1, y: 0.5)
        halo.type = .radial; halo.startPoint = CGPoint(x: 0.5, y: 0.5); halo.endPoint = CGPoint(x: 1, y: 1)
        halo.colors = [UIColor(white: 0, alpha: 0.5).cgColor, UIColor(white: 0, alpha: 0.22).cgColor, UIColor(white: 0, alpha: 0).cgColor]; halo.locations = [0, 0.5, 1]
        hint.layer.addSublayer(dusk); hint.layer.addSublayer(halo); hint.addSubview(hintWord); hint.alpha = 0; hint.isUserInteractionEnabled = false
        cover.addSubview(hint)
        for v in [veil, sheet, cover, crown] as [UIView] { addSubview(v) }

        pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:))); pan.delegate = self; addGestureRecognizer(pan)
        single = UITapGestureRecognizer(target: self, action: #selector(tapped)); cover.addGestureRecognizer(single)
        double = UITapGestureRecognizer(target: self, action: #selector(doubled(_:))); double.numberOfTapsRequired = 2; double.isEnabled = false; cover.addGestureRecognizer(double)
        twice = UITapGestureRecognizer(target: self, action: #selector(doubled(_:))); twice.numberOfTapsRequired = 2; pic.addGestureRecognizer(twice)
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(spared), name: Settings.saverChanged, object: nil)
        n.addObserver(self, selector: #selector(changed), name: Player.changed, object: nil)
        n.addObserver(self, selector: #selector(moved), name: Player.moved, object: nil)
        n.addObserver(self, selector: #selector(hearted), name: Library.lovedChanged, object: nil)
        n.addObserver(self, selector: #selector(tinted), name: Ink.accentChanged, object: nil)
        n.addObserver(self, selector: #selector(renamed), name: Library.changed, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    // ---------- places ----------

    private var ready = CGRect.zero
    override func layoutSubviews() {
        super.layoutSubviews()
        let top = root.topInset
        if ready == bounds, spots.coverY == Spots(bounds.width, bounds.height, top: top, nav: nav, boxed: Settings.saver).coverY { return }
        ready = bounds
        let w = bounds.width, h = bounds.height
        spots = Spots(w, h, top: top, nav: nav, boxed: Settings.saver)
        veil.frame = bounds
        open.bounds = bounds; crown.bounds = bounds
        bar.frame = CGRect(x: 0, y: 0, width: w, height: top + Bar.high)
        strip.frame = CGRect(x: 0, y: 0, width: w, height: 72)
        sTap.frame = CGRect(x: 0, y: 0, width: w - 72, height: 72)
        sPlay.frame.origin = CGPoint(x: w - 72, y: 0)
        sWords.frame = CGRect(x: 90, y: 0, width: w - 90 - 72, height: 72)
        sName.frame = CGRect(x: 0, y: 16, width: sWords.bounds.width, height: 19); sWho.frame = CGRect(x: 0, y: 38, width: sWords.bounds.width, height: 17)
        rail.frame = CGRect(x: 0, y: 0, width: w, height: 1)
        glow.bounds = bounds; glow.fit(bounds.size)
        pic.frame = CGRect(x: 0, y: 0, width: w, height: max(spots.title - 34, 0)); pic.isHidden = !spots.melts
        let soft = spots.melts
        who.tint(soft ? Ink.soft : Ink.mute); time.dress(soft ? Ink.soft : Ink.dim, soft ? UIColor(white: 1, alpha: 0.24) : Ink.faint)
        bar.title.isHidden = soft
        (soft ? pic : cover).addSubview(hint)
        time.place(spots.left, spots.right, line: spots.line, times: spots.times)
        play.center = CGPoint(x: spots.right - Glyph.mark / 2, y: spots.mark)
        heart.center = CGPoint(x: spots.right - Glyph.mark / 2, y: spots.row)
        hint.frame = CGRect(x: 0, y: 0, width: spots.cover / 2, height: soft ? pic.bounds.height : spots.cover)
        dusk.frame = hint.bounds; halo.frame = hint.bounds; dusk.isHidden = soft; halo.isHidden = !soft
        if let t = track { name.put(t.name, left: spots.left, base: spots.title, room: spots.right - spots.left - 48); load(t, fade: false) }
        settleWords()
        for p in [queuePage, addPage] as [UIView?] { p?.frame = bounds }
        pose()
    }
    private func settleWords() {
        let room = spots.right - spots.left - 48
        who.spot(spots.left - who.style.air(who.said).0, spots.artist, room: room)
        foot.spot(bounds.width / 2, spots.foot, 0.5)
        nextWord.at(spots.left, baseline: spots.words)
        loopWord.at(nextWord.frame.maxX + 30.5, baseline: spots.words)
    }

    /// Everything that depends on how far the player is open.
    private func pose() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let h = bounds.height, stripH = 72 + nav, stripTop = h - stripH, sunk = sink * stripH
        let y = max(0, mix(stripTop, 0, f) + sunk)
        sheet.frame = CGRect(x: 0, y: y, width: bounds.width, height: h - y)
        veil.alpha = 0.55 * f
        root.stepBack(f)
        let a = clamp(1 - f * 4)
        rail.opacity = Float(a); run.opacity = Float(a)
        strip.alpha = clamp(1 - f * 3.5); strip.isHidden = f > 0.3
        if open.isHidden != (f == 0) { open.isHidden = f == 0; crown.isHidden = f == 0; if f > 0 { time.tick() } }
        if f > 0 {
            open.alpha = clamp((f - 0.42) / 0.58)
            open.center = CGPoint(x: bounds.width / 2, y: h / 2 + (1 - f) * 90 - y)
            crown.alpha = clamp((f - 0.8) / 0.2); crown.center = CGPoint(x: open.center.x, y: open.center.y + y)
        }
        let s = mix(50, spots.cover, f)
        cover.bounds = CGRect(x: 0, y: 0, width: s, height: s)
        cover.center = CGPoint(x: mix(24, spots.coverX, f) + s / 2 + (f > 0.5 ? slip * 1.4 : 0), y: mix(stripTop + 11, spots.coverY, f) + sunk + s / 2)
        cover.isHidden = sink == 1
        if spots.melts {
            let w = bounds.width, k = s / max(w, 1), pull = slip * 0.55 * f, more = 1 + 2 * abs(pull) / max(w, 1)
            glow.isHidden = f == 0
            if f > 0 {
                // pulled sideways it gives way a little, and is that much larger, so no edge ever shows
                glow.transform = CGAffineTransform(scaleX: k * more, y: k * more)
                glow.center = CGPoint(x: mix(24, 0, f) + s / 2 + pull, y: mix(stripTop + 11, 0, f) + sunk - y)
                glow.alpha = clamp((f - 0.12) / 0.5)
                glow.soften(clamp((1 - f) * 0.9, 0, 0.34))
            }
            // the cover itself goes when its light is there
            cover.alpha = glow.ready ? 1 - clamp((f - 0.62) / 0.38) : 1
            cover.center.x -= f > 0.5 ? slip * 1.4 : 0
            cover.layer.cornerRadius = 7 * (1 - f)
        } else {
            glow.isHidden = true; cover.alpha = 1
            cover.layer.cornerRadius = mix(7, 12, f)
        }
        sWords.transform = CGAffineTransform(translationX: slip, y: 0)
        CATransaction.commit()
        let big = f > 0.5
        if single.isEnabled == big { single.isEnabled = !big; double.isEnabled = big }
        if f == 0 || f == 1 { light(); root.beat() }
    }

    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
        let v = super.hitTest(p, with: e)
        if v === self || v === veil { return f == 0 ? nil : self }
        return v
    }

    func go(_ to: CGFloat, _ v: CGFloat? = nil) {
        if to == 0 { shut() } else if !isOpen { Tick.open(); prepare() }
        expand.go(to, 0.86, 300, velocity: v)
        root.setNeedsStatusBarAppearanceUpdate()
    }
    func snap(_ to: CGFloat) { if to == 0 { shut() }; expand.snap(to) }

    // ---------- fingers ----------

    private var axis = 0, caught = false            // 1 up and down, 2 sideways
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard g === pan else { return true }
        if layered || track == nil { return false }
        let v = pan.velocity(in: self), p = pan.location(in: self)
        if abs(v.x) > abs(v.y) {
            if f == 1, time.frame.insetBy(dx: -12, dy: 0).contains(convert(p, to: open)) { return false }
            guard f == 0 || (spots.melts ? p.y < spots.title - 34 : cover.frame.contains(p)) else { return false }
            axis = 2
        } else {
            if f == 0, v.y > 0 { return false }
            axis = 1
        }
        return true
    }
    private var start: CGFloat = 0
    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self), v = g.velocity(in: self), range = max(1, bounds.height - 72 - nav - root.topInset)
        if axis == 1 {
            switch g.state {
            case .began: expand.stop(); start = f; prepare()
            case .changed: expand.snap(clamp(start - t.y / range))
            default: go(v.y < -650 ? 1 : v.y > 650 ? 0 : f > 0.5 ? 1 : 0, -v.y / range)
            }
        } else {
            switch g.state {
            case .began: swipe.stop(); caught = false
            case .changed:
                swipe.snap(t.x * 0.45)
                if (abs(t.x) > 72) != caught { caught.toggle(); Tick.caught(caught) }
            case .ended where abs(t.x) > 72:
                Tick.skip()
                t.x < 0 ? Player.shared.next() : Player.shared.previous()
                swipe.snap(-clamp(slip, -60, 60) * 0.6)
                swipe.go(0, 0.75, 420)
            default: swipe.go(0, 0.75, 420)
            }
        }
    }
    @objc private func tapped() { if f < 0.5 { go(1) } }
    @objc private func doubled(_ g: UITapGestureRecognizer) { if let v = g.view { jump(g.location(in: v).x < v.bounds.width / 2 ? -1 : 1) } }
    private func jump(_ way: Double) {
        Tick.jump()
        Player.shared.seek(Player.shared.position + way * 2)
        // which way it went, for a moment, on the side that was tapped
        hintWord.say(way < 0 ? "−2 s" : "+2 s")
        let s = hintWord.size()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        hint.frame.origin.x = way < 0 ? 0 : spots.cover / 2
        let dark = UIColor(white: 0, alpha: 0.6).cgColor, clear = UIColor(white: 0, alpha: 0).cgColor
        dusk.colors = way < 0 ? [dark, clear] : [clear, dark]
        hintWord.frame = CGRect(x: (hint.bounds.width - s.width) / 2, y: (hint.bounds.height - s.height) / 2, width: s.width, height: s.height)
        CATransaction.commit()
        hint.layer.removeAllAnimations(); hint.alpha = 1
        UIView.animate(withDuration: 0.42, delay: 0.26, options: .allowUserInteraction) { self.hint.alpha = 0 }
    }
    override func accessibilityPerformEscape() -> Bool { if layered { back(); return true }; if isOpen { go(0); return true }; return false }

    // ---------- what is playing ----------

    @objc func changed() {
        let p = Player.shared
        defer { root.beat() }
        guard let t = p.current else {
            // when the queue is empty, the next song starts from the strip again
            if track != nil { snap(0); shown.go(0, 0.9, 320); track = nil }
            return
        }
        sPlay.set(p.isPlaying); play.set(p.isPlaying)
        loopWord.set(p.mode == .one ? "Repeat one" : "Repeat", p.mode != .off)
        if track !== t {
            let fresh = track == nil, other = track != t
            track = t
            words(t, fade: !fresh && other)
            if other { load(t, fade: !fresh); heart.set(Library.shared.isLoved(t), jump: false) }
            if shown.target != 1 { fresh && window == nil ? shown.snap(1) : shown.go(1, 0.9, 320) }
        }
        settleWords()
        light()
        tick()
    }
    @objc private func renamed() { if let t = track { words(t, fade: false); settleWords() } }
    private func words(_ t: Track, fade: Bool) {
        let say: (Word, String) -> Void = { fade ? $0.turn($1) : $0.say($1) }
        say(sName, t.name); say(sWho, t.who); say(who, t.who)
        name.put(t.name, left: spots.left, base: spots.title, room: spots.right - spots.left - 48, turn: fade)
        bar.title.say(t.album.uppercased()); bar.setNeedsLayout()
        sTap.accessibilityLabel = "Now playing, \(t.name). Open player"
        foot.say("")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let q = Library.quality(t)
            DispatchQueue.main.async { if self?.track == t { self?.foot.turn(q); self?.settleWords() } }
        }
        settleWords()
    }
    /// The saver was turned on or off: another player, at once.
    @objc private func spared() {
        if Settings.saver { glow.forget(); Melted.forget() }
        ready = .zero; setNeedsLayout(); layoutIfNeeded()
        light(); root.beat()
    }
    /// The melting picture is made a moment after a song begins, so that it is there when the player opens; if not, when a finger asks for it.
    private func prepare() { if spots.melts, let t = track { glow.show(t) } }
    /// What follows from being seen, and from the music playing.
    @objc func light() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.light() }; return }
        let seen = f == 1 && !layered && root.only == nil && UIApplication.shared.applicationState != .background, playing = Player.shared.isPlaying
        if f > 0 { prepare() }
        glow.dim(!playing)
        name.open = f == 1 && root.only == nil; name.moves = seen && playing
        root.beat()
    }
    /// Nobody will look for a while: the large pictures go. They are there again before the lily has left.
    func shed() { glow.forget(); cover.image = nil }
    /// The app is back on the screen.
    func woke() { if let t = track { if cover.image == nil { load(t, fade: false) }; if isOpen { prepare() } else { ahead(t) } }; light() }
    private func ahead(_ t: Track) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in if let s = self, s.track == t, UIApplication.shared.applicationState == .active { s.prepare() } }
    }

    private func load(_ t: Track, fade: Bool) {
        ahead(t)
        if !fade { cover.image = Art.ready(t) }
        Art.big(t, px: spots.cover * 2) { [weak self] i, _ in
            guard let s = self, s.track == t else { return }
            if fade { let c = CATransition(); c.type = .fade; c.duration = 0.28; s.cover.layer.add(c, forKey: "turn") }
            s.cover.image = i
        }
    }
    @objc private func hearted() { if let t = track { heart.set(Library.shared.isLoved(t), jump: true) } }
    @objc private func moved() { tick() }
    @objc private func tinted() { CATransaction.begin(); CATransaction.setAnimationDuration(0.7); run.backgroundColor = Ink.accent.cgColor; CATransaction.commit() }

    /// Draws only what can be seen: the line on the strip, or the one in the player.
    func tick() {
        if f < 0.3 {
            let p = Player.shared
            run.frame = CGRect(x: 0, y: 0, width: bounds.width * clamp(CGFloat(p.position / max(p.duration, 0.1))), height: 1)
        }
        if f > 0, !layered { time.tick() }
    }
    /// How long the next step can wait; nil when nothing here moves.
    var pace: TimeInterval? { layered || track == nil ? nil : f > 0 ? time.step : Settings.saver ? 1 : Timeline.step(bounds.width, 2) }

    // ---------- up next, over the player ----------

    private func rise(_ v: UIView) {
        v.frame = bounds; addSubview(v)
        v.alpha = 0; v.transform = CGAffineTransform(translationX: 0, y: bounds.height / 10)
        UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: .allowUserInteraction) { v.alpha = 1; v.transform = .identity }
        root.beat()
    }
    private func leave(_ v: UIView) {
        v.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.18, delay: 0, options: .curveEaseIn, animations: { v.alpha = 0; v.transform = CGAffineTransform(translationX: 0, y: self.bounds.height / 12) }) { _ in v.removeFromSuperview() }
    }
    func openQueue() {
        if queuePage != nil { return }
        let q = QueuePage(root); queuePage = q
        rise(q)
        light()
    }
    func openAdd() {
        if addPage != nil { return }
        let a = AddPage(root); addPage = a
        a.close = { [weak self] in self?.back() }
        rise(a)
    }
    /// One layer down. False when there is none.
    @discardableResult func back() -> Bool {
        if let a = addPage { addPage = nil; a.endEditing(true); leave(a); return true }
        if let q = queuePage { queuePage = nil; leave(q); tick(); light(); return true }
        return false
    }
    private func shut() { while back() {} }
}

/// The song that plays and the ones picked to follow it. Repeat sends each finished song to the bottom, round and round.
final class QueuePage: Page {
    private var rows: [Track] = [], now: Track?
    private var loop: Toggle!, clear: Toggle!
    private let floor = UIView()
    private var carrier: Carrier!, mine = false
    private var controls: Bool { Player.shared.queue.loops || !rows.isEmpty }
    override var strip: CGFloat { (controls ? 58 : 16) + root.view.safeAreaInsets.bottom }

    init(_ root: Root) {
        super.init(root, Bar("Up next"))
        bar.start = MarkTap(.down, "Close up next") { [unowned root] in root.deck.back() }
        bar.ends = [WordTap("Add") { [unowned root] in root.deck.openAdd() }]
        loop = Toggle("Repeat") { Player.shared.loopUpNext(!Player.shared.queue.loops); Tick.flip(Player.shared.queue.loops) }
        clear = Toggle("Clear") { Player.shared.clearUpNext() }
        floor.backgroundColor = .black
        floor.addSubview(loop); floor.addSubview(clear)
        addSubview(floor)
        carrier = Carrier(table, section: 1, move: { [weak self] a, b in
            guard let s = self else { return }
            s.rows.insert(s.rows.remove(at: a), at: b)
            s.mine = true; Player.shared.movePick(a, b); s.mine = false
        }, drop: { [weak self] in self?.playing() })
        playing()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let nav = root.view.safeAreaInsets.bottom
        floor.frame = CGRect(x: 0, y: bounds.height - 58 - nav, width: bounds.width, height: 58 + nav)
        loop.frame.origin = CGPoint(x: 24, y: 0)
        clear.frame.origin = CGPoint(x: bounds.width - 24 - clear.bounds.width, y: 0)
    }
    @objc override func playing() {
        if mine || carrier?.busy == true { return }
        let p = Player.shared, q = p.queue, picks = q.picks
        let title = p.mode == .one ? "Repeating \(p.current?.name ?? "")" : "Up next"
        bar.title.say(title.uppercased()); bar.setNeedsLayout()
        loop.set("Repeat", q.loops)
        // one row less is a row that leaves; anything else is a new list
        if picks != rows || now != p.current {
            let gone = rows.enumerated().filter { !picks.contains($0.element) }
            if now == p.current, gone.count == 1, picks.count == rows.count - 1, rows.filter({ $0 != gone[0].element }) == picks {
                rows = picks
                table.deleteRows(at: [IndexPath(row: gone[0].offset, section: 1)], with: .fade)
            } else { rows = picks; now = p.current; table.reloadData() }
        }
        floor.isHidden = !controls
        quiet(rows.isEmpty ? Quiet("", q.loops ? "Only this song goes round." : "Pick the songs that play after this one.", [
            WordTap("Add songs", .act.with(Ink.accent), pad: UIEdgeInsets(top: 0, left: 0, bottom: 14, right: 0)) { [unowned root] in root.deck.openAdd() },
        ]) : nil, inset: 72 + 14)
        insets()
    }
    func numberOfSections(in t: UITableView) -> Int { 2 }
    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { s == 0 ? (now == nil ? 0 : 1) : rows.count }
    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        if i.section == 0 {
            let c = t.dequeueReusableCell(withIdentifier: "row", for: i) as! RowCell
            c.show(now!, playing: true, tail: .playing)
            return c
        }
        let c = t.dequeueReusableCell(withIdentifier: "move", for: i) as! MoveCell, s = rows[i.row]
        c.show(s); c.close.isHidden = true; c.isHidden = false; c.setNeedsLayout()
        c.remove = { Player.shared.unpick(s) }
        return c
    }
    override func tableView(_ t: UITableView, didSelectRowAt i: IndexPath) {
        t.deselectRow(at: i, animated: false)
        if i.section == 0 { root.deck.back() } else if rows.indices.contains(i.row) { Tick.start(); Player.shared.playPick(rows[i.row]) }
    }
    override func tableView(_ t: UITableView, prefetchRowsAt p: [IndexPath]) { for i in p where i.section == 1 && rows.indices.contains(i.row) { Art.thumb(rows[i.row]) { _ in } } }
}
