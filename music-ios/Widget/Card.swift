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
                Rectangle().fill(tint).frame(width: g.size.width * CGFloat(show?.part(now) ?? 0))
            }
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
