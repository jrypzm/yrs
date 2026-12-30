// Pearl. Where the app leaves things for its widgets, and where the widgets look for them.
// Normally that is one folder that both share. TrollStore signs apps with a certificate that belongs to another app
// ("GTA Tracker"), so iOS may take the widget for that app and show it another folder than it shows Pearl. So the app
// leaves everything at every place where its widget may be living, and the widget takes the newest it can find. And there is one
// place more that has nothing to do with who is who: a plain folder on the phone, which the widget is allowed to read by its path.
import Foundation

enum Shelf {
    static let group = "group.com.yrs.music", widget = "com.yrs.music.widget", stranger = "com.icraze.gtatracker", knock = widget as CFString
    static let plain = "/var/mobile/Library/Pearl"
    enum Size: String, CaseIterable { case small, medium, large }

    private static let lock = NSLock()
    private static var known: [URL]?
    /// Every place, the shared folder first. Asked for from any thread.
    static var folders: [URL] {
        lock.lock(); defer { lock.unlock() }
        if known == nil { known = find() }
        return known!
    }
    /// Look again: a place may only exist once the widget has run for the first time.
    static func again() { let f = find(); lock.lock(); known = f; lock.unlock() }

    private static func find() -> [URL] {
        let fm = FileManager.default
        var all: [URL] = []
        // installers that sign with someone's own name also rename the shared folder, and leave the new name behind
        for n in [group] + (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []) {
            if let u = fm.containerURL(forSecurityApplicationGroupIdentifier: n) { all.append(u) }
        }
        #if WIDGET
        // the widget: what iOS says is mine, however it says it
        all += [URL(fileURLWithPath: NSHomeDirectory()), fm.urls(for: .documentDirectory, in: .userDomainMask).first?.deletingLastPathComponent(), URL(fileURLWithPath: NSTemporaryDirectory()).deletingLastPathComponent()].compactMap { $0 }.map { $0.appendingPathComponent("Documents", isDirectory: true) }
        #else
        // the app, when it may look around: the same shared folder by its name, and the widget's own places
        let home = NSHomeDirectory(), base = home.range(of: "/Containers/").map { String(home[..<$0.lowerBound]) } ?? "/var/mobile"
        for (at, names, sub) in [("Shared/AppGroup", [group], ""), ("Data/PluginKitPlugin", [widget, stranger], "Documents"), ("Data/Application", [stranger], "Documents")] {
            let d = URL(fileURLWithPath: base + "/Containers/" + at, isDirectory: true)
            for n in (try? fm.contentsOfDirectory(atPath: d.path)) ?? [] {
                let u = d.appendingPathComponent(n, isDirectory: true)
                guard let i = NSDictionary(contentsOf: u.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"] as? String, names.contains(i) else { continue }
                all.append(sub.isEmpty ? u : u.appendingPathComponent(sub, isDirectory: true))
            }
        }
        #endif
        all.append(URL(fileURLWithPath: plain, isDirectory: true))
        var seen = Set<String>(), out: [URL] = []
        for u in all {
            let d = u.appendingPathComponent("front", isDirectory: true)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            if fm.isReadableFile(atPath: d.path), seen.insert(d.resolvingSymlinksInPath().path).inserted { out.append(d) }
        }
        #if TRACE
        NSLog("pearl places %@ | home %@", out.map { $0.path }.joined(separator: " "), NSHomeDirectory())
        #endif
        return out
    }

    // ---------- the note ----------

    static func read() -> Show? {
        folders.compactMap { try? Data(contentsOf: $0.appendingPathComponent("now")) }.compactMap { try? JSONDecoder().decode(Show.self, from: $0) }.max { $0.stamp < $1.stamp }
    }
    static func write(_ s: Show?) {
        let d = s.flatMap { try? JSONEncoder().encode($0) }
        for f in folders {
            let n = f.appendingPathComponent("now")
            if let d = d { try? d.write(to: n, options: .atomic) } else { try? FileManager.default.removeItem(at: n) }
        }
    }

    // ---------- the pictures ----------

    private static func name(_ key: String, _ s: Size) -> String { "\(s.rawValue) \(key).jpg" }
    static func picture(_ key: String, _ s: Size) -> URL? { folders.map { $0.appendingPathComponent(name(key, s)) }.first { FileManager.default.fileExists(atPath: $0.path) } }
    static func put(_ d: Data, _ key: String, _ s: Size) { for f in folders { try? d.write(to: f.appendingPathComponent(name(key, s)), options: .atomic) } }
    /// Is it at every place? One that is only at some is copied to the others.
    static func has(_ key: String, _ s: Size) -> Bool {
        guard let from = picture(key, s) else { return false }
        for f in folders {
            let to = f.appendingPathComponent(name(key, s))
            if !FileManager.default.fileExists(atPath: to.path) { try? FileManager.default.copyItem(at: from, to: to) }
        }
        return true
    }

    // ---------- signs of life ----------

    private static func sign(_ n: String) -> Bool { folders.contains { FileManager.default.fileExists(atPath: $0.appendingPathComponent(n).path) } }
    private static func leave(_ n: String) { for f in folders { try? Data().write(to: f.appendingPathComponent(n)) } }
    // a widget says that it is there, so that nothing is drawn for widgets nobody has
    static func wanted(_ s: Size) -> Bool { sign("has " + s.rawValue) }
    static func want(_ s: Size) { leave("has " + s.rawValue) }
    /// ...and what it found, for Pearl to read when someone asks why it is black.
    @discardableResult static func ran(_ s: String) -> Bool { folders.map { (try? Data(s.utf8).write(to: $0.appendingPathComponent("ran"))) != nil }.contains(true) }
    // and the app says that it was, so that a widget which can't see it asks for the right thing
    static var met: Bool { sign("here") }
    static func here() { leave("here") }
}
