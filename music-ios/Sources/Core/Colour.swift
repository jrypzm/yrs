// Pearl. One colour from the cover: the hue it is really about, always equally easy to read on black.
import Foundation

enum Colour {
    typealias RGB = (r: Double, g: Double, b: Double)
    static let silver: RGB = (0xDC / 255, 0xDC / 255, 0xE0 / 255)
    private static let linear: [Double] = (0..<256).map { let v = Double($0) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    /// `px`: four bytes a dot, red green blue and one unused.
    static func pick(_ px: [UInt8]) -> RGB {
        let bins = 36
        var weight = [Double](repeating: 0, count: bins), sa = weight, sb = weight, sc = weight
        for i in stride(from: 0, to: px.count - 3, by: 4) {
            let r = linear[Int(px[i])], g = linear[Int(px[i + 1])], b = linear[Int(px[i + 2])]
            let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
            let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
            let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
            let light = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
            let A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
            let B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
            let chroma = hypot(A, B)
            // near black there is no colour to see, near grey there is none to take
            if light < 0.2 || chroma < 0.013 { continue }
            let deg = (atan2(B, A) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            let bin = min(bins - 1, Int(deg / 10))
            // squared, so a few vivid letters count for more than a whole dull shadow
            let k = (chroma - 0.008) * (chroma - 0.008)
            weight[bin] += k; sa[bin] += A / chroma * k; sb[bin] += B / chroma * k; sc[bin] += chroma * k
        }
        func near(_ of: [Double], _ i: Int) -> Double { of[(i + bins - 1) % bins] + of[i] + of[(i + 1) % bins] }
        let best = (0..<bins).max { near(weight, $0) < near(weight, $1) }!
        let total = near(weight, best)
        if total < Double(px.count / 4) * 0.00001 { return silver }
        return onBlack(atan2(near(sb, best), near(sa, best)), min(max(near(sc, best) / total * 1.5, 0.075), 0.17))
    }

    /// The most colour, up to `chroma`, that a screen can show at this brightness.
    private static func onBlack(_ hue: Double, _ chroma: Double) -> RGB {
        let light = 0.77
        var c = chroma
        while true {
            let a = c * cos(hue), b = c * sin(hue)
            let l = pow(light + 0.3963377774 * a + 0.2158037573 * b, 3)
            let m = pow(light - 0.1055613458 * a - 0.0638541728 * b, 3)
            let s = pow(light - 0.0894841775 * a - 1.2914855480 * b, 3)
            let r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
            let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
            let u = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
            if c < 0.01 || [r, g, u].allSatisfy({ (0...1).contains($0) }) { return (gamma(r), gamma(g), gamma(u)) }
            c -= 0.004
        }
    }
    private static func gamma(_ v: Double) -> Double { let v = min(max(v, 0), 1); return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055 }
}
