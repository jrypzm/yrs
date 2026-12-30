// Pearl. When a widget stays black, Pearl can't see why, but on a phone where it may look around it can find out: does iOS's own
// widget service run at all, was the widget ever opened, did it draw anything, did it stop? iOS draws every widget on the phone through
// one service, chronod; where that was switched off to save memory, all widgets are blank, not only Pearl's.
import Foundation
import UIKit

enum Doctor {
    struct Finding { let good: Bool, say: String, all: String }
    private static let service = "com.apple.chronod", mobile = "/var/mobile"
    private static let work = DispatchQueue(label: "pearl.doctor", qos: .utility)

    private static func pids(_ name: String) -> [pid_t] {
        var q: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], size = 0
        guard sysctl(&q, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        size += size / 8
        var all = [kinfo_proc](repeating: kinfo_proc(), count: size / MemoryLayout<kinfo_proc>.stride)
        size = all.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&q, 3, &all, &size, nil, 0) == 0 else { return [] }
        return all.prefix(size / MemoryLayout<kinfo_proc>.stride).compactMap { p in
            var c = p.kp_proc.p_comm
            let n = withUnsafeBytes(of: &c) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return n == name ? p.kp_proc.p_pid : nil
        }
    }

    /// Switched off by name, as cleaners and "debloat" guides do it. It stays so through restarts.
    private static var off: Bool {
        for f in ["disabled.plist", "disabled.501.plist"] {
            if let d = NSDictionary(contentsOfFile: "/private/var/db/com.apple.xpc.launchd/" + f), (d[service] as? NSNumber)?.boolValue == true { return true }
        }
        return false
    }
    /// Is one of Pearl's widgets on the home screen?
    private static var placed: Bool {
        for f in ["IconState.plist", "DesiredIconState.plist"] {
            if let d = try? Data(contentsOf: URL(fileURLWithPath: mobile + "/Library/SpringBoard/" + f)), let p = try? PropertyListSerialization.propertyList(from: d, options: [], format: nil), "\(p)".contains(Shelf.widget) { return true }
        }
        return false
    }

    /// After an update the widget's old program may still be running, and iOS goes on with what it knew of it: a black square, until the
    /// phone is restarted. So once after every update both are asked to begin anew.
    static func heal(_ then: @escaping () -> Void) {
        guard Places.wide else { return }
        work.async {
            let d = UserDefaults.standard, me = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "", mark = me + "|" + Bundle.main.bundlePath
            guard d.string(forKey: "healed") != mark else { return }
            d.set(mark, forKey: "healed")
            pids("PearlWidget").forEach { kill($0, SIGKILL) }
            if placed { pids("chronod").forEach { kill($0, SIGTERM) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: then)
        }
    }
    /// A widget is there, and nothing on this phone could draw it.
    static func hopeless(_ then: @escaping () -> Void) {
        guard Places.wide else { return }
        work.async { if off, placed { DispatchQueue.main.async(execute: then) } }
    }

    static func look(_ then: @escaping (Finding) -> Void) {
        Front.wake { Player.shared.front(); Front.knockUp() }
        work.asyncAfter(deadline: .now() + 4) {
            let fm = FileManager.default, runs = !pids("chronod").isEmpty, dead = off, there = placed
            var drawn: [String] = [], notes: [(Date, String)] = []
            for f in Shelf.folders {
                if let s = try? String(contentsOf: f.appendingPathComponent("ran"), encoding: .utf8) { notes.append(((try? fm.attributesOfItem(atPath: f.appendingPathComponent("ran").path)[.modificationDate]) as? Date ?? .distantPast, s)) }
                let c = f.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("SystemData/com.apple.chrono")
                if let e = fm.enumerator(atPath: c.path) { for case let n as String in e where n.hasSuffix("timeline") { drawn.append("\(n.suffix(70)) \(((try? fm.attributesOfItem(atPath: c.appendingPathComponent(n).path)[.size]) as? Int ?? 0) / 1024) KB") } }
            }
            let ran = notes.max { $0.0 < $1.0 }
            let crashes = mobile + "/Library/Logs/CrashReporter"
            let fall = ((try? fm.contentsOfDirectory(atPath: crashes)) ?? []).filter { $0.hasPrefix("PearlWidget") }.map { ($0, (try? fm.attributesOfItem(atPath: crashes + "/" + $0)[.modificationDate]) as? Date ?? .distantPast) }.max { $0.1 < $1.1 }
            let why = fall.flatMap { try? String(contentsOfFile: crashes + "/" + $0.0, encoding: .utf8) }.map { s in s.components(separatedBy: "\n").filter { l in ["\"termination\"", "\"exception\"", "\"reason", "Termination", "Exception", "Library not", "Symbol not", "\"asi\""].contains { l.contains($0) } }.prefix(6).map { String($0.prefix(300)) }.joined(separator: "\n") } ?? ""

            let say: String, good: Bool
            if dead { good = false; say = "iOS’s widget service (chronod) is switched off on this iPhone, so every widget stays blank. Turn it on again in iCleaner, then restart." }
            else if !runs { good = false; say = "iOS’s widget service (chronod) isn’t running, so no widget can be drawn. If a cleaner switched it off, turn it on again, then restart." }
            else if let f = fall, f.1 > (ran?.0 ?? .distantPast) { good = false; say = "The widget stops while it opens. Tap Copy and send what it says." }
            else if ran == nil { good = false; say = there ? "iOS has not opened the widget yet. Restart the iPhone, or take the widget off and add it again." : "No Pearl widget on the home screen yet. iOS’s widget service is running." }
            else if drawn.isEmpty { good = false; say = "The widget was opened but nothing was drawn. Tap Copy and send what it says." }
            else { good = true; say = "It works: iOS opened the widget and drew it." }

            var s = utsname(); uname(&s)
            let model = withUnsafeBytes(of: &s.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let all = ["Pearl \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "") on \(model), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
                       "service runs \(runs), switched off \(dead), widget on the home screen \(there), widget program runs \(!pids("PearlWidget").isEmpty)",
                       "opened: \(ran.map { "\($0.0) \($0.1)" } ?? "never")", "drawn: \(drawn.isEmpty ? "nothing" : drawn.prefix(6).joined(separator: "; "))",
                       "stopped: \(fall.map { "\($0.1) \($0.0)" } ?? "never")", why, "places: " + Shelf.folders.map(\.path).joined(separator: "; ")].filter { !$0.isEmpty }.joined(separator: "\n")
            DispatchQueue.main.async { then(Finding(good: good, say: say, all: all)) }
        }
    }
}
