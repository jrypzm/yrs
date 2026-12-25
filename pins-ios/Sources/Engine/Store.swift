// What the app remembers on the phone (none of it leaves it): settings, pins you hid and sites or people you
// muted, recent searches, the board you last saved to, private notes and stars, the pins you've saved (for the
// "saved" dot, "In your boards", smart boards, Rediscover and Spotlight), smart boards, pinned boards, text read
// from pictures, and boards kept for offline.

import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

/// Writes happen one after another on this queue, so an older snapshot can never land after a newer one.
private let keptQueue = DispatchQueue(label: "yrs.pins.kept", qos: .utility)

/// A JSON file in Application Support (kept by iOS, unlike Caches). It's read off the main thread when warmed at
/// launch (or on first use, if that comes sooner), and written on a background queue: changes in a row are written
/// once, and everything pending is written when the app goes to the background.
@MainActor
final class Kept<T: Codable> {
    private let url: URL
    private let empty: T
    private var loaded: T?
    private var pending = false

    var value: T {
        get {
            if let v = loaded { return v }
            let v = Kept.read(url) ?? empty
            loaded = v
            return v
        }
        set { loaded = newValue; scheduleSave() }
    }

    init(_ name: String, _ empty: T) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent(name)
        self.empty = empty
        KeptFiles.flushers.append { [weak self] in self?.flush() }
    }

    nonisolated private static func read(_ u: URL) -> T? {
        (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// Reads and decodes the file in the background now, so the first use doesn't wait for it.
    func warm() {
        guard loaded == nil else { return }
        let u = url
        Task { [weak self] in
            let read = await Task.detached(priority: .userInitiated) { Sent(value: Kept.read(u)) }.value
            guard let self, self.loaded == nil else { return }
            self.loaded = read.value ?? self.empty
        }
    }

    private func scheduleSave() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.flush() }
    }

    func flush() {
        guard pending, let v = loaded else { return }
        pending = false
        let snapshot = Sent(value: v), u = url
        keptQueue.async {
            if let d = try? JSONEncoder().encode(snapshot.value) { try? d.write(to: u, options: .atomic) }
        }
    }
}

@MainActor
enum KeptFiles {
    fileprivate static var flushers: [() -> Void] = []

    /// Writes everything pending and waits for it (called when the app goes to the background).
    static func flushAll() {
        flushers.forEach { $0() }
        keptQueue.sync {}
    }

    /// Starts reading the bigger files at launch.
    static func warm() {
        Saved.warm()
        Notes.warm()
        Hidden.warm()
    }
}

// MARK: - settings

@MainActor
enum Prefs {
    static let changed = Notification.Name("yrs.prefs.changed")
    private static let d = UserDefaults.standard

    private static func flag(_ k: String) -> Bool { d.bool(forKey: "pref." + k) }
    private static func set(_ k: String, _ v: Any) {
        d.set(v, forKey: "pref." + k)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static var hideVideos: Bool { get { flag("hideVideos") } set { set("hideVideos", newValue) } }
    static var hideAI: Bool { get { flag("hideAI") } set { set("hideAI", newValue) } }
    /// Calm mode: no counts anywhere.
    static var calm: Bool { get { flag("calm") } set { set("calm", newValue) } }
    static var startMuted: Bool { get { flag("startMuted") } set { set("startMuted", newValue) } }
    /// Double-tap a tile in the grid to save it (off by default: it makes every single tap wait a moment).
    static var gridDoubleTap: Bool { get { flag("gridDoubleTap") } set { set("gridDoubleTap", newValue) } }
    /// 0 automatic (Low Power Mode or a hot phone), 1 always, 2 never.
    static var saver: Int { get { d.integer(forKey: "pref.saver") } set { set("saver", newValue) } }
    /// A short buzz on "saved" for iPhones whose Taptic Engine ignores the usual feedback (the 6s).
    static var oldTaptic: Bool { get { flag("oldTaptic") } set { set("oldTaptic", newValue) } }
    static var columns: Int {
        get { let c = d.integer(forKey: "pref.columns"); return c == 0 ? 2 : min(max(c, 2), 4) }
        set { set("columns", min(max(newValue, 2), 4)) }
    }
    /// The one-time "you can swipe this tile" nudge has been shown.
    /// The private 18+ section is switched on (after confirming you're an adult).
    static var privateSection: Bool { get { flag("privateSection") } set { set("privateSection", newValue) } }
    static var nudged: Bool { get { flag("nudged") } set { d.set(newValue, forKey: "pref.nudged") } }
}

// MARK: - hidden pins, muted sites and people

@MainActor
enum Hidden {
    static let changed = Notification.Name("yrs.hidden.changed")

    private struct Sets: Codable {
        var ids: [String] = []
        var keys: [String] = []
        var domains: [String] = []
        var users: [String] = []
    }
    private static let store = Kept("hidden.json", Sets())
    static func warm() { store.warm() }

    static var count: Int { store.value.ids.count }
    static var domains: [String] { store.value.domains }
    static var users: [String] { store.value.users }

    private static func post() { NotificationCenter.default.post(name: changed, object: nil) }

    static func hide(_ p: Pin) {
        var s = store.value
        s.ids.append(p.id); s.keys.append(p.imageKey)
        if s.ids.count > 5000 { s.ids.removeFirst(s.ids.count - 5000) }
        if s.keys.count > 5000 { s.keys.removeFirst(s.keys.count - 5000) }
        store.value = s
        post()
    }

    static func unhide(_ p: Pin) {
        store.value.ids.removeAll { $0 == p.id }
        store.value.keys.removeAll { $0 == p.imageKey }
        post()
    }

    static func mute(domain: String) {
        guard !domain.isEmpty, !store.value.domains.contains(domain) else { return }
        store.value.domains.append(domain); post()
    }

    static func mute(user: String) {
        let u = user.lowercased()
        guard !u.isEmpty, !store.value.users.contains(u) else { return }
        store.value.users.append(u); post()
    }

    static func unmute(domain: String) { store.value.domains.removeAll { $0 == domain }; post() }
    static func unmute(user: String) { store.value.users.removeAll { $0 == user.lowercased() }; post() }
    static func clearHidden() { store.value.ids = []; store.value.keys = []; post() }

    /// Everything a feed leaves out right now (hidden, muted and the clean-feed switches).
    static var filter: FeedFilter {
        var f = FeedFilter()
        f.hideVideos = Prefs.hideVideos
        f.hideAI = Prefs.hideAI
        f.hiddenIDs = Set(store.value.ids)
        f.hiddenKeys = Set(store.value.keys)
        f.mutedDomains = Set(store.value.domains)
        f.mutedUsers = Set(store.value.users)
        return f
    }
}

// MARK: - recent searches, last board

@MainActor
enum Recents {
    private static let store = Kept("recents.json", RecentList())
    static var items: [String] { store.value.items }
    static func add(_ q: String) { guard !PrivateMode.active else { return }; store.value.add(q) }
    static func remove(_ q: String) { store.value.remove(q) }
    static func clear() { store.value.clear() }
    static func matching(_ t: String) -> [String] { store.value.matching(t) }
}

@MainActor
enum LastBoard {
    private static let d = UserDefaults.standard
    static var current: Board? {
        guard let id = d.string(forKey: "last.board.id"), !id.isEmpty else { return nil }
        return Board(id: id, name: d.string(forKey: "last.board.name") ?? "your board")
    }
    static func set(_ b: Board) {
        d.set(b.id, forKey: "last.board.id")
        d.set(b.name, forKey: "last.board.name")
    }
}

// MARK: - notes and stars

@MainActor
enum Notes {
    static let changed = Notification.Name("yrs.notes.changed")
    private static let store = Kept("notes.json", [String: PinNote]())
    static func warm() { store.warm() }

    static func get(_ p: Pin) -> PinNote { store.value[p.imageKey] ?? PinNote() }
    static func stars(_ p: Pin) -> Int { store.value[p.imageKey]?.stars ?? 0 }

    static func set(_ p: Pin, _ n: PinNote) {
        store.value[p.imageKey] = n.isEmpty ? nil : n
        NotificationCenter.default.post(name: changed, object: nil)
    }
}

// MARK: - the pins you've saved

@MainActor
enum Saved {
    private struct Entry: Codable { var pin: Pin; var boards: [String]; var boardIDs: [String]; var seen: Date }
    private static let store = Kept("saved-v1.json", [String: Entry]())
    static let cap = 4000

    static var count: Int { store.value.count }
    static func warm() { store.warm() }

    /// Newest first (sorted once, until the next change).
    static var all: [Pin] {
        if let a = sortedCache { return a }
        let a = store.value.values.sorted { $0.seen > $1.seen }.map(\.pin)
        sortedCache = a
        return a
    }
    private static var sortedCache: [Pin]?
    static func contains(_ p: Pin) -> Bool { store.value[p.imageKey] != nil }
    static func pin(forKey k: String) -> Pin? { store.value[k]?.pin }
    static func boards(for p: Pin) -> [String] { store.value[p.imageKey]?.boards ?? [] }
    static func boardID(for p: Pin) -> String? { store.value[p.imageKey]?.boardIDs.first }

    /// Notes pins that are on your boards (from your board feeds, your saves, or a save made here).
    static func record(_ pins: [Pin], board: String? = nil, boardID: String? = nil) {
        // nothing seen in the private section is remembered here (or put in Spotlight)
        guard !pins.isEmpty, !PrivateMode.active else { return }
        var s = store.value
        var fresh: [Pin] = []
        let now = Date()
        for p in pins where !p.imageKey.isEmpty {
            var e = s[p.imageKey] ?? Entry(pin: p, boards: [], boardIDs: [], seen: now)
            if s[p.imageKey] == nil { fresh.append(p) }
            e.pin = p
            let name = board ?? (p.board.isEmpty ? nil : p.board)
            if let n = name, !e.boards.contains(n) { e.boards.append(n) }
            let bid = boardID ?? (p.boardID.isEmpty ? nil : p.boardID)
            if let b = bid, !e.boardIDs.contains(b) { e.boardIDs.append(b) }
            s[p.imageKey] = e
        }
        if s.count > cap {
            for (k, _) in s.sorted(by: { $0.value.seen < $1.value.seen }).prefix(s.count - cap) { s[k] = nil }
        }
        store.value = s
        sortedCache = nil
        Spotlight.index(fresh, boards: { boards(for: $0) })
    }

    static func forget(_ p: Pin) {
        store.value[p.imageKey] = nil
        sortedCache = nil
        Spotlight.remove(p.imageKey)
    }
}

/// Your saved pins in the iPhone's own search (swipe down on the Home Screen and type).
@MainActor
enum Spotlight {
    static func index(_ pins: [Pin], boards: (Pin) -> [String]) {
        guard !pins.isEmpty, CSSearchableIndex.isIndexingAvailable() else { return }
        let items = pins.prefix(400).map { p -> CSSearchableItem in
            let a = CSSearchableItemAttributeSet(contentType: UTType.image)
            a.title = p.title.isEmpty ? (p.board.isEmpty ? "Pin" : p.board) : p.title
            let where_ = boards(p).joined(separator: ", ")
            a.contentDescription = [where_.isEmpty ? nil : "In \(where_)", p.about.isEmpty ? nil : p.about].compactMap { $0 }.joined(separator: " · ")
            a.keywords = boards(p) + [p.domain].filter { !$0.isEmpty }
            return CSSearchableItem(uniqueIdentifier: p.imageKey, domainIdentifier: "saved", attributeSet: a)
        }
        CSSearchableIndex.default().indexSearchableItems(Array(items)) { _ in }
    }

    static func remove(_ key: String) {
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [key]) { _ in }
    }
}

// MARK: - smart boards, pinned boards, text read from pictures

@MainActor
enum SmartBoards {
    private static let store = Kept("smart-boards.json", [SmartRule]())
    static var rules: [SmartRule] { get { store.value } set { store.value = newValue } }

    static func pins(_ r: SmartRule) -> [Pin] {
        Saved.all.filter { p in
            let n = Notes.get(p)
            return r.matches(p, stars: n.stars, note: n.text, text: PictureText.get(p))
        }
    }
}

@MainActor
enum PinnedBoards {
    private static let d = UserDefaults.standard
    static var ids: [String] { d.stringArray(forKey: "pinned.boards") ?? [] }
    static func contains(_ b: Board) -> Bool { ids.contains(b.id) }
    static func toggle(_ b: Board) {
        var l = ids
        if let i = l.firstIndex(of: b.id) { l.remove(at: i) } else { l.insert(b.id, at: 0) }
        d.set(l, forKey: "pinned.boards")
    }
    /// Pinned boards first (in the order you pinned them), the rest as they were.
    static func order(_ boards: [Board]) -> [Board] {
        let p = ids
        let pinned = p.compactMap { id in boards.first { $0.id == id } }
        return pinned + boards.filter { !p.contains($0.id) }
    }
}

@MainActor
enum PictureText {
    private static let store = Kept("picture-text.json", [String: String]())
    static func get(_ p: Pin) -> String { store.value[p.imageKey] ?? "" }
    static func has(_ p: Pin) -> Bool { store.value[p.imageKey] != nil }
    static func set(_ p: Pin, _ t: String) { store.value[p.imageKey] = t }
}

// MARK: - boards kept for offline

/// A board's pins and picture files, kept in Application Support so they survive cache trimming.
final class Offline: @unchecked Sendable {
    static let shared = Offline()

    private let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("offline", isDirectory: true)
        try? FileManager.default.createDirectory(at: d.appendingPathComponent("img", isDirectory: true), withIntermediateDirectories: true)
        return d
    }()

    private func listURL(_ boardID: String) -> URL { dir.appendingPathComponent("board-\(boardID).json") }

    func imageURL(_ url: String) -> URL {
        var h: UInt64 = 14695981039346656037
        for b in url.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return dir.appendingPathComponent("img", isDirectory: true).appendingPathComponent(String(h, radix: 16))
    }

    /// The kept bytes of a picture, if any board kept it.
    func data(_ url: String) -> Data? { try? Data(contentsOf: imageURL(url), options: .mappedIfSafe) }

    func isKept(_ boardID: String) -> Bool { FileManager.default.fileExists(atPath: listURL(boardID).path) }

    func pins(_ boardID: String) -> [Pin]? {
        guard let d = try? Data(contentsOf: listURL(boardID)) else { return nil }
        return try? JSONDecoder().decode([Pin].self, from: d)
    }

    func savePins(_ pins: [Pin], boardID: String) {
        if let d = try? JSONEncoder().encode(pins) { try? d.write(to: listURL(boardID), options: .atomic) }
    }

    func keepImage(_ data: Data, url: String) { try? data.write(to: imageURL(url), options: .atomic) }

    /// Forgets the board's list (its pictures stay only if another kept board uses them).
    func drop(_ boardID: String) {
        let gone = pins(boardID) ?? []
        try? FileManager.default.removeItem(at: listURL(boardID))
        let still = Set(((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("board-") }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap { try? JSONDecoder().decode([Pin].self, from: $0) }
            .flatMap { $0 }.flatMap(Offline.urls))
        for u in gone.flatMap(Offline.urls) where !still.contains(u) { try? FileManager.default.removeItem(at: imageURL(u)) }
    }

    /// The picture addresses a kept pin needs: its grid pictures, its detail picture and its slides.
    static func urls(_ p: Pin) -> [String] {
        var u = [p.gridPicture(sharp: true)?.url, p.gridPicture(sharp: false)?.url, p.detailPicture?.url].compactMap { $0 }
        if p.isGallery { u += p.thumbs }
        return Array(Set(u))
    }

    var bytesUsed: Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir.appendingPathComponent("img"), includingPropertiesForKeys: [.totalFileAllocatedSizeKey])) ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0) }
    }
}

// MARK: - the private section

/// Whether the private section is unlocked right now. While it is, nothing is added to recent searches, your known
/// saves or Spotlight, and pictures aren't written to the disk cache.
@MainActor
enum PrivateMode {
    static var active = false { didSet { Pictures.shared.privateMode = active } }
}

/// Pins kept in the private section: only on this iPhone, newest first.
@MainActor
enum Vault {
    static let changed = Notification.Name("yrs.vault.changed")
    private static let store = Kept("private.json", [Pin]())
    static let cap = 3000

    static var pins: [Pin] { store.value }
    static func contains(_ p: Pin) -> Bool { store.value.contains { $0.imageKey == p.imageKey } }

    static func keep(_ p: Pin) {
        var list = store.value.filter { $0.imageKey != p.imageKey }
        list.insert(p, at: 0)
        if list.count > cap { list.removeLast(list.count - cap) }
        store.value = list
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func remove(_ p: Pin) {
        store.value.removeAll { $0.imageKey == p.imageKey }
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func clear() {
        store.value = []
        PrivateRecents.clear()
        NotificationCenter.default.post(name: changed, object: nil)
    }
}

/// The private section's own recent searches, kept apart from the normal ones.
@MainActor
enum PrivateRecents {
    private static let store = Kept("private-recents.json", RecentList())
    static var items: [String] { store.value.items }
    static func add(_ q: String) { store.value.add(q) }
    static func remove(_ q: String) { store.value.remove(q) }
    static func clear() { store.value.clear() }
}
