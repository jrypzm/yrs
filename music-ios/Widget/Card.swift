// Pearl. What a widget looks like: the cover from edge to edge, going out of focus into black, and on the black the song.
import SwiftUI
import UIKit

struct Front_: View {
    let show: Show?, size: Shelf.Size, picture: UIImage?, now: Date
    var met = true                                             // has Pearl been here at all?

    private var tint: Color { show.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue, opacity: 1) } ?? .white }
    private func words(_ name: CGFloat, _ who: CGFloat, _ gap: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: gap) {
            Text(show?.name ?? "Pearl").font(.custom("InterDisplay-Bold", fixedSize: name)).kerning(-0.026 * name).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.78)
            Text(show?.who ?? (met ? "Choose a song" : "Open Pearl once")).font(.custom("Inter-Medium", fixedSize: who)).foregroundColor(.white.opacity(0.7)).lineLimit(1)
        }
    }
    private var line: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.2))
                if let s = show, let l = Hand.line(s, now, g.size.width, tint) { l } else { Rectangle().fill(tint).frame(width: g.size.width * CGFloat(show?.part(now) ?? 0)) }
            }.clipped()
        }.frame(height: 2.5).opacity(show == nil ? 0 : 1)
    }
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            back
            switch size {
            case .small: words(17, 13, 1).padding(.horizontal, 15).padding(.bottom, 13)
            case .medium: VStack(alignment: .leading, spacing: 11) { words(21, 14, 1); line }.padding(.horizontal, 20).padding(.bottom, 16)
            case .large: VStack(alignment: .leading, spacing: 18) { words(28, 16, 2); line }.padding(.horizontal, 22).padding(.bottom, 25)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(show.map { "\($0.name), \($0.who)" } ?? "Pearl")
    }
    var back: some View {
        GeometryReader { g in
            ZStack {
                Color.black
                if let p = picture { Image(uiImage: p).resizable().aspectRatio(contentMode: .fill).frame(width: g.size.width, height: g.size.height).clipped() }
            }
        }
    }
}

/// A line that glides. iOS 15 gives a widget only still pictures, one after another, but there is one thing it moves by itself: the hands
/// of its own clock. So the line is the edge of a very large, very slow hand. It turns around a point far below the widget, and of its
/// circle one sees only the few points that pass behind the line: there it goes straight on. The phone does this without asking anyone.
enum Hand {
    private static let kind: Any.Type? = { if #available(iOS 16, *) { return nil }; return _typeByName("9WidgetKit24_ClockHandRotationEffectV") }()
    static var there: Bool { kind != nil }
    private static let day = 86_400.0

    /// How often it goes round in a day, and how far away its middle is, so that its edge goes `speed` points a second.
    static func plan(_ speed: Double) -> (turns: Double, far: Double) {
        let turns = max((speed * day / (2 * .pi * 1500)).rounded(), 1)
        return (turns, speed * day / (2 * .pi * turns))
    }
    static func line(_ s: Show, _ now: Date, _ w: CGFloat, _ tint: Color) -> AnyView? {
        guard let k = kind as? Decodable.Type, s.playing, s.calm != true, s.secs > 0, s.moment(now) < s.secs, w > 1 else { return nil }
        let (turns, far) = plan(Double(w) / s.secs)
        guard far > 400 else { return nil }                                       // hours long: it would not go straight, and nobody sees it move
        // where the hand of the clock is when the song is half over: there the edge has to stand in the middle
        let half = s.stamp.addingTimeInterval(s.secs / 2 - s.at).timeIntervalSince1970, round = day / turns
        let at = half.truncatingRemainder(dividingBy: round) / round * 2 * .pi
        let high: CGFloat = 120, wide = w * 1.4, across = CGFloat(far) * 2 + high
        // iOS turns it rightly only around its own middle, so the hand lies in an empty square as large as the whole clock
        let json = "{\"anchor\":[0.5,0.5],\"period\":\(round),\"timeZone\":{\"identifier\":\"GMT\"}}"
        func make<T: Decodable>(_ t: T.Type) -> Any? { try? JSONDecoder().decode(T.self, from: Data(json.utf8)) }
        guard let m = _openExistential(k, do: make) as? any ViewModifier else { return nil }
        func with<M: ViewModifier>(_ m: M) -> AnyView {
            AnyView(GeometryReader { g in
                Color.clear.overlay(
                    ZStack(alignment: .topLeading) { Color.clear; Rectangle().fill(tint).frame(width: wide, height: high).offset(x: across / 2 - wide) }
                        .frame(width: across, height: across).rotationEffect(.radians(-at)).modifier(m).offset(y: (g.size.height - high) / 2)
                , alignment: .top)
            })
        }
        return with(m)
    }
}
