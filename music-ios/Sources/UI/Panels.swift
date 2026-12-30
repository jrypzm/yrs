// Pearl. The menu and the sheets: black, one hairline, words.
import UIKit

enum Panel { case menu, song(Track), info(Track), sort }

/// One line of a menu or a sheet.
final class Line: Tap {
    private let text: Word, value: Word?
    private let side: CGFloat
    init(_ t: String, _ s: Style = .setting, value v: String? = nil, _ vs: Style = .sans("Regular", 15, -0.012, Ink.mute), high: CGFloat = 54, side: CGFloat = 24, _ go: @escaping () -> Void) {
        text = Word(s, t); value = v.map { Word(vs, $0) }; self.side = side
        super.init(go)
        bounds.size.height = high
        addSubview(text); if let v = value { addSubview(v) }
        accessibilityLabel = t; accessibilityValue = v
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        let m = bounds.height / 2, v = value?.size() ?? .zero, s = text.size(bounds.width - side * 2 - v.width - 12)
        text.frame = CGRect(x: side, y: px(m - s.height / 2), width: s.width, height: s.height)
        value?.frame = CGRect(x: px(bounds.width - side - v.width), y: px(m - v.height / 2), width: v.width, height: v.height)
    }
}

final class Panels: UIView, UIGestureRecognizerDelegate {
    unowned let root: Root
    private let dim = UIView()
    private var box: UIView?, menu = false
    private var pull: Spring!
    private(set) var up = false

    init(_ root: Root) {
        self.root = root
        super.init(frame: root.view.bounds)
        isHidden = true
        dim.backgroundColor = .black; dim.alpha = 0
        addSubview(dim)
        dim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(away)))
        pull = Spring { [weak self] y in self?.box?.transform = CGAffineTransform(translationX: 0, y: y) }
        accessibilityViewIsModal = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); dim.frame = bounds }
    @objc private func away() { hide() }
    override func accessibilityPerformEscape() -> Bool { hide(); return true }

    func show(_ p: Panel) {
        let old = box
        if case .menu = p { menu = true } else { menu = false }
        let b = menu ? menuBox() : sheet(p)
        box = b
        addSubview(b)
        isHidden = false; up = true; root.beat()
        UIView.animate(withDuration: 0.18) { self.dim.alpha = self.menu ? 0.5 : 0.66 }
        if let o = old { UIView.animate(withDuration: 0.12, animations: { o.alpha = 0 }) { _ in o.removeFromSuperview() } }
        if menu {
            b.alpha = 0; b.transform = CGAffineTransform(scaleX: 0.88, y: 0.88)
            UIView.animate(withDuration: 0.12) { b.alpha = 1 }
            UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0, options: .allowUserInteraction) { b.transform = .identity }
        } else {
            pull.snap(b.bounds.height)
            pull.go(0, 0.88, 420)
        }
        UIAccessibility.post(notification: .screenChanged, argument: b)
    }

    func hide(then: (() -> Void)? = nil) {
        guard let b = box else { then?(); return }
        box = nil; up = false
        pull.stop()
        UIView.animate(withDuration: menu ? 0.14 : 0.22, delay: 0, options: .curveEaseIn, animations: {
            self.dim.alpha = 0
            if self.menu { b.alpha = 0; b.transform = CGAffineTransform(scaleX: 0.94, y: 0.94) } else { b.transform = CGAffineTransform(translationX: 0, y: b.bounds.height) }
        }) { _ in b.removeFromSuperview(); if self.box == nil { self.isHidden = true } }
        root.beat()
        then?()
    }

    // ---------- the three dots ----------

    private func menuBox() -> UIView {
        let v = UIView()
        v.backgroundColor = .black
        v.layer.cornerRadius = 16; v.layer.borderWidth = 1; v.layer.borderColor = Ink.edge.cgColor
        let s = Style.sans("Regular", 16, -0.012)
        func row(_ t: String, _ value: String? = nil, _ go: @escaping () -> Void) -> Line { Line(t, s, value: value, .sub, high: 48, side: 18, go) }
        let rows = [
            row("Loved") { [unowned self] in self.hide { self.root.go(LovedPage(self.root)) } },
            row("Sort by", Settings.sort.name) { [unowned self] in self.show(.sort) },
            row("Focus mode") { [unowned self] in self.alone(.focus) },
            row("Landscape mode") { [unowned self] in self.alone(.stand) },
            row("Battery saver", Settings.saver ? "On" : "Off") { [unowned self] in self.spare() },
            row("Settings") { [unowned self] in self.hide { self.root.go(SettingsPage(self.root)) } },
        ]
        for (i, r) in rows.enumerated() { r.frame = CGRect(x: 0, y: 6 + CGFloat(i) * 48, width: 236, height: 48); v.addSubview(r) }
        let h = 12 + CGFloat(rows.count) * 48
        v.layer.anchorPoint = CGPoint(x: 0.92, y: 0)
        v.bounds = CGRect(x: 0, y: 0, width: 236, height: h)
        v.center = CGPoint(x: bounds.width - 16 - 236 * 0.08, y: root.topInset + 56)
        return v
    }
    private func spare() {
        hide()
        Settings.saver.toggle(); Tick.flip(Settings.saver)
        root.say(Settings.saver ? "Battery saver on" : "Battery saver off")
    }
    private func alone(_ m: Alone.Mode) {
        hide()
        if Player.shared.current == nil { root.say("Play a song first") } else { root.alone(m); root.say("Swipe down to leave") }
    }

    // ---------- the sheet ----------

    private func sheet(_ p: Panel) -> UIView {
        let w = bounds.width, v = UIView(), inside = UIScrollView()
        var y: CGFloat = 22
        func put(_ x: UIView, _ h: CGFloat) { x.frame = CGRect(x: 0, y: y, width: w, height: h); inside.addSubview(x); y += h }
        func line(_ t: String, _ s: Style = .setting, value: String? = nil, _ vs: Style = .sans("Regular", 15, -0.012, Ink.mute), _ go: @escaping () -> Void) { put(Line(t, s, value: value, vs, go), 54) }
        func fact(_ n: String, _ t: String) {
            let a = Word(.sans("Regular", 15, -0.012, Ink.mute, line: 21), n), b = Word(.sans("Regular", 15, -0.012, .white, line: 21), t, lines: 0)
            let s = b.size(w - 48 - 116)
            a.spot(24, y + 6.5 + 21 + b.style.font.descender)
            b.frame = CGRect(x: 24 + 116, y: y + 6.5, width: s.width, height: s.height)
            a.accessibilityLabel = "\(n): \(t)"; b.isAccessibilityElement = false
            inside.addSubview(a); inside.addSubview(b)
            y += s.height + 13
        }
        let lib = Library.shared
        switch p {
        case .menu: break
        case .song(let t):
            let c = SongCell(style: .default, reuseIdentifier: nil)
            c.isUserInteractionEnabled = false
            c.backgroundColor = .clear; c.contentView.backgroundColor = .clear        // the sheet's hairline runs behind it
            c.show(t); y -= 7; put(c, 72); y += 3
            line("Play next") { [unowned self] in self.hide(); Player.shared.pick(t, next: true); self.root.say("Plays next") }
            line("Add to Up next") { [unowned self] in self.hide(); Player.shared.pick(t); self.root.say("Added to Up next") }
            line(lib.isLoved(t) ? "Remove from Loved" : "Love") { [unowned self] in self.hide(); lib.toggleLoved(t) }
            line("Song details") { [unowned self] in self.show(.info(t)) }
        case .info(let t):
            let art = UIImageView(frame: CGRect(x: 24, y: y + 4, width: 72, height: 72))
            Art.thumb(t, 72, 9) { [weak art] in art?.image = $0 }
            // here nothing is cut off: the name takes as many lines as it needs
            let n = Word(.display(21, -0.028, 26), t.name, lines: 0), a = Word(.sub, t.who)
            let room = w - 48 - 88, s = n.size(room), b = a.size(room)
            n.frame = CGRect(x: 112, y: y + 4, width: s.width, height: s.height)
            a.frame = CGRect(x: 112, y: n.frame.maxY + 4, width: b.width, height: b.height)
            for v in [art, n, a] as [UIView] { inside.addSubview(v) }
            y += max(76, 4 + s.height + 4 + b.height) + 18
            fact("File", t.file)
            fact("Location", Places.words(t.folder))
            fact("Quality", Library.quality(t).replacingOccurrences(of: " BIT", with: "\u{A0}bit").replacingOccurrences(of: " KHZ", with: "\u{A0}kHz").replacingOccurrences(of: " KBPS", with: "\u{A0}kbps"))
            fact("Length", Names.clock(t.secs))
            y += 10
            // only from the player's own three dots, not from a song in a list
            if root.deck.isOpen, !root.deck.layered {
                line("Focus mode") { [unowned self] in self.alone(.focus) }
                line("Landscape mode") { [unowned self] in self.alone(.stand) }
                line("Battery saver", value: Settings.saver ? "On" : "Off", .sans("Regular", 15, -0.012, Settings.saver ? Ink.accent : Ink.mute)) { [unowned self] in self.spare() }
            }
        case .sort:
            let h = Word(.caps, "SORT SONGS BY"), s = h.size()
            h.frame = CGRect(x: 24, y: y + 4, width: s.width, height: s.height); inside.addSubview(h); y += s.height + 16
            for o in Sort.allCases {
                line(o.name, .setting.with(o == Settings.sort ? Ink.accent : .white)) { [unowned self] in if o != Settings.sort { Settings.sort = o; self.again(.sort) } }
            }
            let r = UIView(frame: CGRect(x: 24, y: y + 6, width: w - 48, height: 1)); r.backgroundColor = Ink.hair; inside.addSubview(r); y += 13
            line("Order", value: Settings.sort.words(up: Settings.up), .sans("Regular", 15, -0.012)) { [unowned self] in Settings.up.toggle(); self.again(.sort) }
        }
        let nav = root.view.safeAreaInsets.bottom, most = bounds.height - root.topInset - 24, h = min(y + 14 + nav, most)
        inside.frame = CGRect(x: 0, y: 0, width: w, height: h)
        inside.contentSize = CGSize(width: w, height: y + 14 + nav)
        inside.isScrollEnabled = inside.contentSize.height > h
        inside.contentInsetAdjustmentBehavior = .never
        inside.delaysContentTouches = false
        inside.showsVerticalScrollIndicator = false
        v.frame = CGRect(x: 0, y: bounds.height - h, width: w, height: h)
        // a little more black below, for when the spring lifts it past its place
        let shape = CAShapeLayer()
        shape.path = UIBezierPath(roundedRect: CGRect(x: 0.5, y: 0.5, width: w - 1, height: h + 80), byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 20, height: 20)).cgPath
        shape.fillColor = UIColor.black.cgColor; shape.strokeColor = Ink.edge.cgColor; shape.lineWidth = 1
        v.layer.addSublayer(shape)
        v.addSubview(inside)
        let g = UIPanGestureRecognizer(target: self, action: #selector(pulled(_:))); g.delegate = self
        v.addGestureRecognizer(g)
        return v
    }
    /// The same sheet with its new answer, without coming up again.
    private func again(_ p: Panel) {
        guard let old = box else { return }
        let b = sheet(p)
        box = b; addSubview(b); old.removeFromSuperview()
    }
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let p = g as? UIPanGestureRecognizer else { return true }
        let v = p.velocity(in: self), s = p.view?.subviews.first as? UIScrollView
        return v.y > abs(v.x) && (s?.contentOffset.y ?? 0) <= 0
    }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer }
    @objc private func pulled(_ g: UIPanGestureRecognizer) {
        let y = max(0, g.translation(in: self).y)
        switch g.state {
        case .began: pull.stop()
        case .changed: pull.snap(y)
        default: if g.state == .ended, y > 110 || g.velocity(in: self).y > 900 { hide() } else { pull.go(0, 0.8, 500) }
        }
    }
}

/// A short line that rises above the strip and leaves on its own.
final class Toast: UIView {
    private let word = Word(.sub.with(.white))
    private var count = 0
    init() {
        super.init(frame: .zero)
        backgroundColor = Ink.toast
        layer.cornerRadius = 12; layer.borderWidth = 1; layer.borderColor = Ink.edge.cgColor
        addSubview(word)
        alpha = 0; isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }
    func say(_ t: String, in v: UIView, bottom: CGFloat) {
        count += 1
        let mine = count, s = word.size
        word.say(t)
        let z = s(v.bounds.width - 80)
        v.addSubview(self)
        transform = .identity
        frame = CGRect(x: px((v.bounds.width - z.width - 32) / 2), y: px(v.bounds.height - bottom - 14 - z.height - 22), width: z.width + 32, height: z.height + 22)
        word.frame = CGRect(x: 16, y: 11, width: z.width, height: z.height)
        if alpha == 0 { transform = CGAffineTransform(translationX: 0, y: bounds.height / 2) }
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: .beginFromCurrentState) { self.alpha = 1; self.transform = .identity }
        UIAccessibility.post(notification: .announcement, argument: t)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let s = self, s.count == mine else { return }
            UIView.animate(withDuration: 0.22, animations: { s.alpha = 0 }) { _ in if s.count == mine { s.removeFromSuperview() } }
        }
    }
}
