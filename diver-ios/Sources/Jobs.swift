// Diver. The songs: what is on its way, and what is on the phone.
//
// Each song is one request for the whole of it. While Diver is open it asks itself, which is the fastest; the moment it is closed,
// everything that isn't there yet is handed to iOS, which goes on without it.
import UIKit

final class Job {
    enum State: Equatable { case wait, load, done, wrong(String) }
    let song: Song
    var state = State.wait, part = 0.0, again = 0, alone = false, shown = true, file = ""
    fileprivate var task: URLSessionTask?, asking: Task<Void, Never>?
    /// How long each step took, in seconds.
    var t = (link: 0.0, load: 0.0, make: 0.0), size = 0, since = Date()
    init(_ s: Song) { song = s }
}

final class Jobs: NSObject, URLSessionDownloadDelegate {
    static let shared = Jobs(), changed = Notification.Name("jobs"), listed = Notification.Name("list")
    /// The newest first.
    private(set) var all: [Job] = []
    var list: [Job] { all.filter { $0.shown } }
    var going: Int { all.reduce(0) { $0 + ($1.state == .wait || $1.state == .load ? 1 : 0) } }
    /// iOS calls when everything it was given is there and Diver was asleep.
    var woken: (() -> Void)?
    private var away = false, grace = UIBackgroundTaskIdentifier.invalid
    private let most = 4                                                  // more at once would only share the same internet

    private lazy var far: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "com.yrs.diver.songs")
        c.isDiscretionary = false; c.sessionSendsLaunchEvents = true; c.httpMaximumConnectionsPerHost = 5; c.timeoutIntervalForResource = 24 * 3600
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    private lazy var near: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.httpMaximumConnectionsPerHost = 5; c.timeoutIntervalForRequest = 25
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    private static let fm = FileManager.default
    static let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static let home: URL = { let u = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Diver"); try? fm.createDirectory(at: u, withIntermediateDirectories: true); return u }()
    private static let book = home.appendingPathComponent("songs.json")
    static func small(_ id: String) -> URL { home.appendingPathComponent(id + ".jpg") }
    private static func large(_ id: String) -> URL { fm.temporaryDirectory.appendingPathComponent(id + ".cover") }

    // MARK: remembering

    private struct Line: Codable { let song: Song, file: String, shown: Bool }
    override init() {
        super.init()
        for l in (try? JSONDecoder().decode([Line].self, from: Data(contentsOf: Jobs.book))) ?? [] {
            let j = Job(l.song); j.file = l.file; j.shown = l.shown
            if !l.file.isEmpty { guard Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(l.file).path) else { try? Jobs.fm.removeItem(at: Jobs.small(l.song.id)); continue }; j.state = .done }
            all.append(j)
        }
    }
    private func write() { try? JSONEncoder().encode(all.map { Line(song: $0.song, file: $0.file, shown: $0.shown) }).write(to: Jobs.book, options: .atomic) }
    private func tell(_ list: Bool = false) { if list { write() }; NotificationCenter.default.post(name: list ? Jobs.listed : Jobs.changed, object: nil) }
    func job(_ id: String) -> Job? { all.first { $0.song.id == id } }

    /// Diver starts: what iOS still has on its way goes on, what never got that far begins again.
    func wake() {
        away = UIApplication.shared.applicationState == .background
        far.getAllTasks { l in DispatchQueue.main.async {
            for x in l where x.state == .running || x.state == .suspended { if let s = Jobs.song(x), let j = self.job(s.id), j.state != .done { j.state = .load; j.task = x } else { x.cancel() } }
            self.pump(); self.tell()
        } }
    }
    func left() {
        guard !away else { return }
        away = true; guard going > 0 else { return }
        // a little time to fetch the links that are still missing
        if grace == .invalid { grace = UIApplication.shared.beginBackgroundTask { self.rest() } }
        for j in all where j.state == .load && j.task != nil { let old = j.task; j.task = nil; old?.cancel(); if let l = Tube.ready(j.song.id) { load(j, l) } else { j.state = .wait } }
        pump()
    }
    /// Open again: whatever went wrong while nobody was looking gets another chance by itself.
    func back() { away = false; rest(); for j in all where j.alone { j.alone = false; if case .wrong = j.state { j.state = .wait; j.again = 0 } }; pump(); tell() }
    private func rest() { if grace != .invalid { UIApplication.shared.endBackgroundTask(grace); grace = .invalid } }

    #if DEMO
    func pretendAway(_ b: Bool) { away = b }
    #endif

    // MARK: what a finger can do

    func get(_ s: Song) {
        if let j = job(s.id) {
            if j.state == .done { if !j.shown { j.shown = true; all.removeAll { $0 === j }; all.insert(j, at: 0); tell(true) }; return }
            guard case .wrong = j.state else { return }
            j.state = .wait; j.again = 0; j.part = 0; pump(); tell(); return
        }
        all.insert(Job(s), at: 0); tell(true); pump()
    }
    /// Off the phone if it is there, and off its way if it isn't yet.
    func delete(_ id: String) {
        guard let j = job(id) else { return }
        j.asking?.cancel(); let t = j.task; j.task = nil; t?.cancel(); all.removeAll { $0 === j }
        if !j.file.isEmpty { try? Jobs.fm.removeItem(at: Jobs.folder.appendingPathComponent(j.file)) }
        try? Jobs.fm.removeItem(at: Jobs.small(id)); tell(true); pump()
    }
    /// The list only. Every song stays on the phone.
    func clear() { for j in all where j.state == .done { j.shown = false }; tell(true) }

    // MARK: fetching

    private func pump() {
        var busy = all.filter { $0.asking != nil || ($0.state == .load && !away) }.count      // away, iOS decides how many at a time
        for j in all.reversed() where j.state == .wait && j.asking == nil {
            if busy >= most { break }
            busy += 1; ask(j)
        }
        if going == 0 { rest() }
    }
    private func ask(_ j: Job) {
        let t = Date()
        j.asking = Task { @MainActor in
            do {
                let l: Link; if let k = Tube.ready(j.song.id) { l = k } else { l = try await Tube.link(j.song.id).0 }
                j.asking = nil; if Task.isCancelled { return }
                j.t.link = Date().timeIntervalSince(t); load(j, l); pump()
            } catch {
                j.asking = nil; if Task.isCancelled { return }
                j.alone = away; j.state = .wrong((error as? URLError)?.code == .notConnectedToInternet ? "No internet" : error.localizedDescription); pump()
            }
            tell()
        }
        Task { await cover(j.song) }
    }
    private func load(_ j: Job, _ l: Link) {
        j.state = .load; j.size = l.size; j.since = Date(); j.part = 0
        var r = URLRequest(url: URL(string: l.url)!); r.setValue(l.agent, forHTTPHeaderField: "User-Agent")
        r.setValue("bytes=0-\(l.size - 1)", forHTTPHeaderField: "Range")                  // with its size said, YouTube sends it at full speed
        let x = (away ? far : near).downloadTask(with: r)
        x.taskDescription = (try? JSONEncoder().encode(j.song)).map { String(decoding: $0, as: UTF8.self) }; x.countOfBytesClientExpectsToReceive = Int64(l.size); j.task = x; x.resume()
    }
    private static func song(_ t: URLSessionTask) -> Song? { t.taskDescription.flatMap { try? JSONDecoder().decode(Song.self, from: Data($0.utf8)) } }
    @discardableResult private func cover(_ s: Song) async -> Data? {
        if let d = try? Data(contentsOf: Jobs.large(s.id)), d.count > 500 { return d }
        guard let u = s.cover(1200), let d = try? await Tube.sure({ () async throws -> Data in let (d, a) = try await Tube.line.data(from: u); if (a as? HTTPURLResponse)?.statusCode != 200 { throw Tube.Trouble.nothing }; return d }), d.count > 500 else { return nil }
        try? d.write(to: Jobs.large(s.id)); return d
    }
    private func mine(_ j: Job, _ t: URLSessionTask, _ s: URLSession) -> Bool { j.task === t || (s === far && j.task?.taskIdentifier == t.taskIdentifier && away) }
    /// A video's picture is wide; a cover is square.
    private static func square(_ d: Data?) -> Data? {
        guard let d, let i = UIImage(data: d), let c = i.cgImage, abs(c.width - c.height) > 2 else { return d }
        let n = min(c.width, c.height); return c.cropping(to: CGRect(x: (c.width - n) / 2, y: (c.height - n) / 2, width: n, height: n)).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.92) } ?? d
    }
    /// Once more with a new link; after the third time it says so.
    private func stumble(_ j: Job, _ why: String, old: Bool = false) {
        #if DEMO
        Tube.trouble.append("\(j.song.name): \(why), \(away ? "closed" : "open"), try \(j.again)")
        #endif
        j.task = nil; j.again += 1; if old { Tube.forget(j.song.id) }; j.part = 0; j.alone = away
        if j.again < 3 { j.state = .wait } else { j.state = .wrong(why) }
        pump(); tell()
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData n: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        guard let x = Jobs.song(t), let j = job(x.id), mine(j, t, s) else { return }
        j.part = min(Double(w) / Double(e > 0 ? e : Int64(max(j.size, 1))), 1); tell()
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        guard let x = Jobs.song(t), let j = job(x.id), j.state != .done else { return }
        let code = (t.response as? HTTPURLResponse)?.statusCode ?? 0; j.t.load = Date().timeIntervalSince(j.since)
        guard code == 200 || code == 206 else { stumble(j, "YouTube answered \(code)", old: true); return }
        let raw = Jobs.fm.temporaryDirectory.appendingPathComponent(x.id + ".part"); try? Jobs.fm.removeItem(at: raw)
        do { try Jobs.fm.moveItem(at: u, to: raw) } catch { stumble(j, "No room on the phone"); return }
        j.task = nil; j.part = 1; let t0 = Date(); tell()
        Task.detached(priority: .userInitiated) {
            let c = Jobs.square(await self.cover(x)), half = Jobs.fm.temporaryDirectory.appendingPathComponent(x.id + ".m4a"); var name = x.file + ".m4a", n = 2, wrong = false
            while Jobs.fm.fileExists(atPath: Jobs.folder.appendingPathComponent(name).path) { name = "\(x.file) \(n).m4a"; n += 1 }
            do { try Box.finish(raw, half, Tags(name: x.name, artist: x.artist, album: x.album, cover: c)); try Jobs.fm.moveItem(at: half, to: Jobs.folder.appendingPathComponent(name)) } catch { wrong = true }
            if !wrong, let c, let i = UIImage(data: c)?.preparingThumbnail(of: CGSize(width: 168, height: 168)) { try? i.jpegData(compressionQuality: 0.85)?.write(to: Jobs.small(x.id)) }
            for f in [raw, half, Jobs.large(x.id)] { try? Jobs.fm.removeItem(at: f) }
            await MainActor.run { [name, wrong] in
                if self.job(x.id) !== j { try? Jobs.fm.removeItem(at: Jobs.folder.appendingPathComponent(name)); try? Jobs.fm.removeItem(at: Jobs.small(x.id)); return }      // deleted meanwhile
                if wrong { self.stumble(j, "The song came broken") } else { j.t.make = Date().timeIntervalSince(t0); j.file = name; j.state = .done; self.write(); self.pump(); self.tell() }
            }
        }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard let e, let x = Jobs.song(t), let j = job(x.id), mine(j, t, s), j.state != .done else { return }
        stumble(j, (e as? URLError)?.code == .notConnectedToInternet ? "No internet" : "\((e as NSError).code) \(e.localizedDescription)")
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession s: URLSession) {
        // the last song may still be getting its cover
        func look(_ n: Int) { if n == 0 || !all.contains(where: { $0.state == .load && $0.part >= 1 }) { woken?(); woken = nil } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { look(n - 1) } } }
        look(40)
    }
}
