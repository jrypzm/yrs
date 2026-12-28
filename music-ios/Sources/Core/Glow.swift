// Pearl. The picture behind Focus mode: a cover that goes further and further out of focus on its way down, until only
// a glow of its colours is left, and that sinks into black. Every dot of the screen is worked out for itself, once for
// a song: nothing is stretched, so nothing can look coarse. The Android app does the same sums.
import Foundation

enum Glow {
    private static let n = 96                                             // the grid the soft pictures live on
    private static let soft: [Float] = [0.010, 0.026, 0.065, 0.19]        // how far out of focus each of them is, in screen widths

    private static func ease(_ t: Float) -> Float { let k = min(max(t, 0), 1); return k * k * k * (k * (k * 6 - 15) + 10) }
    /// Past an edge the picture is seen as in a mirror.
    private static func mirror(_ i: Int, _ n: Int) -> Int { let m = i % (2 * n), p = m < 0 ? m + 2 * n : m; return p < n ? p : 2 * n - 1 - p }

    /// Four neighbours and their say, for a place between dots. `round` smooths everything, otherwise edges stay crisp.
    private struct Taps {
        var i: [Int], k: [Float]
        init(_ count: Int, _ from: Int, round: Bool, _ at: (Int) -> Float) {
            i = [Int](repeating: 0, count: count * 4); k = [Float](repeating: 0, count: count * 4)
            for o in 0..<count {
                let p = at(o), f = p.rounded(.down), t = p - f
                for j in 0..<4 {
                    let x = abs(t - Float(j - 1)), x2 = x * x, x3 = x2 * x
                    i[o * 4 + j] = Glow.mirror(Int(f) + j - 1, from)
                    if round { k[o * 4 + j] = x < 1 ? (3 * x3 - 6 * x2 + 4) / 6 : x < 2 ? (2 - x) * (2 - x) * (2 - x) / 6 : 0 }
                    else if x < 1 { k[o * 4 + j] = (7 * x3 - 12 * x2 + 16 / 3) / 6 }
                    else if x < 2 { let a = -7 / 3 * x3, b = 12 * x2 - 20 * x + 32 / 3; k[o * 4 + j] = (a + b) / 6 }
                }
            }
        }
    }

    private static func blur(_ from: [Float], _ sigma: Float, across: Bool) -> [Float] {
        let r = min(Int((sigma * 3).rounded(.up)), n * 2), k = (0...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let all = k[0] + 2 * k.dropFirst().reduce(0, +)
        var out = from
        from.withUnsafeBufferPointer { from in out.withUnsafeMutableBufferPointer { out in
            for y in 0..<n { for x in 0..<n {
                var a: Float = 0, b: Float = 0, c: Float = 0
                for d in -r...r {
                    let p = (across ? y * n + mirror(x + d, n) : mirror(y + d, n) * n + x) * 3, m = k[abs(d)]
                    a += from[p] * m; b += from[p + 1] * m; c += from[p + 2] * m
                }
                let o = (y * n + x) * 3
                out[o] = a / all; out[o + 1] = b / all; out[o + 2] = c / all
            } }
        } }
        return out
    }

    /// A widget's picture: the same glow, but black sooner, because the names need the lower part and must be readable on any cover.
    static func card(_ cover: [UInt8], _ s: Int, w: Int, h: Int, wide: Bool) -> [UInt8] {
        let H = Float(h), high = min(w, Int((H * (wide ? 0.67 : 0.77)).rounded()))
        var out = melt(cover, s, w: w, high: high, h: h)
        let from = H * (wide ? 0.30 : 0.34), to = H * (wide ? 0.82 : 0.76), most: Float = wide ? 0.86 : 0.74
        var seed: UInt32 = 2463534242
        out.withUnsafeMutableBufferPointer { o in
            for y in 0..<h {
                let t = min(max((Float(y) - from) / (to - from), 0), 1), m = 1 - most * t * t * (3 - 2 * t)
                if m >= 1 { continue }
                for x in 0..<w { let p = (y * w + x) * 4; for c in 0..<3 {
                    // a die for every dot, so that no step can be seen in the dark
                    seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
                    o[p + c] = UInt8(min(Float(o[p + c]) * m + Float(seed & 255) / 256, 255))
                } }
            }
            for x in 0..<w { let p = ((h - 1) * w + x) * 4; o[p] = 0; o[p + 1] = 0; o[p + 2] = 0 }
        }
        return out
    }

    /// `cover` is a square, s by s, four bytes a dot, shown `w` wide and `high` tall at the top of a screen w by h.
    static func melt(_ cover: [UInt8], _ s: Int, w: Int, high: Int, h: Int) -> [UInt8] {
        let cut = (1 - Float(high) / Float(w)) / 2, tall = 1 - 2 * cut        // a very wide screen shows the middle of it
        let S = Float(s), W = Float(w), H = Float(h), top = Float(high), N = Float(n)

        // the part that is shown, small: each dot the average of all it stands for
        var base = [Float](repeating: 0, count: n * n * 3)
        cover.withUnsafeBufferPointer { cover in
            for y in 0..<n { for x in 0..<n {
                let x0 = x * s / n, x1 = min(max(x0 + 1, (x + 1) * s / n), s)
                let y0 = min(max(Int((cut + tall * Float(y) / N) * S), 0), s - 1), y1 = min(max(y0 + 1, Int((cut + tall * Float(y + 1) / N) * S)), s)
                var r = 0, g = 0, b = 0
                for v in y0..<y1 { for u in x0..<x1 { let p = (v * s + u) * 4; r += Int(cover[p]); g += Int(cover[p + 1]); b += Int(cover[p + 2]) } }
                let c = Float((y1 - y0) * (x1 - x0)), o = (y * n + x) * 3
                base[o] = Float(r) / c; base[o + 1] = Float(g) / c; base[o + 2] = Float(b) / c
            } }
        }
        let far = soft.map { blur(blur(base, $0 * N, across: true), $0 * N * W / top, across: false) }

        let fine = Taps(w, s, round: false) { (Float($0) + 0.5) * S / W - 0.5 }
        let fineY = Taps(high, s, round: false) { (cut + tall * (Float($0) + 0.5) / top) * S - 0.5 }
        let wide = Taps(w, n, round: true) { (Float($0) + 0.5) * N / W - 0.5 }
        // below its edge the cover comes back up, more slowly, as in still water
        let deep = Taps(h, n, round: true) { y in
            let p = Float(y) + 0.5
            return (p < top ? p / top : 1 - (p - top) / (H - top) * 0.45) * N - 0.5
        }

        var out = [UInt8](repeating: 0, count: w * h * 4)
        var rows = [[Float]](repeating: [Float](repeating: 0, count: w * 3), count: 4), held = [-1, -1, -1, -1]   // the cover's own lines, widened, reused
        var a = [Float](repeating: 0, count: n * 3), b = a, one = [Float](repeating: 0, count: w * 3)
        let start = top * 0.60
        var seed: UInt32 = 88172645
        func fold(_ p: [Float], _ y: Int, _ into: inout [Float]) {
            for o in 0..<(n * 3) {
                var v: Float = 0
                for j in 0..<4 { v += p[deep.i[y * 4 + j] * n * 3 + o] * deep.k[y * 4 + j] }
                into[o] = v
            }
        }
        for y in 0..<h {
            let t = (Float(y) + 0.5 - start) / (top * 1.2 - start), q = min(max(t, 0), 1)
            let level = t <= 0 ? 0 : (1 - (1 - q) * (1 - q) * (1 - 0.35 * q)) * Float(soft.count)      // 0 sharp, then further and further out
            let lo = min(Int(level), soft.count - 1), mix = level - Float(lo), crisp = lo == 0
            let dark = 1 - ease((Float(y) + 0.5 - top * 0.62) / (H * 0.985 - top * 0.62)), rich = 1 + 0.18 * q
            if dark <= 0 { for p in (y * w)..<(h * w) { out[p * 4 + 3] = 255 }; break }

            // the sharp line, from the four of the cover around it
            if crisp {
                let need = (0..<4).map { fineY.i[y * 4 + $0] }
                for v in need where !held.contains(v) {
                    let at = held.firstIndex { !need.contains($0) }!
                    held[at] = v
                    rows[at].withUnsafeMutableBufferPointer { r in cover.withUnsafeBufferPointer { cover in fine.i.withUnsafeBufferPointer { fi in fine.k.withUnsafeBufferPointer { fk in
                        for x in 0..<w {
                            var a: Float = 0, b: Float = 0, c: Float = 0
                            for q in (x * 4)..<(x * 4 + 4) { let p = (v * s + fi[q]) * 4, m = fk[q]; a += Float(cover[p]) * m; b += Float(cover[p + 1]) * m; c += Float(cover[p + 2]) * m }
                            r[x * 3] = a; r[x * 3 + 1] = b; r[x * 3 + 2] = c
                        }
                    } } } }
                }
                let l = need.map { v in held.firstIndex(of: v)! }, k = (0..<4).map { fineY.k[y * 4 + $0] }
                one.withUnsafeMutableBufferPointer { one in
                    rows[l[0]].withUnsafeBufferPointer { r0 in rows[l[1]].withUnsafeBufferPointer { r1 in rows[l[2]].withUnsafeBufferPointer { r2 in rows[l[3]].withUnsafeBufferPointer { r3 in
                        for o in 0..<(w * 3) { let u = r0[o] * k[0] + r1[o] * k[1]; one[o] = u + r2[o] * k[2] + r3[o] * k[3] }
                    } } } }
                }
            }
            if level > 0 { fold(far[lo], y, &b); if !crisp { fold(far[lo - 1], y, &a) } }

            out.withUnsafeMutableBufferPointer { out in one.withUnsafeBufferPointer { one in a.withUnsafeBufferPointer { a in b.withUnsafeBufferPointer { b in
                wide.i.withUnsafeBufferPointer { wi in wide.k.withUnsafeBufferPointer { wk in
                    for x in 0..<w {
                        var r: Float = 0, g: Float = 0, u: Float = 0
                        if crisp { r = one[x * 3]; g = one[x * 3 + 1]; u = one[x * 3 + 2] }
                        if level > 0 {
                            var r1: Float = 0, g1: Float = 0, u1: Float = 0
                            for q in (x * 4)..<(x * 4 + 4) {
                                let o = wi[q] * 3, m = wk[q]
                                r1 += b[o] * m; g1 += b[o + 1] * m; u1 += b[o + 2] * m
                                if !crisp { r += a[o] * m; g += a[o + 1] * m; u += a[o + 2] * m }
                            }
                            r += (r1 - r) * mix; g += (g1 - g) * mix; u += (u1 - u) * mix
                            let grey = 0.213 * r + 0.715 * g + 0.072 * u
                            r = (grey + (r - grey) * rich) * dark; g = (grey + (g - grey) * rich) * dark; u = (grey + (u - grey) * rich) * dark
                        }
                        // two throws of a die for each colour: what falls between two steps of brightness is spread so evenly that no step can be seen
                        seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
                        let p = (y * w + x) * 4
                        func set(_ v: Float, _ shift: UInt32) -> UInt8 {
                            let die = Float((seed >> shift & 31) + (seed >> (shift + 5) & 31)) / 32
                            return UInt8(min(max(v + die - 0.47, 0), 255))
                        }
                        out[p] = set(r, 0); out[p + 1] = set(g, 10); out[p + 2] = set(u, 20); out[p + 3] = 255
                    }
                } }
            } } } }
        }
        return out
    }
}
