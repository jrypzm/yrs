// Pearl. Reads what a FLAC or MP3 file says about itself, touching only the few bytes that say it.
import Foundation

struct Tags {
    var title = "", artist = "", album = "", year = "", number = 0
    var secs = 0.0, rate = 0.0, bits = 0
    var art: Data?

    /// nil when the file is not one of the two, or has nothing to read.
    static func read(_ path: String, art: Bool) -> Tags? {
        guard let f = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? f.close() }
        guard let head = f.take(10), head.count == 10 else { return nil }
        if head.starts(with: Array("ID3".utf8)) {
            let end = 10 + sync(head, 6)
            var t = id3(f, head, end, art: art)
            // some FLAC files wear an ID3 tag in front
            f.go(end)
            if f.take(4).map({ $0.elementsEqual(Array("fLaC".utf8)) }) == true, let x = flac(f, end + 4, art: art) { return x }
            if t.title.isEmpty, t.artist.isEmpty, t.art == nil, !art { t = Tags() }
            return t
        }
        if head.starts(with: Array("fLaC".utf8)) { return flac(f, 4, art: art) }
        return nil
    }

    // ---------- FLAC ----------

    private static func flac(_ f: FileHandle, _ from: Int, art: Bool) -> Tags? {
        var t = Tags(), at = from, last = false, front = false
        while !last {
            f.go(at)
            guard let h = f.take(4), h.count == 4 else { break }
            last = h[0] & 0x80 != 0
            let kind = h[0] & 0x7F, size = Int(h[1]) << 16 | Int(h[2]) << 8 | Int(h[3])
            at += 4 + size
            switch kind {
            case 0:
                guard let d = f.take(size), d.count >= 18 else { return nil }
                let rate = Int(d[10]) << 12 | Int(d[11]) << 4 | Int(d[12]) >> 4
                t.rate = Double(rate)
                t.bits = (Int(d[12] & 1) << 4 | Int(d[13]) >> 4) + 1
                let n = Int(d[13] & 15) << 32 | Int(d[14]) << 24 | Int(d[15]) << 16 | Int(d[16]) << 8 | Int(d[17])
                if rate > 0 { t.secs = Double(n) / Double(rate) }
            case 4 where !art:
                guard size < 4_000_000, let d = f.take(size) else { continue }
                comments(d, &t)
            case 6 where art && !front:
                guard size < 40_000_000, let d = f.take(size) else { continue }
                var i = 0
                func n() -> Int? {
                    guard i + 4 <= d.count else { return nil }
                    defer { i += 4 }
                    return Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3])
                }
                guard let type = n(), let mime = n() else { continue }
                i += mime
                guard let words = n() else { continue }
                i += words + 16
                guard let long = n(), long > 0, i + long <= d.count else { continue }
                // the front cover if it says so, else the first picture there is
                if type == 3 || t.art == nil { t.art = Data(d[i..<(i + long)]) }
                front = type == 3
            default: break
            }
        }
        return t.rate > 0 ? t : nil
    }

    private static func comments(_ d: [UInt8], _ t: inout Tags) {
        var i = 0
        func n() -> Int? {
            guard i + 4 <= d.count else { return nil }
            defer { i += 4 }
            return Int(d[i]) | Int(d[i + 1]) << 8 | Int(d[i + 2]) << 16 | Int(d[i + 3]) << 24
        }
        guard let vendor = n(), i + vendor <= d.count else { return }
        i += vendor
        guard let count = n() else { return }
        for _ in 0..<min(count, 10_000) {
            guard let long = n(), i + long <= d.count else { return }
            let s = String(decoding: d[i..<(i + long)], as: UTF8.self)
            i += long
            guard let eq = s.firstIndex(of: "=") else { continue }
            t.put(String(s[..<eq]).uppercased(), String(s[s.index(after: eq)...]))
        }
    }

    private mutating func put(_ key: String, _ raw: String) {
        let v = raw.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.controlCharacters))
        if v.isEmpty { return }
        switch key {
        case "TITLE", "TIT2", "TT2": if title.isEmpty { title = v }
        case "ARTIST", "TPE1", "TP1": artist = artist.isEmpty ? v : artist + ", " + v
        case "ALBUM", "TALB", "TAL": if album.isEmpty { album = v }
        case "DATE", "YEAR", "TYER", "TDRC", "TYE": if year.isEmpty { year = String(v.prefix(4)) }
        case "TRACKNUMBER", "TRCK", "TRK": number = Int(v.prefix { $0.isNumber }) ?? 0
        default: break
        }
    }

    // ---------- MP3 ----------

    private static func sync(_ d: [UInt8], _ i: Int) -> Int { Int(d[i] & 127) << 21 | Int(d[i + 1] & 127) << 14 | Int(d[i + 2] & 127) << 7 | Int(d[i + 3] & 127) }

    private static func id3(_ f: FileHandle, _ head: [UInt8], _ end: Int, art: Bool) -> Tags {
        var t = Tags()
        let version = head[3], old = version == 2
        guard (2...4).contains(version) else { return t }
        var body: [UInt8]? = nil                 // only for tags that were "unsynchronised" as a whole
        if head[5] & 0x80 != 0, version < 4, end < 40_000_000 { f.go(10); body = f.take(end - 10).map(resync) }
        var at = 10, front = false
        func take(_ n: Int) -> [UInt8]? {
            defer { at += n }
            guard n >= 0 else { return nil }
            if let b = body { return at - 10 + n <= b.count ? Array(b[(at - 10)..<(at - 10 + n)]) : nil }
            f.go(at)
            return f.take(n).flatMap { $0.count == n ? $0 : nil }
        }
        if head[5] & 0x40 != 0, !old, let x = take(4) {
            at += version == 4 ? sync(x, 0) - 4 : Int(x[0]) << 24 | Int(x[1]) << 16 | Int(x[2]) << 8 | Int(x[3])
        }
        while at < end, let h = take(old ? 6 : 10), h[0] != 0 {
            let id = String(decoding: h[..<(old ? 3 : 4)], as: UTF8.self)
            let size = old ? Int(h[3]) << 16 | Int(h[4]) << 8 | Int(h[5])
                : version == 4 ? sync(h, 4) : Int(h[4]) << 24 | Int(h[5]) << 16 | Int(h[6]) << 8 | Int(h[7])
            guard size > 0, at + size <= end else { break }
            let picture = id == "APIC" || id == "PIC"
            if picture ? (art && !front) : (!art && id.hasPrefix("T") && size < 100_000), var d = take(size) {
                if version == 4 {
                    if h[9] & 1 != 0 { d = Array(d.dropFirst(4)) }
                    if h[9] & 2 != 0 { d = resync(d) }
                }
                if picture {
                    guard let (type, data) = pic(d, old) else { continue }
                    if type == 3 || t.art == nil { t.art = data }
                    front = type == 3
                } else if let kind = d.first {
                    t.put(id, text(d[1...], kind).replacingOccurrences(of: "\0", with: ", "))
                }
            } else { if !(picture ? (art && !front) : (!art && id.hasPrefix("T") && size < 100_000)) { at += size } }
        }
        return t
    }

    private static func resync(_ d: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(d.count)
        for (i, b) in d.enumerated() where !(b == 0 && i > 0 && d[i - 1] == 0xFF) { out.append(b) }
        return out
    }

    private static func pic(_ d: [UInt8], _ old: Bool) -> (Int, Data)? {
        guard d.count > 12 else { return nil }
        let wide = d[0] == 1 || d[0] == 2
        var i = 1
        if old { i = 4 } else { while i < d.count, d[i] != 0 { i += 1 }; i += 1 }
        guard i < d.count else { return nil }
        let type = Int(d[i]); i += 1
        if wide { while i + 1 < d.count, d[i] != 0 || d[i + 1] != 0 { i += 2 }; i += 2 } else { while i < d.count, d[i] != 0 { i += 1 }; i += 1 }
        return i < d.count ? (type, Data(d[i...])) : nil
    }

    private static func text(_ d: ArraySlice<UInt8>, _ kind: UInt8) -> String {
        var d = d
        if kind == 1 || kind == 2 {
            var big = kind == 2
            if d.count >= 2 {
                let a = d[d.startIndex], b = d[d.startIndex + 1]
                if a == 0xFF, b == 0xFE { big = false; d = d.dropFirst(2) } else if a == 0xFE, b == 0xFF { big = true; d = d.dropFirst(2) }
            }
            var u: [UInt16] = [], i = d.startIndex
            while i + 1 < d.endIndex { u.append(big ? UInt16(d[i]) << 8 | UInt16(d[i + 1]) : UInt16(d[i + 1]) << 8 | UInt16(d[i])); i += 2 }
            while u.last == 0 { u.removeLast() }
            return String(decoding: u.filter { $0 != 0xFEFF }, as: UTF16.self)
        }
        while d.last == 0 { d = d.dropLast() }
        if let s = String(bytes: d, encoding: .utf8) { return s }
        return String(bytes: d, encoding: .windowsCP1252) ?? String(d.map { Character(UnicodeScalar($0)) })
    }
}

private extension FileHandle {
    func go(_ at: Int) { try? seek(toOffset: UInt64(max(0, at))) }
    func take(_ n: Int) -> [UInt8]? { (try? read(upToCount: n)).flatMap { $0 }.map { [UInt8]($0) } }
}
