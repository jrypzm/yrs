// Diagnostics, so "it's slow" turns into numbers: every Pinterest request (status, time, size), how long the
// first pins took, how long a video took to start, and a hitch meter that measures dropped frames while you
// scroll (Apple's measure: hitch milliseconds per second of scrolling; under 5 is smooth, over 10 you feel it).
// Nothing here leaves the phone.

import UIKit

@MainActor
enum Diag {
    static let launched = Date()
    private(set) static var lines: [RequestLog] = []
    static var firstPins: TimeInterval?
    static var lastVideoStart: TimeInterval?
    static var videoError: String?
    static var homeFromCache = false
    /// Multi-photo pins whose feed entry left pages out, and how many lookups brought them back.
    static var slidesMissing = 0
    static var slidesFetched = 0

    static func add(_ l: RequestLog) {
        lines.append(l)
        if lines.count > 60 { lines.removeFirst(lines.count - 60) }
    }

    static func markFirstPins() {
        if firstPins == nil { firstPins = Date().timeIntervalSince(launched) }
    }

    static var report: String {
        var out: [String] = []
        let v = ProcessInfo.processInfo.operatingSystemVersion
        out.append("iOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion) · \(lowRAM ? "2 GB" : "large") memory · \(Adapt.describe)")
        out.append("Signed in: \(Account.isSignedIn ? "yes" : "no")\(Account.expired ? " (expired)" : "")")
        if let f = firstPins { out.append(String(format: "First pins on screen: %.2f s after launch%@", f, homeFromCache ? " (from cache)" : "")) }
        if let s = lastVideoStart { out.append(String(format: "Last video started in %.2f s", s)) }
        if let e = videoError { out.append("Last video problem: \(e)") }
        out.append(FrameMeter.shared.summary)
        if slidesMissing > 0 { out.append("Multi-photo pins missing pages: \(slidesMissing), filled in: \(slidesFetched)") }
        out.append("")
        out.append("Recent requests:")
        for l in lines.reversed().prefix(30) {
            out.append("\(l.status) \(l.name) \(l.ms) ms \(l.bytes / 1024) KB\(l.signedIn ? " ●" : "")")
        }
        return out.joined(separator: "\n")
    }
}

/// Counts frames that missed their deadline while a list is scrolling.
@MainActor
final class FrameMeter: NSObject {
    static let shared = FrameMeter()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var scrolling: TimeInterval = 0
    private var hitches: TimeInterval = 0
    private var worst: TimeInterval = 0

    func start() {
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .tracking)     // only runs while a finger or a fling is moving a list
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
        last = 0
    }

    @objc private func tick(_ l: CADisplayLink) {
        defer { last = l.timestamp }
        guard last > 0 else { return }
        let gap = l.timestamp - last
        let frame = l.duration > 0 ? l.duration : 1.0 / 60
        guard gap < 0.5 else { return }            // a pause between scrolls, not a hitch
        scrolling += gap
        if gap > frame * 1.5 {
            hitches += gap - frame
            worst = max(worst, gap)
        }
    }

    var summary: String {
        guard scrolling > 1 else { return "Scrolling smoothness: scroll a feed for a few seconds to measure." }
        let ratio = hitches * 1000 / scrolling
        let verdict = ratio < 5 ? "smooth" : ratio < 10 ? "a little rough" : "rough"
        return String(format: "Scrolling: %.1f ms of hitches per second (%@), worst frame %.0f ms, over %.0f s", ratio, verdict, worst * 1000, scrolling)
    }
}

/// Plays it lighter when the phone is in Low Power Mode, hot, or short of memory.
enum Adapt {
    /// Saver mode: Settings › Saver mode (automatic in Low Power Mode or when the phone runs hot, or always/never).
    static var lean: Bool {
        switch UserDefaults.standard.integer(forKey: "pref.saver") {
        case 1: return true
        case 2: return false
        default:
            let p = ProcessInfo.processInfo
            return p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical
        }
    }

    /// How many tiles ahead to fetch while scrolling.
    static var prefetchDepth: Int { lean ? 6 : (lowRAM ? 12 : 24) }

    /// Never fetch a video wider than this.
    static func videoWidth(_ shownPx: Int) -> Int { lean ? min(shownPx, 360) : shownPx }

    static var describe: String {
        let p = ProcessInfo.processInfo
        var bits: [String] = []
        if p.isLowPowerModeEnabled { bits.append("Low Power Mode") }
        switch p.thermalState {
        case .serious: bits.append("hot")
        case .critical: bits.append("very hot")
        default: break
        }
        return bits.isEmpty ? "normal power" : bits.joined(separator: ", ")
    }
}
