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

    // MARK: remembering

    private struct Line: Codable { let song: Song, file: String, shown: Bool }
    init() {
        for l in (try? JSONDecoder().decode([Line].self, from: Data(contentsOf: Jobs.book))) ?? [] {
            let j = Job(l.song); j.file = l.file; j.shown = l.shown
            if !l.file.isEmpty { guard Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(l.file).path) else { try? Jobs.fm.removeItem(at: Jobs.small(l.song.id)); continue }; j.state = .done }
            all.append(j)
        }
    }
    private func write() { try? JSONEncoder().encode(all.map { Line(song: $0.song, file: $0.file, shown: $0.shown) }).write(to: Jobs.book, options: .atomic) }
    private func tell(_ list: Bool = false) { if list { write() }; NotificationCenter.default.post(name: list ? Jobs.listed : Jobs.changed, object: nil) }
    func job(_ id: String) -> Job? { all.first { $0.song.id == id } }

    /// Diver starts: what never got there begins again.
    func wake() { pump(); tell() }
    func left() { away = true; if going > 0 { awake.stay() } }
    /// Open again: whatever went wrong while nobody was looking gets another chance by itself.
    func back() { away = false; awake.sleep(); for j in all where j.alone { j.alone = false; if case .wrong = j.state { j.state = .wait } }; pump(); tell() }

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
        try? Jobs.fm.removeItem(at: Jobs.small(id)); tell(true); pump()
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
        let x = j.song, raw = Jobs.fm.temporaryDirectory.appendingPathComponent(x.id + ".part"); j.state = .load; j.part = 0; tell()
        Task { await cover(x) }
        j.work = Task { @MainActor in
            var wrong: String?
            do {
                let g = try await Tube.fetch(x.id, to: raw) { p in DispatchQueue.main.async { if p > j.part { j.part = min(p, 1); self.tell() } } }
                j.part = 1; j.size = g.size; j.t.link = g.link; j.t.load = g.load; j.road = g.road.rawValue; tell(); let t = Date()
                let f = await finish(x, raw); try Task.checkCancellation()
                if let f { j.t.make = Date().timeIntervalSince(t); j.file = f; j.state = .done } else { wrong = "The song came broken" }
            } catch is CancellationError {} catch let e as Wire.Cut { if case .noRoad = e { wrong = "No internet" } else { wrong = "The line keeps breaking" } } catch { wrong = error.localizedDescription }
            try? Jobs.fm.removeItem(at: raw); j.work = nil
            guard job(x.id) === j else { if !j.file.isEmpty { try? Jobs.fm.removeItem(at: Jobs.folder.appendingPathComponent(j.file)) }; pump(); return }
            if let wrong { j.alone = away; j.state = .wrong(wrong) }
            write(); pump(); tell()
        }
    }
    /// Cover and names go in, and the song goes to its place. Its file's name, or nothing if the song was broken.
    private func finish(_ x: Song, _ raw: URL) async -> String? {
        let big = await cover(x)
        return await Task.detached(priority: .userInitiated) { () -> String? in
            let c = Jobs.square(big), half = Jobs.fm.temporaryDirectory.appendingPathComponent(x.id + ".m4a"); var name = x.file + ".m4a", n = 2
            defer { for f in [half, Jobs.large(x.id)] { try? Jobs.fm.removeItem(at: f) } }
            do {
                try Box.finish(raw, half, Tags(name: x.name, artist: x.artist, album: x.album, cover: c)); Jobs.lock.lock(); defer { Jobs.lock.unlock() }
                while Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(name).path) { name = "\(x.file) \(n).m4a"; n += 1 }
                try Jobs.fm.moveItem(at: half, to: Jobs.folder.appendingPathComponent(name))
            } catch { return nil }
            if let c, let i = UIImage(data: c)?.preparingThumbnail(of: CGSize(width: 168, height: 168)) { try? i.jpegData(compressionQuality: 0.85)?.write(to: Jobs.small(x.id)) }
            return name
        }.value
    }
    private static let lock = NSLock()
    @discardableResult private func cover(_ s: Song) async -> Data? {
        if let d = try? Data(contentsOf: Jobs.large(s.id)), d.count > 500 { return d }
        // not every video has the large picture; the small one always is there
        var found: Data?
        for u in [s.cover(1200), s.cover(300)] {
            guard found == nil, let u else { continue }
            let d = try? await Tube.sure { () async throws -> Data in let (d, a) = try await Tube.line.data(from: u); return (a as? HTTPURLResponse)?.statusCode == 200 ? d : Data() }
            if let d, d.count > 500 { found = d }
        }
        guard let d = found else { return nil }
        try? d.write(to: Jobs.large(s.id)); return d
    }
    /// A video's picture is wide; a cover is square.
    private static func square(_ d: Data?) -> Data? {
        guard let d, let i = UIImage(data: d), let c = i.cgImage, abs(c.width - c.height) > 2 else { return d }
        let n = min(c.width, c.height); return c.cropping(to: CGRect(x: (c.width - n) / 2, y: (c.height - n) / 2, width: n, height: n)).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.92) } ?? d
    }
}
