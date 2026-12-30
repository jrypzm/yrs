// Diver. What the app and its share button both do with a song that has come: the cover, the names, and its place.
import UIKit

enum Bring {
    private static let fm = FileManager.default, lock = NSLock()
    static func cover(_ s: Song) async -> Data? {
        // not every video has the large picture; the small one always is there
        for u in [s.cover(1200), s.cover(300)] {
            guard let u else { continue }
            let d = try? await Tube.sure { () async throws -> Data in let (d, a) = try await Tube.line.data(from: u); return (a as? HTTPURLResponse)?.statusCode == 200 ? d : Data() }
            if let d, d.count > 500 { return d }
        }
        return nil
    }
    /// A video's picture is wide; a cover is square.
    static func square(_ d: Data?) -> Data? {
        guard let d, let i = UIImage(data: d), let c = i.cgImage, abs(c.width - c.height) > 2 else { return d }
        let n = min(c.width, c.height); return c.cropping(to: CGRect(x: (c.width - n) / 2, y: (c.height - n) / 2, width: n, height: n)).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.92) } ?? d
    }
    /// Puts the song from `raw` into `folder`, and a small cover at `small`. The name of its file, or nothing if it was broken.
    static func finish(_ s: Song, _ raw: URL, _ big: Data?, _ folder: URL, _ small: URL) -> String? {
        let c = square(big), half = raw.appendingPathExtension("m4a"); defer { try? fm.removeItem(at: half) }
        do { try Box.finish(raw, half, Tags(name: s.name, artist: s.artist, album: s.album, cover: c)) } catch { return nil }
        lock.lock(); defer { lock.unlock() }
        var name = s.file + ".m4a", n = 2; while fm.fileExists(atPath: folder.appendingPathComponent(name).path) { name = "\(s.file) \(n).m4a"; n += 1 }
        do { try fm.moveItem(at: half, to: folder.appendingPathComponent(name)) } catch { do { try fm.copyItem(at: half, to: folder.appendingPathComponent(name)) } catch { return nil } }
        if let c, let i = UIImage(data: c)?.preparingThumbnail(of: CGSize(width: 168, height: 168)) { try? i.jpegData(compressionQuality: 0.85)?.write(to: small) }
        return name
    }
    /// A song on the phone, as it is written down.
    struct Line: Codable { let song: Song, file: String, shown: Bool }

    /// The same cover under water: blue, and only every other line of it.
    static func sunk(_ i: UIImage) -> UIImage {
        let n: CGFloat = 56, r = CGRect(x: 0, y: 0, width: n, height: n), f = UIGraphicsImageRendererFormat.default(); f.opaque = true
        return UIGraphicsImageRenderer(size: r.size, format: f).image { c in
            let k = max(n / max(i.size.width, 1), n / max(i.size.height, 1)), w = i.size.width * k, h = i.size.height * k; i.draw(in: CGRect(x: (n - w) / 2, y: (n - h) / 2, width: w, height: h)); let g = c.cgContext; g.setBlendMode(.multiply)
            let s = CGColorSpaceCreateDeviceRGB(); g.drawLinearGradient(CGGradient(colorsSpace: s, colors: [UIColor(red: 0.09, green: 0.66, blue: 1, alpha: 1).cgColor, UIColor(red: 0.04, green: 0.24, blue: 0.94, alpha: 1).cgColor] as CFArray, locations: [0, 1])!, start: .zero, end: CGPoint(x: 0, y: n), options: [])
            g.setBlendMode(.normal); g.setFillColor(UIColor.black.cgColor); var y: CGFloat = 5; while y < n { g.fill(CGRect(x: 0, y: y, width: n, height: 3)); y += 8 }
        }
    }
}
