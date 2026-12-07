// The songs: every audio file in the app's own folder (Files app: On My iPhone > yrs. music).
// Read once, on a background queue, and remembered; next time only new or changed files are read.

import AudioToolbox
import AVFoundation
import ImageIO
import UIKit

struct Track: Codable, Equatable {
    /// Relative to the app's Documents folder, so it survives app updates.
    var path: String
    var title: String
    var artist: String
    var album: String
    var secs: Double
    var mtime: Double
}

final class Library {
    static let shared = Library()
    static let changed = Notification.Name("yrs.library")
    static let lovedChanged = Notification.Name("yrs.loved")
    static let kinds: Set<String> = ["mp3", "m4a", "m4b", "mp4", "aac", "wav", "aif", "aiff", "aifc", "caf", "flac", "alac"]

    enum Sort: Int { case recent, title }

    private(set) var tracks: [Track] = []
    private(set) var scanning = false
    private(set) var sort: Sort
    private(set) var loved: Set<String>
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private let work = DispatchQueue(label: "yrs.library", qos: .utility)
    private var again = false

    private var cacheURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("library.json")
    }

    init() {
        sort = Sort(rawValue: UserDefaults.standard.integer(forKey: "sort")) ?? .recent
        loved = Set(UserDefaults.standard.stringArray(forKey: "loved") ?? [])
        ensureVisible()
        if let d = try? Data(contentsOf: cacheURL), let t = try? JSONDecoder().decode([Track].self, from: d) {
            set(t)
        }
    }

    func url(_ t: Track) -> URL { docs.appendingPathComponent(t.path) }

    /// Makes the app's folder appear in Files (On My iPhone → music) straight away. iOS only lists
    /// an app there once its folder isn't empty, so on the first launch — when there are no songs
    /// yet — we drop in a short note explaining how to add music. The scanner ignores .txt, and the
    /// note can be deleted. Once there's anything in the folder this does nothing.
    private func ensureVisible() {
        let fm = FileManager.default
        let items = ((try? fm.contentsOfDirectory(atPath: docs.path)) ?? []).filter { !$0.hasPrefix(".") }
        guard items.isEmpty else { return }
        let note = """
        Put your music in this folder.

        Drop audio files — or whole folders of them — in here from a Mac (Finder), AirDrop, \
        LocalSend, or iCloud Drive. You can add many at once; they do not go in one by one.

        yrs. music plays everything in this folder and picks up new songs each time you open it.

        (You can delete this note.)
        """
        try? note.data(using: .utf8)?.write(to: docs.appendingPathComponent("How to add music.txt"))
    }

    // MARK: sort

    func setSort(_ s: Sort) {
        guard s != sort else { return }
        sort = s
        UserDefaults.standard.set(s.rawValue, forKey: "sort")
        tracks = Library.sorted(tracks, by: s)
        NotificationCenter.default.post(name: Library.changed, object: nil)
    }

    private static func sorted(_ t: [Track], by s: Sort) -> [Track] {
        switch s {
        case .recent: return t.sorted { $0.mtime > $1.mtime }
        case .title: return t.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }

    private func set(_ t: [Track]) {
        tracks = Library.sorted(t, by: sort)
    }

    // MARK: loved

    func isLoved(_ path: String) -> Bool { loved.contains(path) }

    func toggleLoved(_ path: String) {
        if loved.contains(path) { loved.remove(path) } else { loved.insert(path) }
        UserDefaults.standard.set(Array(loved), forKey: "loved")
        NotificationCenter.default.post(name: Library.lovedChanged, object: nil)
    }

    var lovedTracks: [Track] { tracks.filter { loved.contains($0.path) } }

    // MARK: scanning

    func scan() {
        if scanning { again = true; return }
        scanning = true
        let known = Dictionary(tracks.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        let docs = self.docs
        work.async {
            let found = Library.walk(docs, known: known)
            if let d = try? JSONEncoder().encode(found) { try? d.write(to: self.cacheURL, options: .atomic) }
            DispatchQueue.main.async {
                self.set(found)
                // forget loved songs whose files are gone, so the set can't grow forever
                let have = Set(found.map { $0.path })
                let kept = self.loved.intersection(have)
                if kept != self.loved { self.loved = kept; UserDefaults.standard.set(Array(kept), forKey: "loved") }
                self.scanning = false
                Library.giveBack()
                NotificationCenter.default.post(name: Library.changed, object: nil)
                if self.again { self.again = false; self.scan() }
            }
        }
    }

    private static func walk(_ docs: URL, known: [String: Track]) -> [Track] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let base = docs.standardizedFileURL.resolvingSymlinksInPath().path
        var found: [Track] = []
        guard let e = FileManager.default.enumerator(at: docs, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [] }
        for case let u as URL in e {
            guard kinds.contains(u.pathExtension.lowercased()) else { continue }
            let v = try? u.resourceValues(forKeys: Set(keys))
            guard v?.isRegularFile == true else { continue }
            let full = u.standardizedFileURL.resolvingSymlinksInPath().path
            guard full.hasPrefix(base + "/") else { continue }
            let rel = String(full.dropFirst(base.count + 1))
            let m = v?.contentModificationDate?.timeIntervalSince1970 ?? 0
            if let t = known[rel], t.mtime == m { found.append(t); continue }
            if let t = autoreleasepool(invoking: { read(u, rel: rel, mtime: m) }) { found.append(t) }
        }
        return found
    }

    /// Title, artist, album and length from the file's tags; the file name and folder otherwise.
    /// Read with AudioToolbox's small AudioFile API, not AVFoundation, which would build large
    /// caches for nothing. A file iOS can't open as audio isn't listed.
    private static func read(_ u: URL, rel: String, mtime: Double) -> Track? {
        guard let f = open(u) else { return nil }
        defer { AudioFileClose(f) }
        var secs: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        AudioFileGetProperty(f, kAudioFilePropertyEstimatedDuration, &size, &secs)
        guard secs.isFinite, secs > 0 else { return nil }
        var title = u.deletingPathExtension().lastPathComponent
        var artist = "", album = ""
        var dict: Unmanaged<CFDictionary>?
        size = UInt32(MemoryLayout<Unmanaged<CFDictionary>?>.size)
        if AudioFileGetProperty(f, kAudioFilePropertyInfoDictionary, &size, &dict) == noErr,
           let d = dict?.takeRetainedValue() as? [String: Any] {
            let get = { (k: String) in (d[k] as? String)?.trimmingCharacters(in: .whitespaces) ?? "" }
            if !get(kAFInfoDictionary_Title).isEmpty { title = get(kAFInfoDictionary_Title) }
            artist = get(kAFInfoDictionary_Artist)
            album = get(kAFInfoDictionary_Album)
        }
        if album.isEmpty, rel.contains("/") { album = u.deletingLastPathComponent().lastPathComponent }
        return Track(path: rel, title: title, artist: artist, album: album, secs: secs, mtime: mtime)
    }

    private static func open(_ u: URL) -> AudioFileID? {
        var f: AudioFileID?
        return AudioFileOpenURL(u as CFURL, .readPermission, 0, &f) == noErr ? f : nil
    }

    private static let folderCovers = ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "Cover.jpg", "Folder.jpg", "front.jpg"]

    /// The cover, shrunk to `px` on its longest side: from the file's tag, a cover image in its
    /// folder, or — for files AudioToolbox can't read art from (FLAC, some MP3s) — AVFoundation.
    static func cover(_ u: URL, px: CGFloat) -> UIImage? {
        var data: Data?
        if let f = open(u) {
            var art: Unmanaged<CFData>?
            var size = UInt32(MemoryLayout<Unmanaged<CFData>?>.size)
            if AudioFileGetProperty(f, kAudioFilePropertyAlbumArtwork, &size, &art) == noErr, let d = art?.takeRetainedValue() {
                data = d as Data
            }
            AudioFileClose(f)
        }
        if data == nil {
            let dir = u.deletingLastPathComponent()
            for n in folderCovers {
                if let d = try? Data(contentsOf: dir.appendingPathComponent(n)) { data = d; break }
            }
        }
        if data == nil {
            // AVFoundation reads art from more files. Reached only when a cover is actually shown,
            // so the heavier framework never touches the fast library scan.
            let asset = AVURLAsset(url: u)
            for item in asset.commonMetadata where item.commonKey == .commonKeyArtwork {
                if let d = item.dataValue { data = d; break }
            }
        }
        guard let d = data, let src = CGImageSourceCreateWithData(d as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: px,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// A plain tile with the song's first letter, for the lock screen when there's no cover.
    static func letterCover(_ title: String, px: CGFloat) -> UIImage {
        let side = max(px, 1)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            UIColor(white: 0.08, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            let s = String(title.prefix(1)).uppercased() as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: side * 0.42, weight: .bold),
                .foregroundColor: UIColor(white: 0.25, alpha: 1),
            ]
            let b = s.size(withAttributes: attrs)
            s.draw(at: CGPoint(x: (side - b.width) / 2, y: (side - b.height) / 2), withAttributes: attrs)
        }
    }

    // MARK: list thumbnails (small covers, read off the main thread and remembered)

    private static let thumbCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>(); c.countLimit = 400; return c
    }()
    private static let noArt = NSCache<NSString, NSNumber>()
    /// A few covers decode at once (not one at a time), at interactive priority, so the list fills
    /// quickly while you scroll — but the count is capped low so an older phone like the 6s stays cool.
    private static let thumbOps: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 3
        q.qualityOfService = .userInitiated
        return q
    }()
    /// Requests in flight, so the same cover is never decoded twice (e.g. prefetch + display at once).
    private static var waiting: [NSString: [(UIImage?) -> Void]] = [:]
    private static let waitLock = NSLock()

    /// A small cover for a list row. A cached hit comes back on the main thread right away; a miss is
    /// decoded on the thumbnail queue (a few at a time) and the result — image or "this file has no
    /// art" — is remembered, and duplicate requests for the same cover share a single decode.
    static func thumb(for t: Track, px: CGFloat, done: @escaping (UIImage?) -> Void) {
        let key = "\(t.path)|\(Int(t.mtime))" as NSString
        if let img = thumbCache.object(forKey: key) { done(img); return }
        if noArt.object(forKey: key) != nil { done(nil); return }
        let url = Library.shared.url(t)
        waitLock.lock()
        if waiting[key] != nil { waiting[key]?.append(done); waitLock.unlock(); return }
        waiting[key] = [done]
        waitLock.unlock()
        thumbOps.addOperation {
            let img = cover(url, px: px)
            DispatchQueue.main.async {
                if let img = img { thumbCache.setObject(img, forKey: key) } else { noArt.setObject(1, forKey: key) }
                waitLock.lock(); let cbs = waiting[key] ?? []; waiting[key] = nil; waitLock.unlock()
                for cb in cbs { cb(img) }
            }
        }
    }

    /// Gives memory that was freed back to iOS, so it stops counting against the app.
    static func giveBack() {
        malloc_zone_pressure_relief(nil, 0)
    }

    /// Copies songs or whole folders picked in the Files app into the library.
    /// Calls back with the path of the first song added.
    func importItems(_ urls: [URL], done: ((String?) -> Void)? = nil) {
        let docs = self.docs
        work.async {
            var first: String?
            let fm = FileManager.default
            let inbox = docs.appendingPathComponent("Inbox")
            for u in urls {
                let scoped = u.startAccessingSecurityScopedResource()
                defer { if scoped { u.stopAccessingSecurityScopedResource() } }
                // a file already inside our folder (opened from Files "in place") stays where it is
                if u.standardizedFileURL.path.hasPrefix(docs.standardizedFileURL.path + "/"), !u.path.hasPrefix(inbox.path) { continue }
                var dest = docs.appendingPathComponent(u.lastPathComponent)
                var n = 2
                while fm.fileExists(atPath: dest.path) {
                    let stem = u.deletingPathExtension().lastPathComponent
                    let ext = u.pathExtension
                    dest = docs.appendingPathComponent(ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)")
                    n += 1
                }
                if u.path.hasPrefix(inbox.path) { try? fm.moveItem(at: u, to: dest) } else { try? fm.copyItem(at: u, to: dest) }
                if first == nil, Library.kinds.contains(dest.pathExtension.lowercased()) { first = dest.lastPathComponent }
            }
            DispatchQueue.main.async {
                self.scan()
                if let done = done {
                    // wait for the scan that includes the new songs
                    var token: NSObjectProtocol?
                    token = NotificationCenter.default.addObserver(forName: Library.changed, object: nil, queue: .main) { _ in
                        if let t = token { NotificationCenter.default.removeObserver(t) }
                        done(first)
                    }
                }
            }
        }
    }

    func delete(_ t: Track) {
        try? FileManager.default.removeItem(at: url(t))
        scan()
    }

    // MARK: auto-import from a watched folder (e.g. LocalSend's)

    private func watchedURL() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: "watchBookmark") else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    /// The name of the folder currently set to auto-import, if any (shown in the + menu).
    var watchedFolderName: String? { watchedURL()?.lastPathComponent }

    /// Remember a folder the user picked once; from now on its new songs come in by themselves.
    func setWatch(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: "watchBookmark")
        }
        importFromWatch()
    }

    func clearWatch() {
        UserDefaults.standard.removeObject(forKey: "watchBookmark")
        NotificationCenter.default.post(name: Library.changed, object: nil)
    }

    /// Copies any audio in the watched folder that isn't in the library yet, then rescans. Runs on
    /// every launch and every time the app comes to the front, so songs dropped into that folder
    /// (by LocalSend or anything else) show up on their own. Files are copied, never deleted from
    /// the source, and each is remembered so it's never brought in twice. With no folder set, just scans.
    func importFromWatch() {
        guard let folder = watchedURL() else { scan(); return }
        let docs = self.docs
        work.async {
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            var imported = Set(UserDefaults.standard.stringArray(forKey: "watchImported") ?? [])
            let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
            if let e = fm.enumerator(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
                for case let f as URL in e {
                    guard Library.kinds.contains(f.pathExtension.lowercased()) else { continue }
                    let v = try? f.resourceValues(forKeys: Set(keys))
                    guard v?.isRegularFile == true else { continue }
                    let key = "\(f.lastPathComponent)|\(v?.fileSize ?? 0)|\(Int(v?.contentModificationDate?.timeIntervalSince1970 ?? 0))"
                    if imported.contains(key) { continue }
                    // already have this exact song (same name and size)? just remember it, don't duplicate
                    let direct = docs.appendingPathComponent(f.lastPathComponent)
                    if let dv = try? direct.resourceValues(forKeys: [.fileSizeKey]), dv.fileSize == v?.fileSize {
                        imported.insert(key); continue
                    }
                    var dest = direct
                    var n = 2
                    while fm.fileExists(atPath: dest.path) {
                        let stem = f.deletingPathExtension().lastPathComponent
                        let ext = f.pathExtension
                        dest = docs.appendingPathComponent(ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)")
                        n += 1
                    }
                    if (try? fm.copyItem(at: f, to: dest)) != nil { imported.insert(key) }
                }
            }
            UserDefaults.standard.set(Array(imported), forKey: "watchImported")
            DispatchQueue.main.async { self.scan() }
        }
    }
}
