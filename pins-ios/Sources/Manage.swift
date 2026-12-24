// Pin and board management shared across screens:
//   • PhotoSaver — save one pin to Photos (photo or video) from anywhere, e.g. a long-press on a grid tile.
//   • BoardMerge — move every pin from one board into another, then remove the emptied board.
//   • BoardDedup — find pins that are the same image and remove the extras, keeping one of each.

import Photos
import UIKit

/// Fetches bytes from i.pinimg.com / v.pinimg.com: no cache, Safari's name.
enum Download {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpMaximumConnectionsPerHost = lowRAM ? 6 : 10
        c.timeoutIntervalForRequest = 30
        c.httpAdditionalHeaders = ["User-Agent": safariUA]
        return URLSession(configuration: c)
    }()

    /// The first candidate that comes back as real bytes.
    static func first(_ candidates: [String]) async -> Data? {
        for s in candidates {
            guard let u = URL(string: s), let (d, r) = try? await session.data(from: u) else { continue }
            if !d.isEmpty, (r as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false { return d }
        }
        return nil
    }

    /// Whether a file is really an MP4/MOV (an 'ftyp' box near the start), never an error page.
    static func looksLikeVideo(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let b = [UInt8](h.readData(ofLength: 12))
        return b.count >= 8 && b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70
    }
}

/// Saves a single pin to Photos. A photo saves the full-resolution original (raw bytes, no re-encode); a video
/// saves the real MP4, or rebuilds one from the stream when that's all there is.
@MainActor
enum PhotoSaver {
    static func save(_ pin: Pin, from vc: UIViewController) {
        Task { @MainActor [weak vc] in
            let msg = await run(pin, vc)
            vc?.flash(msg)
        }
    }

    private static func run(_ pin: Pin, _ vc: UIViewController?) async -> String {
        guard await allowed() else { return "Allow yrs. pins to add to Photos in Settings › Privacy › Photos." }
        guard let v = pin.video else {
            guard !pin.saveCandidates.isEmpty else { return "No picture to save." }
            guard let d = await Download.first(pin.saveCandidates) else { return "Couldn't fetch the picture." }
            return await write { $0.addResource(with: .photo, data: d, options: nil) } ? "Saved to Photos — full quality." : "Couldn't save. Try again."
        }
        let progress = UIAlertController(title: "Saving video", message: "Downloading…", preferredStyle: .alert)
        let job = Task { () -> String in
            if let s = v.saveFile, let u = URL(string: s) {
                guard let (tmp, r) = try? await Download.session.download(from: u),
                      (r as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false else {
                    return "Couldn't download the video. Try again."
                }
                let file = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
                try? FileManager.default.moveItem(at: tmp, to: file)
                return await saveVideoFile(file)
            }
            guard let s = v.hls, let u = URL(string: s) else { return "This one can't be saved here." }
            do {
                let file = try await HLS.assemble(u) { f in progress.message = "Downloading… \(Int(f * 100))%" }
                return await saveVideoFile(file)
            } catch HLS.Failure.ts {
                return "This video uses an older streaming format I can't rebuild on the phone."
            } catch {
                return Task.isCancelled ? "Stopped." : "Couldn't download the video. Try again."
            }
        }
        progress.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in job.cancel() })
        vc?.present(progress, animated: true)
        let msg = await job.value
        if progress.presentingViewController != nil { progress.dismiss(animated: true) }
        return msg
    }

    private static func saveVideoFile(_ file: URL) async -> String {
        defer { try? FileManager.default.removeItem(at: file) }
        guard Download.looksLikeVideo(file) else { return "That didn't come back as a video." }
        return await write { $0.addResource(with: .video, fileURL: file, options: nil) } ? "Video saved to Photos." : "Couldn't save. Try again."
    }

    static func allowed() async -> Bool {
        let s = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return s == .authorized || s == .limited
    }

    /// One Photos transaction.
    static func write(_ add: @escaping (PHAssetCreationRequest) -> Void) async -> Bool {
        (try? await PHPhotoLibrary.shared().performChanges { add(PHAssetCreationRequest.forAsset()) }) != nil
    }
}

/// Pages through a whole board (up to `cap` pins).
func allPins(of boardID: String, cap: Int = 5000, progress: @MainActor (Int) -> Void) async throws -> [Pin] {
    var pins: [Pin] = []
    var bm: String?
    repeat {
        try Task.checkCancellation()
        let page = try await API.boardFeed(boardID, bm)
        pins += page.items
        bm = page.next
        await progress(pins.count)
    } while bm != nil && pins.count < cap
    return pins
}

/// Merge one board into another: move every pin into the target, then — only if every pin moved — remove the
/// emptied source. A few moves run at once to stay quick but gentle.
@MainActor
final class BoardMerge {
    private let fromID: String, toID: String
    private let progress: (String) -> Void
    private let done: (_ moved: Int, _ failed: Int, _ removedSource: Bool, _ error: String?) -> Void
    private var job: Task<Void, Never>?

    init(fromBoardID: String, toBoardID: String, progress: @escaping (String) -> Void, done: @escaping (Int, Int, Bool, String?) -> Void) {
        fromID = fromBoardID; toID = toBoardID; self.progress = progress; self.done = done
    }

    func cancel() { job?.cancel() }

    func start() {
        progress("Finding pins…")
        job = Task { [fromID, toID, progress, done] in
            let pins: [Pin]
            do { pins = try await allPins(of: fromID) { progress("Finding pins… (\($0))") } } catch {
                if !Task.isCancelled { done(0, 0, false, describe(error)) } else { done(0, 0, false, nil) }
                return
            }
            var moved = 0, failed = 0
            await withTaskGroup(of: Bool.self) { g in
                var next = 0
                func add() {
                    guard next < pins.count, !Task.isCancelled else { return }
                    let p = pins[next]; next += 1
                    g.addTask { (try? await API.movePin(p.id, to: toID)) != nil }
                }
                for _ in 0 ..< 4 { add() }
                while let ok = await g.next() {
                    if ok { moved += 1 } else { failed += 1 }
                    progress("Merging… \(moved + failed) of \(pins.count)")
                    add()
                }
            }
            var removed = false
            if !Task.isCancelled, failed == 0 { removed = (try? await API.deleteBoard(fromID)) != nil }
            done(moved, failed, removed, nil)
        }
    }
}

/// Find pins in a board that are the same image and remove the extras, keeping the first of each. Two pins are
/// the same when the picture's file name (the same content hash at every size) matches.
@MainActor
final class BoardDedup {
    private let boardID: String
    private var extras: [Pin] = []
    private var job: Task<Void, Never>?

    init(boardID: String) { self.boardID = boardID }
    func cancel() { job?.cancel() }

    /// `done(count, error)`: how many extra copies can be removed.
    func scan(progress: @escaping (String) -> Void, done: @escaping (Int, String?) -> Void) {
        job = Task { [boardID] in
            do {
                let pins = try await allPins(of: boardID) { progress("Scanning… (\($0))") }
                var seen = Set<String>()
                self.extras = pins.filter { p in
                    guard let key = BoardDedup.identity(p) else { return false }
                    return !seen.insert(key).inserted
                }
                done(self.extras.count, nil)
            } catch {
                done(0, Task.isCancelled ? nil : describe(error))
            }
        }
    }

    /// Removes the duplicates `scan` found. `done(removed, failed)`.
    func removeFound(progress: @escaping (String) -> Void, done: @escaping (Int, Int) -> Void) {
        let list = extras
        job = Task {
            var removed = 0, failed = 0
            await withTaskGroup(of: Bool.self) { g in
                var next = 0
                func add() {
                    guard next < list.count, !Task.isCancelled else { return }
                    let p = list[next]; next += 1
                    g.addTask { (try? await API.deletePin(p.id)) != nil }
                }
                for _ in 0 ..< 4 { add() }
                while let ok = await g.next() {
                    if ok { removed += 1 } else { failed += 1 }
                    progress("Removing… \(removed + failed) of \(list.count)")
                    add()
                }
            }
            done(removed, failed)
        }
    }

    nonisolated static func identity(_ p: Pin) -> String? {
        guard let u = p.gridPicture(sharp: false)?.url, let url = URL(string: u) else { return nil }
        return url.deletingPathExtension().lastPathComponent
    }
}
