// Diver. The downloads. Each song is one request for the whole of it, handed to iOS, which goes on with it while the app is closed.
import Foundation

final class Job {
    enum State: Equatable { case link, load, wait, done(String), wrong(String) }
    let song: Song
    var state = State.link, part = 0.0, again = false, began = Date()
    /// How long each step took, in seconds.
    var t = (link: 0.0, load: 0.0, make: 0.0), size = 0, rate = 0, loading = Date()
    init(_ s: Song) { song = s }
}

final class Jobs: NSObject, URLSessionDownloadDelegate {
    static let shared = Jobs()
    static let changed = Notification.Name("jobs")
    private(set) var all: [Job] = []
    /// iOS calls when everything it was given is there and the app was asleep.
    var woken: (() -> Void)?
    /// With iOS (goes on while the app is closed), or by the app itself: to see which is faster.
    var asleep = true

    private lazy var far: URLSession = {
        let c = URLSessionConfiguration.background(withIdentifier: "com.yrs.diver.songs")
        c.isDiscretionary = false; c.sessionSendsLaunchEvents = true; c.httpMaximumConnectionsPerHost = 5; c.timeoutIntervalForResource = 6 * 3600
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    private lazy var near: URLSession = {
        let c = URLSessionConfiguration.ephemeral; c.httpMaximumConnectionsPerHost = 5
        return URLSession(configuration: c, delegate: self, delegateQueue: .main)
    }()
    static let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private static let covers = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]

    /// Songs that were on their way when the app was closed.
    func wake() {
        far.getAllTasks { l in DispatchQueue.main.async { for x in l where x.state == .running || x.state == .suspended { if let s = Jobs.song(x), self.job(s.id) == nil { let j = Job(s); j.state = .load; self.all.insert(j, at: 0) } }; self.tell() } }
    }
    func forget(_ id: String) { all.removeAll { $0.song.id == id } }
    func job(_ id: String) -> Job? { all.first { $0.song.id == id } }
    private func tell() { NotificationCenter.default.post(name: Jobs.changed, object: nil) }
    private static func song(_ t: URLSessionTask) -> Song? { t.taskDescription.flatMap { try? JSONDecoder().decode(Song.self, from: Data($0.utf8)) } }

    func get(_ s: Song) {
        if let j = job(s.id) { if case .wrong = j.state { all.removeAll { $0 === j } } else { return } }
        let j = Job(s); all.insert(j, at: 0); tell(); Task { await cover(s) }; begin(j)
    }
    private func begin(_ j: Job) {
        j.state = .link; let t = Date()
        Task { @MainActor in
            do {
                let l: Link; if let k = Tube.ready(j.song.id) { l = k } else { l = try await Tube.link(j.song.id).0 }
                j.t.link = Date().timeIntervalSince(t); j.size = l.size; j.rate = l.rate; j.state = .load; j.loading = Date()
                var r = URLRequest(url: URL(string: l.url)!); r.setValue(l.agent, forHTTPHeaderField: "User-Agent")
                r.setValue("bytes=0-\(l.size - 1)", forHTTPHeaderField: "Range")       // with its size said, YouTube sends it at full speed
                let x = (asleep ? far : near).downloadTask(with: r)
                x.taskDescription = (try? JSONEncoder().encode(j.song)).map { String(decoding: $0, as: UTF8.self) }; x.countOfBytesClientExpectsToReceive = Int64(l.size); x.resume()
            } catch { j.state = .wrong(error.localizedDescription) }
            tell()
        }
    }
    private func place(_ s: Song) -> URL { Jobs.covers.appendingPathComponent(s.id + ".jpg") }
    @discardableResult private func cover(_ s: Song) async -> Data? {
        if let d = try? Data(contentsOf: place(s)), d.count > 500 { return d }
        guard let u = s.cover(1200), let (d, a) = try? await Tube.line.data(from: u), (a as? HTTPURLResponse)?.statusCode == 200, d.count > 500 else { return nil }
        try? d.write(to: place(s)); return d
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData n: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        guard let x = Jobs.song(t), let j = job(x.id) else { return }
        j.part = Double(w) / Double(e > 0 ? e : Int64(max(j.size, 1))); tell()
    }
    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo u: URL) {
        guard let x = Jobs.song(t) else { return }
        let j = job(x.id) ?? { let j = Job(x); all.insert(j, at: 0); return j }(), code = (t.response as? HTTPURLResponse)?.statusCode ?? 0
        j.t.load = Date().timeIntervalSince(j.loading)
        guard code == 200 || code == 206 else {
            // a link that has grown old: once more with a new one
            if !j.again { j.again = true; Tube.forget(x.id); begin(j) } else { j.state = .wrong("YouTube answered \(code)") }
            tell(); return
        }
        let raw = FileManager.default.temporaryDirectory.appendingPathComponent(x.id + ".part"); try? FileManager.default.removeItem(at: raw)
        do { try FileManager.default.moveItem(at: u, to: raw) } catch { j.state = .wrong(error.localizedDescription); tell(); return }
        j.state = .wait; j.part = 1; let t0 = Date(); tell()
        Task.detached(priority: .userInitiated) {
            let c = await self.cover(x); var name = x.file + ".m4a", n = 2
            while FileManager.default.fileExists(atPath: Jobs.folder.appendingPathComponent(name).path) { name = "\(x.file) \(n).m4a"; n += 1 }
            let half = FileManager.default.temporaryDirectory.appendingPathComponent(x.id + ".m4a"); var wrong: String?
            do { try Box.finish(raw, half, Tags(name: x.name, artist: x.artist, album: x.album, cover: c)); try FileManager.default.moveItem(at: half, to: Jobs.folder.appendingPathComponent(name)) } catch { wrong = "\(error)" }
            try? FileManager.default.removeItem(at: raw); try? FileManager.default.removeItem(at: self.place(x))
            await MainActor.run { [name, wrong] in j.t.make = Date().timeIntervalSince(t0); j.state = wrong.map { .wrong($0) } ?? .done(name); self.tell() }
        }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError e: Error?) {
        guard let e, let x = Jobs.song(t), let j = job(x.id) else { return }
        if !j.again { j.again = true; Tube.forget(x.id); begin(j) } else { j.state = .wrong(e.localizedDescription) }
        tell()
    }
    func urlSessionDidFinishEvents(forBackgroundURLSession s: URLSession) { woken?(); woken = nil }
}
