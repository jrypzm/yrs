// Pearl. The widgets themselves: small, medium and large. They only ever read what the app has left for them.
import SwiftUI
import WidgetKit

struct Moment: TimelineEntry { let date: Date, show: Show?, size: Shelf.Size, picture: UIImage?; var met = true }

struct Source: TimelineProvider {
    private func size(_ c: Context) -> Shelf.Size { c.family == .systemSmall ? .small : c.family == .systemMedium ? .medium : .large }
    private func nobody(_ s: Shelf.Size) -> UIImage? { Bundle.main.path(forResource: "none-" + s.rawValue, ofType: "jpg").flatMap(UIImage.init(contentsOfFile:)) }

    private func now(_ s: Shelf.Size) -> (Show?, UIImage?) {
        guard let w = Shelf.read() else { return (nil, nobody(s)) }
        return (w, Shelf.picture(w.key, s).flatMap { UIImage(contentsOfFile: $0.path) })
    }

    func placeholder(in c: Context) -> Moment { Moment(date: Date(), show: nil, size: size(c), picture: nobody(size(c))) }
    func getSnapshot(in c: Context, completion: @escaping (Moment) -> Void) {
        let s = size(c), (w, p) = now(s)
        completion(p == nil ? placeholder(in: c) : Moment(date: Date(), show: w, size: s, picture: p))
    }
    func getTimeline(in c: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        let s = size(c)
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
        Shelf.ran("\(s.rawValue), song \(w != nil), picture \(p.map { "\(Int($0.size.width * $0.scale)) wide" } ?? "none"), Pearl was here \(met), home \(NSHomeDirectory()), shared \(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Shelf.group) != nil)")
        completion(Timeline(entries: (w?.beats(date, most: most) ?? [date]).map { Moment(date: $0, show: w, size: s, picture: p, met: met) }, policy: .after(next)))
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
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "pearl", provider: Source()) { Face(m: $0) }
            .configurationDisplayName("Pearl")
            .description("The song that is playing.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .edge()
    }
}
