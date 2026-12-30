// Only an experiment: in which shape does iOS 15 draw a line that is the edge of its own slow clock hand?
import SwiftUI
import UIKit
import WidgetKit
var log_ = ""
func note(_ s: String) { log_ += s + "\n"; try? log_.write(toFile: NSHomeDirectory() + "/tmp/probe.txt", atomically: true, encoding: .utf8) }
let kind = _typeByName("9WidgetKit24_ClockHandRotationEffectV") as! Decodable.Type
func clock(_ v: AnyView, _ x: Double, _ y: Double, _ period: Double) -> AnyView {
    let json = "{\"anchor\":[\(x),\(y)],\"period\":\(period),\"timeZone\":{\"identifier\":\"GMT\"}}"
    func make<T: Decodable>(_ t: T.Type) -> Any? { do { return try JSONDecoder().decode(T.self, from: Data(json.utf8)) } catch { note("\(json): \(error)"); return nil } }
    func with<M: ViewModifier>(_ m: M) -> AnyView { AnyView(v.modifier(m)) }
    guard let m = _openExistential(kind, do: make) as? any ViewModifier else { note("not made \(json)"); return AnyView(Color.blue) }
    return with(m)
}
let w: CGFloat = 281
/// 0 as it was; 1 no clock, only the turn it would make now; 2 far point, two units; 3.. a large square turned around its middle
func line(_ n: Int, _ secs: Double, _ at: Double, _ stamp: Date) -> AnyView {
    let day = 86400.0, speed = Double(w) / secs, R: Double = [0: 1500, 1: 1500, 2: 1500, 3: 1500, 4: 700, 5: 1500, 6: 400][n]!
    let turns = max((speed * day / (2 * .pi * R)).rounded(), 1), far = speed * day / (2 * .pi * turns), round = day / turns
    let half = stamp.addingTimeInterval(secs / 2 - at).timeIntervalSince1970, a = half.truncatingRemainder(dividingBy: round) / round * 2 * .pi
    let high: CGFloat = 120, wide = w * 1.4, mid = UnitPoint(x: 1, y: 0.5 + CGFloat(far) / high), red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    note("shape \(n) of \(secs) s: far \(far), round \(round), turned \(a)")
    let bar = Rectangle().fill(red).frame(width: wide, height: high)
    switch n {
    case 0: return AnyView(Color.clear.frame(width: w).overlay(clock(AnyView(bar.rotationEffect(.radians(-a), anchor: mid)), 1, Double(mid.y), round).offset(x: w / 2 - wide), alignment: .leading))
    case 1: let now = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: round) / round * 2 * .pi
        return AnyView(Color.clear.frame(width: w).overlay(bar.rotationEffect(.radians(-a), anchor: mid).rotationEffect(.radians(now), anchor: mid).offset(x: w / 2 - wide), alignment: .leading))
    case 2: // the bar first in a taller box whose own lower edge is the point
        let box = AnyView(ZStack(alignment: .topTrailing) { Color.clear; bar }.frame(width: wide, height: CGFloat(far) + high / 2).rotationEffect(.radians(-a), anchor: .bottomTrailing))
        return AnyView(Color.clear.frame(width: w, height: 20).overlay(clock(box, 1, 1, round).offset(x: w / 2 - wide, y: 10 - high / 2), alignment: .topLeading))
    default:
        let d = CGFloat(far) * 2 + (n == 5 ? 0 : high)
        let g = AnyView(ZStack(alignment: .topLeading) { n == 5 ? Color.black.opacity(0.01) : Color.clear; bar.offset(x: d / 2 - wide) }.frame(width: d, height: d).rotationEffect(.radians(-a)))
        return AnyView(Color.clear.frame(width: w, height: 20).overlay(clock(g, 0.5, 0.5, round).offset(y: n == 5 ? 10 : 10 - high / 2), alignment: .top))
    }
}
@main final class App: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let win = UIWindow(frame: UIScreen.main.bounds), r = UIViewController(); win.rootViewController = r; win.backgroundColor = .black; win.makeKeyAndVisible(); window = win
        note("widgets known: \(WidgetFamily.systemMedium)"); let t0 = Date(), songs = [(60.0, 10.0), (187.0, 60.0), (240.0, 200.0)]; var all: [(UIView, Int, Double, Double)] = []
        for n in 0...6 { for (j, (secs, at)) in songs.enumerated() {
            let h = UIHostingController(rootView: AnyView(line(n, secs, at, t0).frame(width: w, height: 20).clipped())); h.view.backgroundColor = .black
            h.view.frame = CGRect(x: 47, y: 30 + CGFloat(n * 90 + j * 26), width: w, height: 20); r.view.addSubview(h.view); r.addChild(h); all.append((h.view, n, secs, at))
        } }
        for k in 0..<4 { DispatchQueue.main.asyncAfter(deadline: .now() + 2 + Double(k) * 5) {
            for (v, n, secs, at) in all {
                let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.preferredRange = .standard; let now = Date()
                let i = UIGraphicsImageRenderer(size: v.bounds.size, format: f).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: false) }.cgImage!
                var p = [UInt8](repeating: 0, count: 281 * 20 * 4); CGContext(data: &p, width: 281, height: 20, bitsPerComponent: 8, bytesPerRow: 281 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(i, in: CGRect(x: 0, y: 0, width: 281, height: 20))
                let red = (0..<281).filter { p[(10 * 281 + $0) * 4] > 127 }, blue = (0..<281).filter { p[(10 * 281 + $0) * 4 + 2] > 200 }.count
                note(String(format: "shape %d, %.0f s: %d (from %d to %d, blue %d), should be %.1f", n, secs, red.count, red.first ?? -1, red.last ?? -1, blue, min((at + now.timeIntervalSince(t0)) / secs, 1) * Double(w)))
            }
            note("--")
        } }
        return true
    }
}
