// On-phone picture smarts with Apple's Vision framework (runs on the CPU on an iPhone 6s, which has no Neural
// Engine, so every job here is capped, cancellable and off the main thread): reading text in a picture,
// labelling what's in it, "looks like" feature prints, difference hashes for look-alikes, and palettes.

import CoreImage
import UIKit
import Vision

enum Looks {
    private static let queue = DispatchQueue(label: "yrs.pins.looks", qos: .userInitiated)

    /// A picture as a CGImage no larger than `maxPx` on its longest side (decoded off the main thread).
    static func image(_ url: String, maxPx: Int) async -> CGImage? {
        await Pictures.shared.load(PictureRequest.fit(url, maxPoints: CGFloat(maxPx), scale: 1))?.cgImage
    }

    private static func run<T>(_ work: @escaping () -> T) async -> T {
        let box: Sent<T> = await withCheckedContinuation { c in
            queue.async { c.resume(returning: Sent(value: autoreleasepool { work() })) }
        }
        return box.value
    }

    /// Every line of text in the picture, top to bottom. `accurate` is slower (about 2 s on a 6s) but much better.
    static func text(_ cg: CGImage, accurate: Bool) async -> String {
        let img = Sent(value: cg)
        return await run {
            let req = VNRecognizeTextRequest()
            if VNRecognizeTextRequest.supportedRevisions.contains(VNRecognizeTextRequestRevision2) {
                req.revision = VNRecognizeTextRequestRevision2
            }
            req.recognitionLevel = accurate ? .accurate : .fast
            req.usesLanguageCorrection = accurate
            let langs = Locale.preferredLanguages.map { $0.replacingOccurrences(of: "_", with: "-") }
            let supported = (try? req.supportedRecognitionLanguages()) ?? ["en-US"]
            let pick = langs.filter { l in supported.contains(l) || supported.contains { $0.hasPrefix(l.prefix(2)) } }
                .compactMap { l in supported.first { $0 == l } ?? supported.first { $0.hasPrefix(l.prefix(2)) } }
            req.recognitionLanguages = Array(NSOrderedSet(array: pick + ["en-US"]).compactMap { $0 as? String }.prefix(3))
            let h = VNImageRequestHandler(cgImage: img.value, options: [:])
            do { try h.perform([req]) } catch { return "" }
            let obs = (req.results ?? []).sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            return obs.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
    }

    /// A few words for what's in the picture ("kitchen", "dog", "food"), most confident first.
    static func labels(_ cg: CGImage) async -> [String] {
        let img = Sent(value: cg)
        return await run {
            let req = VNClassifyImageRequest()
            let h = VNImageRequestHandler(cgImage: img.value, options: [:])
            do { try h.perform([req]) } catch { return [] }
            return (req.results ?? []).filter { $0.confidence > 0.35 }.prefix(3)
                .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
        }
    }

    /// A "looks like" print: closer prints mean pictures that look more alike.
    static func featurePrint(_ cg: CGImage) async -> VNFeaturePrintObservation? {
        let img = Sent(value: cg)
        let r: Sent<VNFeaturePrintObservation?> = await run {
            let req = VNGenerateImageFeaturePrintRequest()
            req.imageCropAndScaleOption = .scaleFill
            let h = VNImageRequestHandler(cgImage: img.value, options: [:])
            do { try h.perform([req]) } catch { return Sent(value: nil) }
            return Sent(value: req.results?.first)
        }
        return r.value
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float {
        var d: Float = .greatestFiniteMagnitude
        try? a.computeDistance(&d, to: b)
        return d
    }

    /// The picture's pixels at `side`×`side`, as 0xRRGGBB (for palettes).
    static func pixels(_ cg: CGImage, side: Int = 40) -> [UInt32] {
        var buf = [UInt8](repeating: 0, count: side * side * 4)
        let ok: Bool = buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard ok else { return [] }
        return stride(from: 0, to: buf.count, by: 4).map { UInt32(buf[$0]) << 16 | UInt32(buf[$0 + 1]) << 8 | UInt32(buf[$0 + 2]) }
    }

    /// The picture shrunk to 9×8 greys, for a difference hash.
    static func gray9x8(_ cg: CGImage) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: 72)
        let ok: Bool = buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: 9, height: 8, bitsPerComponent: 8, bytesPerRow: 9,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 9, height: 8))
            return true
        }
        return ok ? buf : []
    }

    /// A QR code for `text`, crisp at `side` points.
    @MainActor
    static func qr(_ text: String, side: CGFloat) -> UIImage? {
        guard let f = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        f.setValue(Data(text.utf8), forKey: "inputMessage")
        f.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = f.outputImage else { return nil }
        let k = side * UIScreen.main.scale / out.extent.width
        let scaled = out.transformed(by: CGAffineTransform(scaleX: k, y: k))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg, scale: UIScreen.main.scale, orientation: .up)
    }
}
