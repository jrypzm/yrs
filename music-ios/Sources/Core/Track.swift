// Pearl. A song, and the small file that remembers them all.
import Foundation

final class Track: Equatable {
    /// Where it is, in words that stay true when iOS moves an app's folder: see Places.
    let id: String
    let title: String, artist: String, album: String, year: String, number: Int
    let secs: Double, size: Int, changed: Double, added: Double

    init(id: String, title: String = "", artist: String = "", album: String = "", year: String = "", number: Int = 0,
         secs: Double = 0, size: Int = 0, changed: Double = 0, added: Double = 0) {
        self.id = id; self.title = title; self.artist = artist; self.album = album; self.year = year; self.number = number
        self.secs = secs; self.size = size; self.changed = changed; self.added = added
    }

    static func == (a: Track, b: Track) -> Bool { a.id == b.id }

    var file: String { id.lastPart }
    var folder: String { id.parent }
    var ext: String { let f = file; return f.lastIndex(of: ".").map { f[f.index(after: $0)...].lowercased() } ?? "" }
    var stem: String { let f = file; return f.lastIndex(of: ".").map { String(f[..<$0]) } ?? f }

    // never blank, worked out once
    private var tidy: (clean: Bool, name: String, who: String)?
    private func words() -> (clean: Bool, name: String, who: String) {
        if let t = tidy, t.clean == Names.clean { return t }
        let raw = title.isBlank ? stem : title
        let by = artist.isBlank ? "" : artist
        let t = (Names.clean, Names.clean ? Names.title(raw, by) : raw, by.isEmpty ? "Unknown artist" : Names.clean ? Names.artist(by) : by)
        tidy = t
        return t
    }
    var name: String { words().name }
    var who: String { words().who }

    /// What a search looks in: plain letters only.
    private(set) lazy var findName = Names.plain(name)
    private(set) lazy var find = Names.plain([name, title, artist, album, file].joined(separator: " "))

    /// Changes when the file does, so an old cover is never shown for a new file.
    var artKey: String { "\(id)|\(Int(changed))|\(size)" }

    // ---------- remembered as plain lines: thousands of songs are read back in a blink ----------

    private static let gap: Character = "\u{1}"
    var line: String {
        func c(_ s: String) -> String { s.contains { $0 == Track.gap || $0.isNewline } ? String(s.map { $0 == Track.gap || $0.isNewline ? " " : $0 }) : s }
        return [id, c(title), c(artist), c(album), c(year), "\(number)", "\(secs)", "\(size)", "\(changed)", "\(added)"].joined(separator: "\u{1}")
    }
    convenience init?(line: Substring) {
        let p = line.split(separator: Track.gap, omittingEmptySubsequences: false)
        guard p.count == 10, !p[0].isEmpty else { return nil }
        self.init(id: String(p[0]), title: String(p[1]), artist: String(p[2]), album: String(p[3]), year: String(p[4]), number: Int(p[5]) ?? 0,
                  secs: Double(p[6]) ?? 0, size: Int(p[7]) ?? 0, changed: Double(p[8]) ?? 0, added: Double(p[9]) ?? 0)
    }
    static func write(_ all: [Track]) -> String { all.lazy.map(\.line).joined(separator: "\n") }
    static func read(_ s: String) -> [Track] { s.split(separator: "\n").compactMap { Track(line: $0) } }
}

enum Sort: Int, CaseIterable {
    case title, artist, album, year, added
    var name: String { ["Title", "Artist", "Album", "Year", "Date added"][rawValue] }
    func words(up: Bool) -> String {
        self == .year || self == .added ? (up ? "Oldest first" : "Newest first") : (up ? "A to Z" : "Z to A")
    }
    func order(_ all: [Track], up: Bool) -> [Track] {
        func cmp(_ a: String, _ b: String) -> Int { a.compare(b, options: [.caseInsensitive, .diacriticInsensitive, .numeric]).rawValue }
        let keyed = all.map { t -> (Track, String) in
            switch self {
            case .artist: return (t, t.artist.isBlank ? "\u{10FFFF}" : t.who)
            case .album: return (t, t.album.isBlank ? "\u{10FFFF}" : t.album)
            default: return (t, "")
            }
        }
        let s = keyed.sorted { x, y in
            let a = x.0, b = y.0
            var c = 0
            switch self {
            case .title: break
            case .artist: c = cmp(x.1, y.1); if c == 0 { c = cmp(a.album, b.album) }; if c == 0 { c = a.number - b.number }
            case .album: c = cmp(x.1, y.1); if c == 0 { c = a.number - b.number }
            case .year: c = (Int(a.year.prefix(4)) ?? 0) - (Int(b.year.prefix(4)) ?? 0)
            case .added: c = a.added < b.added ? -1 : a.added > b.added ? 1 : 0
            }
            if c == 0 { c = cmp(a.name, b.name) }
            if c == 0 { return a.id < b.id }
            return up ? c < 0 : c > 0
        }
        return s.map(\.0)
    }
}

enum Search {
    /// Every word has to be somewhere, in any order; the closer the match, the higher it stands.
    static func run(_ q: String, in all: [Track]) -> [Track] {
        let text = Names.plain(q)
        if text.isEmpty { return [] }
        let words = text.split(separator: " ").map(String.init)
        var tier = [[Track]](repeating: [], count: 5)
        for t in all {
            guard words.allSatisfy({ t.find.contains($0) }) else { continue }
            let name = " " + t.findName, whole = " " + t.find
            let at = t.findName.hasPrefix(text) ? 0
                : name.contains(" " + text) ? 1
                : words.allSatisfy({ whole.contains(" " + $0) }) ? (name.contains(" " + words[0]) ? 2 : 3)
                : 4
            tier[at].append(t)
        }
        return tier.flatMap { $0 }
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
    var lastPart: String { lastIndex(of: "/").map { String(self[index(after: $0)...]) } ?? self }
    var parent: String { lastIndex(of: "/").map { String(self[..<$0]) } ?? "" }
}
