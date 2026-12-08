// The engine: turn a pasted YouTube link into an audio file on the phone.
// Extraction (finding the real audio stream, solving the signatures) is done on-device by
// YouTubeKit using JavaScriptCore — forced local-only, so nothing goes through anyone's server
// but YouTube itself. Then a plain URLSession downloads the stream to the chosen folder.
//
// Each job can be paused, resumed and cancelled. A paused download keeps the bytes it already has
// (written in place at their real offsets) and continues from there — it never re-downloads what it
// has. Leaving the app doesn't lose the queue: it's saved, and unfinished items pick back up when you
// return. A background grace window lets a download that's nearly done finish after you switch away.

import Foundation
import UIKit
import YouTubeKit

enum AudioFormat: Int { case m4a, best }     // m4a = plays on iPhone; best = highest bitrate (may be Opus)
enum AudioQuality: Int { case high, low }

/// One item in the queue: a link, its nice title, and where it is.
final class Job {
    let id: UUID
    let input: String
    var title: String
    var state: State = .queued
    var progress: Double = 0
    enum State: Equatable { case queued, working, paused, done(String), failed(String) }
    init(input: String, title: String, id: UUID = UUID()) { self.input = input; self.title = title; self.id = id }
}

/// The bytes-so-far of one download, kept while it's paused or between retries: the part file (written
/// in place, so it's a real file with some ranges filled), the stream URL and a ledger of which byte
/// ranges are already done. Reused on resume so nothing is fetched twice.
private final class Partial {
    let tempURL: URL
    var streamURL: URL
    var expiry: Date?
    let ext: String
    let ledger: RangeLedger
    init(tempURL: URL, streamURL: URL, expiry: Date?, ext: String, ledger: RangeLedger) {
        self.tempURL = tempURL; self.streamURL = streamURL; self.expiry = expiry; self.ext = ext; self.ledger = ledger
    }
    /// A little margin: treat a URL about to expire as already expired, so we don't start a doomed fetch.
    var isExpired: Bool { if let e = expiry { return e.timeIntervalSinceNow < 30 } else { return false } }
}

final class Downloader {
    static let shared = Downloader()
    static let changed = Notification.Name("yrs.get.changed")

    private(set) var jobs: [Job] = []
    private(set) var format: AudioFormat
    private(set) var quality: AudioQuality
    private var running = false

    private var tasks: [UUID: Task<Void, Never>] = [:]      // the running download task per job (for pause/cancel)
    private var partials: [UUID: Partial] = [:]             // bytes-so-far for paused / in-flight jobs
    private var bgTask: UIBackgroundTaskIdentifier = .invalid

    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {
        format = AudioFormat(rawValue: UserDefaults.standard.integer(forKey: "fmt")) ?? .m4a
        quality = AudioQuality(rawValue: UserDefaults.standard.integer(forKey: "q")) ?? .high
        restore()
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
        changed(); persist()
        Task { await self.pump() }
    }

    func removeFinished() {
        jobs.removeAll { switch $0.state { case .done, .failed: return true; default: return false } }
        changed(); persist()
    }

    /// Stop a job and forget it — cancels the in-flight download and throws away any part file.
    func cancel(_ job: Job) {
        tasks[job.id]?.cancel()
        tasks[job.id] = nil
        if let tmp = partials[job.id]?.tempURL { try? FileManager.default.removeItem(at: tmp) }
        partials[job.id] = nil
        jobs.removeAll { $0.id == job.id }
        changed(); persist()
    }

    /// Pause an in-progress download. It keeps the bytes it already has; resume continues from there.
    func pause(_ job: Job) {
        guard case .working = job.state else { return }
        job.state = .paused
        tasks[job.id]?.cancel()        // run() sees Task.isCancelled, returns, and leaves the part file in place
        tasks[job.id] = nil
        changed(); persist()
    }

    /// Resume a paused download (or one interrupted by leaving the app).
    func resume(_ job: Job) {
        guard case .paused = job.state else { return }
        job.state = .queued
        changed(); persist()
        Task { await self.pump() }
    }

    /// Nudge the queue — called when the app comes back to the foreground, to restart anything that was
    /// interrupted while it was away.
    func kick() { Task { await self.pump() } }

    private func changed() {
        DispatchQueue.main.async { NotificationCenter.default.post(name: Downloader.changed, object: nil) }
    }

    // MARK: surviving a trip to the background / a relaunch

    /// Keep the app alive briefly after it's backgrounded, so a nearly-finished download can complete.
    private func beginGrace() {
        DispatchQueue.main.async {
            guard self.bgTask == .invalid else { return }
            self.bgTask = UIApplication.shared.beginBackgroundTask(withName: "yrs.get.download") {
                if self.bgTask != .invalid { UIApplication.shared.endBackgroundTask(self.bgTask); self.bgTask = .invalid }
            }
        }
    }

    private func endGrace() {
        DispatchQueue.main.async {
            if self.bgTask != .invalid { UIApplication.shared.endBackgroundTask(self.bgTask); self.bgTask = .invalid }
        }
    }

    /// Save the unfinished queue (just the links, titles and whether paused) so it survives a relaunch.
    private func persist() {
        let open = jobs.compactMap { job -> [String: Any]? in
            switch job.state {
            case .done, .failed: return nil
            case .paused: return ["input": job.input, "title": job.title, "paused": true]
            default: return ["input": job.input, "title": job.title, "paused": false]
            }
        }
        UserDefaults.standard.set(open, forKey: "queue")
    }

    /// Reload the unfinished queue on launch. Interrupted items come back ready to go (they restart from
    /// the beginning — a few seconds for audio); paused ones come back paused for you to resume.
    private func restore() {
        guard let saved = UserDefaults.standard.array(forKey: "queue") as? [[String: Any]] else { return }
        for item in saved {
            guard let input = item["input"] as? String, !input.isEmpty else { continue }
            let job = Job(input: input, title: (item["title"] as? String) ?? input)
            job.state = (item["paused"] as? Bool == true) ? .paused : .queued
            jobs.append(job)
        }
    }

    // MARK: doing the work, one at a time

    private func pump() async {
        if running { return }
        running = true
        beginGrace()
        while let job = jobs.last(where: { $0.state == .queued }) {
            // While backgrounded, don't start (or restart) jobs — the one already running keeps its grace
            // window to finish; the rest wait and pick up again when the app returns to the foreground.
            let backgrounded = await MainActor.run { UIApplication.shared.applicationState == .background }
            if backgrounded { break }
            let t = Task { await self.run(job) }
            tasks[job.id] = t
            await t.value
            tasks[job.id] = nil
        }
        running = false
        endGrace()
        if jobs.contains(where: { $0.state == .queued }) { await pump() }   // catch anything queued at the last moment
    }

    private func run(_ job: Job) async {
        let resuming = partials[job.id]
        job.state = .working
        if resuming == nil { job.progress = 0 }
        changed(); persist()

        do {
            // A usable stream: reuse the paused one's URL if it's still good, else extract a fresh one
            // (keeping the part file + ledger, so a resume after the link expired still continues).
            let p: Partial
            if let existing = resuming, !existing.isExpired {
                p = existing
            } else if let existing = resuming {
                let picked = try await extract(job)
                existing.streamURL = picked.url; existing.expiry = picked.expiry
                p = existing
            } else {
                let picked = try await extract(job)
                p = Partial(tempURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                            streamURL: picked.url, expiry: picked.expiry, ext: picked.ext, ledger: RangeLedger())
            }
            partials[job.id] = p
            try Task.checkCancellation()

            let dl = FileDownloader { frac in job.progress = frac; self.changed() }
            do {
                try await dl.download(p.streamURL, to: p.tempURL, ledger: p.ledger)
            } catch is FileDownloader.Expired {
                let picked = try await extract(job)             // link went stale mid-download → refresh once
                p.streamURL = picked.url; p.expiry = picked.expiry
                try await dl.download(p.streamURL, to: p.tempURL, ledger: p.ledger)
            }

            try Task.checkCancellation()
            let name = try save(p.tempURL, title: job.title, ext: p.ext)
            partials[job.id] = nil
            job.state = .done(name); job.progress = 1; changed(); persist()
        } catch {
            if Task.isCancelled { return }                      // user paused or cancelled — handled already
            let active = await MainActor.run { UIApplication.shared.applicationState == .active }
            if !active, error is URLError {
                job.state = .queued                             // interrupted by leaving the app → resume on return
            } else {
                if let tmp = partials[job.id]?.tempURL { try? FileManager.default.removeItem(at: tmp) }
                partials[job.id] = nil
                job.state = .failed(message(error))
            }
            changed(); persist()
        }
    }

    /// Find the audio stream for a job: pick by the current format/quality, and read the link's expiry.
    private func extract(_ job: Job) async throws -> (url: URL, ext: String, expiry: Date?) {
        guard let yt = youtube(for: job.input) else { throw Fail.badLink }
        async let titleFetch = niceTitle(job.input)
        let streams = try await yt.streams
        if let t = await titleFetch, job.title == job.input || job.title.isEmpty { job.title = t; changed() }
        let audio = streams.filter { $0.includesAudioTrack && !$0.includesVideoTrack }
        let m4a = audio.filter { $0.fileExtension == .m4a }
        let pool = (format == .m4a) ? (m4a.isEmpty ? audio : m4a) : audio
        let chosen = (quality == .high)
            ? pool.max(by: { bitrate($0) < bitrate($1) })
            : pool.min(by: { bitrate($0) < bitrate($1) })
        guard let stream = chosen else { throw Fail.noAudio }
        try await stream.waitUntilAvailable()
        let ext = (stream.fileExtension == .unknown) ? "m4a" : stream.fileExtension.rawValue
        return (stream.url, ext, expiry(of: stream.url))
    }

    /// Googlevideo links carry their own expiry in an `expire=` query item (unix seconds).
    private func expiry(of url: URL) -> Date? {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let e = comps.queryItems?.first(where: { $0.name == "expire" })?.value,
              let t = TimeInterval(e) else { return nil }
        return Date(timeIntervalSince1970: t)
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

/// Downloads a URL to `dest` using several HTTP byte-range requests at once, and can resume: ranges it
/// has already pulled are recorded in a ledger and skipped, so a paused or interrupted download never
/// re-fetches what it has. Bytes are written in place at their real offsets, so the part file on disk is
/// always a correct prefix-and-holes copy — nothing to reassemble.
///
/// YouTube paces a single continuous connection to roughly half the song's playing time — that's the
/// "minutes per song, then it times out (error 1001)" we saw. Each short range request gets its own
/// fresh allocation, so a handful in parallel pulls the file down at full speed. The stream URL from
/// YouTubeKit already has the anti-throttle `n` signature solved, so this is the whole fix.
final class FileDownloader {
    /// Thrown when the server rejects the link (HTTP 403) — it has expired and must be re-extracted.
    struct Expired: Error {}

    private let session: URLSession
    private let onProgress: (Double) -> Void
    private let chunk = 2 * 1024 * 1024      // 2 MB per request — well under YouTube's throttle threshold
    private let lanes = 5                     // parallel range requests (4–6 is the safe range; more risks 429)

    init(progress: @escaping (Double) -> Void) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 90
        cfg.timeoutIntervalForResource = 3600
        cfg.httpMaximumConnectionsPerHost = 6
        cfg.waitsForConnectivity = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
        onProgress = progress
    }

    func download(_ url: URL, to dest: URL, ledger: RangeLedger) async throws {
        let (firstData, total, ranged) = try await probe(url)

        if !ranged {                              // server ignored Range → `firstData` is the whole file
            FileManager.default.createFile(atPath: dest.path, contents: nil)
            let handle = try FileHandle(forWritingTo: dest)
            defer { try? handle.close() }
            try handle.write(contentsOf: firstData)
            onProgress(1); return
        }
        if total <= 0 {                           // ranged but size unknown → one plain streamed fetch
            let (data, _) = try await session.data(from: url)
            FileManager.default.createFile(atPath: dest.path, contents: nil)
            let handle = try FileHandle(forWritingTo: dest)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            onProgress(1); return
        }

        // If a resumed download comes back a different size (different stream), start the ledger over.
        await ledger.setTotal(total)

        if !FileManager.default.fileExists(atPath: dest.path) { FileManager.default.createFile(atPath: dest.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: dest)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(total))      // the file is the final size; we fill it in

        // The first chunk already came back with the probe — write it and record it.
        let firstEnd = min(firstData.count, total) - 1
        if firstEnd >= 0 {
            try handle.seek(toOffset: 0); try handle.write(contentsOf: firstData)
            await ledger.add((0, firstEnd))
        }

        // Every remaining 2 MB range, minus the ones the ledger already has.
        var all: [(Int, Int)] = []
        var s = firstData.count
        while s < total { let e = min(s + chunk, total) - 1; all.append((s, e)); s = e + 1 }
        let todo = await ledger.pending(all)
        let doneBytes = await ledger.doneBytes()
        onProgress(min(Double(doneBytes) / Double(total), 1))
        if todo.isEmpty { onProgress(1); return }

        let writer = ChunkWriter(handle: handle)
        let meter = ProgressMeter(total: total, start: doneBytes, report: onProgress)
        try await withThrowingTaskGroup(of: Void.self) { group in
            var next = 0
            for _ in 0 ..< min(lanes, todo.count) {
                let r = todo[next]; next += 1
                group.addTask { try await self.fetch(url, r, writer, meter, ledger) }
            }
            while try await group.next() != nil {
                if next < todo.count {
                    let r = todo[next]; next += 1
                    group.addTask { try await self.fetch(url, r, writer, meter, ledger) }
                }
            }
        }
        onProgress(1)
    }

    /// First request: returns the first bytes, the total size, and whether the server honors Range.
    private func probe(_ url: URL) async throws -> (head: Data, total: Int, ranged: Bool) {
        var req = URLRequest(url: url)
        req.setValue("bytes=0-\(chunk - 1)", forHTTPHeaderField: "Range")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 403 { throw Expired() }
        guard (200 ... 299).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        if http.statusCode == 206 {
            if let cr = http.value(forHTTPHeaderField: "Content-Range"),
               let slash = cr.split(separator: "/").last, let total = Int(slash) {
                return (data, total, true)
            }
            return (data, -1, true)               // ranged, but couldn't read the total
        }
        return (data, data.count, false)          // 200: Range ignored, `data` is everything
    }

    private func fetch(_ url: URL, _ r: (Int, Int), _ writer: ChunkWriter, _ meter: ProgressMeter, _ ledger: RangeLedger) async throws {
        var attempt = 0
        while true {
            do {
                try Task.checkCancellation()
                var req = URLRequest(url: url)
                req.setValue("bytes=\(r.0)-\(r.1)", forHTTPHeaderField: "Range")
                let (data, resp) = try await session.data(for: req)
                guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                if http.statusCode == 403 { throw Expired() }
                guard (200 ... 299).contains(http.statusCode) else { throw URLError(.badServerResponse) }
                try await writer.write(data, at: r.0)
                await ledger.add((r.0, r.0 + data.count - 1))
                await meter.add(data.count)
                return
            } catch is Expired {
                throw Expired()                   // don't retry an expired link — bubble up to re-extract
            } catch {
                if Task.isCancelled { throw error }   // paused/cancelled — stop promptly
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

/// Which byte ranges are already on disk, so a resume skips them. Keyed by "start-end" so re-recording
/// the same range (e.g. after a retry) can't double-count. If the total size changes between tries (a
/// different stream), the ledger clears itself and the download starts over.
actor RangeLedger {
    private(set) var total = 0
    private var done: [String: Int] = [:]      // "start-end" -> byte count

    func setTotal(_ t: Int) {
        if total != 0 && total != t { done.removeAll() }
        total = t
    }
    func add(_ r: (Int, Int)) { if r.1 >= r.0 { done["\(r.0)-\(r.1)"] = r.1 - r.0 + 1 } }
    func doneBytes() -> Int { done.values.reduce(0, +) }
    func pending(_ all: [(Int, Int)]) -> [(Int, Int)] { all.filter { done["\($0.0)-\($0.1)"] == nil } }
}

/// Sums bytes across lanes and reports 0…1.
actor ProgressMeter {
    private let total: Int
    private var done: Int
    private let report: (Double) -> Void
    init(total: Int, start: Int, report: @escaping (Double) -> Void) { self.total = total; self.done = start; self.report = report }
    func add(_ n: Int) { done += n; report(min(Double(done) / Double(max(total, 1)), 1)) }
}
