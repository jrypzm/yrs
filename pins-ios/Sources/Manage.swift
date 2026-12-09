// Pin and board management that's shared across screens:
//   • PhotoSaver — save one pin to Photos (photo or video) from anywhere, e.g. a long-press on a grid
//     tile, without opening the pin. Same full-quality path the pin screen uses.
//   • BoardMerge — move every pin from one board into another, then remove the emptied board.
//   • BoardDedup — find pins that are the same image and remove the extras, keeping one of each.

import UIKit
import Photos

/// Saves a single pin to Photos. A photo saves the full-resolution original (raw bytes, no re-encode);
/// a video saves the real MP4. It presents its own small progress/result alerts on the view controller
/// you hand it, and retains itself until the save finishes so the caller doesn't have to hold it.
final class PhotoSaver {
    private static var live: [PhotoSaver] = []          // keeps savers alive while they run (main-thread only)
    private let pin: Pin
    private weak var vc: UIViewController?
    private var dlObs: NSKeyValueObservation?

    /// Save `pin` to Photos, showing progress on `vc`. Call on the main queue.
    static func save(_ pin: Pin, from vc: UIViewController) {
        let s = PhotoSaver(pin: pin, vc: vc)
        live.append(s)
        s.run()
    }

    private init(pin: Pin, vc: UIViewController) { self.pin = pin; self.vc = vc }
    private func retire() { PhotoSaver.live.removeAll { $0 === self } }

    /// Show a final message and let go of this saver. Safe from any thread.
    private func tell(_ t: String) {
        DispatchQueue.main.async {
            defer { self.retire() }
            guard let vc = self.vc else { return }
            let a = UIAlertController(title: t, message: nil, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            if let shown = vc.presentedViewController {       // a progress sheet may still be dismissing
                shown.dismiss(animated: true) { vc.present(a, animated: true) }
            } else {
                vc.present(a, animated: true)
            }
        }
    }

    private func run() {
        if pin.isVideo { saveVideo(); return }
        var candidates = pin.saveCandidates
        guard !candidates.isEmpty else { tell("No picture to save."); return }
        func attempt() {
            guard !candidates.isEmpty else { tell("Couldn't fetch the picture."); return }
            let u = candidates.removeFirst()
            URLSession.shared.dataTask(with: u) { [weak self] d, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if let d = d, !d.isEmpty, (200 ..< 300).contains(code) { self.writeToPhotos(d) } else { attempt() }
                }
            }.resume()
        }
        attempt()
    }

    private func writeToPhotos(_ data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard let self = self else { return }
            guard status == .authorized || status == .limited else {
                self.tell("Allow yrs. pins to add to Photos in Settings › Privacy › Photos."); return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            } completionHandler: { ok, err in
                self.tell(ok ? "Saved to Photos — full quality." : "Couldn't save: \(err?.localizedDescription ?? "try again").")
            }
        }
    }

    // MARK: video

    private func saveVideo() {
        if let u = pin.videoFile { downloadVideoFile(u); return }     // direct MP4 — fast path
        if let hls = pin.hlsURL { assembleHLS(hls); return }          // streaming-only — build an MP4 from HLS
        tell("This one can't be saved here. Open the pin to watch it.")
    }

    private func assembleHLS(_ hls: URL) {
        guard let vc = vc else { retire(); return }
        let progress = UIAlertController(title: "Saving video", message: "Preparing… 0%", preferredStyle: .alert)
        progress.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.retire() })
        vc.present(progress, animated: true)
        HLSVideo.assemble(hls, progress: { [weak progress] (frac: Double) in
            progress?.message = "Downloading… \(Int(frac * 100))%"
        }, done: { [weak self, weak progress, weak vc] (file: URL?, code: String?) in
            guard let self = self, let vc = vc, vc.presentedViewController === progress else { self?.retire(); return }
            progress?.dismiss(animated: true) {
                if let file = file {
                    if self.looksLikeVideo(file) { self.writeVideoToPhotos(file) }
                    else { try? FileManager.default.removeItem(at: file); self.tell("Couldn't assemble the video. Open the pin to watch it.") }
                } else if code == "ts" {
                    self.tell("This video uses an older streaming format I can't rebuild on the phone. Open the pin to watch it.")
                } else {
                    self.tell("Couldn't download the video — try again.")
                }
            }
        })
    }

    private func downloadVideoFile(_ u: URL) {
        guard let vc = vc else { retire(); return }
        let progress = UIAlertController(title: "Saving video", message: "Downloading… 0%", preferredStyle: .alert)
        progress.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in self?.dlObs = nil; self?.retire() })
        vc.present(progress, animated: true)
        let task = URLSession.shared.downloadTask(with: u) { [weak self, weak progress, weak vc] tmp, resp, err in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.dlObs = nil
                guard let vc = vc, vc.presentedViewController === progress else { self.retire(); return }   // cancelled
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                let type = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
                progress?.dismiss(animated: true) {
                    guard let tmp = tmp, err == nil, (200 ..< 300).contains(code) else {
                        self.tell("Couldn't download the video — \(err?.localizedDescription ?? "try again")."); return
                    }
                    guard self.looksLikeVideo(tmp) || type.contains("video") else {
                        self.tell("That didn't come back as a video. Open the pin to watch it."); return
                    }
                    let dest = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
                    try? FileManager.default.removeItem(at: dest)
                    do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { self.tell("Couldn't save the video."); return }
                    self.writeVideoToPhotos(dest)
                }
            }
        }
        dlObs = task.progress.observe(\.fractionCompleted) { [weak progress] p, _ in
            DispatchQueue.main.async { progress?.message = "Downloading… \(Int(p.fractionCompleted * 100))%" }
        }
        task.resume()
    }

    private func writeVideoToPhotos(_ file: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard let self = self else { try? FileManager.default.removeItem(at: file); return }
            guard status == .authorized || status == .limited else {
                try? FileManager.default.removeItem(at: file)
                self.tell("Allow yrs. pins to add to Photos in Settings › Privacy › Photos."); return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: file, options: nil)
            } completionHandler: { ok, err in
                try? FileManager.default.removeItem(at: file)
                self.tell(ok ? "Video saved to Photos." : "Couldn't save: \(err?.localizedDescription ?? "try again").")
            }
        }
    }

    /// A quick check that the download is really an MP4/MOV (an 'ftyp' box near the start).
    private func looksLikeVideo(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let b = [UInt8](h.readData(ofLength: 12))
        guard b.count >= 8 else { return false }
        return b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70   // "ftyp"
    }
}

/// Merge one board into another: page the source board, move every pin into the target, then — only if
/// every pin moved cleanly — remove the now-empty source. Pinterest calls back on the main queue, so all
/// of this runs on main; a small amount of moves are kept in flight at once to stay quick but gentle.
final class BoardMerge {
    private let fromID: String
    private let toID: String
    private let progress: (String) -> Void
    private let done: (_ moved: Int, _ failed: Int, _ removedSource: Bool, _ error: String?) -> Void

    private var pins: [Pin] = []
    private var moved = 0, failed = 0
    private var cancelled = false
    private let cap = 5000
    private let concurrency = 4

    init(fromBoardID: String, toBoardID: String,
         progress: @escaping (String) -> Void,
         done: @escaping (Int, Int, Bool, String?) -> Void) {
        self.fromID = fromBoardID
        self.toID = toBoardID
        self.progress = progress
        self.done = done
    }

    func cancel() { cancelled = true }

    func start() { report("Finding pins…"); gather(nil) }

    private func gather(_ bm: String?) {
        if cancelled { return moveAll() }
        Pinterest.boardFeed(boardID: fromID, bookmark: bm) { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let (new, next)):
                self.pins += new
                self.report("Finding pins… (\(self.pins.count))")
                if let next = next, !self.cancelled, self.pins.count < self.cap { self.gather(next) }
                else { self.moveAll() }
            case .failure(let e):
                if self.pins.isEmpty { self.finish(error: e.description) } else { self.moveAll() }
            }
        }
    }

    private func moveAll() {
        let total = pins.count
        if total == 0 { return afterMoves() }     // nothing to move; an empty source still gets removed
        var idx = 0, active = 0
        func launch() {
            while !cancelled && active < concurrency && idx < pins.count {
                let pin = pins[idx]; idx += 1; active += 1
                Pinterest.movePin(pinID: pin.id, toBoardID: toID) { [weak self] err in
                    guard let self = self else { return }
                    if err == nil { self.moved += 1 } else { self.failed += 1 }
                    active -= 1
                    self.report("Merging… \(self.moved + self.failed) of \(total)")
                    if (self.cancelled || idx >= self.pins.count) && active == 0 { self.afterMoves() }
                    else { launch() }
                }
            }
        }
        launch()
    }

    /// Remove the source board only if nothing was left behind — so a pin that failed to move is never lost.
    private func afterMoves() {
        if !cancelled && failed == 0 {
            Pinterest.deleteBoard(boardID: fromID) { [weak self] err in
                self?.finish(error: nil, removedSource: err == nil)
            }
        } else {
            finish(error: nil, removedSource: false)
        }
    }

    private func finish(error: String?, removedSource: Bool = false) {
        DispatchQueue.main.async { self.done(self.moved, self.failed, removedSource, error) }
    }
    private func report(_ s: String) { DispatchQueue.main.async { self.progress(s) } }
}

/// Find pins in a board that are the same image and remove the extras, keeping the first of each. Two pins
/// are "the same" when their image file (the content-hashed name Pinterest serves at every size) matches,
/// so it catches re-pins of the same picture even across different sizes. Scan first, then — after the
/// caller confirms — remove. Runs on the main queue (Pinterest calls back there).
final class BoardDedup {
    private let boardID: String
    private var pins: [Pin] = []
    private var extras: [Pin] = []
    private var removed = 0, failed = 0
    private var cancelled = false
    private let cap = 5000
    private let concurrency = 4
    private var scanProgress: ((String) -> Void)?

    init(boardID: String) { self.boardID = boardID }
    func cancel() { cancelled = true }

    /// Page the board and work out which pins are duplicates. `done(count, error)` on the main queue —
    /// `count` is how many extra copies can be removed.
    func scan(progress: @escaping (String) -> Void, done: @escaping (Int, String?) -> Void) {
        scanProgress = progress
        gather(nil) { [weak self] error in
            guard let self = self else { return }
            if let error = error, self.pins.isEmpty { self.main { done(0, error) }; return }
            var seen = Set<String>(); var dups: [Pin] = []
            for p in self.pins {
                guard let key = BoardDedup.identity(p) else { continue }   // no image key (e.g. a video): leave it
                if seen.contains(key) { dups.append(p) } else { seen.insert(key) }
            }
            self.extras = dups
            self.main { done(dups.count, nil) }
        }
    }

    /// Remove the duplicates found by `scan`, keeping the first of each. `done(removed, failed)` on main.
    func removeFound(progress: @escaping (String) -> Void, done: @escaping (Int, Int) -> Void) {
        let total = extras.count
        if total == 0 || cancelled { main { done(0, 0) }; return }
        var idx = 0, active = 0
        func launch() {
            while !cancelled && active < concurrency && idx < extras.count {
                let pin = extras[idx]; idx += 1; active += 1
                Pinterest.deletePin(pinID: pin.id) { [weak self] err in
                    guard let self = self else { return }
                    if err == nil { self.removed += 1 } else { self.failed += 1 }
                    active -= 1
                    progress("Removing… \(self.removed + self.failed) of \(total)")
                    if (self.cancelled || idx >= self.extras.count) && active == 0 { self.main { done(self.removed, self.failed) } }
                    else { launch() }
                }
            }
        }
        launch()
    }

    private func gather(_ bm: String?, done: @escaping (String?) -> Void) {
        if cancelled { return done(nil) }
        scanProgress?("Scanning… (\(pins.count))")
        Pinterest.boardFeed(boardID: boardID, bookmark: bm) { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let (new, next)):
                self.pins += new
                if let next = next, !self.cancelled, self.pins.count < self.cap { self.gather(next, done: done) }
                else { done(nil) }
            case .failure(let e):
                done(e.description)
            }
        }
    }

    /// The image's content identity: the file name Pinterest serves (same hash at every size), so the
    /// 236x thumbnail and the original share it. Nil when the pin has no still image.
    static func identity(_ p: Pin) -> String? {
        guard let (u, _) = p.gridImage("236x") else { return nil }
        return u.deletingPathExtension().lastPathComponent
    }

    private func main(_ f: @escaping () -> Void) { DispatchQueue.main.async(execute: f) }
}
