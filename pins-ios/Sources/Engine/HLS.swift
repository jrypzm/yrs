// Saving a streaming-only video: the HLS stream's pieces are downloaded in parallel and joined into one
// MP4 with no re-encoding (fMP4 pieces join byte-for-byte). A separate audio track is muxed in.

import AVFoundation
import Foundation

enum HLS {
    enum Failure: Error { case net, ts, save }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpMaximumConnectionsPerHost = 8
        c.timeoutIntervalForRequest = 30
        c.httpAdditionalHeaders = ["User-Agent": safariUA]
        return URLSession(configuration: c)
    }()

    /// A local .mp4 with video and (when the stream has it) audio. `progress` gets 0…1 on the main thread.
    static func assemble(_ master: URL, progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        let t = try await text(master)
        guard t.contains("#EXT-X-STREAM-INF") else {
            return try await download(t, base: master) { f in await progress(f) }
        }
        guard let s = pickStreams(t, base: master) else { throw Failure.net }
        let vWeight = s.audio == nil ? 1.0 : 0.5
        let video = try await download(try await text(s.video), base: s.video) { f in await progress(f * vWeight) }
        guard let a = s.audio, let at = try? await text(a),
              let audio = try? await download(at, base: a, progress: { f in await progress(0.5 + f * 0.4) }) else { return video }
        let out = await mux(video: video, audio: audio)
        await progress(1)
        return out
    }

    private static func text(_ u: URL) async throws -> String {
        let (d, r) = try await session.data(from: u)
        guard (r as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false else { throw Failure.net }
        return String(decoding: d, as: UTF8.self)
    }

    /// An HLS tag attribute, quoted or bare.
    static func attr(_ line: String, _ key: String) -> String {
        guard let r = line.range(of: key + "=") else { return "" }
        let rest = line[r.upperBound...]
        if rest.first == "\"" { return String(rest.dropFirst().prefix { $0 != "\"" }) }
        return String(rest.prefix { $0 != "," && !$0.isWhitespace })
    }

    /// The highest-resolution variant and its audio rendition, if any.
    static func pickStreams(_ master: String, base: URL) -> (video: URL, audio: URL?)? {
        let lines = master.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        var audio: [String: URL] = [:]
        for l in lines where l.hasPrefix("#EXT-X-MEDIA:") && l.contains("TYPE=AUDIO") {
            let gid = attr(l, "GROUP-ID"), uri = attr(l, "URI")
            if !gid.isEmpty, !uri.isEmpty, let u = URL(string: uri, relativeTo: base)?.absoluteURL { audio[gid] = u }
        }
        var best: (score: Int, url: URL, group: String)?
        var pending: (score: Int, group: String)?
        for l in lines {
            if l.hasPrefix("#EXT-X-STREAM-INF") {
                var score = 0
                let res = attr(l, "RESOLUTION").split(separator: "x")
                if res.count == 2, let w = Int(res[0]), let h = Int(res[1]) { score = w * h }
                if score == 0 { score = Int(attr(l, "BANDWIDTH")) ?? 0 }
                pending = (score, attr(l, "AUDIO"))
            } else if let p = pending, !l.isEmpty, !l.hasPrefix("#") {
                if let u = URL(string: l, relativeTo: base)?.absoluteURL, best.map({ p.score > $0.score }) ?? true { best = (p.score, u, p.group) }
                pending = nil
            }
        }
        guard let b = best else { return nil }
        return (b.url, audio[b.group])
    }

    private static func download(_ media: String, base: URL, progress: @escaping @Sendable (Double) async -> Void) async throws -> URL {
        var initURL: URL?
        var segs: [URL] = []
        for raw in media.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MAP:") {
                let uri = attr(line, "URI")
                if !uri.isEmpty { initURL = URL(string: uri, relativeTo: base)?.absoluteURL }
            } else if !line.isEmpty, !line.hasPrefix("#"), let u = URL(string: line, relativeTo: base)?.absoluteURL {
                segs.append(u)
            }
        }
        guard let initURL else { throw Failure.ts }        // no init piece: old MPEG-TS stream
        guard !segs.isEmpty else { throw Failure.net }
        let all = [initURL] + segs
        var parts = [Data?](repeating: nil, count: all.count)
        try await withThrowingTaskGroup(of: (Int, Data).self) { g in
            var next = 0, done = 0
            func add() {
                guard next < all.count else { return }
                let i = next, u = all[i]
                next += 1
                g.addTask {
                    let (d, r) = try await session.data(from: u)
                    guard !d.isEmpty, (r as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false else { throw Failure.net }
                    return (i, d)
                }
            }
            for _ in 0 ..< 8 { add() }
            while let (i, d) = try await g.next() {
                parts[i] = d
                done += 1
                await progress(Double(done) / Double(all.count))
                add()
            }
        }
        var full = Data()
        for p in parts { guard let p else { throw Failure.net }; full.append(p) }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
        do { try full.write(to: out) } catch { throw Failure.save }
        return out
    }

    /// Joins a video-only and an audio-only file without re-encoding (re-encodes only if it must). On any
    /// failure it returns the video-only file, so it's never worse than no audio.
    private static func mux(video: URL, audio: URL) async -> URL {
        defer { try? FileManager.default.removeItem(at: audio) }
        let comp = AVMutableComposition()
        let vAsset = AVURLAsset(url: video), aAsset = AVURLAsset(url: audio)
        guard let vTrack = try? await vAsset.loadTracks(withMediaType: .video).first,
              let vDur = try? await vAsset.load(.duration),
              let vComp = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              (try? vComp.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)) != nil else { return video }
        if let aTrack = try? await aAsset.loadTracks(withMediaType: .audio).first, let aDur = try? await aAsset.load(.duration),
           let aComp = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? aComp.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(vDur, aDur)), of: aTrack, at: .zero)
        }
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality] {
            if let out = await export(comp, preset) { try? FileManager.default.removeItem(at: video); return out }
        }
        return video
    }

    private static func export(_ comp: AVMutableComposition, _ preset: String) async -> URL? {
        guard let ex = AVAssetExportSession(asset: comp, presetName: preset) else { return nil }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("yrs-\(UUID().uuidString).mp4")
        ex.outputURL = out
        ex.outputFileType = .mp4
        await ex.export()
        return ex.status == .completed ? out : nil
    }
}
