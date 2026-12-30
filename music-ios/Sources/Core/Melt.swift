// Pearl. The picture behind the player: a cover that dissolves over a long way into its own colour, and that into black. There is no
// line anywhere. The same sums as the Android app's; the older ones for Focus mode and the widgets are in Glow.
import Foundation

enum Melt {
    private static let n = 160                                                              // the grid the soft pictures live on
    private static let fine: [Float] = [0.0035, 0.008, 0.018, 0.040, 0.088, 0.19]           // how far out of focus each of them is, in screen widths

    private static func ease(_ t: Float) -> Float { let k = min(max(t, 0), 1); return k * k * (3 - 2 * k) }
    private static func mirror(_ i: Int, _ n: Int) -> Int { let m = i % (2 * n), p = m < 0 ? m + 2 * n : m; return p < n ? p : 2 * n - 1 - p }
    private static func grey(_ r: Float, _ g: Float, _ b: Float) -> Float { 0.213 * r + 0.715 * g + 0.072 * b }

    /// Four neighbours and their say, for a place between dots. `round` smooths everything, otherwise edges stay crisp.
    private struct Taps {
        var i: [Int], k: [Float]
        init(_ count: Int, _ from: Int, round: Bool, _ at: (Int) -> Float) {
            i = [Int](repeating: 0, count: count * 4); k = [Float](repeating: 0, count: count * 4)
            for o in 0..<count {
                let p = at(o), f = p.rounded(.down), t = p - f
                for j in 0..<4 {
                    let x = abs(t - Float(j - 1)), x2 = x * x, x3 = x2 * x
                    i[o * 4 + j] = Melt.mirror(Int(f) + j - 1, from)
                    if round { k[o * 4 + j] = x < 1 ? (3 * x3 - 6 * x2 + 4) / 6 : x < 2 ? (2 - x) * (2 - x) * (2 - x) / 6 : 0 }
                    else if x < 1 { k[o * 4 + j] = (7 * x3 - 12 * x2 + 16 / 3) / 6 }
                    else if x < 2 { let a = -7 / 3 * x3, b = 12 * x2 - 20 * x + 32 / 3; k[o * 4 + j] = (a + b) / 6 }
                }
            }
        }
    }

    private static func blur(_ from: [Float], _ sigma: Float, across: Bool) -> [Float] {
        let r = min(Int((sigma * 3).rounded(.up)), n * 2), k = (0...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let all = 1 / (k[0] + 2 * k.dropFirst().reduce(0, +)), step = across ? 3 : n * 3, line = across ? n * 3 : 3
        var out = from
        // one row (or column) with its mirrored ends, so the sum itself has nothing to ask
        var a = [Float](repeating: 0, count: (n + 2 * r) * 3)
        from.withUnsafeBufferPointer { f in out.withUnsafeMutableBufferPointer { o in a.withUnsafeMutableBufferPointer { a in k.withUnsafeBufferPointer { k in
            for y in 0..<n {
                let at = y * line
                for x in -r..<(n + r) { let p = at + mirror(x, n) * step, q = (x + r) * 3; a[q] = f[p]; a[q + 1] = f[p + 1]; a[q + 2] = f[p + 2] }
                for x in 0..<n {
                    let m = (x + r) * 3
                    var u = a[m] * k[0], v = a[m + 1] * k[0], w = a[m + 2] * k[0]
                    var d = 1
                    while d <= r { let e = k[d], i = m - d * 3, j = m + d * 3; u += (a[i] + a[j]) * e; v += (a[i + 1] + a[j + 1]) * e; w += (a[i + 2] + a[j + 2]) * e; d += 1 }
                    let q = at + x * step
                    o[q] = u * all; o[q + 1] = v * all; o[q + 2] = w * all
                }
            }
        } } } }
        return out
    }

    /// Rows become columns, block by block, which is many times faster than line by line.
    static func turned(_ p: [UInt8], _ w: Int, _ h: Int) -> [UInt8] {
        var o = [UInt8](repeating: 0, count: p.count)
        p.withUnsafeBytes { p in o.withUnsafeMutableBytes { o in
            let a = p.bindMemory(to: UInt32.self), b = o.bindMemory(to: UInt32.self)
            for y0 in stride(from: 0, to: h, by: 32) { for x0 in stride(from: 0, to: w, by: 32) {
                for y in y0..<min(y0 + 32, h) { for x in x0..<min(x0 + 32, w) { b[x * h + y] = a[y * w + x] } }
            } }
        } }
        return o
    }

    /// `cover` is a square, s by s, four bytes a dot, shown `w` wide and `high` tall at the top of a screen w by h. `side`: the picture
    /// is meant to lie on its side. There is less room beside a cover than below it, so more of it stays sharp there.
    static func make(_ cover: [UInt8], _ s: Int, w: Int, high: Int, h: Int, side: Bool) -> [UInt8] {
        let from: Float = side ? 0.54 : 0.42, S = Float(s), W = Float(w), H = Float(h), top = Float(high), N = Float(n), steps = Float(fine.count)
        let cut = (1 - top / W) / 2, tall = 1 - 2 * cut                      // a very wide screen shows the middle of it

        var base = [Float](repeating: 0, count: n * n * 3)
        cover.withUnsafeBufferPointer { cover in
            for y in 0..<n { for x in 0..<n {
                let x0 = min(x * s / n, s - 1), x1 = min(max(x0 + 1, (x + 1) * s / n), s)
                let y0 = min(max(Int((cut + tall * Float(y) / N) * S), 0), s - 1), y1 = min(max(y0 + 1, Int((cut + tall * Float(y + 1) / N) * S)), s)
                var r = 0, g = 0, b = 0
                for v in y0..<y1 { for u in x0..<x1 { let p = (v * s + u) * 4; r += Int(cover[p]); g += Int(cover[p + 1]); b += Int(cover[p + 2]) } }
                let c = Float((y1 - y0) * (x1 - x0)), o = (y * n + x) * 3
                base[o] = Float(r) / c; base[o + 1] = Float(g) / c; base[o + 2] = Float(b) / c
            } }
        }
        let soft = fine.map { blur(blur(base, $0 * N, across: true), $0 * N * W / top, across: false) }

        let taps = Taps(w, s, round: false) { (Float($0) + 0.5) * S / W - 0.5 }
        let tapsY = Taps(high, s, round: false) { (cut + tall * (Float($0) + 0.5) / top) * S - 0.5 }
        let wide = Taps(w, n, round: true) { (Float($0) + 0.5) * N / W - 0.5 }
        // below its edge the cover comes back up, more slowly, as in still water
        let deep = Taps(h, n, round: true) { y in let p = Float(y) + 0.5; return (p < top ? p / top : 1 - (p - top) / (H - top) * 0.45) * N - 0.5 }

        // how light the slope begins, and how much the top gives way to the phone's clock and Pearl's own symbols
        func mean(_ a: Int, _ b: Int) -> Float { var t: Float = 0; for o in (a * n)..<(b * n) { t += grey(base[o * 3], base[o * 3 + 1], base[o * 3 + 2]) }; return t / Float((b - a) * n) }
        let first = min(max(mean(n * 3 / 4, n), min(mean(0, n) * 0.55, 46)), 66)
        let head: Float = side ? 1 : min(0.84, 112 / max(mean(0, n / 7), 1))
        // the light goes down along one soft curve from the middle of the cover to the glow: a dark or a bright strip on the way is evened out
        let each: [Float] = (0..<n).map { y in
            let v = (0..<n).map { x -> Float in let o = (y * n + x) * 3; return grey(base[o], base[o + 1], base[o + 2]) }.sorted()
            return v[(n / 4)..<(n * 3 / 4)].reduce(0, +) / Float(n / 2)      // a few bright letters do not count
        }
        let middle = each[(n * 2 / 5)..<(n * 3 / 5)].reduce(0, +) / Float(n * 3 / 5 - n * 2 / 5)
        let calm: [Float] = (0..<n).map { y in
            let q = N * 0.075, reach = Int(q * 3); var a: Float = 0, k: Float = 0
            for o in -reach...reach { let e = exp(-Float(o * o) / (2 * q * q)); a += each[mirror(y + o, n)] * e; k += e }
            return a / k
        }

        var out = [UInt8](repeating: 0, count: w * h * 4)
        var rows = [[Float]](repeating: [Float](repeating: 0, count: w * 3), count: 4), held = [-1, -1, -1, -1]      // the cover's own lines, widened, reused
        var far = [Float](repeating: 0, count: n * 3), near = far, haze = far, line = [Float](repeating: 0, count: w * 3), over = line, last = line
        let start = top * from
        var seed: UInt32 = 88172645
        func fold(_ p: [Float], _ y: Int, _ into: inout [Float]) {
            let row = n * 3, q = y * 4
            let a = deep.i[q] * row, b = deep.i[q + 1] * row, c = deep.i[q + 2] * row, d = deep.i[q + 3] * row
            let ka = deep.k[y * 4], kb = deep.k[y * 4 + 1], kc = deep.k[y * 4 + 2], kd = deep.k[y * 4 + 3]
            p.withUnsafeBufferPointer { p in into.withUnsafeMutableBufferPointer { t in
                for o in 0..<(n * 3) { let u: Float = p[a + o] * ka + p[b + o] * kb, v: Float = p[c + o] * kc + p[d + o] * kd; t[o] = u + v }
            } }
        }
        /// One line of the grid, as wide as the screen.
        func spread(_ p: [Float], _ into: inout [Float]) {
            p.withUnsafeBufferPointer { p in into.withUnsafeMutableBufferPointer { t in wide.i.withUnsafeBufferPointer { wi in wide.k.withUnsafeBufferPointer { wk in
                for x in 0..<w {
                    let q = x * 4, a = wi[q] * 3, b = wi[q + 1] * 3, c = wi[q + 2] * 3, d = wi[q + 3] * 3, ka = wk[q], kb = wk[q + 1], kc = wk[q + 2], kd = wk[q + 3]
                    for o in 0..<3 { let u: Float = p[a + o] * ka + p[b + o] * kb, v: Float = p[c + o] * kc + p[d + o] * kd; t[x * 3 + o] = u + v }
                }
            } } } }
        }
        for y in 0..<h {
            let Y = Float(y) + 0.5
            let t = (Y - start) / (top * (from + 0.68) - start)
            let level = t <= 0 ? 0 : pow(min(t, 1), 1.45) * steps            // 0 sharp, then further and further out
            let lo = min(Int(level), fine.count - 1), mix = level - Float(lo), crisp = lo == 0
            let slope = 1 - ease((Y - top * 1.02) / (H * (side ? 1.02 : 0.875) - top * 1.02))
            if slope <= 0.0004 { for p in (y * w)..<(h * w) { out[p * 4 + 3] = 255 }; break }
            let shade = 1 - (1 - head) * (1 - ease(Y / (top * 0.24)))
            let want = middle + (first - middle) * ease((Y / top - from) / (side ? 0.90 : 0.84))
            let left = ease((Y / top - from - 0.08) / 0.61)                  // how much only the colour is left
            let calmer = side ? ease((Y / top - 0.80) / 0.55) : 0

            // the sharp line, from the four of the cover around it
            if crisp {
                let need = (0..<4).map { tapsY.i[y * 4 + $0] }
                for v in need where !held.contains(v) {
                    let at = held.firstIndex { !need.contains($0) }!
                    held[at] = v
                    rows[at].withUnsafeMutableBufferPointer { r in cover.withUnsafeBufferPointer { cover in taps.i.withUnsafeBufferPointer { fi in taps.k.withUnsafeBufferPointer { fk in
                        for x in 0..<w {
                            var a: Float = 0, b: Float = 0, c: Float = 0
                            for q in (x * 4)..<(x * 4 + 4) { let p = (v * s + fi[q]) * 4, m = fk[q]; a += Float(cover[p]) * m; b += Float(cover[p + 1]) * m; c += Float(cover[p + 2]) * m }
                            r[x * 3] = a; r[x * 3 + 1] = b; r[x * 3 + 2] = c
                        }
                    } } } }
                }
                let l = need.map { v in held.firstIndex(of: v)! }, k = (0..<4).map { tapsY.k[y * 4 + $0] }
                line.withUnsafeMutableBufferPointer { one in
                    rows[l[0]].withUnsafeBufferPointer { r0 in rows[l[1]].withUnsafeBufferPointer { r1 in rows[l[2]].withUnsafeBufferPointer { r2 in rows[l[3]].withUnsafeBufferPointer { r3 in
                        for o in 0..<(w * 3) { let u = r0[o] * k[0] + r1[o] * k[1]; one[o] = u + r2[o] * k[2] + r3[o] * k[3] }
                    } } } }
                }
            } else if level > 0 { fold(soft[lo - 1], y, &near); spread(near, &line) }
            if level > 0 {
                fold(soft[lo], y, &far); spread(far, &over)
                line.withUnsafeMutableBufferPointer { a in over.withUnsafeBufferPointer { b in for o in 0..<(w * 3) { a[o] += (b[o] - a[o]) * mix } } }
            }
            var gain: Float = 1
            if level > 0 {
                var own: Float = 0; for j in 0..<4 { own += calm[deep.i[y * 4 + j]] * deep.k[y * 4 + j] }
                gain = 1 + (min(max(want / max(own, 1), 0.45), 1.9) - 1) * ease((Y / top - from - 0.02) / 0.47)
            }
            if left > 0 {
                fold(soft[fine.count - 1], y, &haze)
                var all: Float = 0; for o in 0..<n { all += grey(haze[o * 3], haze[o * 3 + 1], haze[o * 3 + 2]) }
                all = max(all / N, 0.5)
                let light = want * pow(slope, 0.62)
                for o in 0..<n {
                    let r = haze[o * 3], g = haze[o * 3 + 1], b = haze[o * 3 + 2], q = max(grey(r, g, b), 0.5), k = light * (q / all).squareRoot() / q
                    // pale colours are made a little stronger, strong ones stay as they are
                    let more = 1 + 0.4 * min(r, g, b) / max(r, g, b, 1)
                    haze[o * 3] = max((q + (r - q) * more) * k, 0); haze[o * 3 + 1] = max((q + (g - q) * more) * k, 0); haze[o * 3 + 2] = max((q + (b - q) * more) * k, 0)
                }
                spread(haze, &last)
            }
            out.withUnsafeMutableBufferPointer { out in line.withUnsafeBufferPointer { line in last.withUnsafeBufferPointer { last in
                for x in 0..<w {
                    var r = line[x * 3] * gain, g = line[x * 3 + 1] * gain, b = line[x * 3 + 2] * gain
                    if left > 0 { r += (last[x * 3] - r) * left; g += (last[x * 3 + 1] - g) * left; b += (last[x * 3 + 2] - b) * left }
                    if calmer > 0 {
                        // words lie on nearly all of it here: a little darker, and the colours a little deeper
                        let y0: Float = max((r + g + b) / 3 * 0.8, 0.01), y1: Float = 84 * tanh(y0 / 84), more: Float = y1 / y0 * 1.38
                        func deeper(_ v: Float) -> Float { let to: Float = max(y1 + (v * 0.8 - y0) * more, 0); return v + (to - v) * calmer }
                        r = deeper(r); g = deeper(g); b = deeper(b)
                    }
                    // two throws of a die for each colour: what falls between two steps of brightness is spread so evenly that no step can be seen
                    seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
                    let p = (y * w + x) * 4, n = seed
                    let d0 = Float((n & 31) &+ (n >> 5 & 31)), d1 = Float((n >> 10 & 31) &+ (n >> 15 & 31)), d2 = Float((n >> 20 & 31) &+ (n >> 25 & 31))
                    func dot(_ v: Float, _ d: Float) -> UInt8 { let e: Float = v * shade + d * 0.03125 - 0.47; return UInt8(min(max(e, 0), 255)) }
                    out[p] = dot(r, d0); out[p + 1] = dot(g, d1); out[p + 2] = dot(b, d2)
                    out[p + 3] = 255
                }
            } } }
        }
        return out
    }

    // ---------- the light that moves over it ----------

    /// Where a spot of light lies and how large it is, in covers: along the way from the cover, and across it.
    struct Spot { let along, across, size: Float }
    static let spots = [Spot(along: 1.22, across: 0.28, size: 0.64), Spot(along: 1.38, across: 0.74, size: 0.60), Spot(along: 1.10, across: 0.90, size: 0.50)]

    /// The colour of a finished picture around a place, made as bright as a word on it can bear.
    static func colour(_ p: [UInt8], w: Int, h: Int, x: Float, y: Float, r: Float) -> (Float, Float, Float) {
        var a: Float = 0, b: Float = 0, c: Float = 0, k: Float = 0
        for v in stride(from: max(Int(y - r), 0), to: min(Int(y + r), h), by: 6) { for u in stride(from: max(Int(x - r), 0), to: min(Int(x + r), w), by: 6) {
            let q = (v * w + u) * 4; a += Float(p[q]); b += Float(p[q + 1]); c += Float(p[q + 2]); k += 1
        } }
        if k == 0 { return (0, 0, 0) }
        a /= k; b /= k; c /= k
        let g = max(grey(a, b, c), 0.5), to = min(g * 2.5 + 8, 100), m = to / g
        return (min(a * m, 255), min(b * m, 255), min(c * m, 255))
    }

    /// A round, soft light of one colour: `n` by `n` dots, premultiplied, dithered so that it has no rings.
    static func pool(_ n: Int, _ c: (Float, Float, Float)) -> [UInt8] {
        var o = [UInt8](repeating: 0, count: n * n * 4), seed: UInt32 = 2463534242
        let m = Float(n) / 2
        for y in 0..<n { for x in 0..<n {
            let dx = (Float(x) + 0.5 - m) / m, dy = (Float(y) + 0.5 - m) / m, d = max(1 - dx * dx - dy * dy, 0), a = d * d * d * 0.6
            if a <= 0 { continue }
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            let die = Float(seed & 255) / 256, p = (y * n + x) * 4, al = UInt8(min(a * 255 + die, 255))
            // no colour may be stronger than its own cover, or the edges would shine
            o[p] = min(UInt8(min(c.0 * a + die, 255)), al); o[p + 1] = min(UInt8(min(c.1 * a + die, 255)), al); o[p + 2] = min(UInt8(min(c.2 * a + die, 255)), al); o[p + 3] = al
        } }
        return o
    }
}
