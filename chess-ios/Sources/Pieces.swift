// Piece artwork. Each piece is drawn once from its Unicode chess glyph — filled in the piece's colour
// with a thin contrasting outline so it reads clearly on both light and dark squares — and cached as a
// crisp image for its cell size. No image assets to ship; the whole app stays tiny.

import UIKit

enum Pieces {
    // Solid (filled) glyphs, used for both colours and tinted, so white and black match in weight.
    private static let glyph: [UInt32] = [0x265F, 0x265E, 0x265D, 0x265C, 0x265B, 0x265A]  // P N B R Q K
    private static var cache: [String: UIImage] = [:]

    static func image(for piece: Piece, cell: CGFloat) -> UIImage {
        let scale = UIScreen.main.scale
        let px = Int((cell * scale).rounded())
        let key = "\(piece.zIndex)-\(px)"
        if let c = cache[key] { return c }

        let fill   = piece.color == .white ? UIColor(red: 0.97, green: 0.97, blue: 0.95, alpha: 1)
                                           : UIColor(red: 0.15, green: 0.15, blue: 0.17, alpha: 1)
        let stroke = piece.color == .white ? UIColor(white: 0.12, alpha: 0.95)
                                           : UIColor(white: 0.88, alpha: 0.85)

        let fontSize = cell * 0.82
        let font = UIFont.systemFont(ofSize: fontSize)
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fill,
            .strokeColor: stroke,
            .strokeWidth: -6.0,           // negative → fill AND stroke the glyph
            .paragraphStyle: para,
        ]
        let str = String(UnicodeScalar(glyph[piece.kind.rawValue])!)

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: cell, height: cell))
        let img = renderer.image { _ in
            let lineHeight = font.lineHeight
            let rect = CGRect(x: 0, y: (cell - lineHeight) / 2, width: cell, height: lineHeight)
            (str as NSString).draw(in: rect, withAttributes: attrs)
        }
        cache[key] = img
        return img
    }

    /// Render all pieces for a cell size up front, so the first move doesn't hitch.
    static func preload(cell: CGFloat) {
        for color in [Color.white, .black] {
            for kind in Kind.allCases { _ = image(for: Piece(color: color, kind: kind), cell: cell) }
        }
    }
}
