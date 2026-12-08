// Download a whole board to Photos — every pin's full-resolution image, saved one at a time so it
// stays light on an old iPhone and gentle on Pinterest. Videos are skipped in a bulk run (save those
// from the pin itself). This is the "save the actual full-size images" people reach for paid tools to do.

import Foundation
import Photos

final class BoardArchive {
    private let boardID: String
    private let progress: (String) -> Void
    private let done: (String) -> Void

    private var pins: [Pin] = []
    private var i = 0
    private var saved = 0, failed = 0, skipped = 0
    private var cancelled = false
    private let cap = 2000                 // a safety ceiling for very large boards; Stop ends it sooner

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpMaximumConnectionsPerHost = 4
        c.timeoutIntervalForRequest = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpAdditionalHeaders = ["User-Agent": safariUA]
        return URLSession(configuration: c)
    }()

    /// `progress` and `done` are both called on the main queue.
    init(boardID: String, progress: @escaping (String) -> Void, done: @escaping (String) -> Void) {
        self.boardID = boardID
        self.progress = progress
        self.done = done
    }

    func cancel() { cancelled = true }

    func start() {
        report("Preparing…")
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard let self = self else { return }
            guard status == .authorized || status == .limited else {
                self.finishNow("Allow yrs. pins to add to Photos in Settings › Privacy › Photos.")
                return
            }
            self.gather(bookmark: nil)
        }
    }

    /// Page through the whole board first, collecting pins, then save them one by one.
    private func gather(bookmark: String?) {
        if cancelled { return saveNext() }
        report("Finding pins… (\(pins.count))")
        Pinterest.boardFeed(boardID: boardID, bookmark: bookmark) { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let (new, next)):
                self.pins += new
                if let next = next, !self.cancelled, self.pins.count < self.cap {
                    self.gather(bookmark: next)
                } else {
                    self.saveNext()
                }
            case .failure(let e):
                if self.pins.isEmpty { self.finishNow("Couldn't load the board — \(e.description)") }
                else { self.saveNext() }       // save whatever we managed to list
            }
        }
    }

    private func saveNext() {
        if cancelled || i >= pins.count { return finish() }
        let pin = pins[i]; i += 1
        report("Saving \(i) of \(pins.count)…")
        if pin.isVideo { skipped += 1; return step() }     // videos: save from the pin; skipped in bulk
        let candidates = pin.saveCandidates
        guard !candidates.isEmpty else { skipped += 1; return step() }
        saveImage(candidates) { [weak self] ok in
            guard let self = self else { return }
            if ok { self.saved += 1 } else { self.failed += 1 }
            self.step()
        }
    }

    /// Try each candidate URL (orig, then the full-res /originals/ upgrade, then the sized one) until one saves.
    private func saveImage(_ candidates: [URL], done: @escaping (Bool) -> Void) {
        var cands = candidates
        func attempt() {
            if cancelled { done(false); return }
            guard !cands.isEmpty else { done(false); return }
            let u = cands.removeFirst()
            session.dataTask(with: u) { d, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                guard let d = d, !d.isEmpty, (200..<300).contains(code) else { attempt(); return }
                PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: d, options: nil)
                } completionHandler: { ok, _ in done(ok) }
            }.resume()
        }
        attempt()
    }

    /// A short pause between saves — gentle on memory and on i.pinimg.com.
    private func step() {
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.saveNext() }
    }

    private func finish() {
        let msg: String
        if saved == 0 && failed == 0 && skipped == 0 {
            msg = cancelled ? "Stopped before anything was saved." : "Nothing to save."
        } else {
            var m = "Saved \(saved) photo\(saved == 1 ? "" : "s") to Photos."
            if skipped > 0 { m += " \(skipped) video\(skipped == 1 ? "" : "s") skipped — save those from the pin." }
            if failed > 0 { m += " \(failed) couldn’t be fetched." }
            msg = cancelled ? "Stopped. " + m : m
        }
        finishNow(msg)
    }

    private func report(_ s: String) { DispatchQueue.main.async { self.progress(s) } }
    private func finishNow(_ s: String) { DispatchQueue.main.async { self.done(s) } }
}
