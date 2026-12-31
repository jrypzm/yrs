// Pearl. Covers, never larger in memory than they are on screen, and the one colour each of them gives.
import AudioToolbox
import AVFoundation
import ImageIO
import UIKit

enum Art {
    private static let small: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 160; return c }()
    private static let line: OperationQueue = { let q = OperationQueue(); q.maxConcurrentOperationCount = 2; q.qualityOfService = .userInitiated; return q }()
    private static let shelf: URL = {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private static var waiting: [NSString: [(UIImage) -> Void]] = [:]       // main thread only

    /// Only the big ones and the many: visible covers stay with the rows that show them.
    static func forget() { small.removeAllObjects(); hold.lock(); held = nil; hold.unlock() }

    // ---------- the one that plays ----------

    /// The player, its colour, its melting picture and the widgets all want the cover of the song that plays, and all at the same moment.
    /// It is read from the file once, as large as the screen is wide, and everything smaller is made from that.
    private static var held: (key: String, image: UIImage?)?
    private static let hold = NSLock()
    private static let whole: CGFloat = min(UIScreen.main.nativeBounds.width, UIScreen.main.nativeBounds.height)
    static func playing(_ t: Track, px: CGFloat) -> UIImage? {
        guard px <= whole else { return file(t, px: px) }
        hold.lock()
        if held?.key != t.artKey { held = (t.artKey, file(t, px: whole)) }
        let i = held!.image
        hold.unlock()
        guard let c = i?.cgImage, CGFloat(min(c.width, c.height)) > px * 1.5 else { return i }
        let k = px / CGFloat(min(c.width, c.height)), w = Int((CGFloat(c.width) * k).rounded()), h = Int((CGFloat(c.height) * k).rounded())
        guard let x = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return i }
        x.interpolationQuality = .high
        x.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
        return x.makeImage().map { UIImage(cgImage: $0) } ?? i
    }

    // ---------- small ----------

    static func ready(_ t: Track, _ side: CGFloat = 50, _ radius: CGFloat = 7) -> UIImage? { small.object(forKey: "\(t.artKey)|\(side)" as NSString) }

    /// A cover with its corners already cut, on black, so scrolling has nothing left to work out.
    static func thumb(_ t: Track, _ side: CGFloat = 50, _ radius: CGFloat = 7, then: @escaping (UIImage) -> Void) {
        let key = "\(t.artKey)|\(side)" as NSString
        if let i = small.object(forKey: key) { then(i); return }
        if waiting[key] != nil { waiting[key]!.append(then); return }
        waiting[key] = [then]
        line.addOperation {
            let name = shelf.appendingPathComponent(mark("\(t.artKey)|\(side)"))
            var i = (try? Data(contentsOf: name)).flatMap { $0.isEmpty ? letter(t, side: side, radius: radius) : UIImage(data: $0, scale: 2)?.preparingForDisplay() }
            if i == nil {
                if let c = file(t, px: side * 2) {
                    let made = cut(side, radius) { r in
                        let s = max(r.width / c.size.width, r.height / c.size.height), w = c.size.width * s, h = c.size.height * s
                        c.draw(in: CGRect(x: (r.width - w) / 2, y: (r.height - h) / 2, width: w, height: h))
                    }
                    try? made.jpegData(compressionQuality: 0.9)?.write(to: name)
                    i = made
                } else {
                    try? Data().write(to: name)          // no picture: worth knowing, so the file isn't opened again
                    i = letter(t, side: side, radius: radius)
                }
            }
            let done = i!
            DispatchQueue.main.async {
                small.setObject(done, forKey: key)
                waiting.removeValue(forKey: key)?.forEach { $0(done) }
            }
        }
    }

    private static func mark(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 36)
    }

    private static func cut(_ side: CGFloat, _ radius: CGFloat, _ draw: (CGRect) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 2; f.opaque = true; f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { c in
            let r = CGRect(x: 0, y: 0, width: side, height: side)
            UIColor.black.setFill(); c.fill(r)
            if radius > 0 { UIBezierPath(roundedRect: r, cornerRadius: radius).addClip() }
            c.cgContext.interpolationQuality = .high
            draw(r)
        }
    }

    /// A calm tile with one letter when there is no cover.
    static func letter(_ t: Track, side: CGFloat, radius: CGFloat) -> UIImage {
        cut(side, radius) { r in
            Ink.tile.setFill(); UIRectFill(r)
            let l = (t.album.isBlank ? "Unknown album" : t.album).first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "♪"
            let a: [NSAttributedString.Key: Any] = [.font: UIFont(name: "InterDisplay-Bold", size: side * 0.42) ?? .boldSystemFont(ofSize: side * 0.42), .foregroundColor: Ink.letter]
            let s = (l as NSString).size(withAttributes: a)
            (l as NSString).draw(at: CGPoint(x: (r.width - s.width) / 2, y: (r.height - s.height) / 2), withAttributes: a)
        }
    }

    // ---------- from the file ----------

    private static let beside = ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "Cover.jpg", "Folder.jpg", "front.jpg", "AlbumArt.jpg"]

    static func file(_ t: Track, px: CGFloat) -> UIImage? {
        guard let u = Places.url(t.id) else { return nil }
        Meter.hit("covers read from files")
        var d = Tags.read(u.path, art: true)?.art
        if d == nil, t.ext != "flac" {
            var f: AudioFileID?
            if AudioFileOpenURL(u as CFURL, .readPermission, 0, &f) == noErr, let f = f {
                var a: Unmanaged<CFData>?, n = UInt32(MemoryLayout<Unmanaged<CFData>?>.size)
                if AudioFileGetProperty(f, kAudioFilePropertyAlbumArtwork, &n, &a) == noErr { d = a?.takeRetainedValue() as Data? }
                AudioFileClose(f)
            }
            if d == nil, ["m4a", "m4b", "mp4", "alac"].contains(t.ext) {
                d = AVURLAsset(url: u).commonMetadata.first { $0.commonKey == .commonKeyArtwork }?.dataValue
            }
        }
        if let d = d, let i = shrink(d, px) { return i }
        let dir = u.deletingLastPathComponent()
        for n in beside { if let d = try? Data(contentsOf: dir.appendingPathComponent(n), options: .mappedIfSafe), let i = shrink(d, px) { return i } }
        return nil
    }

    /// Read straight to the size asked for: the full picture is never unpacked. The short side fills the place.
    private static func shrink(_ d: Data, _ px: CGFloat) -> UIImage? {
        guard let s = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? CGFloat, let h = p[kCGImagePropertyPixelHeight] as? CGFloat, w > 0, h > 0 else { return nil }
        let long = min(px * max(w, h) / min(w, h), px * 3)
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: long]
        return CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
    }

    /// The large one for the player: always a square, always something to show.
    static func big(_ t: Track, px: CGFloat, then: @escaping (UIImage, Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let (i, real) = square(t, px: px)
            DispatchQueue.main.async { then(i, real) }
        }
    }
    static func square(_ t: Track, px: CGFloat) -> (image: UIImage, real: Bool) {
        var i = playing(t, px: px)
        if let c = i?.cgImage, c.width != c.height {
            let s = min(c.width, c.height)
            i = c.cropping(to: CGRect(x: (c.width - s) / 2, y: (c.height - s) / 2, width: s, height: s)).map { UIImage(cgImage: $0) }
        }
        return i.map { ($0, true) } ?? (letter(t, side: px / 2, radius: 0), false)
    }

    // ---------- one colour ----------

    private static var colours: [String: UIColor] = [:]
    static func accent(_ t: Track?, then: @escaping (UIColor) -> Void) {
        guard Settings.colour, let t = t else { then(Ink.peach); return }
        if let c = colours[t.artKey] { then(c); return }
        DispatchQueue.global(qos: .userInitiated).async {
            var out = Ink.peach
            if let c = playing(t, px: 64)?.cgImage {
                let w = min(c.width, 64), h = min(c.height, 64)
                var px = [UInt8](repeating: 0, count: w * h * 4)
                px.withUnsafeMutableBytes { b in
                    CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?
                        .draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
                }
                let p = Colour.pick(px)
                out = UIColor(red: p.r, green: p.g, blue: p.b, alpha: 1)
            }
            DispatchQueue.main.async { colours[t.artKey] = out; then(out) }
        }
    }
}
