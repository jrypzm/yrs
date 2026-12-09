// Download a whole board to Photos — fast. Many images come down at once and are written to the
// camera roll in batches (one Photos transaction per batch) instead of one-at-a-time, so a big board
// finishes in seconds rather than minutes. Full-resolution images; videos are skipped in a bulk run
// (save those from the pin itself). Raw JPEG bytes go straight to Photos with no decode, so the whole
// run stays light on memory even on a 2 GB iPhone.

import Foundation
import Photos

final class BoardArchive {
    private let boardID: String
    private let progress: (String) -> Void
    private let done: (String) -> Void

    private var pins: [Pin] = []
    private var presetPins: [Pin]?          // set by init(pins:) — save these directly, skip board paging
    private var saved = 0, failed = 0, skipped = 0
    private var total = 0
    private var cancelled = false
    private let cap = 2000                 // a safety ceiling for very large boards; Stop ends it sooner

    // Tuned by device RAM: a 2 GB iPhone (6s/SE) fetches fewer at once and writes smaller batches, so
    // peak memory stays low; newer phones go wider and finish faster.
    private let workers: Int
    private let batchSize: Int

    private let session: URLSession

    /// `progress` and `done` are both called on the main queue.
    init(boardID: String, progress: @escaping (String) -> Void, done: @escaping (String) -> Void) {
        self.boardID = boardID
        self.progress = progress
        self.done = done
        let lowRAM = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824 <= 2.5
        workers = lowRAM ? 6 : 10
        batchSize = lowRAM ? 15 : 25
        let c = URLSessionConfiguration.ephemeral
        // caps real parallelism; over HTTP/2 (i.pinimg.com is on Fastly) these connections multiplex
        c.httpMaximumConnectionsPerHost = lowRAM ? 6 : 10
        c.timeoutIntervalForRequest = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpAdditionalHeaders = ["User-Agent": safariUA]
        session = URLSession(configuration: c)
    }

    /// Save an explicit set of pins (e.g. a multi-selection) with the same fast batched engine, skipping
    /// the board-paging step. `progress` and `done` are called on the main queue.
    convenience init(pins: [Pin], progress: @escaping (String) -> Void, done: @escaping (String) -> Void) {
        self.init(boardID: "", progress: progress, done: done)
        self.presetPins = pins
    }

    func cancel() { cancelled = true }     // set and read only on the main queue

    func start() {
        report("Preparing…")
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard let self = self else { return }
            guard status == .authorized || status == .limited else {
                self.finishNow("Allow yrs. pins to add to Photos in Settings › Privacy › Photos.")
                return
            }
            DispatchQueue.main.async {
                if let preset = self.presetPins { self.pins = preset; self.saveAll() }
                else { self.gather(bookmark: nil) }
            }
        }
    }

    /// Page through the whole board first, collecting pins. (Pinterest calls back on the main queue, so
    /// this recursion — and everything after it — runs on main; only the image fetches go off-thread.)
    private func gather(bookmark: String?) {
        if cancelled { return saveAll() }
        report("Finding pins… (\(pins.count))")
        Pinterest.boardFeed(boardID: boardID, bookmark: bookmark) { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let (new, next)):
                self.pins += new
                if let next = next, !self.cancelled, self.pins.count < self.cap {
                    self.gather(bookmark: next)
                } else {
                    self.saveAll()
                }
            case .failure(let e):
                if self.pins.isEmpty { self.finishNow("Couldn't load the board — \(e.description)") }
                else { self.saveAll() }           // save whatever we managed to list
            }
        }
    }

    /// Build the download jobs (skip videos and pins with no image), then run them in batches. On main.
    private func saveAll() {
        if cancelled { return finish() }
        var jobs: [[URL]] = []
        for p in pins {
            if p.isVideo { skipped += 1; continue }        // videos: save from the pin; skipped in bulk
            let urls = p.saveCandidates
            if urls.isEmpty { skipped += 1; continue }
            jobs.append(urls)
        }
        total = jobs.count
        if total == 0 { return finish() }
        runBatch(jobs, from: 0)
    }

    /// One batch at a time: download the batch in parallel, write the whole batch to Photos in a single
    /// transaction, then move to the next. Downloads overlap (up to the worker count); only the Photos
    /// write is grouped — which is the part that was slow when done one image at a time.
    private func runBatch(_ jobs: [[URL]], from start: Int) {
        if cancelled || start >= jobs.count { return finish() }
        let end = min(start + batchSize, jobs.count)
        let slice = Array(jobs[start ..< end])
        report("Saving \(min(end, total)) of \(total)…")
        downloadAll(slice) { [weak self] datas in           // back on main; datas = the clean downloads
            guard let self = self else { return }
            self.failed += slice.count - datas.count
            self.writeBatch(datas) { ok in
                if ok { self.saved += datas.count } else { self.failed += datas.count }
                self.report("Saving \(min(end, self.total)) of \(self.total)…")
                self.runBatch(jobs, from: end)
            }
        }
    }

    /// Download every image in the batch at once (URLSession caps real parallelism to the worker count),
    /// then call back on the main queue with the bytes that came down cleanly.
    private func downloadAll(_ slice: [[URL]], done: @escaping ([Data]) -> Void) {
        let group = DispatchGroup()
        let lock = NSLock()
        var out: [Data] = []
        for urls in slice {
            group.enter()
            fetch(urls) { data in
                if let data = data { lock.lock(); out.append(data); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { done(out) }
    }

    /// Try each candidate URL (orig, then the /originals/ full-res upgrade, then the sized one) until one
    /// returns real bytes. The completion runs on a background queue.
    private func fetch(_ candidates: [URL], done: @escaping (Data?) -> Void) {
        var cands = candidates
        func attempt() {
            guard !cands.isEmpty else { done(nil); return }
            let u = cands.removeFirst()
            session.dataTask(with: u) { d, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if let d = d, !d.isEmpty, (200 ..< 300).contains(code) { done(d) } else { attempt() }
            }.resume()
        }
        attempt()
    }

    /// Write a whole batch of images to Photos in one transaction — far faster than one call per image.
    /// Raw JPEG bytes go straight in (no decode). performChanges is atomic, so if a batch can't be
    /// committed it's tallied as failures and the run carries on with the next batch.
    private func writeBatch(_ datas: [Data], done: @escaping (Bool) -> Void) {
        guard !datas.isEmpty else { done(true); return }
        PHPhotoLibrary.shared().performChanges {
            for d in datas {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: d, options: nil)
            }
        } completionHandler: { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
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
