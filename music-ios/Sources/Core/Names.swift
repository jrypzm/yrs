// Pearl. Tidy names, on screen only: the files and their tags are never changed.
import Foundation

enum Names {
    /// Follows the "Clean song names" switch.
    static var clean = true

    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static let official = rx(#"\s*[(\[]\s*official(\s+(music|lyrics?|audio|video|hd|4k|visuali[sz]er))*\s*[)\]]"#)
    private static let dash = rx(#"\s+[-–—]\s+"#)
    private static let space = rx(#"\s{2,}"#)

    private static func cut(_ s: String) -> (String, String)? {
        guard s.contains(where: { $0 == "-" || $0 == "–" || $0 == "—" }),
              let m = dash.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s) else { return nil }
        return (String(s[..<r.lowerBound]), String(s[r.upperBound...]))
    }
    private static func swap(_ x: NSRegularExpression, _ s: String, _ by: String) -> String {
        x.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: by)
    }
    private static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Few rules, all careful: when one of them would leave nothing, the name stays as it was.
    static func title(_ raw: String, _ artist: String) -> String {
        var s = raw
        if raw.range(of: "official", options: .caseInsensitive) != nil { s = swap(official, raw, "") }
        s = trim(s)
        if s.isEmpty { return raw }
        let who = artist.isEmpty ? "" : Names.artist(artist)
        func same(_ a: String, _ b: String) -> Bool { !b.isEmpty && a.caseInsensitiveCompare(b) == .orderedSame }
        // "Tame Impala - Elephant" by Tame Impala is just "Elephant"; "X - X - Song" says X once
        while let (first, rest) = cut(s) {
            if rest.isBlank || !(same(first, who) || same(first, artist) || same(first, cut(rest)?.0 ?? "")) { break }
            s = rest
        }
        if cut(s) != nil { s = swap(dash, s, " – ") }
        if s.contains("  ") { s = swap(space, s, " ") }
        return quotes(s)
    }

    /// "SonySoundtracksVEVO" and "Sade - Topic" are channel names, not artists.
    static func artist(_ raw: String) -> String {
        var s = raw
        if s.hasSuffix(" - Topic") { s.removeLast(8) }
        if s.count > 5, s.hasSuffix("VEVO") { s.removeLast(4) }
        s = trim(s)
        return s.isEmpty ? raw : s
    }

    /// Straight quotes become the ones a printer would use.
    private static func quotes(_ s: String) -> String {
        guard s.contains("\"") || s.contains("'") else { return s }
        var out = "", last: Character?
        for c in s {
            let opens = last.map { $0.isWhitespace || "([{–—-/".contains($0) } ?? true
            out.append(c == "\"" ? (opens ? "“" : "”") : c == "'" ? "’" : c)
            last = c
        }
        return out
    }

    /// Lower case, no accents, no marks: "Beyoncé’s" and "beyonces" are the same word.
    static func plain(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var gap = false
        for u in s.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            // accents over Latin letters go; vowel signs of other scripts are part of the word and stay
            if (0x300...0x36F).contains(u.value) || u == "'" || u == "’" || u == "‘" || u == "`" { continue }
            let p = u.properties
            if p.isAlphabetic || p.numericType != nil || p.generalCategory == .nonspacingMark || p.generalCategory == .spacingMark {
                if gap, !out.isEmpty { out.append(" ") }
                gap = false
                out.append(u)
            } else { gap = true }
        }
        return String(out)
    }

    static func clock(_ secs: Double) -> String {
        let s = secs.isFinite ? max(0, Int(secs)) : 0
        func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
        return s >= 3600 ? "\(s / 3600):\(two(s / 60 % 60)):\(two(s % 60))" : "\(s / 60):\(two(s % 60))"
    }

    static func count(_ n: Int) -> String {
        var s = "\(n)", i = s.count - 3
        while i > 0 { s.insert(",", at: s.index(s.startIndex, offsetBy: i)); i -= 3 }
        return s
    }
    static func songs(_ n: Int) -> String { n == 1 ? "1 song" : "\(count(n)) songs" }

    static func khz(_ rate: Double) -> String {
        let k = rate / 1000
        return abs(k - k.rounded()) < 0.05 ? "\(Int(k.rounded())) KHZ" : "\(Double(Int((k * 10).rounded())) / 10) KHZ"
    }
}

/// Folders with the most songs first. What lies inside a folder that is on is counted there, not listed again.
enum Folders {
    static func show(_ found: [String: Int], on: Set<String>, own: String) -> [(String, Int)] {
        func covered(_ p: String) -> Bool { p == own || p.hasPrefix(own + "/") || on.contains { p.hasPrefix($0 + "/") } }
        return Set(found.keys).union(on).filter { !$0.isEmpty && !covered($0) }
            .map { p in (p, found.reduce(0) { $0 + ($1.key == p || (on.contains(p) && $1.key.hasPrefix(p + "/")) ? $1.value : 0) }) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.lowercased() < $1.0.lowercased() }
    }
    static func inside(_ found: [String: Int], _ path: String) -> Int {
        found.reduce(0) { $0 + ($1.key == path || $1.key.hasPrefix(path + "/") ? $1.value : 0) }
    }
}
