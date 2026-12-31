// Pearl. The cover that melts into its own colour, and that into black. The picture is worked out once for a song; after that it is one
// still picture on the screen, which costs nothing.
import UIKit

enum Shape: String { case player, side, focus }

/// How far the cover reaches from the edge it starts at.
func reach(_ s: CGSize, _ shape: Shape) -> CGFloat { shape == .side ? min(s.height, (s.width * 0.475).rounded()) : min(s.width, (s.height * 0.62).rounded()) }

/// What a cover becomes. The last one stays, so that opening the player shows it at once.
final class Melted {
    let image: CGImage
    private init(_ i: CGImage) { image = i }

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
            Meter.hit("melting covers made")
            let m = autoreleasepool { build(t, s, shape, scale) }
            DispatchQueue.main.async {
                if let m = m { kept.append((k, m)); if kept.count > 1 { kept.removeFirst() } }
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
        return Melted(i)
    }
}

final class Melting: UIView {
    let shape: Shape
    private let still = CALayer(), night = CALayer(), edges = CAGradientLayer()
    private var track: Track?, room = CGSize.zero
    private(set) var ready = false
    /// The first picture has arrived, or the next.
    var came: () -> Void = {}

    init(_ s: Shape) {
        shape = s
        super.init(frame: .zero)
        backgroundColor = .black; clipsToBounds = true; isUserInteractionEnabled = false; isAccessibilityElement = false
        layer.allowsGroupOpacity = false
        for l in [still, night, edges] as [CALayer] { l.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "opacity": NSNull(), "locations": NSNull(), "hidden": NSNull()]; layer.addSublayer(l) }
        still.isOpaque = true
        night.backgroundColor = UIColor.black.cgColor; night.opacity = 0; edges.isHidden = true
        edges.colors = [UIColor.black.cgColor, UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.black.cgColor]
        edges.startPoint = CGPoint(x: 0, y: 0.5); edges.endPoint = CGPoint(x: 1, y: 0.5)
    }
    required init?(coder: NSCoder) { fatalError() }

    func fit(_ s: CGSize) {
        guard s != room else { return }
        room = s; track = nil; ready = false; still.contents = nil
        for l in [still, night, edges] as [CALayer] { l.frame = CGRect(origin: .zero, size: s) }
    }
    /// While it grows it is narrower than the sheet it lies in: its sides are soft until they meet the edges.
    func soften(_ f: CGFloat) {
        edges.isHidden = f <= 0.002
        if f > 0.002 { edges.locations = [0, NSNumber(value: Double(f)), NSNumber(value: Double(1 - f)), 1] }
    }

    /// The old picture stays until the new one is whole, so one simply becomes the other.
    func show(_ t: Track) {
        guard room.width > 0, track != t else { return }
        track = t
        Melted.make(t, room, shape, still: { [weak self] in self?.track == t }) { [weak self] m in
            guard let s = self, s.track == t, let m = m else { return }
            if s.ready || s.shape != .player {
                let c = CATransition(); c.type = .fade; c.duration = s.ready ? 0.5 : 0.3
                c.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                s.still.add(c, forKey: "turn")
            }
            s.still.contents = m.image
            s.ready = true
            s.came()
        }
    }
    func forget() { track = nil; ready = false; still.contents = nil }
    /// Paused it is a little darker.
    func dim(_ on: Bool) {
        let to: Float = on ? 0.24 : 0
        if night.opacity == to { return }
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = night.presentation()?.opacity ?? night.opacity; a.toValue = to; a.duration = on ? 0.5 : 0.8; a.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.1, 0.3, 1)
        night.opacity = to; night.add(a, forKey: "opacity")
    }
}
