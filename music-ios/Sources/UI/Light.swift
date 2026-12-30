// Pearl. The cover that melts, and the light that lives in it. The picture is worked out once for a song. Over it lie three soft,
// round lights in its own colours; iOS carries them slowly about by itself, and fifteen times a second Pearl tells them how
// loud the music is. That is all it costs. With Pearl's battery saver, or the phone's own, nothing moves.
import UIKit

enum Shape: String { case player, side, focus }

/// How far the cover reaches from the edge it starts at.
func reach(_ s: CGSize, _ shape: Shape) -> CGFloat { shape == .side ? min(s.height, (s.width * 0.475).rounded()) : min(s.width, (s.height * 0.62).rounded()) }

/// What a cover becomes. The last few stay, so that opening the player shows them at once.
final class Melted {
    let image: CGImage, pools: [CGImage]
    private init(_ i: CGImage, _ p: [CGImage]) { image = i; pools = p }

    private static var kept: [(String, Melted)] = []                          // main thread only, like everything but the sums
    private static let work = DispatchQueue(label: "pearl.melt", qos: .userInitiated)
    private static var asked = Set<String>()
    private static func key(_ t: Track, _ s: CGSize, _ shape: Shape) -> String { "\(t.artKey)|\(Int(s.width))|\(shape.rawValue)" }
    static func forget() { kept = [] }
    static func ready(_ t: Track, _ s: CGSize, _ shape: Shape) -> Melted? {
        let k = key(t, s, shape)
        guard let i = kept.firstIndex(where: { $0.0 == k }) else { return nil }
        let m = kept.remove(at: i); kept.append(m)
        return m.1
    }
    /// `still` is asked just before the work begins: songs that were skipped are not worked out.
    static func make(_ t: Track, _ s: CGSize, _ shape: Shape, still: @escaping () -> Bool = { true }, then: @escaping (Melted?) -> Void) {
        if let m = ready(t, s, shape) { then(m); return }
        let k = key(t, s, shape), scale = UIScreen.main.scale
        work.async {
            guard DispatchQueue.main.sync(execute: { still() && !kept.contains { $0.0 == k } }) else { DispatchQueue.main.async { then(ready(t, s, shape)) }; return }
            let m = autoreleasepool { build(t, s, shape, scale) }
            DispatchQueue.main.async {
                if let m = m { kept.append((k, m)); if kept.count > 2 { kept.removeFirst() } }
                then(m)
            }
        }
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func picture(_ p: [UInt8], _ w: Int, _ h: Int, _ a: CGImageAlphaInfo) -> CGImage? {
        CGDataProvider(data: Data(p) as CFData).flatMap { CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space, bitmapInfo: CGBitmapInfo(rawValue: a.rawValue), provider: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent) }
    }
    private static func build(_ t: Track, _ room: CGSize, _ shape: Shape, _ k: CGFloat) -> Melted? {
        let w = Int((room.width * k).rounded()), h = Int((room.height * k).rounded()), high = Int((reach(room, shape) * k).rounded()), side = shape == .side
        guard let c = Art.square(t, px: CGFloat(side ? h : w)).image.cgImage else { return nil }
        let s = min(c.width, c.height, side ? h : w)
        guard s > 1, w > 8, h > 8 else { return nil }
        var p = [UInt8](repeating: 0, count: s * s * 4)
        p.withUnsafeMutableBytes { b in
            let x = CGContext(data: b.baseAddress, width: s, height: s, bitsPerComponent: 8, bytesPerRow: s * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            x?.interpolationQuality = .high
            x?.draw(c, in: CGRect(x: 0, y: 0, width: s, height: s))
        }
        let o: [UInt8]
        switch shape {
        case .side: o = Melt.turned(Melt.make(Melt.turned(p, s, s), s, w: h, high: high, h: w, side: true), h, w)
        case .player: o = Melt.make(p, s, w: w, high: high, h: h, side: false)
        case .focus: o = Glow.melt(p, s, w: w, high: high, h: h)
        }
        guard let i = picture(o, w, h, .noneSkipLast) else { return nil }
        let top = Float(high)
        let pools = Melt.spots.compactMap { f -> CGImage? in
            let c = Melt.colour(o, w: w, h: h, x: (side ? f.along : f.across) * top, y: (side ? f.across : f.along) * top, r: f.size * top * 0.35)
            return picture(Melt.pool(200, c), 200, 200, .premultipliedLast)
        }
        return Melted(i, pools)
    }
}

final class Living: UIView {
    let shape: Shape
    private let still = CALayer(), box = CALayer(), pools = [CALayer(), CALayer(), CALayer()], night = CAGradientLayer(), edges = CAGradientLayer()
    private var track: Track?, room = CGSize.zero
    private(set) var ready = false
    /// The first picture has arrived, or the next.
    var came: () -> Void = {}

    init(_ s: Shape) {
        shape = s
        super.init(frame: .zero)
        backgroundColor = .black; clipsToBounds = true; isUserInteractionEnabled = false; isAccessibilityElement = false
        layer.allowsGroupOpacity = false
        for l in [still, box, night, edges] as [CALayer] { l.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "opacity": NSNull(), "locations": NSNull(), "hidden": NSNull()]; layer.addSublayer(l) }
        for p in pools { p.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull()]; box.addSublayer(p) }
        box.opacity = 0; night.opacity = 0; edges.isHidden = true
        night.colors = (0...20).map { k in let t = CGFloat(k) / 20; return UIColor(white: 0, alpha: t * t * (3 - 2 * t)).cgColor }
        edges.colors = [UIColor.black.cgColor, UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.black.cgColor]
        edges.startPoint = CGPoint(x: 0, y: 0.5); edges.endPoint = CGPoint(x: 1, y: 0.5)
    }
    required init?(coder: NSCoder) { fatalError() }

    func fit(_ s: CGSize) {
        guard s != room else { return }
        room = s; track = nil; ready = false; still.contents = nil
        let all = CGRect(origin: .zero, size: s), high = reach(s, shape)
        for l in [still, box, edges] as [CALayer] { l.frame = all }
        if shape == .side {
            night.startPoint = CGPoint(x: 0, y: 0.5); night.endPoint = CGPoint(x: 1, y: 0.5)
            night.frame = CGRect(x: high * 0.8, y: 0, width: s.width - high * 0.8, height: s.height)
        } else { night.frame = CGRect(x: 0, y: high * 0.8, width: s.width, height: s.height - high * 0.8) }
        for (i, f) in Melt.spots.enumerated() {
            let r = CGFloat(f.size) * high, a = CGFloat(f.along) * high, b = CGFloat(f.across) * high
            pools[i].bounds = CGRect(x: 0, y: 0, width: r * 2, height: r * 2)
            pools[i].position = shape == .side ? CGPoint(x: a, y: b) : CGPoint(x: b, y: a)
        }
    }
    /// While it grows it is narrower than the sheet it lies in: its sides are soft until they meet the edges.
    func soften(_ f: CGFloat) {
        edges.isHidden = f <= 0.002
        if f > 0.002 { edges.locations = [0, NSNumber(value: Double(f)), NSNumber(value: Double(1 - f)), 1] }
    }

    /// The old picture stays until the new one is whole, so one light simply becomes the other.
    func show(_ t: Track) {
        guard room.width > 0, track != t else { return }
        track = t
        Melted.make(t, room, shape, still: { [weak self] in self?.track == t }) { [weak self] m in
            guard let s = self, s.track == t, let m = m else { return }
            if s.ready || s.shape != .player {
                let c = CATransition(); c.type = .fade; c.duration = s.ready ? 0.5 : 0.3
                c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                s.still.add(c, forKey: "turn")
                for p in s.pools { p.add(c, forKey: "turn") }
            }
            s.still.contents = m.image
            for (p, i) in zip(s.pools, m.pools) { p.contents = i }
            s.ready = true
            s.came()
        }
    }
    func forget() { track = nil; ready = false; still.contents = nil; for p in pools { p.contents = nil } }

    // ---------- alive ----------

    private(set) var alive = false
    private var bass: CGFloat = 0
    /// Someone looks, there is music, and nobody is saving battery.
    func live(_ on: Bool) {
        guard on != alive else { return }
        alive = on
        if on { drift() } else {
            bass = 0
            fade(box, 0, 0.9)
            // once it is out there is nothing left to carry about
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in if let s = self, !s.alive { s.pools.forEach { $0.removeAllAnimations(); $0.transform = CATransform3DIdentity } } }
        }
    }
    /// Paused it is darker as well.
    func dim(_ on: Bool) { let to: Float = on ? 0.34 : 0; if night.opacity != to { fade(night, to, on ? 0.7 : 1.1) } }
    private func fade(_ l: CALayer, _ to: Float, _ secs: Double) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = l.presentation()?.opacity ?? l.opacity; a.toValue = to; a.duration = secs; a.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.1, 0.3, 1)
        l.opacity = to; l.add(a, forKey: "opacity")
    }
    private func drift() {
        let high = reach(room, shape)
        for (i, p) in pools.enumerated() {
            for (j, path) in ["position.x", "position.y"].enumerated() {
                let a = CABasicAnimation(keyPath: path), far = high * [0.09, 0.11, 0.07][i] * (j == 0 ? 1 : 0.8)
                a.isAdditive = true
                a.fromValue = -far; a.toValue = far
                a.duration = [[9.5, 13], [12, 8.5], [10.5, 15]][i][j]; a.timeOffset = [[2, 7], [6, 1], [4, 9]][i][j]
                a.autoreverses = true; a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                // it goes so slowly that the eye finds no difference, and the phone does half the work
                a.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 60, preferred: 30)
                p.add(a, forKey: path)
            }
        }
    }
    /// One word from the music, 0 to 1: how it swells. iOS makes the steps in between.
    func breathe(_ heard: CGFloat, _ dt: CGFloat) {
        guard alive else { return }
        bass += (heard - bass) * (1 - exp(-dt / (heard > bass ? 0.09 : 0.42)))
        let to = Float(0.20 + 0.80 * bass), big = 1 + 0.12 * bass
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = box.presentation()?.opacity ?? box.opacity; a.toValue = to; a.duration = Double(dt) * 1.5
        box.opacity = to; box.add(a, forKey: "opacity")
        CATransaction.begin(); CATransaction.setAnimationDuration(Double(dt) * 1.8); CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        for p in pools { p.transform = CATransform3DMakeScale(big, big, 1) }
        CATransaction.commit()
    }
    /// iOS drops everything that moves when the app leaves the screen.
    func wake() { if alive { drift() } }
}
