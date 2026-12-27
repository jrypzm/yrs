// Pearl. Where songs live. iOS gives every app's folder a new random name now and then, so a song is
// remembered as "app:org.localsend/Documents/a.flac" and looked up again, never by that random name.
import Foundation

enum Places {
    static let own = "me:"
    private static let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    /// Where a person's things are on an iPhone. The simulator keeps the same rooms in another house.
    private static let base: String = {
        #if DEMO
        return docs.pathComponents.dropLast(5).joined(separator: "/").replacingOccurrences(of: "//", with: "/")
        #else
        return "/var/mobile"
        #endif
    }()
    private static let apps = base + "/Containers/Data/Application", groups = base + "/Containers/Shared/AppGroup"
    private static let lock = NSRecursiveLock()
    private static var picked: [String: URL] = [:]
    private static let store = UserDefaults.standard

    /// True when iOS lets Pearl look outside its own folder (installed with TrollStore, or a jailbreak).
    static let wide: Bool = {
        #if DEMO
        if !ProcessInfo.processInfo.arguments.contains("-wide") { return false }
        #endif
        return ((try? FileManager.default.contentsOfDirectory(atPath: apps))?.count ?? 0) > 1
    }()

    static func flat(_ p: String) -> String { p.hasPrefix("/private/var/") ? String(p.dropFirst(8)) : p }

    static func url(_ id: String) -> URL? {
        guard let c = id.firstIndex(of: ":") else { return nil }
        let kind = id[..<c], rest = String(id[id.index(after: c)...])
        let cut = rest.firstIndex(of: "/") ?? rest.endIndex
        let first = String(rest[..<cut]), tail = String(rest[cut...])
        func at(_ base: URL?) -> URL? { base.map { tail.isEmpty ? $0 : $0.appendingPathComponent(String(tail.dropFirst())) } }
        switch kind {
        case "me": return at(docs)
        case "disk": return URL(fileURLWithPath: base + rest)
        case "pick": return at(pick(first))
        case "app": return at(box(apps, first))
        case "group": return at(box(groups, first))
        default: return nil
        }
    }

    /// The lasting name of a folder on the phone, if Pearl can go there by itself.
    static func id(_ path: String) -> String? {
        let p = flat(path), me = flat(docs.path)
        if p == me || p.hasPrefix(me + "/") { return own + p.dropFirst(me.count) }
        for (root, kind) in [(apps, "app:"), (groups, "group:")] where p.hasPrefix(root + "/") {
            let parts = p.dropFirst(root.count + 1).split(separator: "/", maxSplits: 1)
            guard let name = owner(root + "/" + parts[0]) else { break }
            return kind + name + (parts.count > 1 ? "/" + parts[1] : "")
        }
        return p.hasPrefix(base + "/") ? "disk:" + p.dropFirst(base.count) : nil
    }

    // ---------- another app's folder ----------

    private static func owner(_ folder: String) -> String? {
        guard let d = FileManager.default.contents(atPath: folder + "/.com.apple.mobile_container_manager.metadata.plist"),
              let p = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] else { return nil }
        return p["MCMMetadataIdentifier"] as? String
    }

    private static func box(_ root: String, _ name: String) -> URL? {
        lock.lock(); defer { lock.unlock() }
        let key = "box " + root.lastPart + " " + name
        if let p = store.string(forKey: key), owner(p) == name { return URL(fileURLWithPath: p) }
        for d in (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? [] where owner(root + "/" + d) == name {
            store.set(root + "/" + d, forKey: key)
            return URL(fileURLWithPath: root + "/" + d)
        }
        return nil
    }

    // ---------- a folder chosen in Files, when iOS keeps the rest closed ----------

    private static func pick(_ n: String) -> URL? {
        lock.lock(); defer { lock.unlock() }
        if let u = picked[n] { return u }
        guard let d = store.data(forKey: "pick " + n) else { return nil }
        var stale = false
        guard let u = try? URL(resolvingBookmarkData: d, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        _ = u.startAccessingSecurityScopedResource()
        if stale, let d = try? u.bookmarkData() { store.set(d, forKey: "pick " + n) }
        picked[n] = u
        return u
    }

    static func add(_ u: URL) -> String? {
        if wide, let id = id(u.path) { return id }
        let p = flat(u.path)
        if let id = id(u.path), id.hasPrefix(own) { return id }
        // the same folder chosen twice is one folder
        for n in 1...200 where store.object(forKey: "pick \(n)") != nil { if let o = pick("\(n)"), flat(o.path) == p { return "pick:\(n)" } }
        guard let n = (1...200).first(where: { store.object(forKey: "pick \($0)") == nil }) else { return nil }
        let open = u.startAccessingSecurityScopedResource()
        guard let d = try? u.bookmarkData() else { if open { u.stopAccessingSecurityScopedResource() }; return nil }
        store.set(d, forKey: "pick \(n)")
        store.set(u.lastPathComponent, forKey: "pick \(n) name")
        lock.lock(); picked["\(n)"] = u; lock.unlock()
        return "pick:\(n)"
    }

    // ---------- in a person's words ----------

    private static let songs = "disk:/Media/iTunes_Control/Music", local = "group:group.com.apple.FileProvider.LocalStorage/File Provider Storage"

    static func name(_ folder: String) -> String { words(folder).components(separatedBy: " / ").last ?? folder }

    static func words(_ folder: String) -> String {
        func join(_ a: String, _ b: Substring) -> String { ([a] + b.split(separator: "/").map(String.init)).joined(separator: " / ") }
        if folder.hasPrefix(own) { return join("iPhone / Pearl", folder.dropFirst(own.count)) }
        if folder.hasPrefix(songs) { return "iPhone / Apple Music" }
        if folder.hasPrefix(local) { return join("iPhone", folder.dropFirst(local.count)) }
        let box = "disk:/Containers/Data/Application/"
        if folder.hasPrefix(box) { return join("iPhone / Another app", folder.dropFirst(box.count).drop { $0 != "/" }) }
        if folder.hasPrefix("disk:") { return join("iPhone", folder.dropFirst(5)) }
        let rest = folder.drop { $0 != ":" }.dropFirst()
        let id = String(rest.prefix { $0 != "/" })
        var tail = rest.dropFirst(id.count)
        if folder.hasPrefix("pick:") { return join("iPhone / " + (store.string(forKey: "pick \(id) name") ?? "Folder"), tail) }
        if tail == "/Documents" || tail.hasPrefix("/Documents/") { tail = tail.dropFirst(10) }
        return join("iPhone / " + ((store.dictionary(forKey: "names") as? [String: String])?[id] ?? id.components(separatedBy: ".").last ?? id), tail)
    }

    /// Every place worth looking in, for a search of the whole phone: its lasting name, and what to call it meanwhile.
    static func everywhere() -> [(id: String, url: URL, name: String)] {
        let fm = FileManager.default
        var out: [(id: String, url: URL, name: String)] = [(own, docs, "Pearl")]
        guard wide else { return out }
        var names = store.dictionary(forKey: "names") as? [String: String] ?? [:]
        let bundles = base == "/var/mobile" ? "/var/containers/Bundle/Application" : base + "/Containers/Bundle/Application"
        for d in (try? fm.contentsOfDirectory(atPath: bundles)) ?? [] {
            guard let a = (try? fm.contentsOfDirectory(atPath: bundles + "/" + d))?.first(where: { $0.hasSuffix(".app") }),
                  let i = NSDictionary(contentsOfFile: bundles + "/" + d + "/" + a + "/Info.plist"), let id = i["CFBundleIdentifier"] as? String else { continue }
            names[id] = i["CFBundleDisplayName"] as? String ?? i["CFBundleName"] as? String ?? String(a.dropLast(4))
        }
        store.set(names, forKey: "names")
        for p in ["Media/iTunes_Control/Music", "Media/Downloads", "Media/Music", "Documents", "Downloads", "Music"] where fm.fileExists(atPath: base + "/" + p) {
            out.append(("disk:/" + p, URL(fileURLWithPath: base + "/" + p), p.lastPart))
        }
        for d in (try? fm.contentsOfDirectory(atPath: groups)) ?? [] where owner(groups + "/" + d) == "group.com.apple.FileProvider.LocalStorage" {
            out.append((local, URL(fileURLWithPath: groups + "/" + d + "/File Provider Storage"), "Files"))
        }
        let me = flat(docs.deletingLastPathComponent().path)
        for d in (try? fm.contentsOfDirectory(atPath: apps)) ?? [] {
            let p = apps + "/" + d
            guard p != me, fm.fileExists(atPath: p + "/Documents") else { continue }
            let id = owner(p)
            // an app that hides its name can still share its songs
            out.append((id.map { "app:" + $0 + "/Documents" } ?? "disk:/Containers/Data/Application/" + d + "/Documents", URL(fileURLWithPath: p + "/Documents"), id.map { names[$0] ?? $0 } ?? "Another app"))
        }
        return out
    }

    /// Songs from the Music app sit in fifty folders with names like F07: to a person that is one place.
    static func gather(_ folder: String) -> String { folder.hasPrefix(songs) ? songs : folder }
}
