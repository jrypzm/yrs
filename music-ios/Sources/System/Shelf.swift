// Pearl. The folder that the app and its widgets share, and nothing else does.
import Foundation

enum Shelf {
    static let group = "group.com.yrs.music", knock = "com.yrs.music.widget" as CFString
    enum Size: String, CaseIterable { case small, medium, large }

    /// The folder both can open. Installers that sign with someone's own name also rename it, and leave the new name behind.
    static let folder: URL? = {
        let names = [group] + (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? [])
        for n in names { if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: n) {
            let d = u.appendingPathComponent("front", isDirectory: true)
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            return d
        } }
        return nil
    }()

    private static var note: URL? { folder?.appendingPathComponent("now") }
    static func read() -> Show? { note.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Show.self, from: $0) } }
    static func write(_ s: Show?) {
        guard let n = note else { return }
        if let s = s { try? JSONEncoder().encode(s).write(to: n, options: .atomic) } else { try? FileManager.default.removeItem(at: n) }
    }

    static func picture(_ key: String, _ s: Size) -> URL? { folder?.appendingPathComponent("\(s.rawValue) \(key).jpg") }

    // a widget says that it is there, so that nothing is drawn for widgets nobody has
    static func wanted(_ s: Size) -> Bool { folder.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent("has \(s.rawValue)").path) } ?? false }
    static func want(_ s: Size) { if let f = folder { try? Data().write(to: f.appendingPathComponent("has \(s.rawValue)")) } }
}
