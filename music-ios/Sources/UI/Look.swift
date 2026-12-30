// Pearl. The look: black, white and one colour. Every number here is the Android app's.
import AudioToolbox
import UIKit

enum Ink {
    private static func c(_ v: UInt32) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
    static let mute = c(0x8E8E93), dim = c(0x636366), off = c(0x7C7C80), faint = c(0x48484A), rail = c(0x262628), hair = c(0x161618)
    static let tile = c(0x111113), edge = c(0x1F1F22), lift = c(0x0E0E10), letter = c(0x3A3A3C), toast = c(0x0B0B0C), peach = c(0xF2A27A)
    static let soft = UIColor(white: 1, alpha: 0.65)
    /// The one colour of the moment, borrowed from the cover.
    static var accent = peach
    static let accentChanged = Notification.Name("pearl.accent")
}

struct Style {
    var font: UIFont, kern: CGFloat = 0, color: UIColor = .white, line: CGFloat = 0
    static func f(_ name: String, _ size: CGFloat, even: Bool = false) -> UIFont {
        let f = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .medium)
        // figures that are all as wide as each other, so a running clock never trembles
        return even ? UIFont(descriptor: f.fontDescriptor.addingAttributes([.featureSettings: [[UIFontDescriptor.FeatureKey.featureIdentifier: kNumberSpacingType, UIFontDescriptor.FeatureKey.typeIdentifier: kMonospacedNumbersSelector]]]), size: size) : f
    }
    static func display(_ s: CGFloat, _ em: CGFloat, _ line: CGFloat = 0) -> Style { Style(font: f("InterDisplay-Bold", s), kern: em * s, line: line) }
    static func sans(_ w: String, _ s: CGFloat, _ em: CGFloat = 0, _ c: UIColor = .white, even: Bool = false, line: CGFloat = 0) -> Style { Style(font: f("Inter-" + w, s, even: even), kern: em * s, color: c, line: line) }
    func with(_ c: UIColor) -> Style { var s = self; s.color = c; return s }

    static let big = display(26, -0.028, 30)
    static let meta = sans("SemiBold", 11, 0.12, Ink.dim, even: true)
    static let caps = sans("SemiBold", 10.5, 0.14, Ink.dim, even: true)
    static let act = sans("SemiBold", 15, -0.01)
    static let title = sans("Medium", 16, -0.013)
    static let sub = sans("Regular", 14, 0, Ink.mute)
    static let sub13 = sans("Regular", 13, 0, Ink.mute)
    static let artist = sans("Medium", 17, -0.01, Ink.mute)
    static let time = sans("Medium", 12.5, 0, Ink.dim, even: true)
    static let rowTime = sans("Medium", 13, 0, Ink.dim, even: true)
    static let body = sans("Regular", 15, 0, Ink.mute, line: 22)
    static let setting = sans("Regular", 17, -0.012)
    static let small = sans("Regular", 13, 0, Ink.dim, line: 19)

    func attributes(lines: Int = 1, cut: NSLineBreakMode = .byTruncatingTail) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if kern != 0 { a[.kern] = kern }
        if lines != 1, line > 0 {
            let p = NSMutableParagraphStyle(); p.minimumLineHeight = line; p.maximumLineHeight = line; p.lineBreakMode = cut
            a[.paragraphStyle] = p
        }
        return a
    }

    /// Letters carry a little air on each side, so a big word looks further in than a small one hung from the
    /// same margin. This is that air: before the first letter, and after the last.
    func air(_ s: String) -> (CGFloat, CGFloat) {
        guard !s.isEmpty else { return (0, 0) }
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attributes()))
        let b = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds), w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
        return b.isNull || b.isInfinite || b.isEmpty ? (0, 0) : (b.minX, w - b.maxX)
    }
}

/// Plain text: words first, then how they look.
final class Word: UILabel {
    var style: Style { didSet { let t = said; said = "\u{0}"; say(t) } }
    private(set) var said = ""
    init(_ s: Style, _ text: String = "", lines: Int = 1) {
        style = s
        super.init(frame: .zero)
        numberOfLines = lines
        say(text)
    }
    required init?(coder: NSCoder) { fatalError() }
    func say(_ t: String) {
        if t == said { return }
        said = t
        attributedText = t.isEmpty ? nil : NSAttributedString(string: t, attributes: style.attributes(lines: numberOfLines))
    }
    func tint(_ c: UIColor, over secs: Double = 0) {
        if style.color == c { return }
        if secs > 0, window != nil { let f = CATransition(); f.duration = secs; f.type = .fade; layer.add(f, forKey: "tint") }
        style = style.with(c)
    }
    /// The words change, softly.
    func turn(_ t: String) {
        if t == said { return }
        if window != nil { let f = CATransition(); f.duration = 0.26; f.type = .fade; layer.add(f, forKey: "turn") }
        say(t)
    }
    func size(_ room: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        let s = sizeThatFits(CGSize(width: room, height: .greatestFiniteMagnitude))
        return CGSize(width: min(ceil(s.width), room), height: ceil(s.height))
    }
    /// Puts words by their (last) baseline: `anchor` 0 hangs them from the left at x, 1 from the right, 0.5 from the middle.
    func spot(_ x: CGFloat, _ baseline: CGFloat, _ anchor: CGFloat = 0, room: CGFloat = .greatestFiniteMagnitude) {
        let s = size(room), one = numberOfLines == 1 || style.line == 0
        let up = one ? (s.height - style.font.lineHeight) / 2 - style.font.descender : -style.font.descender
        frame = CGRect(x: px(x - s.width * anchor), y: px(baseline - s.height + up), width: s.width, height: s.height)
    }
}

/// The nearest place a screen dot really is.
func px(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
func clamp(_ v: CGFloat, _ a: CGFloat = 0, _ b: CGFloat = 1) -> CGFloat { min(max(v, a), b) }

/// What the hand is told, and only where something really happens. The iPhone 6s has the motor but not Apple's newer way to ask for
/// it, so there each of these is one or two of its own two knocks: a light one and a firm one.
enum Tick {
    private static let old: Bool = {
        var s = utsname(); uname(&s)
        let m = withUnsafeBytes(of: &s.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return m.hasPrefix("iPhone8,")
    }()
    private static let soft = UIImpactFeedbackGenerator(style: .soft), crisp = UIImpactFeedbackGenerator(style: .rigid), firm = UIImpactFeedbackGenerator(style: .medium)
    private static func light(_ much: CGFloat = 0.7) { if old { AudioServicesPlaySystemSound(1519) } else { crisp.impactOccurred(intensity: much) } }
    private static func hard(_ much: CGFloat = 1) { if old { AudioServicesPlaySystemSound(1520) } else { firm.impactOccurred(intensity: much) } }
    private static func round(_ much: CGFloat = 0.9) { if old { AudioServicesPlaySystemSound(1519) } else { soft.impactOccurred(intensity: much) } }
    private static func later(_ s: Double, _ go: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: go) }

    /// The big button goes down under the finger.
    static func play() { hard() }
    /// A song from a list begins.
    static func start() { light(0.9) }
    /// The player opens: something heavy slides into place.
    static func open() { round() }
    /// A heart beats twice. Taken back, it only lets go.
    static func love(_ on: Bool) { if on { light(0.8); later(0.13) { hard() } } else { round() } }
    static func jump() { light(0.9) }
    static func flip(_ on: Bool) { on ? hard(0.8) : light(0.6) }
    /// Dragged far enough to skip: let go now and it is the next song.
    static func caught(_ yes: Bool) { if yes { light(1) } else if !old { crisp.impactOccurred(intensity: 0.4) } }
    static func skip() { hard() }
    /// The timeline is taken hold of, and let go.
    static func grab() { round() }
    static func release() { light() }
    static func wall() { hard() }
    /// A song in the list moves one place; something was picked up; something is gone for good.
    static func tick() { light(0.6) }
    static func hold() { hard() }
    static func gone() { hard() }
}

/// Holds things, and is not there itself: a touch that meets none of them goes on to what lies below.
final class Clear: UIView {
    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? { let v = super.hitTest(p, with: e); return v === self ? nil : v }
}

/// The only touch feedback in the app: the thing you press softens and, for symbols, gives a little.
class Tap: UIControl {
    var go: () -> Void
    var shrink = false
    init(_ go: @escaping () -> Void = {}) {
        self.go = go
        super.init(frame: .zero)
        addTarget(self, action: #selector(fire), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func fire() { go() }
    override func accessibilityActivate() -> Bool { go(); return true }
    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            let down = isHighlighted
            UIView.animate(withDuration: down ? 0.07 : 0.28, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.alpha = down ? 0.58 : 1
                if self.shrink { self.transform = down ? CGAffineTransform(scaleX: 0.9, y: 0.9) : .identity }
            }
        }
    }
}

/// A word you can press, with room around it for a thumb.
final class WordTap: Tap {
    let word: Word
    private let pad: UIEdgeInsets
    init(_ text: String, _ s: Style = .act, pad: UIEdgeInsets = UIEdgeInsets(top: 15, left: 0, bottom: 15, right: 0), _ go: @escaping () -> Void = {}) {
        word = Word(s, text); self.pad = pad
        super.init(go)
        addSubview(word)
        accessibilityLabel = text
        fit()
    }
    required init?(coder: NSCoder) { fatalError() }
    func say(_ t: String) { word.say(t); accessibilityLabel = t; fit() }
    func fit() {
        let s = word.size()
        word.frame = CGRect(x: pad.left, y: pad.top, width: s.width, height: s.height)
        bounds.size = CGSize(width: s.width + pad.left + pad.right, height: s.height + pad.top + pad.bottom)
    }
    func at(x: CGFloat, middle: CGFloat, right: Bool = false) {
        center = CGPoint(x: right ? x - bounds.width / 2 : x + bounds.width / 2, y: middle)
        frame = CGRect(x: px(frame.minX), y: px(frame.minY), width: frame.width, height: frame.height)
    }
    // small words are still easy to hit
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { bounds.insetBy(dx: -10, dy: -2).contains(p) }
}

/// Every symbol: sharp corners, one line thickness, one width.
enum Glyph {
    static let mark: CGFloat = 17.167
    case more, down, back, heart, heartFull, grip, plus, check, close
    var size: CGSize {
        switch self {
        case .more: return CGSize(width: Glyph.mark, height: 3.434)
        case .down: return CGSize(width: Glyph.mark, height: 10.3)
        case .back: return CGSize(width: 10.3, height: Glyph.mark)
        case .heart, .heartFull: return CGSize(width: Glyph.mark, height: 16.3)
        case .grip: return CGSize(width: 12.6, height: 6)
        case .plus: return CGSize(width: 14, height: 14)
        case .check: return CGSize(width: 15, height: 11.4)
        case .close: return CGSize(width: 11, height: 11)
        }
    }
    private var thick: CGFloat { switch self { case .grip: return 1.4; case .plus, .check: return 1.8; case .close: return 1.6; default: return 2 } }
    private var path: CGPath {
        func lines(_ l: [[CGFloat]]) -> CGPath {
            let p = CGMutablePath()
            for s in l { p.addLines(between: stride(from: 0, to: s.count, by: 2).map { CGPoint(x: s[$0], y: s[$0 + 1]) }) }
            return p
        }
        switch self {
        case .more:
            let p = CGMutablePath()
            for x in [1.717, 8.583, 15.45] { p.addEllipse(in: CGRect(x: x - 1.717, y: 0, width: 3.434, height: 3.434)) }
            return p
        case .down: return lines([[0.707, 0.707, 8.583, 8.583, 16.46, 0.707]])
        case .back: return lines([[9.29, 0.707, 1.414, 8.583, 9.29, 16.46]])
        case .heart, .heartFull:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 8.58, y: 14.61)); p.addLine(to: CGPoint(x: 2.2, y: 8.24))
            p.addArc(withCenter: CGPoint(x: 5.12, y: 5.32), radius: 4.13, startAngle: .pi * 0.75, endAngle: .pi * 1.75, clockwise: true)
            p.addLine(to: CGPoint(x: 8.58, y: 2.95)); p.addLine(to: CGPoint(x: 9.13, y: 2.4))
            p.addArc(withCenter: CGPoint(x: 12.045, y: 5.32), radius: 4.13, startAngle: .pi * 1.25, endAngle: .pi * 2.25, clockwise: true)
            p.close()
            return p.cgPath
        case .grip: return lines([[0, 0.7, 12.6, 0.7], [0, 5.3, 12.6, 5.3]])
        case .plus: return lines([[7, 0, 7, 14], [0, 7, 14, 7]])
        case .check: return lines([[0.65, 5.3, 5.4, 10.05, 14.35, 0.65]])
        case .close: return lines([[0.6, 0.6, 10.4, 10.4], [10.4, 0.6, 0.6, 10.4]])
        }
    }
    func dress(_ l: CAShapeLayer, _ c: UIColor) {
        l.path = path
        l.lineWidth = self == .more ? 0 : thick
        l.lineCap = .butt; l.lineJoin = .miter; l.miterLimit = 10
        l.strokeColor = self == .more ? nil : c.cgColor
        l.fillColor = self == .more || self == .heartFull ? c.cgColor : nil
    }
}

final class Mark: UIView {
    override class var layerClass: AnyClass { CAShapeLayer.self }
    private(set) var glyph: Glyph
    var color: UIColor { didSet { glyph.dress(layer as! CAShapeLayer, color) } }
    init(_ g: Glyph, _ c: UIColor = .white) {
        glyph = g; color = c
        super.init(frame: CGRect(origin: .zero, size: g.size))
        isUserInteractionEnabled = false
        g.dress(layer as! CAShapeLayer, c)
    }
    required init?(coder: NSCoder) { fatalError() }
    func turn(_ g: Glyph, _ c: UIColor) { glyph = g; bounds.size = g.size; color = c }
}

/// A symbol in a 48 point place to press. Its visible edge sits a fixed step in, so symbols line up with words.
final class MarkTap: Tap {
    let mark: Mark
    static let step = (48 - Glyph.mark) / 2
    init(_ g: Glyph, _ label: String, _ c: UIColor = .white, _ go: @escaping () -> Void = {}) {
        mark = Mark(g, c)
        super.init(go)
        shrink = true
        frame.size = CGSize(width: 48, height: 48)
        addSubview(mark)
        mark.frame.origin = CGPoint(x: MarkTap.step, y: (48 - g.size.height) / 2)
        accessibilityLabel = label
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// The heart, with its small jump when a song becomes loved.
final class Heart: Tap {
    private let mark = Mark(.heart)
    private var on = false
    override init(_ go: @escaping () -> Void = {}) {
        super.init(go)
        shrink = true
        frame.size = CGSize(width: 48, height: 48)
        mark.center = CGPoint(x: 24, y: 24)
        addSubview(mark)
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ loved: Bool, jump: Bool) {
        accessibilityLabel = loved ? "Loved. Remove from Loved" : "Love"
        if loved == on { return }
        on = loved
        mark.turn(loved ? .heartFull : .heart, .white)
        guard loved, jump else { return }
        mark.transform = CGAffineTransform(scaleX: 0.78, y: 0.78)
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0, options: .allowUserInteraction) { self.mark.transform = .identity }
    }
}

/// Two bars, as far apart as they are wide, that lean together into a triangle.
final class PlayPause: Tap {
    private let shape = CAShapeLayer()
    private let inset: CGFloat, scale: CGFloat, left: Bool
    private var playing = false
    init(_ box: CGFloat, inset: CGFloat, scale: CGFloat = 1, left: Bool = false) {
        self.inset = inset; self.scale = scale; self.left = left
        super.init { Player.shared.toggle() }
        addTarget(self, action: #selector(knock), for: .touchDown)
        shrink = true
        frame.size = CGSize(width: box, height: box)
        shape.fillColor = UIColor.white.cgColor
        layer.addSublayer(shape)
        shape.path = path(1)
        accessibilityLabel = "Play"
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Next song") { _ in Player.shared.next(); return true },
            UIAccessibilityCustomAction(name: "Previous song") { _ in Player.shared.previous(); return true },
        ]
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func knock() { Tick.play() }

    private func path(_ t: CGFloat) -> CGPath {
        let u = Glyph.mark / 60 * scale, w: CGFloat = 93.5, h: CGFloat = 54, cy = bounds.height / 2, right = bounds.width - inset
        let p = CGMutablePath()
        // each corner: where it is in the pause, where it goes in the play, measured from the right edge
        func quad(_ c: [CGFloat]) {
            for i in 0..<4 {
                let x = left ? inset + mix(60 - c[i * 4], w - c[i * 4 + 2], t) * u : right - mix(c[i * 4], c[i * 4 + 2], t) * u
                let q = CGPoint(x: x, y: cy + mix(c[i * 4 + 1], c[i * 4 + 3], t) * u)
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
            p.closeSubpath()
        }
        quad([60, -60, w, -h, 40, -60, w / 2 - 1.2, -h / 2 + 0.693, 40, 60, w / 2 - 1.2, h / 2 - 0.693, 60, 60, w, h])
        quad([20, -60, w / 2 + 1.2, -h / 2 - 0.693, 0, -60, 0, 0, 0, 60, 0, 0, 20, 60, w / 2 + 1.2, h / 2 + 0.693])
        return p
    }
    func set(_ on: Bool, smooth: Bool = true) {
        if on == playing { return }
        playing = on
        accessibilityLabel = on ? "Pause" : "Play"
        let to = path(on ? 0 : 1)
        if smooth, window != nil {
            let a = CABasicAnimation(keyPath: "path")
            a.fromValue = shape.presentation()?.path ?? shape.path
            a.toValue = to
            a.duration = 0.22
            a.timingFunction = CAMediaTimingFunction(controlPoints: 0.65, 0, 0.35, 1)
            shape.add(a, forKey: "path")
        }
        CATransaction.begin(); CATransaction.setDisableActions(true); shape.path = to; CATransaction.commit()
    }
}

/// A value on a spring. The screen is only woken while one of them moves.
final class Spring {
    private(set) var x: CGFloat
    private(set) var target: CGFloat
    private var v: CGFloat = 0, damp: CGFloat = 1, stiff: CGFloat = 400
    private let step: (CGFloat) -> Void
    private var done: (() -> Void)?
    private static var live: [Spring] = []
    private static var link: CADisplayLink?
    private static var last = 0.0
    private static let runner = Runner()
    private final class Runner: NSObject { @objc func run(_ l: CADisplayLink) { Spring.run(l) } }

    init(_ x: CGFloat = 0, _ step: @escaping (CGFloat) -> Void) { self.x = x; target = x; self.step = step }
    var moving: Bool { Spring.live.contains { $0 === self } }

    func snap(_ to: CGFloat) { stop(); x = to; target = to; step(to) }
    func stop() { Spring.live.removeAll { $0 === self }; v = 0; done = nil; Spring.rest() }
    func go(_ to: CGFloat, _ damping: CGFloat, _ stiffness: CGFloat, velocity: CGFloat? = nil, then: (() -> Void)? = nil) {
        target = to; damp = damping; stiff = stiffness; done = then
        if let n = velocity { v = n }
        if !moving { Spring.live.append(self) }
        if Spring.link == nil {
            Spring.last = 0
            Spring.link = CADisplayLink(target: Spring.runner, selector: #selector(Runner.run(_:)))
            if #available(iOS 15, *) { Spring.link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120) }
            Spring.link?.add(to: .main, forMode: .common)
        }
    }
    private static func rest() { if live.isEmpty { link?.invalidate(); link = nil } }
    private static func run(_ l: CADisplayLink) {
        let dt = last == 0 ? l.duration : min(l.timestamp - last, 0.05)
        last = l.timestamp
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for s in live { s.move(CGFloat(dt)) }
        CATransaction.commit()
        rest()
    }
    private func move(_ dt: CGFloat) {
        let n = max(1, Int((dt * 480).rounded(.up))), h = dt / CGFloat(n), c = 2 * damp * stiff.squareRoot()
        for _ in 0..<n { v += (stiff * (target - x) - c * v) * h; x += v * h }
        let span = max(1, abs(target)) * 0.0006
        if abs(x - target) < span, abs(v) < span * 30 {
            x = target; v = 0
            Spring.live.removeAll { $0 === self }
            step(x)
            let d = done; done = nil; d?()
        } else { step(x) }
    }
}
