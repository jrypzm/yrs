// Pearl. The song's name in the player. It takes the size its length allows, and one that is still too long glides past,
// softly up to speed and softly to rest. iOS moves it by itself; Pearl sleeps meanwhile.
import UIKit

final class Glide: UIView, CAAnimationDelegate {
    private let belt = UIView(), one = Word(.big), two = Word(.big), soft = CAGradientLayer()
    private(set) var said = ""
    private var way: CGFloat = 0, running = false, shown = false
    /// There is music and someone is looking. A song that is paused still shows its whole name once.
    var moves = false { didSet { if moves != oldValue { go() } } }
    /// The player is open, all the way.
    var open = false { didSet { if open != oldValue { if open { shown = false; go() } else { rest() } } } }
    private static let before: CGFloat = 10

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false; clipsToBounds = true
        belt.addSubview(one); belt.addSubview(two); addSubview(belt)
        soft.startPoint = CGPoint(x: 0, y: 0.5); soft.endPoint = CGPoint(x: 1, y: 0.5)
        isAccessibilityElement = true; accessibilityTraits = .staticText
        NotificationCenter.default.addObserver(self, selector: #selector(back), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    /// iOS drops everything that moves when the app leaves the screen.
    @objc private func back() { rest(); go() }

    /// `left` is where the first letter stands, `base` the line it stands on, `room` how wide it may be: beyond that it fades.
    func put(_ t: String, left: CGFloat, base: CGFloat, room: CGFloat, scale: CGFloat = 1, turn: Bool = false) {
        var size: CGFloat = 28, style = Style.display(28 * scale, -0.028), wide: CGFloat = 0
        repeat { style = Style.display(size * scale, -0.028); one.style = style; one.say(t); wide = one.size().width; size -= 0.5 } while wide > room + 4 && size >= 23.5
        let air = style.air(t).0, high = one.size().height, up = (high - style.font.lineHeight) / 2 + style.font.ascender
        let f = CGRect(x: px(left - Glide.before), y: px(base - up), width: px(room + Glide.before + 2), height: high)
        let same = t == said && f == frame
        said = t; accessibilityLabel = t
        if same { return }
        if turn, window != nil { let c = CATransition(); c.duration = 0.26; c.type = .fade; layer.add(c, forKey: "turn") }
        rest(); shown = false
        frame = f
        way = wide > room + 4 ? wide + 64 : 0
        belt.frame = CGRect(x: 0, y: 0, width: way + wide + 20, height: high)
        one.frame = CGRect(x: px(Glide.before - air), y: 0, width: wide, height: high)
        two.isHidden = way == 0
        if way > 0 {
            two.style = style; two.say(t); two.frame = one.frame.offsetBy(dx: way, dy: 0)
            soft.frame = bounds
            soft.locations = [0, NSNumber(value: Double(26 / bounds.width)), NSNumber(value: Double(1 - 40 / bounds.width)), 1]
            soft.colors = Glide.edge(false)
            layer.mask = soft
        } else { layer.mask = nil }
        go()
    }
    private static func edge(_ moving: Bool) -> [CGColor] { [UIColor(white: 1, alpha: moving ? 0 : 1).cgColor, UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor] }

    private func go() {
        guard way > 0, open, !running, window != nil, moves || !shown, !Settings.saver, UIApplication.shared.applicationState != .background else { return }
        running = true
        let run = Double(way / 34) + 0.9, wait = shown ? (rounds < 2 ? 2.4 : 12) : 2.0, all = wait + run
        let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
        a.values = [0, 0, -way]; a.keyTimes = [0, NSNumber(value: wait / all), 1]
        a.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(controlPoints: 0.08, 0, 0.92, 1)]
        a.duration = all; a.delegate = self
        let e = CAKeyframeAnimation(keyPath: "colors")
        e.values = [Glide.edge(false), Glide.edge(false), Glide.edge(true), Glide.edge(true), Glide.edge(false)]
        e.keyTimes = [0, NSNumber(value: wait / all), NSNumber(value: (wait + 0.8) / all), NSNumber(value: (all - 0.8) / all), 1]
        e.duration = all
        belt.layer.add(a, forKey: "glide"); soft.add(e, forKey: "edge")
        rounds = shown ? rounds + 1 : 1
        shown = true
    }
    /// How often this name has gone by. Who has read it twice does not need it all the time: then it rests longer in between.
    private var rounds = 0
    private func rest() { running = false; belt.layer.removeAnimation(forKey: "glide"); soft.removeAnimation(forKey: "edge") }
    func animationDidStop(_ a: CAAnimation, finished: Bool) { if finished { running = false; go() } }
}
