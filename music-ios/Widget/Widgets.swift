// Pearl. The widgets themselves: small, medium and large. They only ever read what the app has left for them.
import SwiftUI
import WidgetKit
import os

struct Moment: TimelineEntry { let date: Date, show: Show?, size: Shelf.Size, picture: UIImage?; var met = true }

/// How far the widget came, step by step: told by a number that always gets through, and written down where that is allowed.
enum Trace {
    private static var lines: [String] = [], sign = Sign()
    /// Tweaks that were put into this program from outside.
    private static let guests: String = {
        let own = Bundle.main.bundlePath
        return (0..<_dyld_image_count()).compactMap { _dyld_get_image_name($0).map { String(cString: $0) } }
            .filter { n in !["/System/", "/usr/lib/", "/private/preboot/Cryptexes", "/Library/Developer/"].contains { n.hasPrefix($0) } && !n.contains("/Contents/") && !n.contains(own) && !n.contains("PearlWidget") }.map { ($0 as NSString).lastPathComponent }.joined(separator: " ")
    }()
    static func step(_ s: Sign.Step, _ more: String = "", song: Bool = false, picture: Bool = false) {
        let left = UInt64(os_proc_available_memory() / 1_048_576)
        lines.append("\(Int(Date().timeIntervalSince1970)) \(s) \(left) MB left\(more.isEmpty ? "" : ", " + more)")
        if s == .opened { lines.append("home \(NSHomeDirectory()), guests: \(guests.isEmpty ? "none" : guests)") }
        sign.step = s; sign.left = left; sign.when = UInt64(Date().timeIntervalSince1970); sign.song = song || sign.song; sign.picture = picture || sign.picture
        sign.leave()                                             // first the number, in case writing is what stops it
        sign.writes = Shelf.ran(lines.suffix(24).joined(separator: "\n"))
        if s == .opened { sign.shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Shelf.group) != nil }
        sign.leave()
    }
}

struct Source: TimelineProvider {
    private func size(_ c: Context) -> Shelf.Size { c.family == .systemSmall ? .small : c.family == .systemMedium ? .medium : .large }
    private func nobody(_ s: Shelf.Size) -> UIImage? { Bundle.main.path(forResource: "none-" + s.rawValue, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:)) }

    private func now(_ s: Shelf.Size) -> (Show?, UIImage?) {
        guard let w = Shelf.read() else { return (nil, nobody(s)) }
        return (w, Shelf.picture(w.key, s).flatMap { UIImage(contentsOfFile: $0.path) })
    }

    func placeholder(in c: Context) -> Moment { Trace.step(.placeholder, size(c).rawValue); return Moment(date: Date(), show: nil, size: size(c), picture: nobody(size(c))) }
    func getSnapshot(in c: Context, completion: @escaping (Moment) -> Void) {
        let s = size(c), (w, p) = now(s)
        Trace.step(.snapshot, s.rawValue, song: w != nil, picture: p != nil)
        completion(p == nil ? placeholder(in: c) : Moment(date: Date(), show: w, size: s, picture: p))
    }
    func getTimeline(in c: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let s = size(c)
        Trace.step(.asked, s.rawValue)
        Shelf.want(s)
        let (w, p) = now(s), date = Date()
        // Pearl may be playing right now; if so it draws what is missing and calls again
        if w == nil || p == nil { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(Shelf.knock), nil, nil, true) }
        // each of these is kept by iOS as a picture, so the larger the widget the fewer
        // Pearl calls when something changes. Should a call ever get lost, the widget looks for itself: when the song is over, or now and then
        let met = Shelf.met, left = w.map { $0.secs - $0.moment(date) } ?? 0
        let next = date.addingTimeInterval(w?.playing == true && p != nil ? max(left, 60) + 3 : w == nil || p == nil ? 600 : 1800)
        // iOS refuses a timeline that is too heavy and leaves a blank square instead, so there are never many
        let most = s == .small ? 1 : s == .medium ? 8 : 5
        completion(Timeline(entries: (w?.beats(date, most: most) ?? [date]).map { Moment(date: $0, show: w, size: s, picture: p, met: met) }, policy: .after(next)))
        Trace.step(.given, "\(s.rawValue), Pearl was here \(met), picture \(p.map { "\(Int($0.size.width * $0.scale)) wide" } ?? "none")", song: w != nil, picture: p != nil)
    }
}

struct Face: View {
    let m: Moment
    var body: some View {
        let f = Front_(show: m.show, size: m.size, picture: m.picture, now: m.date, met: m.met)
        // from iOS 17 a widget has to say which part of it is the background
        // never as grey bars: before the first song it says so in words
        if #available(iOSApplicationExtension 17.0, *) { f.containerBackground(for: .widget) { Color.black }.unredacted() } else { f.unredacted() }
    }
}

extension WidgetConfiguration {
    /// The cover goes to the very edge; from iOS 17 that has to be asked for.
    func edge() -> some WidgetConfiguration {
        if #available(iOSApplicationExtension 17.0, *) { return contentMarginsDisabled() } else { return self }
    }
}

@main struct PearlWidget: Widget {
    init() { Trace.step(.opened, Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") }
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pearl", provider: Source()) { Face(m: $0) }
            .configurationDisplayName("Pearl")
            .description("The song that is playing.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .edge()
    }
}
