// Pearl. The glow under a cover in Focus mode: the lower part of the cover, far out of focus, sinking into black.
// Worked out once for a song and kept as one picture, so showing it costs nothing. The Android app does the same sums.
import Foundation

enum Glow {
    static let from = 32
    /// Where on the cover the glow begins to take over; at its lower edge nothing of the cover is left.
    static let top: Float = 0.55
    private static let n = 24
    private static func ease(_ t: Float) -> Float { let k = min(max(t, 0), 1); return k * k * (3 - 2 * k) }

    /// `cover` is the picture shrunk to 32 by 32, four bytes a dot. `w`, `high` and `h` are the sizes of the screen's parts:
    /// the cover is w by high, the screen ends at h. The answer lies over everything below `top` of the cover: four bytes a dot, premultiplied.
    static func make(_ cover: [UInt8], w: Float, high: Float, h: Float, outW: Int, outH: Int) -> [UInt8] {
        let top = high * Glow.top, tall = h - top, last = Float(n - 1)
        // the cover upside down from its lower edge, a little wider than the screen
        var a = [Float](repeating: 0, count: n * n * 3)
        for j in 0..<n {
            let v = (1 - (Float(j) / last * tall) / (h - high * 0.45) / 2.3) * Float(from - 1)
            let row = min(max(Int(v + 0.5), 0), from - 1)
            for i in 0..<n {
                let c = (row * from + Int(Float(i) / last * Float(from - 1) + 0.5)) * 4
                for k in 0..<3 { a[(j * n + i) * 3 + k] = Float(cover[c + k]) }
            }
        }
        func blur(_ s: [Float], _ sigma: Float, _ across: Bool) -> [Float] {
            let k = (0..<n).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
            var out = s
            for y in 0..<n { for x in 0..<n {
                var sum: (Float, Float, Float) = (0, 0, 0), all: Float = 0
                for d in -(n - 1)...(n - 1) {
                    let p = across ? y * n + min(max(x + d, 0), n - 1) : min(max(y + d, 0), n - 1) * n + x, m = k[abs(d)]
                    sum.0 += s[p * 3] * m; sum.1 += s[p * 3 + 1] * m; sum.2 += s[p * 3 + 2] * m; all += m
                }
                let o = (y * n + x) * 3
                out[o] = sum.0 / all; out[o + 1] = sum.1 / all; out[o + 2] = sum.2 / all
            } }
            return out
        }
        a = blur(blur(a, 0.2 * w / (1.4 * w / last), true), 0.2 * w / (tall / last), false)
        for o in stride(from: 0, to: a.count, by: 3) {
            let grey = 0.213 * a[o] + 0.715 * a[o + 1] + 0.072 * a[o + 2]
            for k in 0..<3 { a[o + k] = min(max((grey + (a[o + k] - grey) * 1.2) * 0.85, 0), 255) }
        }

        var out = [UInt8](repeating: 255, count: outW * outH * 4), seed: UInt32 = 20261
        let across = (0..<outW).map { x -> (Int, Float) in
            let g = ((Float(x) + 0.5) / Float(outW) + 0.2) / 1.4 * last, i = min(Int(g), n - 2)
            return (i, g - Float(i))
        }
        a.withUnsafeBufferPointer { a in out.withUnsafeMutableBufferPointer { out in
            for y in 0..<outH {
                let at = (Float(y) + 0.5) / Float(outH), here = top + at * tall
                let dark = 1 - ease((here - high * 0.75) / (h * 0.99 - high * 0.75)), alpha = ease((here - top) / (high - top))
                let g = at * last, y0 = min(Int(g), n - 2), fy = g - Float(y0)
                for x in 0..<outW {
                    let (x0, fx) = across[x], o = (y0 * n + x0) * 3, p = (y * outW + x) * 4, d = n * 3
                    let a8 = UInt8(alpha * 255 + 0.5)
                    for k in 0..<3 {
                        let v = (a[o + k] * (1 - fx) + a[o + 3 + k] * fx) * (1 - fy) + (a[o + d + k] * (1 - fx) + a[o + d + 3 + k] * fx) * fy
                        // a grain finer than one step of brightness: without it the dark end would show as stripes
                        seed = seed &* 1103515245 &+ 12345
                        out[p + k] = dark <= 0 ? 0 : UInt8(min(v * dark * alpha + Float(seed >> 16 & 1023) / 1024, Float(a8)))
                    }
                    out[p + 3] = a8
                }
            }
        } }
        return out
    }
}
