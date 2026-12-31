// Pearl. A plain line. Touch it and it thickens; drag to choose a moment; let go to jump there.
import UIKit

final class Timeline: UIControl {
    private let rail = CALayer(), fill = CALayer()
    let now: Word, rest: Word
    private var held: CGFloat?
    private var thick: CGFloat = 2
    private let quiet: UIColor
    private var clock: CGFloat = 28.3
    private var sec = -1, long = -1

    init(_ s: Style = .time) {
        now = Word(s.with(.white), "0:00"); rest = Word(s, "−0:00"); quiet = s.color
        super.init(frame: .zero)
        rail.backgroundColor = Ink.faint.cgColor
        fill.backgroundColor = Ink.accent.cgColor
        for l in [rail, fill] { l.actions = ["bounds": NSNull(), "position": NSNull()]; layer.addSublayer(l) }
        addSubview(now); addSubview(rest)
        isAccessibilityElement = true
        accessibilityLabel = "Timeline"
        accessibilityTraits = .adjustable
        NotificationCenter.default.addObserver(self, selector: #selector(tinted), name: Ink.accentChanged, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tinted() { CATransaction.begin(); CATransaction.setAnimationDuration(0.7); fill.backgroundColor = Ink.accent.cgColor; CATransaction.commit() }

    /// `line` is where the line runs, `times` the baseline of the two clocks.
    func place(_ left: CGFloat, _ right: CGFloat, line: CGFloat, times: CGFloat) {
        frame = CGRect(x: px(left), y: px(line) - 24, width: px(right - left), height: 48)
        clock = times - line
        sec = -1
        tick()
    }

    func tick() {
        let p = Player.shared, d = max(p.duration, 0.1)
        let k = held ?? clamp(CGFloat(p.position / d))
        draw(k)
        let s = Int((held.map { Double($0) * d } ?? p.position))
        if s == sec, long == Int(d) { return }
        sec = s; long = Int(d)
        now.say(Names.clock(Double(s)))
        rest.say("−" + Names.clock(Double(max(0, Int(d) - s))))
        now.spot(-now.style.air(now.said).0, 24 + clock)
        rest.spot(bounds.width + rest.style.air(rest.said).1, 24 + clock, 1)
    }
    private var drawn: CGFloat = -1
    /// The same line on another ground: on a light, grey would sink; white you can see a little through does not.
    func dress(_ words: UIColor, _ ground: UIColor) { rest.tint(words); rail.backgroundColor = ground.cgColor; sec = -1; tick() }
    private func draw(_ k: CGFloat) {
        let y = 24 - thick / 2, at = bounds.width * k + thick * 10_000
        // less than a fifth of a dot is nothing to draw
        if abs(at - drawn) < 0.1, rail.bounds.width == bounds.width { return }
        drawn = at
        Meter.hit("line drawn")
        rail.frame = CGRect(x: 0, y: y, width: bounds.width, height: thick)
        // thirds of a dot: the edge is softened by hand so the line creeps instead of stepping
        fill.frame = CGRect(x: 0, y: y, width: bounds.width * k, height: thick)
    }
    /// How long until the line has moved far enough to be worth drawing again.
    var step: TimeInterval { if Settings.saver { return 1 }; return Timeline.step(bounds.width, 4) }
    /// The line moves on by one dot of the screen at a time: anything finer is drawn for nobody. One to `most` times a second, always whole
    /// parts of a second.
    static func step(_ wide: CGFloat, _ most: Double) -> TimeInterval { 1 / min(max((Double(wide * UIScreen.main.scale) / max(Player.shared.duration, 1)).rounded(.up), 1), most) }

    // ---------- a finger ----------

    private func swell(_ t: CGFloat) {
        thick = t
        CATransaction.begin(); CATransaction.setAnimationDuration(0.16)
        for l in [rail, fill] {
            let a = CABasicAnimation(keyPath: "bounds.size.height"); a.fromValue = l.presentation()?.bounds.height; l.add(a, forKey: "h")
        }
        CATransaction.commit()
        tick()
    }
    private var from: CGFloat = 0, base: CGFloat = 0, dragged = false
    override func beginTracking(_ t: UITouch, with e: UIEvent?) -> Bool {
        guard Player.shared.current != nil else { return false }
        from = t.location(in: self).x; dragged = false
        return true
    }
    override func continueTracking(_ t: UITouch, with e: UIEvent?) -> Bool {
        let x = t.location(in: self).x
        if !dragged {
            guard abs(x - from) > 6 else { return true }
            dragged = true; base = clamp(from / max(bounds.width, 1)); from = x
            held = base
            Tick.grab(); swell(6)
        }
        let was = held
        held = clamp(base + (x - from) / max(bounds.width, 1))
        if held != was, held == 0 || held == 1 { Tick.wall() }
        sec = -1; tick()
        return true
    }
    override func endTracking(_ t: UITouch?, with e: UIEvent?) {
        let d = Player.shared.duration
        if let h = held { Player.shared.seek(Double(h) * d); Tick.release() }
        else if let t = t, bounds.insetBy(dx: -12, dy: -8).contains(t.location(in: self)) { Tick.start(); Player.shared.seek(Double(clamp(t.location(in: self).x / max(bounds.width, 1))) * d) }
        let was = held != nil
        held = nil; sec = -1
        if was { swell(2) } else { tick() }
    }
    override func cancelTracking(with e: UIEvent?) { let was = held != nil; held = nil; sec = -1; if was { swell(2) } }
    override func point(inside p: CGPoint, with e: UIEvent?) -> Bool { bounds.insetBy(dx: -12, dy: 0).contains(p) }

    override var accessibilityValue: String? { get { "\(now.said) of \(Names.clock(Player.shared.duration))" } set {} }
    override func accessibilityIncrement() { Player.shared.seek(Player.shared.position + 10) }
    override func accessibilityDecrement() { Player.shared.seek(Player.shared.position - 10) }
}
