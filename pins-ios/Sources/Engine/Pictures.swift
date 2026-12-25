// Pictures, made for smooth scrolling on an iPhone 6s:
//   • each picture is decoded once, off the main thread, at exactly the pixel size it's shown, with its rounded
//     corners drawn in (on the black of the screen), so a tile on screen is a plain opaque bitmap: no decoding,
//     no corner clipping and no off-screen passes while you scroll;
//   • decoding runs on one serial queue (Apple's advice: decoding many at once uses too many threads);
//   • Pinterest's files never change, so their original bytes are kept on disk as they came (no re-compressing);
//   • the same picture asked for twice is fetched once, and a fetch nobody wants any more is cancelled.

import ImageIO
import UIKit

/// What to draw: a URL at a size in pixels, either filling it with rounded corners (tiles, covers, avatars) or
/// just fitting inside it (full pictures).
struct PictureRequest: Sendable, Hashable {
    let url: String
    let width: Int
    let height: Int
    let corner: Int
    let fill: Bool
    let scale: CGFloat

    /// A tile: `size` in points, filled, with rounded corners baked in.
    static func tile(_ url: String, size: CGSize, corner: CGFloat, scale: CGFloat) -> PictureRequest {
        PictureRequest(url: url, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()),
                       corner: Int((corner * scale).rounded()), fill: true, scale: scale)
    }

    /// A whole picture, no larger than `maxPoints` on its longest side.
    static func fit(_ url: String, maxPoints: CGFloat, scale: CGFloat) -> PictureRequest {
        let px = Int((maxPoints * scale).rounded())
        return PictureRequest(url: url, width: px, height: px, corner: 0, fill: false, scale: scale)
    }

    var key: String { "\(fill ? "f" : "w")\(width)x\(height)r\(corner)|\(url)" }
}

/// Lets a value that is safe in practice (an immutable decoded image) cross between threads.
struct Sent<T>: @unchecked Sendable { let value: T }

final class Pictures: @unchecked Sendable {
    static let shared = Pictures()

    private let memory: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        // decoded tiles are big (a 6s tile is ~0.6 MB): a 2 GB phone keeps about 70 of them, newer phones far more
        c.totalCostLimit = lowRAM ? 44_000_000 : 160_000_000
        return c
    }()

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpMaximumConnectionsPerHost = lowRAM ? 6 : 8
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": safariUA, "Accept": "image/jpeg,image/*;q=0.8"]
        return URLSession(configuration: c)
    }()

    private let decoder = DispatchQueue(label: "yrs.pins.decode", qos: .userInitiated)
    private let writer = DispatchQueue(label: "yrs.pins.disk", qos: .utility)
    private let lock = NSLock()
    private var flights: [String: Flight] = [:]
    private var _privateMode = false
    /// On while the private section is open: pictures are still kept in memory, but never written to disk.
    var privateMode: Bool {
        get { locked { _privateMode } }
        set { locked { _privateMode = newValue } }
    }

    /// NSLock.withLock needs iOS 16; this is the same thing for iOS 15.
    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private final class Flight {
        let task: Task<Sent<UIImage?>, Never>
        var waiters = 0
        init(_ t: Task<Sent<UIImage?>, Never>) { task = t }
    }

    private let dir: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("yrs-pictures", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    // MARK: asking for pictures

    /// Already decoded and in memory: shown in the same frame, no waiting.
    func cached(_ r: PictureRequest) -> UIImage? { memory.object(forKey: r.key as NSString) }

    /// The picture, from memory, disk or the network. Cancelling the calling task lets go of it; the fetch itself
    /// stops once nobody is waiting for it.
    func load(_ r: PictureRequest) async -> UIImage? {
        if let i = cached(r) { return i }
        let key = r.key
        let flight: Flight = locked {
            if let f = flights[key] { f.waiters += 1; return f }
            let f = Flight(Task(priority: .userInitiated) { [self] in Sent(value: await self.produce(r)) })
            f.waiters = 1
            flights[key] = f
            return f
        }
        let result = await withTaskCancellationHandler {
            await flight.task.value
        } onCancel: {
            self.release(key)
        }
        locked {
            if let f = flights[key], f === flight {
                f.waiters -= 1
                if f.waiters <= 0 { flights[key] = nil }
            }
        }
        return Task.isCancelled ? nil : result.value
    }

    /// A picture's original bytes (disk copy, offline copy, or downloaded and then kept on disk).
    func bytes(_ url: String) async -> Data? {
        let file = diskURL(url)
        if let d = (try? Data(contentsOf: file, options: .mappedIfSafe)) ?? Offline.shared.data(url) { return d }
        guard let u = URL(string: url), let (d, resp) = try? await session.data(from: u),
              (resp as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false, !d.isEmpty else { return nil }
        if !privateMode { writer.async { try? d.write(to: file, options: .atomic) } }
        return d
    }

    /// Fetch and decode ahead of time; cancel the returned task if it's no longer needed.
    @discardableResult
    func prefetch(_ r: PictureRequest) -> Task<Void, Never>? {
        if cached(r) != nil { return nil }
        return Task(priority: .utility) { _ = await self.load(r) }
    }

    private func release(_ key: String) {
        locked {
            guard let f = flights[key] else { return }
            f.waiters -= 1
            if f.waiters <= 0 { f.task.cancel(); flights[key] = nil }
        }
    }

    /// Let go of every decoded picture (memory warning, going to the background). The disk copies stay.
    func forget() { memory.removeAllObjects() }

    // MARK: making one

    private func produce(_ r: PictureRequest) async -> UIImage? {
        let file = diskURL(r.url)
        var data = (try? Data(contentsOf: file, options: .mappedIfSafe)) ?? Offline.shared.data(r.url)
        if data == nil {
            guard !Task.isCancelled, let u = URL(string: r.url),
                  let (d, resp) = try? await session.data(from: u),
                  (resp as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? false, !d.isEmpty else { return nil }
            data = d
            if !privateMode { writer.async { try? d.write(to: file, options: .atomic) } }
        }
        guard let bytes = data, !Task.isCancelled else { return nil }
        let image: Sent<UIImage?> = await withCheckedContinuation { cont in
            decoder.async {
                let img = autoreleasepool { Pictures.decode(bytes, r) }
                cont.resume(returning: Sent(value: img))
            }
        }
        if let img = image.value {
            let cost = (img.cgImage?.bytesPerRow ?? 0) * (img.cgImage?.height ?? 0)
            memory.setObject(img, forKey: r.key as NSString, cost: cost)
        }
        return image.value
    }

    private static let rgb = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Decodes at the needed size and, for tiles, draws it into an opaque bitmap with rounded corners.
    static func decode(_ data: Data, _ r: PictureRequest) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] ?? [:]
        let sw = Double(JV.int(props[kCGImagePropertyPixelWidth])), sh = Double(JV.int(props[kCGImagePropertyPixelHeight]))
        let longest = max(sw, sh)
        var maxPx = Double(max(r.width, r.height))
        if r.fill, sw > 0, sh > 0 {
            // big enough to cover the tile in both directions
            let k = max(Double(r.width) / sw, Double(r.height) / sh)
            maxPx = ceil(longest * k)
        }
        if longest > 0 { maxPx = min(maxPx, longest) }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPx),
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        guard r.fill, r.width > 0, r.height > 0 else { return UIImage(cgImage: cg, scale: r.scale, orientation: .up) }

        let w = r.width, h = r.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            return UIImage(cgImage: cg, scale: r.scale, orientation: .up)
        }
        ctx.setFillColor(gray: 0, alpha: 1)       // the screen's black shows in the corners
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        if r.corner > 0 {
            // UIKit's rounded rectangle has the continuous ("squircle") corners the rest of iOS uses
            ctx.addPath(UIBezierPath(roundedRect: bounds, cornerRadius: CGFloat(r.corner)).cgPath)
            ctx.clip()
        }
        let iw = Double(cg.width), ih = Double(cg.height)
        let k = max(Double(w) / iw, Double(h) / ih)
        let dw = iw * k, dh = ih * k
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: (Double(w) - dw) / 2, y: (Double(h) - dh) / 2, width: dw, height: dh))
        guard let out = ctx.makeImage() else { return nil }
        return UIImage(cgImage: out, scale: r.scale, orientation: .up)
    }

    // MARK: disk

    private func diskURL(_ url: String) -> URL {
        var h: UInt64 = 14695981039346656037          // FNV-1a: a stable file name for the URL
        for b in url.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return dir.appendingPathComponent(String(h, radix: 16))
    }

    /// Keeps the disk copies under 250 MB, oldest first. Runs in the background at launch.
    func trimDisk() {
        writer.async { [dir] in
            let fm = FileManager.default
            let keys: [URLResourceKey] = [.contentAccessDateKey, .contentModificationDateKey, .totalFileAllocatedSizeKey]
            guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys) else { return }
            var items = files.map { u -> (URL, Date, Int) in
                let v = try? u.resourceValues(forKeys: Set(keys))
                return (u, v?.contentAccessDate ?? v?.contentModificationDate ?? .distantPast, v?.totalFileAllocatedSize ?? 0)
            }
            var total = items.reduce(0) { $0 + $1.2 }
            let cap = 250_000_000
            guard total > cap else { return }
            items.sort { $0.1 < $1.1 }
            for (u, _, size) in items where total > cap * 8 / 10 {
                try? fm.removeItem(at: u)
                total -= size
            }
        }
    }

    /// Opens the connection to the picture server early, so the first tiles don't wait for it.
    func warm() {
        var r = URLRequest(url: URL(string: "https://i.pinimg.com/")!)
        r.httpMethod = "HEAD"
        session.dataTask(with: r).resume()
    }
}
