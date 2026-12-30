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

    /// What iOS itself has on file about the widget: where the program is, and which folder belongs to it.
    private static var filed: (path: String, box: String, version: String)? {
        guard let k = NSClassFromString("LSPlugInKitProxy") as? NSObject.Type, k.responds(to: NSSelectorFromString("pluginKitProxyForIdentifier:")),
              let p = k.perform(NSSelectorFromString("pluginKitProxyForIdentifier:"), with: Shelf.widget)?.takeUnretainedValue() as? NSObject else { return nil }
        func get(_ n: String) -> Any? { p.responds(to: NSSelectorFromString(n)) ? p.value(forKey: n) : nil }
        return ((get("bundleURL") as? URL)?.path ?? "?", (get("dataContainerURL") as? URL)?.path ?? "?", get("bundleVersion") as? String ?? "?")
    }

    /// Begins from nothing: the old program and iOS's service are stopped, the widget is asked for, and then it is seen how far it comes.
    static func look(_ then: @escaping (Finding) -> Void) {
        let begun = UInt64(Date().timeIntervalSince1970)
        work.async {
            Sign().leave()
            pids("PearlWidget").forEach { kill($0, SIGKILL) }
            if placed { pids("chronod").forEach { kill($0, SIGTERM) } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { Front.wake { Player.shared.front(); Front.knockUp() } }
            Thread.sleep(forTimeInterval: 9)
            let fm = FileManager.default, sign = Sign.read(), runs = !pids("chronod").isEmpty, dead = off, there = placed, file = filed
            var drawn: [String] = [], tales: [(Date, String)] = []
            for f in Shelf.folders { let u = f.appendingPathComponent("ran"); if let s = try? String(contentsOf: u, encoding: .utf8) { tales.append(((try? fm.attributesOfItem(atPath: u.path)[.modificationDate]) as? Date ?? .distantPast, s)) } }
            // every folder a widget of Pearl may own
            let boxes = Set(Shelf.folders.map { $0.deletingLastPathComponent().deletingLastPathComponent().path } + [file?.box ?? ""]).filter { $0.contains("PluginKitPlugin") }
            for b in boxes { let c = b + "/SystemData/com.apple.chrono"; if let e = fm.enumerator(atPath: c) { for case let n as String in e where n.hasSuffix("timeline") {
                let a = try? fm.attributesOfItem(atPath: c + "/" + n)
                drawn.append("\(n.contains("timelines/") ? "timeline" : "placeholder") \((n as NSString).lastPathComponent.prefix(12)) \((a?[.size] as? Int ?? 0) / 1024) KB \((a?[.modificationDate] as? Date).map { Int($0.timeIntervalSince1970) } ?? 0)")
            } } }
            // what stopped it, if iOS wrote that down: a fall of its own, or too little memory
            let reports = mobile + "/Library/Logs/CrashReporter", all = (try? fm.contentsOfDirectory(atPath: reports)) ?? []
            func newest(_ n: [String]) -> (String, Date)? { n.map { ($0, (try? fm.attributesOfItem(atPath: reports + "/" + $0)[.modificationDate]) as? Date ?? .distantPast) }.max { $0.1 < $1.1 } }
            let fall = newest(all.filter { $0.hasPrefix("PearlWidget") })
            let short = newest(all.filter { $0.hasPrefix("JetsamEvent") }.filter { (try? String(contentsOfFile: reports + "/" + $0, encoding: .utf8))?.contains("PearlWidget") == true })
            let why = fall.flatMap { try? String(contentsOfFile: reports + "/" + $0.0, encoding: .utf8) }.map { s in s.components(separatedBy: "\n").filter { l in ["\"termination\"", "\"exception\"", "\"reason", "Termination", "Exception", "Library not", "Symbol not", "\"asi\""].contains { l.contains($0) } }.prefix(6).map { String($0.prefix(300)) }.joined(separator: "\n") } ?? ""

            let fresh = sign.when >= begun && sign.step != .none, made = drawn.contains { $0.hasPrefix("timeline") }
            let say: String, good: Bool
            if dead { good = false; say = "iOS’s widget service (chronod) is switched off on this iPhone, so every widget stays blank." }
            else if !there { good = false; say = "There is no Pearl widget on the home screen. Add it, then check again." }
            else if !fresh { good = false; say = "iOS does not open Pearl’s widget. Tap Copy and send what it says." }
            else if sign.step != .given && sign.step != .snapshot { good = false; say = "The widget is opened but stops on the way. Tap Copy and send what it says." }
            else if !made { good = false; say = "The widget does its work, but iOS does not keep it. Tap Copy and send what it says." }
            else { good = true; say = "The widget was opened, and iOS drew it. If it is still black, tap Copy and send what it says." }

            var s = utsname(); uname(&s)
            let model = withUnsafeBytes(of: &s.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            let lines = ["Pearl \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "") on \(model), iOS \(ProcessInfo.processInfo.operatingSystemVersionString), check began \(begun)",
                         "service runs \(runs), switched off \(dead), widget on the home screen \(there), widget program runs \(!pids("PearlWidget").isEmpty)",
                         "sign: \(sign.step) at \(sign.when), writes \(sign.writes), shared folder \(sign.shared), song \(sign.song), picture \(sign.picture), \(sign.left) MB left",
                         "filed: \(file.map { "\($0.version) \($0.path) | \($0.box)" } ?? "nothing")", "me: \(Bundle.main.bundlePath)",
                         "drawn: \(drawn.isEmpty ? "nothing" : drawn.suffix(8).joined(separator: "; "))",
                         "fell: \(fall.map { "\(Int($0.1.timeIntervalSince1970)) \($0.0)" } ?? "never written down"), short of memory: \(short.map { "\(Int($0.1.timeIntervalSince1970)) \($0.0)" } ?? "never written down")", why,
                         "places: " + Shelf.folders.map(\.path).joined(separator: "; "), "its own words:", tales.max { $0.0 < $1.0 }?.1 ?? "none"].filter { !$0.isEmpty }.joined(separator: "\n")
            DispatchQueue.main.async { then(Finding(good: good, say: say, all: lines)) }
        }
    }
}
