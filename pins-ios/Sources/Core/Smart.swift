// The thinking behind the extra features, kept apart from UIKit so it's tested on Linux: colour maths (sorting
// a board as a rainbow, colour families, palettes), shape and word filters, the "likely AI" guess, recent
// searches, look-alike detection (difference hashes), smart-board rules and mixing related pins.

import Foundation

// MARK: - colour

enum Colour {
    enum Family: String, CaseIterable, Codable, Sendable {
        case red, orange, yellow, green, teal, blue, purple, pink, brown, neutral

        var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
        /// A typical colour of the family, for its chip.
        var sample: UInt32 {
            switch self {
            case .red: return 0xD7263D
            case .orange: return 0xF18F01
            case .yellow: return 0xF4D35E
            case .green: return 0x3BB273
            case .teal: return 0x1B9AAA
            case .blue: return 0x2E86DE
            case .purple: return 0x7B4FBF
            case .pink: return 0xE85D9E
            case .brown: return 0x8B5A3C
            case .neutral: return 0x9A9A9A
            }
        }
    }

    static func rgb(_ c: UInt32) -> (r: Double, g: Double, b: Double) {
        (Double((c >> 16) & 0xFF) / 255, Double((c >> 8) & 0xFF) / 255, Double(c & 0xFF) / 255)
    }

    static func pack(_ r: Double, _ g: Double, _ b: Double) -> UInt32 {
        func q(_ x: Double) -> UInt32 { UInt32(max(0, min(255, (x * 255).rounded()))) }
        return q(r) << 16 | q(g) << 8 | q(b)
    }

    /// Hue 0..<1, saturation and value 0...1.
    static func hsv(_ c: UInt32) -> (h: Double, s: Double, v: Double) {
        let (r, g, b) = rgb(c)
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
            else if mx == g { h = (b - r) / d + 2 }
            else { h = (r - g) / d + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        return (h, mx > 0 ? d / mx : 0, mx)
    }

    static func hex(_ c: UInt32) -> String { String(format: "#%06X", c & 0xFFFFFF) }

    static func isNeutral(_ c: UInt32) -> Bool {
        let (_, s, v) = hsv(c)
        return s < 0.15 || v < 0.12
    }

    static func family(_ c: UInt32) -> Family {
        let (h, s, v) = hsv(c)
        if s < 0.15 || v < 0.12 { return .neutral }
        let deg = h * 360
        switch deg {
        case ..<15, 345...: return .red
        case 15 ..< 45: return v < 0.6 ? .brown : .orange
        case 45 ..< 70: return v < 0.45 ? .brown : .yellow
        case 70 ..< 165: return .green
        case 165 ..< 195: return .teal
        case 195 ..< 255: return .blue
        case 255 ..< 290: return .purple
        default: return .pink
        }
    }

    /// A rainbow: colourful pins by hue (light before dark within a hue band), then greys and blacks from light
    /// to dark, then pins with no colour at all. Stable for equal keys.
    static func sortedByColour(_ pins: [Pin]) -> [Pin] {
        func key(_ p: Pin) -> (Int, Double, Double) {
            guard let c = p.color else { return (2, 0, 0) }
            let (h, _, v) = hsv(c)
            if isNeutral(c) { return (1, -v, 0) }
            // 24 hue bands, so close hues group and brightness orders inside a band
            return (0, floor(h * 24), -v)
        }
        return pins.enumerated().sorted { a, b in
            let ka = key(a.element), kb = key(b.element)
            if ka.0 != kb.0 { return ka.0 < kb.0 }
            if ka.1 != kb.1 { return ka.1 < kb.1 }
            if ka.2 != kb.2 { return ka.2 < kb.2 }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// CIE L*a*b* (D65), for colour distances that match what eyes see.
    static func lab(_ c: UInt32) -> (l: Double, a: Double, b: Double) {
        func lin(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        let (r0, g0, b0) = rgb(c)
        let r = lin(r0), g = lin(g0), b = lin(b0)
        let x = (r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047
        let y = (r * 0.2126 + g * 0.7152 + b * 0.0722)
        let z = (r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116 }
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    /// ΔE (CIE76): under about 10 looks "similar", under 3 "the same".
    static func distance(_ a: UInt32, _ b: UInt32) -> Double {
        let p = lab(a), q = lab(b)
        return ((p.l - q.l) * (p.l - q.l) + (p.a - q.a) * (p.a - q.a) + (p.b - q.b) * (p.b - q.b)).squareRoot()
    }
}

/// The main colours of a picture: k-means over its pixels (0xRRGGBB), biggest group first.
enum Palette {
    static func extract(_ pixels: [UInt32], k: Int = 5, iterations: Int = 10) -> [UInt32] {
        guard !pixels.isEmpty, k > 0 else { return [] }
        let pts = pixels.map { c -> (Double, Double, Double) in Colour.rgb(c) }
        func d2(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
            (a.0 - b.0) * (a.0 - b.0) + (a.1 - b.1) * (a.1 - b.1) + (a.2 - b.2) * (a.2 - b.2)
        }
        // deterministic start: the first pixel, then each time the pixel farthest from every centre so far
        var centres = [pts[0]]
        var nearest = pts.map { d2($0, pts[0]) }
        while centres.count < min(k, pts.count) {
            guard let far = nearest.indices.max(by: { nearest[$0] < nearest[$1] }), nearest[far] > 1e-6 else { break }
            centres.append(pts[far])
            for i in pts.indices { nearest[i] = min(nearest[i], d2(pts[i], pts[far])) }
        }
        var counts = [Int](repeating: 0, count: centres.count)
        for _ in 0 ..< iterations {
            var sums = [(Double, Double, Double)](repeating: (0, 0, 0), count: centres.count)
            counts = [Int](repeating: 0, count: centres.count)
            for p in pts {
                var best = 0, bd = Double.infinity
                for (j, c) in centres.enumerated() { let d = d2(p, c); if d < bd { bd = d; best = j } }
                sums[best].0 += p.0; sums[best].1 += p.1; sums[best].2 += p.2
                counts[best] += 1
            }
            for j in centres.indices where counts[j] > 0 {
                let n = Double(counts[j])
                centres[j] = (sums[j].0 / n, sums[j].1 / n, sums[j].2 / n)
            }
        }
        return centres.indices.filter { counts[$0] > 0 }.sorted { counts[$0] > counts[$1] }
            .map { Colour.pack(centres[$0].0, centres[$0].1, centres[$0].2) }
    }
}

// MARK: - shape, words, filters

enum Shape: String, CaseIterable, Codable, Sendable {
    case any, tall, portrait, square, wide

    var title: String { self == .any ? "Any shape" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// `ratio` is height ÷ width.
    static func of(ratio: Double) -> Shape {
        switch ratio {
        case 1.6...: return .tall
        case 1.1 ..< 1.6: return .portrait
        case 0.9 ..< 1.1: return .square
        default: return .wide
        }
    }
}

/// A search typed with "-word" to leave out pins that mention that word.
struct SearchQuery: Sendable, Equatable {
    let text: String
    let excluded: [String]

    init(_ raw: String) {
        var keep: [String] = [], out: [String] = []
        for t in raw.split(whereSeparator: { $0.isWhitespace }) {
            if t.hasPrefix("-"), t.count > 1 { out.append(t.dropFirst().lowercased()) } else { keep.append(String(t)) }
        }
        text = keep.joined(separator: " ")
        excluded = out
    }

    func allows(_ p: Pin) -> Bool {
        guard !excluded.isEmpty else { return true }
        let hay = (p.title + " " + p.about + " " + p.board + " " + p.link).lowercased()
        return !excluded.contains { hay.contains($0) }
    }
}

/// A guess from the words on a pin, since Pinterest's own "AI modified" label isn't in the replies the app gets.
enum LikelyAI {
    static let phrases = ["midjourney", "stable diffusion", "dall-e", "dalle", "ai generated", "ai-generated",
                          "generated by ai", "generated with ai", "made with ai", "ai art", "aiart", "#ai",
                          "leonardo.ai", "nightcafe", "ai image", "ai artwork", "ai illustration"]

    static func guess(_ p: Pin) -> Bool {
        let hay = " " + (p.title + " " + p.about).lowercased() + " "
        return phrases.contains { phrase in
            var from = hay.startIndex
            while let r = hay.range(of: phrase, range: from ..< hay.endIndex) {
                // whole words only, so "said" or "paint" never match "ai"
                let before = hay[hay.index(before: r.lowerBound)]
                let after = r.upperBound < hay.endIndex ? hay[r.upperBound] : " "
                if !before.isLetter, !after.isLetter { return true }
                from = r.upperBound
            }
            return false
        }
    }
}

/// What a grid leaves out: pins you hid, sites and people you muted, and the clean-feed switches.
struct FeedFilter: Sendable, Equatable {
    var hideVideos = false
    var hideAI = false
    var hiddenIDs: Set<String> = []
    var hiddenKeys: Set<String> = []
    var mutedDomains: Set<String> = []
    var mutedUsers: Set<String> = []
    var shape: Shape = .any
    var family: Colour.Family?
    var query: SearchQuery?

    func allows(_ p: Pin) -> Bool {
        if hiddenIDs.contains(p.id) || hiddenKeys.contains(p.imageKey) { return false }
        if hideVideos, p.isVideo { return false }
        if hideAI, LikelyAI.guess(p) { return false }
        if !p.domain.isEmpty, mutedDomains.contains(p.domain) { return false }
        if !p.user.isEmpty, mutedUsers.contains(p.user.lowercased()) { return false }
        if shape != .any, Shape.of(ratio: p.rawRatio) != shape { return false }
        if let f = family { guard let c = p.color, Colour.family(c) == f else { return false } }
        if let q = query, !q.allows(p) { return false }
        return true
    }
}

// MARK: - recent searches

struct RecentList: Codable, Equatable, Sendable {
    private(set) var items: [String] = []
    var cap = 15

    init(_ items: [String] = [], cap: Int = 15) { self.cap = cap; self.items = Array(items.prefix(cap)) }

    mutating func add(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        items.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame }
        items.insert(t, at: 0)
        if items.count > cap { items.removeLast(items.count - cap) }
    }

    mutating func remove(_ q: String) { items.removeAll { $0.caseInsensitiveCompare(q) == .orderedSame } }
    mutating func clear() { items.removeAll() }

    /// Recent searches containing what's typed so far (all of them when nothing is typed).
    func matching(_ typed: String) -> [String] {
        let t = typed.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? items : items.filter { $0.range(of: t, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

// MARK: - look-alikes

/// Difference hashes: 64 bits from a 9×8 greyscale thumbnail; pictures within a few bits look the same.
enum DHash {
    /// `gray` is 9 wide × 8 high, row by row.
    static func hash(_ gray: [UInt8]) -> UInt64 {
        guard gray.count >= 72 else { return 0 }
        var h: UInt64 = 0
        for y in 0 ..< 8 {
            for x in 0 ..< 8 {
                h <<= 1
                if gray[y * 9 + x] > gray[y * 9 + x + 1] { h |= 1 }
            }
        }
        return h
    }

    static func distance(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }

    /// Groups of two or more ids whose hashes are within `within` bits (chained: A~B and B~C groups all three).
    static func groups(_ items: [(id: String, hash: UInt64)], within: Int = 6) -> [[String]] {
        var parent = Array(items.indices)
        func root(_ i: Int) -> Int {
            var i = i
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        for i in items.indices {
            for j in (i + 1) ..< items.count where distance(items[i].hash, items[j].hash) <= within {
                let a = root(i), b = root(j)
                if a != b { parent[b] = a }
            }
        }
        var byRoot: [Int: [String]] = [:]
        var order: [Int] = []
        for i in items.indices {
            let r = root(i)
            if byRoot[r] == nil { order.append(r) }
            byRoot[r, default: []].append(items[i].id)
        }
        return order.compactMap { byRoot[$0] }.filter { $0.count > 1 }
    }
}

// MARK: - smart boards, notes, mixing, sampling

/// A saved filter over the pins you've saved ("a smart board"): words, colour, shape, videos, stars.
struct SmartRule: Codable, Equatable, Sendable {
    var name: String
    var words = ""
    var family: Colour.Family?
    var shape: Shape = .any
    var videosOnly = false
    var minStars = 0

    var summary: String {
        var bits: [String] = []
        if !words.isEmpty { bits.append("“\(words)”") }
        if let f = family { bits.append(f.title) }
        if shape != .any { bits.append(shape.title) }
        if videosOnly { bits.append("Videos") }
        if minStars > 0 { bits.append(String(repeating: "★", count: minStars) + "+") }
        return bits.isEmpty ? "Everything you've saved" : bits.joined(separator: " · ")
    }

    func matches(_ p: Pin, stars: Int = 0, note: String = "", text: String = "") -> Bool {
        if videosOnly, !p.isVideo { return false }
        if stars < minStars { return false }
        if shape != .any, Shape.of(ratio: p.rawRatio) != shape { return false }
        if let f = family { guard let c = p.color, Colour.family(c) == f else { return false } }
        let w = words.trimmingCharacters(in: .whitespaces).lowercased()
        if !w.isEmpty {
            let hay = (p.title + " " + p.about + " " + p.board + " " + note + " " + text).lowercased()
            let q = SearchQuery(w)
            for term in q.text.split(separator: " ") where !hay.contains(term) { return false }
            if !q.allows(p) { return false }
        }
        return true
    }
}

/// A private note and a 1–5 star rating for a pin.
struct PinNote: Codable, Equatable, Sendable {
    var text = ""
    var stars = 0
    var isEmpty: Bool { text.isEmpty && stars == 0 }
}

enum Mix {
    /// Pins related to several pins at once: those that turn up for more than one come first, then the rest taken
    /// in turn from each list. Duplicates (by picture) and `excluding` are left out.
    static func shared(_ lists: [[Pin]], excluding: Set<String> = []) -> [Pin] {
        var hits: [String: Int] = [:]
        for l in lists {
            var seen = Set<String>()
            for p in l where seen.insert(p.imageKey).inserted { hits[p.imageKey, default: 0] += 1 }
        }
        var out: [Pin] = [], used = excluding
        for l in lists { for p in l where (hits[p.imageKey] ?? 0) > 1 && used.insert(p.imageKey).inserted { out.append(p) } }
        let longest = lists.map(\.count).max() ?? 0
        for i in 0 ..< longest {
            for l in lists where i < l.count && used.insert(l[i].imageKey).inserted { out.append(l[i]) }
        }
        return out
    }
}

enum Sample {
    /// `count` items in a shuffled order that's the same for the same seed.
    static func pick<T>(_ items: [T], count: Int, seed: UInt64) -> [T] {
        var state = seed &+ 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            state = state &+ 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        var a = items
        if a.count > 1 {
            for i in stride(from: a.count - 1, to: 0, by: -1) {
                let j = Int(next() % UInt64(i + 1))
                a.swapAt(i, j)
            }
        }
        return Array(a.prefix(max(0, count)))
    }
}
