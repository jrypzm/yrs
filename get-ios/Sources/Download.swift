// The engine: turn a pasted YouTube link into an audio file on the phone.
// Extraction (finding the real audio stream, solving the signatures) is done on-device by
// YouTubeKit using JavaScriptCore — forced local-only, so nothing goes through anyone's server
// but YouTube itself. Then a plain URLSession downloads the stream to the chosen folder.

import Foundation
import YouTubeKit

enum AudioFormat: Int { case m4a, best }     // m4a = plays on iPhone; best = highest bitrate (may be Opus)
enum AudioQuality: Int { case high, low }

/// One item in the queue: a link, its nice title, and where it is.
final class Job {
    let id = UUID()
    let input: String
    var title: String
    var state: State = .queued
    var progress: Double = 0
    enum State: Equatable { case queued, working, done(String), failed(String) }
    init(input: String, title: String) { self.input = input; self.title = title }
}

final class Downloader {
    static let shared = Downloader()
    static let changed = Notification.Name("yrs.get.changed")

    private(set) var jobs: [Job] = []
    private(set) var format: AudioFormat
    private(set) var quality: AudioQuality
    private var running = false

    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {
        format = AudioFormat(rawValue: UserDefaults.standard.integer(forKey: "fmt")) ?? .m4a
        quality = AudioQuality(rawValue: UserDefaults.standard.integer(forKey: "q")) ?? .high
    }

    // MARK: settings

    func setFormat(_ f: AudioFormat) { format = f; UserDefaults.standard.set(f.rawValue, forKey: "fmt") }
    func setQuality(_ q: AudioQuality) { quality = q; UserDefaults.standard.set(q.rawValue, forKey: "q") }

    // MARK: where files are saved (a folder the user picked once, else this app's own Documents)

    func setDestination(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: "dest")
            changed()
        }
    }

    func clearDestination() { UserDefaults.standard.removeObject(forKey: "dest"); changed() }

    private func destinationURL() -> URL? {
        guard let d = UserDefaults.standard.data(forKey: "dest") else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: d, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    var destinationName: String { destinationURL()?.lastPathComponent ?? "yrs. get (this app)" }

    // MARK: the queue

    /// Paste one link or many (separated by spaces or new lines) — each becomes a job.
    func add(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let parts = text.split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).map(String.init)
        for link in (parts.isEmpty ? [text] : parts) {
            jobs.insert(Job(input: link, title: link), at: 0)
        }
        changed()
        Task { await self.pump() }
    }

    func removeFinished() {
        jobs.removeAll { switch $0.state { case .done, .failed: return true; default: return false } }
        changed()
    }

    private func changed() {
        DispatchQueue.main.async { NotificationCenter.default.post(name: Downloader.changed, object: nil) }
    }

    // MARK: doing the work, one at a time

    private func pump() async {
        if running { return }
        running = true
        defer { running = false }
        while let job = jobs.last(where: { $0.state == .queued }) {
            await run(job)
        }
    }

    private func run(_ job: Job) async {
        job.state = .working; job.progress = 0; changed()
        async let titleFetch = niceTitle(job.input)   // fetch the title while extracting, not before it
        do {
            guard let yt = youtube(for: job.input) else { throw Fail.badLink }
            let streams = try await yt.streams
            if let t = await titleFetch { job.title = t; changed() }
            let audio = streams.filter { $0.includesAudioTrack && !$0.includesVideoTrack }
            let m4a = audio.filter { $0.fileExtension == .m4a }
            let pool = (format == .m4a) ? (m4a.isEmpty ? audio : m4a) : audio
            let chosen = (quality == .high)
                ? pool.max(by: { bitrate($0) < bitrate($1) })
                : pool.min(by: { bitrate($0) < bitrate($1) })
            guard let stream = chosen else { throw Fail.noAudio }
            try await stream.waitUntilAvailable()
            let ext = (stream.fileExtension == .unknown) ? "m4a" : stream.fileExtension.rawValue
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let dl = FileDownloader { p in job.progress = p; self.changed() }
            try await dl.download(stream.url, to: tmp)
            let name = try save(tmp, title: job.title, ext: ext)
            job.state = .done(name); job.progress = 1; changed()
        } catch {
            job.state = .failed(message(error)); changed()
        }
    }

    private func youtube(for input: String) -> YouTube? {
        let s = input.trimmingCharacters(in: .whitespaces)
        if s.contains("://"), let u = URL(string: s) {
            return YouTube(url: u, methods: [.local])
        }
        guard !s.isEmpty else { return nil }
        return YouTube(videoID: s, methods: [.local])
    }

    private func bitrate(_ s: YouTubeKit.Stream) -> Int { s.averageBitrate ?? s.bitrate ?? 0 }

    /// The video's real title, from YouTube's public oEmbed endpoint (no login, very stable).
    private func niceTitle(_ input: String) async -> String? {
        guard let enc = input.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let u = URL(string: "https://www.youtube.com/oembed?url=\(enc)&format=json"),
              let (d, _) = try? await URLSession.shared.data(from: u),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let t = j["title"] as? String, !t.isEmpty else { return nil }
        return t
    }

    private func save(_ tmp: URL, title: String, ext: String) throws -> String {
        let dest = destinationURL()
        let scoped = dest?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { dest?.stopAccessingSecurityScopedResource() } }
        let folder = dest ?? docs
        let base = cleanName(title)
        var out = folder.appendingPathComponent("\(base).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: out.path) {
            out = folder.appendingPathComponent("\(base) \(n).\(ext)"); n += 1
        }
        try FileManager.default.moveItem(at: tmp, to: out)
        return out.lastPathComponent
    }

    private func cleanName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?*\"<>|")
        let joined = s.components(separatedBy: bad).joined(separator: " ")
        let trimmed = joined.trimmingCharacters(in: .whitespacesAndNewlines)
        let capped = String(trimmed.prefix(80)).trimmingCharacters(in: .whitespaces)
        return capped.isEmpty ? "audio" : capped
    }

    private func message(_ e: Error) -> String {
        if let f = e as? Fail { return f.text }
        return String("\(e)".prefix(140))
    }

    enum Fail: Error { case badLink, noAudio
        var text: String { self == .badLink ? "Not a valid YouTube link" : "No audio stream found" }
    }
}

/// Downloads a URL to `dest` using several HTTP byte-range requests at once.
///
/// YouTube paces a single continuous connection to roughly half the song's playing time — that's
/// the "minutes per song, then it times out (error 1001)" we saw. Each short range request gets its
/// own fresh allocation, so a handful in parallel pulls the file down at full speed. The stream URL
/// from YouTubeKit already has the anti-throttle `n` signature solved, so this is the whole fix.
/// If the server ignores Range (sends the whole file at once), we just take that.
final class FileDownloader {
    private let session: URLSession
    private let onProgress: (Double) -> Void
    private let chunk = 2 * 1024 * 1024      // 2 MB per request — well under YouTube's throttle threshold
    private let lanes = 5                    // parallel range requests (4–6 is the safe range; more risks 429)

    init(progress: @escaping (Double) -> Void) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 90       // generous, but each request is small so this is just a backstop
        cfg.timeoutIntervalForResource = 3600
        cfg.httpMaximumConnectionsPerHost = 6
        cfg.waitsForConnectivity = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
        onProgress = progress
    }

    func download(_ url: URL, to dest: URL) async throws {
        FileManager.default.createFile(atPath: dest.path, contents: nil)
        let handle = try FileHandle(forWritingTo: dest)
        var ok = false
        defer { try? handle.close(); if !ok { try? FileManager.default.removeItem(at: dest) } }

        let (head, total, ranged) = try await probe(url)

        if !ranged {                              // server ignored Range → `head` is the whole file
            try handle.seek(toOffset: 0); try handle.write(contentsOf: head)
            onProgress(1); ok = true; return
        }
        if total < 0 {                            // ranged but size unknown → one plain streamed fetch
            let (data, _) = try await session.data(from: url)
            try handle.seek(toOffset: 0); try handle.write(contentsOf: data)
            onProgress(1); ok = true; return
        }

        try handle.seek(toOffset: 0); try handle.write(contentsOf: head)
        if total <= head.count { onProgress(1); ok = true; return }
        onProgress(Double(head.count) / Double(total))

        var ranges: [(Int, Int)] = []
        var s = head.count
        while s < total { let e = min(s + chunk, total) - 1; ranges.append((s, e)); s = e + 1 }

        let writer = ChunkWriter(handle: handle)
        let meter = ProgressMeter(total: total, start: head.count, report: onProgress)
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            for _ in 0..<min(lanes, ranges.count) { let r = ranges[next]; next += 1; group.addTask { try await self.fetch(url, r, writer, meter) } }
            while try await group.next() != nil {
                if next < ranges.count { let r = ranges[next]; next += 1; group.addTask { try await self.fetch(url, r, writer, meter) } }
            }
        }
        onProgress(1); ok = true
    }

    /// First request: returns the first bytes, the total size, and whether the server honors Range.
    private func probe(_ url: URL) async throws -> (head: Data, total: Int, ranged: Bool) {
        var req = URLRequest(url: url)
        req.setValue("bytes=0-\(chunk - 1)", forHTTPHeaderField: "Range")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        if http.statusCode == 206 {
            if let cr = http.value(forHTTPHeaderField: "Content-Range"),
               let slash = cr.split(separator: "/").last, let total = Int(slash) {
                return (data, total, true)
            }
            return (data, -1, true)               // ranged, but couldn't read the total
        }
        return (data, data.count, false)          // 200: Range ignored, `data` is everything
    }

    private func fetch(_ url: URL, _ r: (Int, Int), _ writer: ChunkWriter, _ meter: ProgressMeter) async throws {
        var attempt = 0
        while true {
            do {
                var req = URLRequest(url: url)
                req.setValue("bytes=\(r.0)-\(r.1)", forHTTPHeaderField: "Range")
                let (data, resp) = try await session.data(for: req)
                guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw URLError(.badServerResponse) }
                try await writer.write(data, at: r.0)
                await meter.add(data.count)
                return
            } catch {
                attempt += 1
                if attempt >= 3 { throw error }
                try? await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)   // back off, then retry this chunk
            }
        }
    }
}

/// One file handle, written from several lanes at once (chunks arrive out of order), so serialize it.
actor ChunkWriter {
    private let handle: FileHandle
    init(handle: FileHandle) { self.handle = handle }
    func write(_ data: Data, at offset: Int) throws {
        try handle.seek(toOffset: UInt64(offset))
        try handle.write(contentsOf: data)
    }
}

/// Sums bytes across lanes and reports 0…1.
actor ProgressMeter {
    private let total: Int
    private var done: Int
    private let report: (Double) -> Void
    init(total: Int, start: Int, report: @escaping (Double) -> Void) { self.total = total; self.done = start; self.report = report }
    func add(_ n: Int) { done += n; report(min(Double(done) / Double(max(total, 1)), 1)) }
}
