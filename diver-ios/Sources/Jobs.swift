// Diver. The songs: what is on its way, and what is on the phone.
//
// Four songs at a time. Closed in the middle, Diver stays awake, silently, until the last one is there, and then sleeps.
import AVFoundation
import UIKit

/// iOS puts a closed app to sleep after half a minute, unless it plays. So while songs are on their way it plays silence, mixed under
/// whatever else is playing, and stops with the last song. (iOS's own downloader can't be told which address to use, so YouTube refuses it.)
final class Awake {
    private var hush: AVAudioPlayer?, grace = UIBackgroundTaskIdentifier.invalid
    private static let silence: Data = {
        let n = 8000; var d = Data(); func le(_ v: Int, _ b: Int) { for k in 0 ..< b { d.append(UInt8(v >> (8 * k) & 255)) } }
        d.append(Data("RIFF".utf8)); le(36 + n * 2, 4); d.append(Data("WAVEfmt ".utf8)); le(16, 4); le(1, 2); le(1, 2); le(8000, 4); le(16000, 4); le(2, 2); le(16, 2)
        d.append(Data("data".utf8)); le(n * 2, 4); d.append(Data(count: n * 2)); return d
    }()
    func stay() {
        if grace == .invalid { grace = UIApplication.shared.beginBackgroundTask { [weak self] in self?.letGo() } }
        guard hush == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers); try? AVAudioSession.sharedInstance().setActive(true)
        hush = try? AVAudioPlayer(data: Awake.silence); hush?.numberOfLoops = -1; hush?.play()
    }
    private func letGo() { if grace != .invalid { UIApplication.shared.endBackgroundTask(grace); grace = .invalid } }
    func sleep() { if hush != nil { hush?.stop(); hush = nil; try? AVAudioSession.sharedInstance().setActive(false) }; letGo() }
}

final class Job {
    enum State: Equatable { case wait, load, done, wrong(String) }
    let song: Song
    var state = State.wait, part = 0.0, alone = false, shown = true, file = ""
    fileprivate var work: Task<Void, Never>?
    /// How long each step took, in seconds.
    var t = (link: 0.0, load: 0.0, make: 0.0), size = 0, road = ""
    init(_ s: Song) { song = s }
}

final class Jobs {
    static let shared = Jobs(), changed = Notification.Name("jobs"), listed = Notification.Name("list")
    /// The newest first.
    private(set) var all: [Job] = []
    var list: [Job] { all.filter { $0.shown } }
    var going: Int { all.reduce(0) { $0 + ($1.state == .wait || $1.state == .load ? 1 : 0) } }
    private var away = false, awake = Awake()
    private let most = 4                                                  // more at once would only share the same internet

    private static let fm = FileManager.default
    static let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static let home: URL = { let u = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Diver"); try? fm.createDirectory(at: u, withIntermediateDirectories: true); return u }()
    private static let book = home.appendingPathComponent("songs.json")
    static func small(_ id: String) -> URL { home.appendingPathComponent(id + ".jpg") }
    private static func large(_ id: String) -> URL { fm.temporaryDirectory.appendingPathComponent(id + ".cover") }
    /// Where a song grows. What has come of a long one is kept, so it goes on from there another time.
    private static func raw(_ id: String) -> URL { home.appendingPathComponent(id + ".part") }
    private static func drop(_ id: String) { for f in [raw(id), raw(id).appendingPathExtension("map"), large(id)] { try? fm.removeItem(at: f) } }

    // MARK: remembering

    /// Songs the share button fetched while nobody was here.
    private func collect() {
        for n in ((try? Jobs.fm.contentsOfDirectory(atPath: Jobs.home.path)) ?? []).filter({ $0.hasPrefix("in-") }).sorted() {
            let u = Jobs.home.appendingPathComponent(n); defer { try? Jobs.fm.removeItem(at: u) }
            guard let d = try? Data(contentsOf: u), let l = try? JSONDecoder().decode(Bring.Line.self, from: d), Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(l.file).path) else { continue }
            all.removeAll { $0.song.id == l.song.id && $0.work == nil }; let j = Job(l.song); j.file = l.file; j.state = .done; all.insert(j, at: 0)
        }
    }
    init() {
        for l in (try? JSONDecoder().decode([Bring.Line].self, from: Data(contentsOf: Jobs.book))) ?? [] {
            let j = Job(l.song); j.file = l.file; j.shown = l.shown
            if !l.file.isEmpty { guard Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(l.file).path) else { try? Jobs.fm.removeItem(at: Jobs.small(l.song.id)); continue }; j.state = .done }
            all.append(j)
        }
        collect()
    }
    private func write() { try? JSONEncoder().encode(all.map { Bring.Line(song: $0.song, file: $0.file, shown: $0.shown) }).write(to: Jobs.book, options: .atomic) }
    private func tell(_ list: Bool = false) { if list { write() }; NotificationCenter.default.post(name: list ? Jobs.listed : Jobs.changed, object: nil) }
    func job(_ id: String) -> Job? { all.first { $0.song.id == id } }

    /// Diver starts: what never got there begins again.
    func wake() { pump(); tell() }
    func left() { away = true; if going > 0 { awake.stay() } }
    /// Open again: whatever went wrong while nobody was looking gets another chance by itself.
    func back() { away = false; awake.sleep(); for j in all where j.alone { j.alone = false; if case .wrong = j.state { j.state = .wait } }; collect(); pump(); tell(true) }

    // MARK: what a finger can do

    func get(_ s: Song) {
        if let j = job(s.id) {
            if j.state == .done { if !j.shown { j.shown = true; all.removeAll { $0 === j }; all.insert(j, at: 0); tell(true) }; return }
            guard case .wrong = j.state else { return }
            j.state = .wait; j.part = 0; pump(); tell(); return
        }
        all.insert(Job(s), at: 0); tell(true); pump()
    }
    /// Off the phone if it is there, and off its way if it isn't yet.
    func delete(_ id: String) {
        guard let j = job(id) else { return }
        j.work?.cancel(); all.removeAll { $0 === j }
        if !j.file.isEmpty { try? Jobs.fm.removeItem(at: Jobs.folder.appendingPathComponent(j.file)) }
        try? Jobs.fm.removeItem(at: Jobs.small(id)); if j.work == nil { Jobs.drop(id) }; tell(true); pump()
    }
    /// The list only. Every song stays on the phone.
    func clear() { for j in all where j.state == .done { j.shown = false }; tell(true) }

    // MARK: fetching

    private func pump() {
        var busy = all.filter { $0.work != nil }.count
        for j in all.reversed() where j.state == .wait && j.work == nil { if busy >= most { break }; busy += 1; bring(j) }
        if going == 0 { awake.sleep() }
    }
    private func bring(_ j: Job) {
        let x = j.song, raw = Jobs.raw(x.id); j.state = .load; j.part = 0; tell()
        Task { await cover(x) }
        j.work = Task { @MainActor in
            var wrong: String?
            do {
                let g = try await Tube.fetch(x.id, to: raw, size: { n in DispatchQueue.main.async { j.size = n } }) { p in DispatchQueue.main.async { if p > j.part { j.part = min(p, 1); self.tell() } } }
                j.part = 1; j.size = g.size; j.t.link = g.link; j.t.load = g.load; j.road = g.road.rawValue; tell(); let t = Date()
                let f = await finish(x, raw); try Task.checkCancellation()
                if let f { j.t.make = Date().timeIntervalSince(t); j.file = f; j.state = .done } else { wrong = "The song came broken" }
            } catch is CancellationError {} catch let e as Wire.Cut { if case .noRoad = e { wrong = "No internet" } else { wrong = "The line keeps breaking" } } catch { wrong = error.localizedDescription }
            j.work = nil; if wrong == nil || job(x.id) !== j || !Jobs.fm.fileExists(atPath: raw.appendingPathExtension("map").path) { Jobs.drop(x.id) }
            guard job(x.id) === j else { if !j.file.isEmpty { try? Jobs.fm.removeItem(at: Jobs.folder.appendingPathComponent(j.file)) }; pump(); return }
            if let wrong { j.alone = away; j.state = .wrong(wrong) }
            write(); pump(); tell()
        }
    }
    /// Cover and names go in, and the song goes to its place. Its file's name, or nothing if the song was broken.
    private func finish(_ x: Song, _ raw: URL) async -> String? {
        let big = await cover(x)
        return await Task.detached(priority: .userInitiated) { Bring.finish(x, raw, big, Jobs.folder, Jobs.small(x.id)) }.value
    }
    @discardableResult private func cover(_ s: Song) async -> Data? {
        if let d = try? Data(contentsOf: Jobs.large(s.id)), d.count > 500 { return d }
        guard let d = await Bring.cover(s) else { return nil }
        try? d.write(to: Jobs.large(s.id)); return d
    }
}
