// Pearl. The songs. Read once and remembered; after that only new or changed files are opened. Files are never moved, copied or changed.
import AudioToolbox
import Foundation

enum Settings {
    private static let d = UserDefaults.standard
    private static func on(_ k: String) -> Bool { d.object(forKey: k) as? Bool ?? true }
    static var skipShort: Bool { get { on("skipShort") } set { d.set(newValue, forKey: "skipShort"); Library.shared.arrange() } }
    static var lookOnOpen: Bool { get { on("lookOnOpen") } set { d.set(newValue, forKey: "lookOnOpen") } }
    static var restart: Bool { get { on("restart") } set { d.set(newValue, forKey: "restart") } }
    static var colour: Bool { get { on("colour") } set { d.set(newValue, forKey: "colour") } }
    /// A boxed cover on black, and everything that still moves takes fewer steps.
    static var saver: Bool { get { d.bool(forKey: "saver") } set { d.set(newValue, forKey: "saver"); NotificationCenter.default.post(name: saverChanged, object: nil) } }
    static let saverChanged = Notification.Name("pearl.saver")
    static var clean: Bool { get { on("clean") } set { d.set(newValue, forKey: "clean"); Names.clean = newValue; Library.shared.renamed() } }
    static var folders: Set<String> {
        get { Set(d.stringArray(forKey: "folders") ?? [Places.own]) }
        set { d.set(newValue.sorted(), forKey: "folders"); Library.shared.scan() }
    }
    static var sort: Sort { get { Sort(rawValue: d.integer(forKey: "order")) ?? .title } set { d.set(newValue.rawValue, forKey: "order"); Library.shared.arrange() } }
    static var up: Bool { get { on("up") } set { d.set(newValue, forKey: "up"); Library.shared.arrange() } }
}

final class Library {
    static let shared = Library()
    static let changed = Notification.Name("pearl.library"), lovedChanged = Notification.Name("pearl.loved"), searched = Notification.Name("pearl.search")
    static let kinds: Set<String> = ["mp3", "m4a", "m4b", "mp4", "aac", "wav", "aif", "aiff", "aifc", "caf", "flac", "alac"]
    static let strangers: Set<String> = ["opus", "ogg", "oga", "webm", "wma", "ape", "wv"]

    /// The songs on screen, in the chosen order.
    private(set) var tracks: [Track] = []
    private(set) var byId: [String: Track] = [:]
    private var all: [Track] = []
    private(set) var loved: [String]
    private var lovedSet: Set<String>
    /// False until the first look at an empty library is done, so "No music yet" is never said too soon.
    private(set) var settled = false

    private let work = DispatchQueue(label: "pearl.library", qos: .utility)
    private var scanning = false, again = false
    private var afterScan: [() -> Void] = []
    private var broken: Set<String> = []            // only touched on `work`
    static let home: URL = {
        var u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Pearl", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
        return u
    }()
    private let file = Library.home.appendingPathComponent("songs")

    private init() {
        let d = UserDefaults.standard
        Names.clean = Settings.clean
        // hearts from the app before Pearl, which kept only a path inside its own folder
        if d.object(forKey: "hearts") == nil, let old = d.stringArray(forKey: "loved") { d.set(old.sorted().map { Places.own + "/" + $0 }, forKey: "hearts") }
        loved = d.stringArray(forKey: "hearts") ?? []
        lovedSet = Set(loved)
        ensureVisible()
        if let s = try? String(contentsOf: file, encoding: .utf8) { all = Track.read(s); keep(all.filter(wanted)); settled = !all.isEmpty }
    }

    private func wanted(_ t: Track) -> Bool { !(Settings.skipShort && t.secs < 30) }
    private func keep(_ t: [Track]) { tracks = t; byId = Dictionary(t.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
    private func tell() { NotificationCenter.default.post(name: Library.changed, object: nil) }

    /// iOS shows an app's folder in Files only once there is something in it.
    private func ensureVisible() {
        guard let u = Places.url(Places.own), ((try? FileManager.default.contentsOfDirectory(atPath: u.path)) ?? []).allSatisfy({ $0.hasPrefix(".") }) else { return }
        try? "Put songs, or whole folders of them, in here. Pearl finds them the next time you open it.\n".write(to: u.appendingPathComponent("Put music here.txt"), atomically: true, encoding: .utf8)
    }

    // ---------- order ----------

    func arrange() {
        let some = all, sort = Settings.sort, up = Settings.up
        work.async {
            let o = sort.order(some, up: up)
            try? Track.write(o).write(to: self.file, atomically: true, encoding: .utf8)
            DispatchQueue.main.async { self.all = o; self.keep(o.filter(self.wanted)); self.tell(); Player.shared.libraryChanged() }
        }
    }

    func renamed() { all = all.map { Track(line: Substring($0.line)) ?? $0 }; arrange() }

    // ---------- loved ----------

    func isLoved(_ t: Track) -> Bool { lovedSet.contains(t.id) }
    var lovedTracks: [Track] { loved.compactMap { byId[$0] } }
    func toggleLoved(_ t: Track) { setLoved(isLoved(t) ? loved.filter { $0 != t.id } : [t.id] + loved) }
    /// A new order for the ones on screen; hearts whose songs are away for now keep their place at the end.
    func reorderLoved(_ t: [Track]) { let ids = t.map(\.id), s = Set(ids); setLoved(ids + loved.filter { !s.contains($0) && byId[$0] == nil }) }
    private func setLoved(_ l: [String]) {
        loved = l; lovedSet = Set(l)
        UserDefaults.standard.set(l, forKey: "hearts")
        NotificationCenter.default.post(name: Library.lovedChanged, object: nil)
    }

    // ---------- reading ----------

    func scan(then: (() -> Void)? = nil) {
        if let t = then { afterScan.append(t) }
        if scanning { again = true; return }
        scanning = true
        Meter.hit("library walks")
        let known = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), sort = Settings.sort, up = Settings.up
        let on = Settings.folders
        let roots = on.filter { r in !on.contains { r != $0 && r.hasPrefix($0 + "/") } }
        work.async {
            var found: [Track] = [], soon = false
            self.rooms = [:]
            for r in roots {
                guard let u = Places.url(r), FileManager.default.isReadableFile(atPath: u.path) else { continue }
                soon = self.walk(r, u, known, &found) || soon
            }
            self.walked = Date()
            let same = found.count == known.count && found.allSatisfy { known[$0.id] === $0 }
            let o = same ? [] : sort.order(found, up: up)
            if !same { try? Track.write(o).write(to: self.file, atomically: true, encoding: .utf8) }
            DispatchQueue.main.async {
                let first = !self.settled
                self.settled = true
                self.scanning = false
                if !same { self.all = o; self.keep(o.filter(self.wanted)); Player.shared.libraryChanged() }
                if !same || first { self.tell() }
                if self.again { self.again = false; self.scan(); return }
                let done = self.afterScan; self.afterScan = []
                done.forEach { $0() }
                // something is still being copied in: look once more when it has landed
                if soon { DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.scan() } }
            }
        }
    }

    private var rooms: [String: Double] = [:], walked = Date.distantPast      // the folders of the last walk and when each was last changed; only touched on `work`
    /// The app was opened again. A folder says itself when something came or went, so as long as none does, no file has to be looked at.
    func glance() {
        work.async {
            let same = !self.rooms.isEmpty && Date().timeIntervalSince(self.walked) < 6 * 3600 && self.rooms.allSatisfy { Library.when($0.key) == $0.value }
            if !same { DispatchQueue.main.async { self.scan() } }
        }
    }
    private static func when(_ path: String) -> Double {
        var s = stat()
        return stat(path, &s) == 0 ? Double(s.st_mtimespec.tv_sec) + Double(s.st_mtimespec.tv_nsec) / 1e9 : -1
    }

    /// Returns true when a file is so fresh that it may still be on its way.
    private func walk(_ root: String, _ u: URL, _ known: [String: Track], _ found: inout [Track]) -> Bool {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey, .isDirectoryKey]
        rooms[u.path] = Library.when(u.path)
        guard let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return false }
        let base = Places.flat(u.path).count, now = Date().timeIntervalSince1970
        var soon = false
        for case let f as URL in e {
            autoreleasepool {
                if f.hasDirectoryPath { rooms[f.path] = Library.when(f.path); return }
                guard Library.kinds.contains(f.pathExtension.lowercased()), let v = try? f.resourceValues(forKeys: keys), v.isRegularFile == true else { return }
                let id = root + Places.flat(f.path).dropFirst(base), when = v.contentModificationDate?.timeIntervalSince1970 ?? 0, size = v.fileSize ?? 0
                if let t = known[id], t.changed == when, t.size == size { found.append(t); return }
                let mark = "\(id)|\(when)|\(size)"
                if broken.contains(mark) { return }
                if abs(now - when) < 3 { soon = true }
                if let t = Library.read(f, id, when, size) { found.append(t) } else if abs(now - when) > 60 { broken.insert(mark) }
            }
        }
        return soon
    }

    private static func open(_ u: URL) -> AudioFileID? {
        var f: AudioFileID?
        return AudioFileOpenURL(u as CFURL, .readPermission, 0, &f) == noErr ? f : nil
    }
    private static func number<T>(_ f: AudioFileID, _ p: AudioFilePropertyID, _ v: T) -> T {
        var v = v, size = UInt32(MemoryLayout<T>.size)
        AudioFileGetProperty(f, p, &size, &v)
        return v
    }

    /// Name, artist, album and length from the file. A file iOS can't open as music isn't listed.
    private static func read(_ u: URL, _ id: String, _ when: Double, _ size: Int) -> Track? {
        guard let f = open(u) else { return nil }
        defer { AudioFileClose(f) }
        var t = Tags.read(u.path, art: false) ?? Tags()
        if t.secs <= 0 { t.secs = number(f, kAudioFilePropertyEstimatedDuration, Float64(0)) }
        guard t.secs.isFinite, t.secs > 0 else { return nil }
        if t.title.isEmpty || t.artist.isEmpty {
            var d: Unmanaged<CFDictionary>?
            var s = UInt32(MemoryLayout<Unmanaged<CFDictionary>?>.size)
            if AudioFileGetProperty(f, kAudioFilePropertyInfoDictionary, &s, &d) == noErr, let d = d?.takeRetainedValue() as? [String: Any] {
                func get(_ k: String) -> String { (d[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
                if t.title.isEmpty { t.title = get(kAFInfoDictionary_Title) }
                if t.artist.isEmpty { t.artist = get(kAFInfoDictionary_Artist) }
                if t.album.isEmpty { t.album = get(kAFInfoDictionary_Album) }
                if t.year.isEmpty { t.year = String(get(kAFInfoDictionary_Year).prefix(4)) }
                if t.number == 0 { t.number = Int(get(kAFInfoDictionary_TrackNumber).prefix { $0.isNumber }) ?? 0 }
            }
        }
        let came = (try? u.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate?.timeIntervalSince1970 ?? when
        return Track(id: id, title: t.title, artist: t.artist, album: t.album, year: t.year, number: t.number, secs: t.secs, size: size, changed: when, added: came)
    }

    /// "FLAC · 16 BIT · 44.1 KHZ · 912 KBPS"
    static func quality(_ t: Track) -> String {
        var parts = [t.ext.uppercased()]
        guard let u = Places.url(t.id), let f = open(u) else { return parts[0] }
        defer { AudioFileClose(f) }
        let a = number(f, kAudioFilePropertyDataFormat, AudioStreamBasicDescription())
        var bits = Int(a.mBitsPerChannel), rate = a.mSampleRate
        if a.mFormatID == kAudioFormatAppleLossless { parts[0] = "ALAC"; bits = [1: 16, 2: 20, 3: 24, 4: 32][Int(a.mFormatFlags)] ?? 0 }
        else if t.ext == "m4a" { parts[0] = "AAC" }
        if t.ext == "flac", let g = Tags.read(u.path, art: false) { bits = g.bits; rate = g.rate }
        if bits > 0 { parts.append("\(bits) BIT") }
        if rate > 0 { parts.append(Names.khz(rate)) }
        var kbps = Int(number(f, kAudioFilePropertyBitRate, UInt32(0))) / 1000
        if kbps <= 0 || t.ext == "flac", t.secs > 0 { kbps = Int(Double(t.size) * 8 / t.secs / 1000) }
        if kbps > 0 { parts.append("\(Names.count(kbps)) KBPS") }
        return parts.joined(separator: " · ")
    }

    // ---------- the whole phone ----------

    struct Look { var running = true, name = "", number = 0, of = 0, found = 0; var fresh: Set<String> = [] }
    private(set) var look: Look?
    private var stop = false
    /// Folders with music, and how many songs lie right inside each.
    private(set) var folders = UserDefaults.standard.dictionary(forKey: "found") as? [String: Int] ?? [:]
    private(set) var unplayable = UserDefaults.standard.integer(forKey: "unplayable")

    func stopSearch() { stop = true }
    func searchPhone() {
        if look?.running == true { return }
        stop = false; look = Look()
        note()
        DispatchQueue.global(qos: .userInitiated).async {
            let places = Places.everywhere()
            var found: [String: Int] = [:], odd = 0
            for (n, p) in places.enumerated() {
                if self.stop { break }
                DispatchQueue.main.async { self.look?.name = p.name; self.look?.number = n + 1; self.look?.of = places.count; self.note() }
                guard let e = FileManager.default.enumerator(atPath: p.url.path) else { continue }
                while !self.stop, let f = e.nextObject() as? String {
                    autoreleasepool {
                        if f.lastPart.hasPrefix(".") { if e.fileAttributes?[.type] as? FileAttributeType == .typeDirectory { e.skipDescendants() }; return }
                        guard let dot = f.lastIndex(of: ".") else { return }
                        let x = f[f.index(after: dot)...].lowercased()
                        if Library.strangers.contains(x) { odd += 1; return }
                        guard Library.kinds.contains(x), e.fileAttributes?[.type] as? FileAttributeType == .typeRegular else { return }
                        // endless little sounds inside games are not music
                        guard (e.fileAttributes?[.size] as? Int ?? 0) > 200_000 else { return }
                        found[Places.gather(p.id + (f.contains("/") ? "/" + f.parent : "")), default: 0] += 1
                    }
                }
            }
            let whole = !self.stop
            DispatchQueue.main.async {
                let before = self.folders
                if !whole { found.merge(before) { a, _ in a } }
                self.folders = found; self.unplayable = odd
                UserDefaults.standard.set(found, forKey: "found"); UserDefaults.standard.set(odd, forKey: "unplayable")
                self.look = Look(running: false, found: max(0, found.values.reduce(0, +) - before.values.reduce(0, +)), fresh: Set(found.keys).subtracting(before.keys))
                self.note()
                self.scan()
            }
        }
    }
    private func note() { NotificationCenter.default.post(name: Library.searched, object: nil) }

    /// What is in the folders that are on, without searching anywhere else.
    func counted() -> [String: Int] {
        var c = folders.filter { k, _ in !Settings.folders.contains { k == $0 || k.hasPrefix($0 + "/") } }
        for t in all { c[Places.gather(t.folder), default: 0] += 1 }
        return c
    }

    // ---------- a song opened from another app ----------

    func take(_ u: URL, then: @escaping (Track) -> Void) {
        let docs = Places.url(Places.own)!, open = u.startAccessingSecurityScopedResource()
        work.async {
            defer { if open { u.stopAccessingSecurityScopedResource() } }
            var id = Places.id(u.path)
            if id == nil || id!.hasPrefix(Places.own + "/Inbox/") || !Library.playsFrom(id!) {
                var to = docs.appendingPathComponent(u.lastPathComponent), n = 2
                let stem = u.deletingPathExtension().lastPathComponent
                while FileManager.default.fileExists(atPath: to.path) {
                    // the very same song again: use the one that is here
                    if (try? to.resourceValues(forKeys: [.fileSizeKey]))?.fileSize == (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize { break }
                    to = docs.appendingPathComponent("\(stem) \(n).\(u.pathExtension)"); n += 1
                }
                if !FileManager.default.fileExists(atPath: to.path) { try? FileManager.default.copyItem(at: u, to: to) }
                if id?.hasPrefix(Places.own + "/Inbox/") == true { try? FileManager.default.removeItem(at: u) }
                id = Places.own + "/" + to.lastPathComponent
            }
            DispatchQueue.main.async { self.scan { if let t = self.all.first(where: { $0.id == id }) { then(t) } } }
        }
    }
    private static func playsFrom(_ id: String) -> Bool { Settings.folders.contains { id.hasPrefix($0 + "/") } }
}
